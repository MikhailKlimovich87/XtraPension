/**
 * How the IPCBR1, the IPC1394 and the Client Summary print an address in the UK (QC training call of 26/11/2026, John,
 * on C05519; salesforce/claims-qc-call-2611-forms/README.md). Nothing stored changes, only what is printed:
 *
 *  - countryToPrint: no "United Kingdom" / "UK" / "U.K." / "Great Britain" / "GB" after an address in the UK ("I'd
 *    prefer to not see the UK in there... we don't need the UK for addresses within the UK"). Any other country
 *    ("Isle of Man", "Northern Ireland", "England", "Ireland") is printed as it is stored.
 *  - address2ToPrint: an Address 2 that only repeats the town ("48-55 Tavistock Square / London / London") is left
 *    out, capitals and spaces aside.
 *  - postcodeToPrint: a UK postcode typed as its first part and the lone sector digit ("NW5 2", "CV37 0", also "NW5 2A")
 *    prints as the first part ("NW5"): "the way the 2 is hanging out there... is not meaningful". The agents may keep
 *    typing it (John's rule of 21/11/2026, feedback_claims_postcode_first_part); the form prints the outward code.
 *    A whole postcode, the first part alone, "NA" and anything else are printed as stored, and so is any postcode of
 *    a row whose country is not the UK (a Canadian "K1A 0" is not touched).
 */
public with sharing class XpUkAddressPrint {

    // The names of the UK itself, without dots and spaces, in small letters
    private static final Set<String> UK_NAMES = new Set<String>{ 'unitedkingdom', 'uk', 'greatbritain', 'gb' };
    // Where a UK-shaped postcode is used: the UK, its four nations and the Crown dependencies
    private static final Set<String> UK_POSTCODE_PLACES = new Set<String>{
        'unitedkingdom', 'uk', 'greatbritain', 'gb', 'britain', 'england', 'scotland', 'wales', 'northernireland',
        'isleofman', 'jersey', 'guernsey', 'channelislands'
    };
    // The outward code, the letters each position may hold (the pattern of XpPostcode)
    private static final String OUTWARD = '[A-PR-UWYZ](?:[0-9][0-9]?|[A-HK-Y][0-9][0-9]?|[0-9][A-HJKPSTUW]|[A-HK-Y][0-9][ABEHMNPRVWXY])';
    // the outward code, a space, then the start of an inward code that is not whole: the sector digit, maybe a letter
    private static final Pattern DANGLING = Pattern.compile('(' + OUTWARD + ')\\s+[0-9][A-Z]?');

    /** The country as an address in the UK prints it: null for the UK itself, anything else as stored. */
    public static String countryToPrint(String country) {
        return isUkName(country) ? null : country;
    }

    /** True for "United Kingdom", "UK", "U.K.", "Great Britain", "GB" (any case, dots and spaces aside). */
    public static Boolean isUkName(String country) {
        return String.isNotBlank(country) && UK_NAMES.contains(squeeze(country));
    }

    /** Address 2, or null when it only repeats the town. */
    public static String address2ToPrint(String address2, String city) {
        if (String.isBlank(address2) || String.isBlank(city)) return address2;
        return address2.normalizeSpace().equalsIgnoreCase(city.normalizeSpace()) ? null : address2;
    }

    /** The postcode of a row in the UK (a blank country counts as the UK: the rows are UK addresses and employers). */
    public static String postcodeToPrint(String postcode, String country) {
        if (String.isBlank(postcode)) return postcode;
        if (String.isNotBlank(country) && !UK_POSTCODE_PLACES.contains(squeeze(country))) return postcode;
        String typed = postcode.replace(' ', ' ').trim();
        Matcher m = DANGLING.matcher(typed.toUpperCase());
        return m.matches() ? typed.substring(0, m.end(1)) : postcode;
    }

    private static String squeeze(String value) {
        return value.toLowerCase().replaceAll('[\\s\\u00A0.]', '');
    }
}