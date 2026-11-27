/**
 * Missing Info, "ever had a UK NINO?" answered "Yes" with no real NINO in the field (owner's decision of 25/11/2026,
 * docs/claims-audit-2026-11-22/findings-raw.md, section N). The "NINO" number line (client) and "<Spouse>: NINO"
 * (husband or wife) fired only with the old tick box on (Claimant_hasNino__c / Partner_Has_Nino__c); the Claim page
 * sets the picklist (Has_Nino__c / Partner_Has_Nino_values__c) alone, so "Yes" there with no number asked nothing.
 * Now the picklist "Yes" fires the same line too, once when both say so.
 * The methods marked "before and after" pass on production's BP_MissingInfo of 24/11/2026 14:24 UTC too. This class
 * names nothing new, so it compiles on that code.
 */
@IsTest
private class XpNinoYesMissingInfoTest {

    private static final String CLIENT_LINE = 'NINO';
    private static final String CLIENT_TEXT = 'Your UK National Insurance number. It is on old UK payslips, P60s and letters from HMRC or the DWP. If you can\'t find it, tell us and we will trace it';
    private static final String SPOUSE_LINE = 'Husband: NINO';
    private static final String SPOUSE_TEXT = 'The UK National Insurance number of your husband, if he had one';

    private static Basic__c claim(Map<String, Object> fields) {
        Contact c = new Contact(LastName = 'Kelly', Email = 'xp.ninoyes.' + Crypto.getRandomInteger() + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = c.Email;
        b.Claimant_title__c = 'Mrs';
        b.Claimant_marital_Status__c = 'Married';
        b.Claimant_date_Of_Marriage__c = Date.newInstance(1962, 6, 1);
        b.Track__c = 'A';
        b.Partner_Title__c = 'Mr';
        b.Partner_First_Name__c = 'Sean';
        b.Partner_Surname__c = 'Kelly';
        b.Partner_DOB__c = Date.newInstance(1938, 1, 1);
        b.Partner_same_as_claimant__c = true;
        b.Has_Nino__c = 'Yes';
        b.Claimant_hasNino__c = true;
        b.Claimant_nino__c = 'AB123456C';
        b.Partner_Has_Nino_values__c = 'Yes';
        b.Partner_Has_Nino__c = true;
        b.Partner_Nino__c = 'CD654321A';
        for (String f : fields.keySet()) b.put(f, fields.get(f));
        insert b;
        return b;
    }

    private static List<BP_MissingInfo.Item> items(Id basicId) {
        return BP_MissingInfo.check(BP_MissingInfo.load(basicId));
    }

    private static Integer count(Id basicId, String line) {
        Integer n = 0;
        for (String l : BP_MissingInfo.agentTexts(items(basicId))) if (l == line) n++;
        return n;
    }

    private static BP_MissingInfo.Item item(Id basicId, String line) {
        for (BP_MissingInfo.Item i : items(basicId)) if (i.agentText == line) return i;
        return null;
    }

    private static String mail(Id basicId) {
        Basic__c b = BP_MissingInfo.load(basicId);
        return BP_MissingInfo.text(b, BP_MissingInfo.clientItems(BP_MissingInfo.check(b)), null, 'Ciara');
    }

    @IsTest
    static void clientYesWithoutTheTickBoxAsksTheNumber() {
        for (String stored : new List<String>{ null, 'NA', 'not known' }) {
            Basic__c b = claim(new Map<String, Object>{ 'Claimant_hasNino__c' => false, 'Claimant_nino__c' => stored });
            System.assertEquals(1, count(b.Id, CLIENT_LINE), 'number "' + stored + '"');
            BP_MissingInfo.Item i = item(b.Id, CLIENT_LINE);
            System.assertEquals(CLIENT_TEXT, i.clientText);
            System.assert(i.optional != true && i.askByDefault == true, 'blocks and is ticked to ask');
            System.assertEquals(new List<String>{ 'Claimant_nino__c' }, i.fields);
            System.assert(mail(b.Id).contains(CLIENT_TEXT + '.'), mail(b.Id));
            System.assert(BP_MissingInfo.fieldValue(items(b.Id)).contains(CLIENT_LINE));
            System.assertEquals(0, count(b.Id, 'NINO: "ever had one?" not answered'), 'answered: Yes');
        }
    }

    @IsTest
    static void spouseYesWithoutTheTickBoxAsksTheNumber() {
        for (String track : new List<String>{ 'A', 'B', 'C' }) {
            Basic__c b = claim(new Map<String, Object>{ 'Track__c' => track, 'Partner_Has_Nino__c' => false, 'Partner_Nino__c' => null });
            System.assertEquals(1, count(b.Id, SPOUSE_LINE), 'track ' + track);
            BP_MissingInfo.Item i = item(b.Id, SPOUSE_LINE);
            System.assertEquals(SPOUSE_TEXT, i.clientText);
            System.assert(i.optional != true, 'blocks');
            System.assertEquals(new List<String>{ 'Partner_Nino__c' }, i.fields);
            System.assert(mail(b.Id).contains(SPOUSE_TEXT + '.'), mail(b.Id));
            System.assertEquals(0, count(b.Id, 'Husband: NINO: "ever had one?" not answered'), 'answered: Yes');
        }
        Basic__c widow = claim(new Map<String, Object>{ 'Claimant_marital_Status__c' => 'Widowed', 'Partner_Has_Nino__c' => false, 'Partner_Nino__c' => 'none' });
        System.assertEquals(1, count(widow.Id, 'Late husband: NINO'));
    }

    // before and after: both say "Yes", no number: one line, not two
    @IsTest
    static void yesAndTheTickBoxGiveOneLine() {
        Basic__c b = claim(new Map<String, Object>{ 'Claimant_nino__c' => null, 'Partner_Nino__c' => null });
        System.assertEquals(1, count(b.Id, CLIENT_LINE));
        System.assertEquals(1, count(b.Id, SPOUSE_LINE));
    }

    // before and after: a real number in the field, typed any way: nothing to ask
    @IsTest
    static void yesWithARealNumberAsksNothing() {
        Basic__c b = claim(new Map<String, Object>{ 'Claimant_hasNino__c' => false, 'Claimant_nino__c' => 'ab 12 34 56 c',
            'Partner_Has_Nino__c' => false, 'Partner_Nino__c' => 'CD-65-43-21-A' });
        System.assertEquals(0, count(b.Id, CLIENT_LINE));
        System.assertEquals(0, count(b.Id, SPOUSE_LINE));
    }

    // before and after: the other answers ask what they asked
    @IsTest
    static void theOtherAnswersAreAsBefore() {
        // Forgot: never asked (the DWP traces it), tick box or not
        Basic__c forgot = claim(new Map<String, Object>{ 'Has_Nino__c' => 'Forgot', 'Claimant_nino__c' => null,
            'Partner_Has_Nino_values__c' => 'Forgot', 'Partner_Nino__c' => null });
        System.assertEquals(0, count(forgot.Id, CLIENT_LINE));
        System.assertEquals(0, count(forgot.Id, SPOUSE_LINE));
        // Never Had, tick box off: nothing
        Basic__c never = claim(new Map<String, Object>{ 'Has_Nino__c' => 'Never Had', 'Claimant_hasNino__c' => false, 'Claimant_nino__c' => null,
            'Partner_Has_Nino_values__c' => 'Never Had', 'Partner_Has_Nino__c' => false, 'Partner_Nino__c' => null });
        System.assertEquals(0, count(never.Id, CLIENT_LINE));
        System.assertEquals(0, count(never.Id, SPOUSE_LINE));
        // no answer, the old tick box on, no number: the number line, as before
        Basic__c tick = claim(new Map<String, Object>{ 'Has_Nino__c' => null, 'Claimant_nino__c' => null,
            'Partner_Has_Nino_values__c' => null, 'Partner_Nino__c' => null });
        System.assertEquals(1, count(tick.Id, CLIENT_LINE));
        System.assertEquals(1, count(tick.Id, SPOUSE_LINE));
        // no answer, tick box off, no number: "not answered" for the client, no number line
        Basic__c none = claim(new Map<String, Object>{ 'Has_Nino__c' => null, 'Claimant_hasNino__c' => false, 'Claimant_nino__c' => null,
            'Partner_Has_Nino_values__c' => null, 'Partner_Has_Nino__c' => false, 'Partner_Nino__c' => null });
        System.assertEquals(0, count(none.Id, CLIENT_LINE));
        System.assertEquals(1, count(none.Id, 'NINO: "ever had one?" not answered'));
        System.assertEquals(0, count(none.Id, SPOUSE_LINE));
    }

    // before and after: Single, nothing about a husband or wife is asked
    @IsTest
    static void aSingleClaimAsksNothingAboutASpouse() {
        Basic__c b = claim(new Map<String, Object>{ 'Claimant_marital_Status__c' => 'Single', 'Partner_Has_Nino__c' => false, 'Partner_Nino__c' => null });
        for (String l : BP_MissingInfo.agentTexts(items(b.Id))) System.assert(!l.contains(': NINO'), l);
    }
}