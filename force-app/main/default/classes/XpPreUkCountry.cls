/**
 * The years before the UK on the countries list (IPCBR1 Q55-Q63). QC call of 26/11/2026, John: most clients lived in
 * Ireland (or Australia) from birth until they went to the UK, and the list only had the country they came back to,
 * from the date they came back. "We got to tell team, 'you were in Ireland from birth up until you went to the UK. Is
 * that right?' ... Birth to UK, UK to current."
 *
 * Missing when the claimant lived in the UK, the date they went there (lived in the UK from, else worked there from,
 * else about the date they left less the approximate years there) is more than 90 days after the date of birth, and no
 * country row of their own starts before that date. The row to add:
 *  - country: the home address's country; else the nationality; else the country marked "now" (never the UK);
 *  - from the date of birth to the date they went to the UK, not "now";
 *  - the social security number of that country's own row (the "now" one first), as the number does not change.
 *
 * Used by the Lived & Worked card (XpLivedWorkedController: "Add the years before the UK", one click) and by
 * BP_MissingInfo (a reminder for the agent only, never sent to the client, does not block). Reads only.
 */
public without sharing class XpPreUkCountry {

    // The dates are approximate (the portal forces a whole day): going within 90 days of birth leaves nothing before
    @TestVisible
    private static final Integer MIN_DAYS = 90;
    private static final Set<String> UK_CODES = new Set<String>{ 'GB', 'GBR', 'UK', 'IM', 'IMN', 'JE', 'JEY', 'GG', 'GGY' };
    // The nationality as typed on the form, to the country's code (used only when the home country is not known)
    private static final Map<String, String> CODE_BY_NATIONALITY = new Map<String, String>{
        'irish' => 'IE', 'australian' => 'AU', 'canadian' => 'CA', 'new zealander' => 'NZ', 'new zealand' => 'NZ',
        'american' => 'US', 'south african' => 'ZA', 'maltese' => 'MT', 'cypriot' => 'CY', 'indian' => 'IN',
        'spanish' => 'ES', 'portuguese' => 'PT', 'french' => 'FR', 'german' => 'DE', 'italian' => 'IT', 'dutch' => 'NL', 'polish' => 'PL'
    };

    public class Suggestion {
        /** Two-letter code of Country__c, as the rows keep it; null when no country could be told (the agent picks it). */
        @AuraEnabled public String countryCode;
        @AuraEnabled public String countryName;
        /** The date of birth. */
        @AuraEnabled public Date fromDate;
        /** The date they went to the UK. */
        @AuraEnabled public Date toDate;
        /** True when toDate is the date they left less the approximate years (no "from" date given). */
        @AuraEnabled public Boolean approximate = false;
        @AuraEnabled public String socialSecurityNumber;
    }

    /**
     * The date they went to the UK: lived there from, else worked there from, else the date they left less the
     * approximate years there (the form asks "Left UK" and "approx. years" when the start is not known: C05501, C05518,
     * C05521, C05524 on 26/11/2026). Null when they never lived there or none of it is given.
     */
    public static Date ukStart(Basic__c b) {
        if (b == null || b.Claimant_ever_Lived_UK__c != true) return null;
        if (b.Claimant_lived_UK_From__c != null) return b.Claimant_lived_UK_From__c;
        if (b.Claimant_worked_UK_From__c != null) return b.Claimant_worked_UK_From__c;
        return fromApproxYears(b);
    }

    // Read by name: a caller's query may not have them
    private static Date fromApproxYears(Basic__c b) {
        Map<String, Object> given = b.getPopulatedFieldsAsMap();
        Date leftUk = (Date) given.get('Claimant_lived_UK_to__c');
        Object years = given.get('Approx_Years_in_UK__c');
        if (leftUk == null || years == null) return null;
        Decimal y = Decimal.valueOf(String.valueOf(years));
        if (y <= 0) return null;
        return leftUk.addMonths(-((y * 12).round(System.RoundingMode.HALF_UP).intValue()));
    }

    /** True when the years before the UK are missing (see the class comment). No query. */
    public static Boolean isMissing(Basic__c b, List<Claimant_Country_lived__c> rows) {
        Date went = ukStart(b);
        Date born = b == null ? null : b.Claimant_dob__c;
        if (went == null || born == null || born.daysBetween(went) <= MIN_DAYS) return false;
        for (Claimant_Country_lived__c c : rows == null ? new List<Claimant_Country_lived__c>() : rows) {
            if (c.Is_Partner__c != true && c.From_date__c != null && c.From_date__c < went) return false;
        }
        return true;
    }

    /** The row to add, or null when nothing is missing. */
    public static Suggestion suggest(Basic__c b, List<Claimant_Country_lived__c> rows) {
        if (!isMissing(b, rows)) return null;
        List<Claimant_Country_lived__c> own = new List<Claimant_Country_lived__c>();
        for (Claimant_Country_lived__c c : rows == null ? new List<Claimant_Country_lived__c>() : rows) {
            if (c.Is_Partner__c != true) own.add(c);
        }
        // Read by name: a caller's query may not have these two
        Map<String, Object> given = b.getPopulatedFieldsAsMap();
        String homeCode = code((String) given.get('Current_Address_Abroad_Country__c'));
        String homeName = (String) given.get('Current_Address_Abroad_Country_Name__c');
        String nationality = (String) given.get('Claimant_nationality__c');
        String nationalityCode = String.isBlank(nationality) ? null : CODE_BY_NATIONALITY.get(nationality.trim().toLowerCase());
        String nowCode = null;
        for (Claimant_Country_lived__c c : own) {
            if (c.Is_Live_Here_Now__c == true && code(c.Country_Type__c) != null) {
                nowCode = code(c.Country_Type__c);
                break;
            }
        }

        // The codes and names the table knows (the card saves only a code of Country__c)
        Set<String> codes = new Set<String>();
        for (String c : new List<String>{ homeCode, nationalityCode, nowCode }) {
            if (c != null) codes.add(c);
        }
        Set<String> names = new Set<String>();
        if (String.isNotBlank(homeName)) names.add(homeName.trim());
        if (String.isNotBlank(nationality)) names.add(nationality.trim());
        Map<String, String> nameByCode = new Map<String, String>();
        Map<String, String> codeByName = new Map<String, String>();
        if (!codes.isEmpty() || !names.isEmpty()) {
            for (Country__c c : [SELECT Name, Country_Code__c FROM Country__c WHERE Country_Code__c IN :codes OR Name IN :names LIMIT 50]) {
                String k = code(c.Country_Code__c);
                if (k == null) continue;
                nameByCode.put(k, c.Name);
                codeByName.put(c.Name.trim().toLowerCase(), k);
            }
        }
        if (homeCode == null && String.isNotBlank(homeName)) homeCode = codeByName.get(homeName.trim().toLowerCase());
        if (nationalityCode == null && String.isNotBlank(nationality)) nationalityCode = codeByName.get(nationality.trim().toLowerCase());

        Suggestion s = new Suggestion();
        s.fromDate = b.Claimant_dob__c;
        s.toDate = ukStart(b);
        s.approximate = b.Claimant_lived_UK_From__c == null && b.Claimant_worked_UK_From__c == null;
        for (String c : new List<String>{ homeCode, nationalityCode, nowCode }) {
            if (c != null && nameByCode.containsKey(c)) {
                s.countryCode = c;
                s.countryName = nameByCode.get(c);
                break;
            }
        }
        if (s.countryCode == null) return s;
        // The number of that country's own row, the "now" one first
        for (Integer pass = 0; pass < 2 && s.socialSecurityNumber == null; pass++) {
            for (Claimant_Country_lived__c c : own) {
                if ((pass == 0) != (c.Is_Live_Here_Now__c == true)) continue;
                if (code(c.Country_Type__c) == s.countryCode && String.isNotBlank(c.Social_Security_Number__c)) {
                    s.socialSecurityNumber = c.Social_Security_Number__c.trim();
                    break;
                }
            }
        }
        return s;
    }

    // Upper-case code, or null when blank or the UK
    private static String code(String value) {
        if (String.isBlank(value)) return null;
        String c = value.trim().toUpperCase();
        return UK_CODES.contains(c) ? null : c;
    }
}