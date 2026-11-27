/**
 * IPCBR1 Q15 / Q50: whose UK rows go where (owner's decisions of 23-24/11/2026; audit of 22-23/11/2026, E2, E3, F2,
 * F3; docs/claims-audit-2026-11-22/findings-raw.md section L; salesforce/claims-br1-own-rows).
 *
 * A row of Claimant_Company__c marked Is_Partner__c is the husband's or wife's (Is_Addresses__c: a UK address, else a
 * UK employer). Q15 printed every address row, his and hers mixed, and Q50 the husband's or wife's employers. Now:
 *  - Q15 is the claimant's own addresses. With none of her own: empty when she never lived in the UK; the husband's,
 *    as before, when she did (the forms of a claim on his record only ask for his), and Missing Info tells the agent;
 *  - Q50 is the claimant's own employers, only when Q49 is Yes; never his;
 *  - the husband's or wife's rows are printed in Other information under a heading that says whose they are
 *    (after "Previous marriage" on a Remarried claim).
 *
 * Every method fails on BP_BR1_Wrapper as it was in production on 23/11/2026 (deploy 0AfVg0000026zqrKAA) and passes
 * on the package's, except the ones marked "before and after", which hold what must not change. This class names
 * nothing the package adds, so it also compiles against production's classes as they were.
 */
@IsTest
private class XpBr1OwnRowsTest {

    private static Basic__c newClaim(Map<String, Object> fields) {
        Contact c = new Contact(LastName = 'OwnRows', Email = 'xp.ownrows.' + Crypto.getRandomInteger() + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = c.Email;
        b.First_Name__c = 'Penny';
        b.Last_Name__c = 'Lane';
        b.Claimant_title__c = 'Mrs';
        b.Claimant_marital_Status__c = 'Married';
        b.Partner_Title__c = 'Mr';
        b.Partner_First_Name__c = 'Arthur';
        b.Partner_Surname__c = 'Lane';
        for (String f : fields.keySet()) b.put(f, fields.get(f));
        insert b;
        return b;
    }

    // The rows are stored with Country 'United Kingdom'; since the QC call of 26/11/2026 the IPCBR1 prints a UK row
    // without it (XpUkAddressPrint), so the expected lines below have no "United Kingdom".
    private static Claimant_Company__c address(Id claimId, Boolean partner, String line1, Integer fromYear) {
        return new Claimant_Company__c(Basic__c = claimId, Name = 'United Kingdom', Is_Addresses__c = true, Is_Partner__c = partner,
            Address1__c = line1, City__c = 'Leeds', Postcode__c = 'LS1 1AA', Country__c = 'United Kingdom',
            From_Date__c = Date.newInstance(fromYear, 1, 1), To_Date__c = Date.newInstance(fromYear + 1, 12, 31));
    }

    private static Claimant_Company__c employer(Id claimId, Boolean partner, String name, String line1, Integer fromYear, Integer toYear) {
        return new Claimant_Company__c(Basic__c = claimId, Name = name, Is_Addresses__c = false, Is_Partner__c = partner,
            Address1__c = line1, City__c = 'Leeds', Postcode__c = 'LS9 7DN', Country__c = 'United Kingdom',
            From_Date__c = Date.newInstance(fromYear, 1, 1), To_Date__c = Date.newInstance(toYear, 12, 31));
    }

    private static BP_BR1_Wrapper.ApplicationDataWrapper br1(Id claimId) {
        return new BP_BR1_Wrapper.ApplicationDataWrapper(BP_PortalUtils.getApplication(claimId)[0]);
    }

    private static void assertEmpty(String what, List<String> boxes) {
        for (String box : boxes) System.assert(String.isBlank(box), what + ' is not empty: ' + boxes);
    }

    private static List<String> q15(BP_BR1_Wrapper.ApplicationDataWrapper w) {
        return new List<String>{ w.q15a, w.q15b, w.q15c, w.q15d, w.q15e, w.q15f, w.q15g, w.q15h, w.q15i, w.q15j, w.q15k, w.q15l };
    }

    private static List<String> q50(BP_BR1_Wrapper.ApplicationDataWrapper w) {
        return new List<String>{ w.q50a, w.q50b, w.q50c, w.q50d, w.q50f, w.q50g, w.q50h, w.q50i, w.q50j, w.q50k, w.q50m, w.q50n };
    }

    private static List<BP_MissingInfo.Item> missingInfo(Id claimId) {
        return BP_MissingInfo.check(BP_MissingInfo.load(claimId));
    }

    // The line that tells the agent Q15 is printing the husband's or wife's addresses; null when it is not there
    private static BP_MissingInfo.Item q15Line(Id claimId) {
        for (BP_MissingInfo.Item item : missingInfo(claimId)) {
            if (item.agentText.contains('Q15 of the IPCBR1 is printing')) return item;
        }
        return null;
    }

    // ---------------------------------------------------------------- the decision

    @IsTest
    static void aWifeWhoLivedInTheUkWithOnlyHisAddressesKeepsThemInQ15() {
        // The shape of the real claims on a husband's record: "lived in the UK" Yes, no address row of her own (the
        // forms only ask for his), his rows. Q15 keeps what it printed; Q50 does not; his rows are also under his name.
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_ever_Lived_UK__c' => true, 'Claimant_Ever_Worked_UK__c' => false });
        insert new List<Claimant_Company__c>{
            address(b.Id, true, '12 Hill Road', 1960), address(b.Id, true, '4 Mill Lane', 1962), address(b.Id, true, '8 Canal Street', 1964),
            employer(b.Id, true, 'Burton Tailoring Co', 'Hudson Road Mills', 1961, 1964)
        };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals(true, w.q14_yes);
        System.assertEquals('12 Hill Road', w.q15a);
        System.assertEquals('Leeds', w.q15b);
        System.assertEquals('LS1 1AA', w.q15d);
        System.assertEquals('01/01/1960', w.q15e);
        System.assertEquals('31/12/1961', w.q15f);
        System.assertEquals('4 Mill Lane', w.q15g);
        System.assert(w.q64.contains('Q15 - Additional Info: \n\nUK address: 8 Canal Street,'), w.q64);
        // his employers are never hers
        assertEmpty('Q50', q50(w));
        System.assert(!w.q64.contains('Q50 - Additional Info'), w.q64);
        // and his rows say whose they are, all of them
        System.assert(w.q64.contains('===================\nHusband\'s UK addresses: \n\n'
            + '12 Hill Road, Leeds, LS1 1AA, from 01/01/1960 to 31/12/1961\n\n'
            + '4 Mill Lane, Leeds, LS1 1AA, from 01/01/1962 to 31/12/1963\n\n'
            + '8 Canal Street, Leeds, LS1 1AA, from 01/01/1964 to 31/12/1965\n\n'), w.q64);
        System.assert(w.q64.contains('Husband\'s UK employers: \n\nBurton Tailoring Co, Hudson Road Mills,'), w.q64);
    }

    @IsTest
    static void theAgentIsToldWhenQ15PrintsTheHusbandsAddresses() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_ever_Lived_UK__c' => true });
        insert address(b.Id, true, '12 Hill Road', 1960);
        BP_MissingInfo.Item line = q15Line(b.Id);
        System.assertNotEquals(null, line, 'the line for the agent');
        System.assert(line.agentText.contains('husband\'s UK addresses. Check they were the client\'s home too, or add the client\'s own in Lived & Worked'), line.agentText);
        // for the agent only: never in the client's email, and it does not block the claim (it can be right as it is)
        System.assertEquals(null, line.clientText);
        System.assertEquals(true, line.optional);
        List<BP_MissingInfo.Item> items = missingInfo(b.Id);
        System.assert(!BP_MissingInfo.fieldValue(items).contains('Q15 of the IPCBR1'), BP_MissingInfo.fieldValue(items));
        for (BP_MissingInfo.Item item : BP_MissingInfo.clientItems(items)) System.assert(!item.clientText.contains('Q15'), item.clientText);
        List<BP_MissingInfo.GroupView> groups = BP_MissingInfo.panelGroups(BP_MissingInfo.load(b.Id), items);
        BP_MissingInfo.GroupView last = groups[groups.size() - 1];
        System.assertEquals('For you to check', last.label);
        Boolean there = false;
        for (BP_MissingInfo.Item item : last.items) there = there || item.agentText.contains('Q15 of the IPCBR1 is printing');
        System.assert(there, 'in the group only the agent sees');

        // not when she has an address of her own (Q15 is hers), never lived in the UK (Q15 is empty) or is Single
        insert address(b.Id, false, '7 Her Own Street', 1958);
        System.assertEquals(null, q15Line(b.Id), 'an address of her own');
        Basic__c neverLived = newClaim(new Map<String, Object>{ 'Claimant_ever_Lived_UK__c' => false });
        insert address(neverLived.Id, true, '12 Hill Road', 1960);
        System.assertEquals(null, q15Line(neverLived.Id), 'never lived in the UK');
        Basic__c singleClaim = newClaim(new Map<String, Object>{ 'Claimant_ever_Lived_UK__c' => true, 'Claimant_marital_Status__c' => 'Single' });
        insert address(singleClaim.Id, true, '12 Hill Road', 1960);
        System.assertEquals(null, q15Line(singleClaim.Id), 'Single');
    }

    @IsTest
    static void aWifeWhoNeverLivedInTheUkHasEmptyQ15AndQ50() {
        // a wife claiming on her husband's record who never lived or worked in the UK
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_ever_Lived_UK__c' => false, 'Claimant_Ever_Worked_UK__c' => false });
        insert new List<Claimant_Company__c>{
            address(b.Id, true, '12 Hill Road', 1960), address(b.Id, true, '4 Mill Lane', 1962),
            employer(b.Id, true, 'Burton Tailoring Co', 'Hudson Road Mills', 1961, 1964), employer(b.Id, true, 'Leeds Tramways', '1 Swinegate', 1965, 1970)
        };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        assertEmpty('Q15', q15(w));
        assertEmpty('Q50', q50(w));
        assertEmpty('Q16 rows 3-4', new List<String>{ w.q16e, w.q16f, w.q16g, w.q16h });
        assertEmpty('Q18', new List<String>{ w.q18a, w.q18h });
        // his rows are still on the form, under his name
        System.assert(w.q64.contains('===================\nHusband\'s UK addresses: \n\n'
            + '12 Hill Road, Leeds, LS1 1AA, from 01/01/1960 to 31/12/1961\n\n'
            + '4 Mill Lane, Leeds, LS1 1AA, from 01/01/1962 to 31/12/1963\n\n'), w.q64);
        System.assert(w.q64.contains('===================\nHusband\'s UK employers: \n\n'
            + 'Burton Tailoring Co, Hudson Road Mills, Leeds, LS9 7DN, from 01/01/1961 to 31/12/1964\n\n'
            + 'Leeds Tramways, 1 Swinegate, Leeds, LS9 7DN, from 01/01/1965 to 31/12/1970\n\n'), w.q64);
        System.assert(!w.q64.contains('Q15 - Additional Info') && !w.q64.contains('Q50 - Additional Info'), w.q64);
    }

    @IsTest
    static void ownAndSpouseRowsEachGoUnderTheirOwner() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_ever_Lived_UK__c' => true, 'Claimant_Ever_Worked_UK__c' => true });
        insert new List<Claimant_Company__c>{
            address(b.Id, true, '12 Hill Road', 1960), address(b.Id, false, '7 Her Own Street', 1958),
            employer(b.Id, true, 'Burton Tailoring Co', 'Hudson Road Mills', 1961, 1964), employer(b.Id, false, 'Her Own Employer Ltd', '2 Park Row', 1958, 1960)
        };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('7 Her Own Street', w.q15a, 'Q15, first address: her own');
        assertEmpty('Q15, second address', new List<String>{ w.q15g, w.q15h, w.q15i, w.q15j, w.q15k, w.q15l });
        System.assertEquals('Her Own Employer Ltd, 2 Park Row', w.q18a, 'Q18: her own employer, as before');
        assertEmpty('Q50 (Q49 is No)', q50(w));
        System.assert(w.q64.contains('Husband\'s UK addresses: \n\n12 Hill Road, Leeds, LS1 1AA, from 01/01/1960 to 31/12/1961\n\n'), w.q64);
        System.assert(w.q64.contains('Husband\'s UK employers: \n\nBurton Tailoring Co, Hudson Road Mills, Leeds, LS9 7DN, from 01/01/1961 to 31/12/1964\n\n'), w.q64);
        // her own rows are not repeated under his name
        System.assert(!w.q64.contains('7 Her Own Street') && !w.q64.contains('Her Own Employer Ltd'), w.q64);
        System.assertEquals(null, q15Line(b.Id), 'Q15 is her own: nothing for the agent to check');
    }

    @IsTest
    static void onlyOwnRowsPrintAsBefore() {
        // before and after
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_ever_Lived_UK__c' => true, 'Claimant_Ever_Worked_UK__c' => true });
        insert new List<Claimant_Company__c>{
            address(b.Id, false, '7 Her Own Street', 1958), address(b.Id, false, '9 Her Second Street', 1960),
            employer(b.Id, false, 'Her Own Employer Ltd', '2 Park Row', 1958, 1960)
        };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('7 Her Own Street', w.q15a);
        System.assertEquals('Leeds', w.q15b);
        System.assertEquals('LS1 1AA', w.q15d);
        System.assertEquals('01/01/1958', w.q15e);
        System.assertEquals('31/12/1959', w.q15f);
        System.assertEquals('9 Her Second Street', w.q15g);
        System.assertEquals('Her Own Employer Ltd, 2 Park Row', w.q18a);
        assertEmpty('Q50', q50(w));
        System.assert(!w.q64.contains('UK addresses:') && !w.q64.contains('UK employers:'), w.q64);
    }

    @IsTest
    static void singlePrintsNoSpouseRowAnywhere() {
        // before and after: what a Single claim still holds about a spouse is never printed
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_marital_Status__c' => 'Single' });
        insert new List<Claimant_Company__c>{
            address(b.Id, true, '12 Hill Road', 1960), employer(b.Id, true, 'Burton Tailoring Co', 'Hudson Road Mills', 1961, 1964)
        };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        assertEmpty('Q15', q15(w));
        assertEmpty('Q50', q50(w));
        System.assert(!w.q64.contains('12 Hill Road') && !w.q64.contains('Burton Tailoring Co') && !w.q64.contains('UK addresses:')
            && !w.q64.contains('UK employers:'), w.q64);
    }

    @IsTest
    static void remarriedRowsAreThePreviousHusbands() {
        // Remarried: Q21-Q28 are the current husband; the rows are those of the form's section 3, the previous one,
        // whose UK record the claim is made on
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_marital_Status__c' => 'Remarried', 'Previous_Marriage_Ended__c' => 'Widowed',
            'Current_Spouse_First_Name__c' => 'Colm', 'Current_Spouse_Last_Name__c' => 'Byrne' });
        insert new List<Claimant_Company__c>{
            address(b.Id, true, '12 Hill Road', 1960), employer(b.Id, true, 'Burton Tailoring Co', 'Hudson Road Mills', 1961, 1964)
        };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('Byrne', w.q21, 'Q21 is the current husband, as before');
        assertEmpty('Q15', q15(w));
        assertEmpty('Q50', q50(w));
        System.assert(w.q64.contains('Late husband\'s UK addresses: \n\n12 Hill Road, Leeds, LS1 1AA, from 01/01/1960 to 31/12/1961\n\n'), w.q64);
        System.assert(w.q64.contains('Late husband\'s UK employers: \n\nBurton Tailoring Co, Hudson Road Mills,'), w.q64);
        // the reader first learns who he is ("Previous marriage"), then reads his rows
        Integer previousMarriage = w.q64.indexOf('Previous marriage (BR1 Q20: married more than once)');
        System.assert(previousMarriage > 0, w.q64);
        System.assert(w.q64.indexOf('Late husband\'s UK addresses') > previousMarriage, 'his addresses come after "Previous marriage": ' + w.q64);
        System.assert(w.q64.indexOf('Late husband\'s UK employers') > w.q64.indexOf('Late husband\'s UK addresses'), w.q64);

        update new Basic__c(Id = b.Id, Previous_Marriage_Ended__c = 'Divorced');
        w = br1(b.Id);
        System.assert(w.q64.contains('Former husband\'s UK addresses: \n\n12 Hill Road,'), w.q64);
        System.assert(w.q64.contains('Former husband\'s UK employers: \n\nBurton Tailoring Co,'), w.q64);
        System.assert(w.q64.indexOf('Former husband\'s UK addresses') > w.q64.indexOf('Previous marriage (BR1 Q20'), w.q64);
    }

    @IsTest
    static void onAMarriedClaimHisRowsStayWhereQ50sOverflowWas() {
        // not Remarried: his rows come before the notes, where "Q50 - Additional Info" was
        Basic__c b = newClaim(new Map<String, Object>{ 'Notes__c' => 'A note of the claim' });
        insert address(b.Id, true, '12 Hill Road', 1960);
        String q64 = br1(b.Id).q64;
        System.assert(q64.indexOf('Husband\'s UK addresses') > 0, q64);
        System.assert(q64.indexOf('Husband\'s UK addresses') < q64.indexOf('Other Notes - Additional Info'), q64);
    }

    @IsTest
    static void theHeadingSaysWhoseRowsTheyAre() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_marital_Status__c' => 'Widowed' });
        insert address(b.Id, true, '12 Hill Road', 1960);
        String q64 = br1(b.Id).q64;
        System.assert(q64.contains('\nLate husband\'s UK addresses: \n\n12 Hill Road,'), q64);

        update new Basic__c(Id = b.Id, Claimant_title__c = 'Mr', Claimant_marital_Status__c = 'Divorced', Partner_Title__c = 'Mrs');
        q64 = br1(b.Id).q64;
        System.assert(q64.contains('\nFormer wife\'s UK addresses: \n\n12 Hill Road,'), q64);

        update new Basic__c(Id = b.Id, Claimant_marital_Status__c = 'Separated');
        q64 = br1(b.Id).q64;
        System.assert(q64.contains('\nWife\'s UK addresses: \n\n12 Hill Road,'), q64);

        update new Basic__c(Id = b.Id, Claimant_marital_Status__c = 'Civil Partner');
        q64 = br1(b.Id).q64;
        System.assert(q64.contains('\nCivil partner\'s UK addresses: \n\n12 Hill Road,'), q64);
    }

    @IsTest
    static void theHeadingWorksOutHusbandOrWifeAsMissingInfoDoes() {
        // the spouse's own title, capitals and a full stop aside; a title that does not tell ("Dr", none): the
        // opposite of the claimant's; "Husband's or wife's" only when neither tells
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_title__c' => 'Mrs', 'Partner_Title__c' => 'Dr' });
        insert address(b.Id, true, '12 Hill Road', 1960);
        String q64 = br1(b.Id).q64;
        System.assert(q64.contains('\nHusband\'s UK addresses: \n\n12 Hill Road,'), 'Mrs married to a Dr: ' + q64);

        update new Basic__c(Id = b.Id, Claimant_title__c = 'Dr', Partner_Title__c = 'MR.');
        q64 = br1(b.Id).q64;
        System.assert(q64.contains('\nHusband\'s UK addresses: \n\n12 Hill Road,'), 'spouse "MR.": ' + q64);

        update new Basic__c(Id = b.Id, Claimant_title__c = 'mr', Partner_Title__c = null);
        q64 = br1(b.Id).q64;
        System.assert(q64.contains('\nWife\'s UK addresses: \n\n12 Hill Road,'), 'a Mr, spouse with no title: ' + q64);

        update new Basic__c(Id = b.Id, Claimant_title__c = 'Dr', Partner_Title__c = 'Dr');
        q64 = br1(b.Id).q64;
        System.assert(q64.contains('\nHusband\'s or wife\'s UK addresses: \n\n12 Hill Road,'), 'two Drs: ' + q64);
    }

    @IsTest
    static void moreRowsThanTheBoxesHold() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_ever_Lived_UK__c' => true, 'Claimant_Ever_Worked_UK__c' => true });
        Claimant_Company__c ownWithoutAddress = address(b.Id, false, null, 1970);
        Claimant_Company__c hisWithoutAddress = address(b.Id, true, null, 1971);
        hisWithoutAddress.City__c = null;
        hisWithoutAddress.Postcode__c = null;
        hisWithoutAddress.Country__c = null;
        insert new List<Claimant_Company__c>{
            // his rows first: they took the two boxes of Q15
            address(b.Id, true, '12 Hill Road', 1960), address(b.Id, true, '4 Mill Lane', 1962), address(b.Id, true, '8 Canal Street', 1964), hisWithoutAddress,
            address(b.Id, false, '1 Own Street', 1950), address(b.Id, false, '2 Own Street', 1952), address(b.Id, false, '3 Own Street', 1954), ownWithoutAddress,
            employer(b.Id, true, 'Burton Tailoring Co', 'Hudson Road Mills', 1961, 1964), employer(b.Id, true, 'Leeds Tramways', '1 Swinegate', 1965, 1970),
            employer(b.Id, true, 'Tetley Brewery', 'Hunslet Road', 1971, 1975)
        };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('1 Own Street', w.q15a);
        System.assertEquals('2 Own Street', w.q15g);
        // past the second: her own rows only, in "Q15 - Additional Info" and, with no street, in Q16
        System.assert(w.q64.contains('Q15 - Additional Info: \n\nUK address: 3 Own Street,'), w.q64);
        String q15More = w.q64.substringAfter('Q15 - Additional Info: \n\n').substringBefore('===================');
        System.assert(!q15More.contains('Hill Road') && !q15More.contains('Mill Lane') && !q15More.contains('Canal Street'), 'his addresses under Q15: ' + q15More);
        // Q16 row 2 is the time worked; with none to print (26/11/2026) the next row moves up into it
        System.assertEquals('01/01/1970', w.q16c, 'Q16, second row: her own time in the UK');
        System.assertEquals('31/12/1971', w.q16d);
        assertEmpty('Q16, third and fourth rows (his dates are not her time in the UK)', new List<String>{ w.q16e, w.q16f, w.q16g, w.q16h });
        // every one of his rows, however many, under his heading; a row with dates only is still there
        System.assert(w.q64.contains('Husband\'s UK addresses: \n\n12 Hill Road, Leeds, LS1 1AA, from 01/01/1960 to 31/12/1961\n\n'
            + '4 Mill Lane, Leeds, LS1 1AA, from 01/01/1962 to 31/12/1963\n\n'
            + '8 Canal Street, Leeds, LS1 1AA, from 01/01/1964 to 31/12/1965\n\n'
            + 'from 01/01/1971 to 31/12/1972\n\n'), w.q64);
        System.assert(w.q64.contains('Husband\'s UK employers: \n\nBurton Tailoring Co, Hudson Road Mills, Leeds, LS9 7DN, from 01/01/1961 to 31/12/1964\n\n'
            + 'Leeds Tramways, 1 Swinegate, Leeds, LS9 7DN, from 01/01/1965 to 31/12/1970\n\n'
            + 'Tetley Brewery, Hunslet Road, Leeds, LS9 7DN, from 01/01/1971 to 31/12/1975\n\n'), w.q64);
        assertEmpty('Q50', q50(w));
        System.assert(!w.q64.contains('Partner Employer') && !w.q64.contains('Q50 - Additional Info'), w.q64);
    }

    // ---------------------------------------------------------------- Q50 as the form asks it

    @IsTest
    static void q50IsTheClaimantsOwnEmployersWhenQ49IsYes() {
        // Q49 Yes: employed in the UK, or by a UK employer, in the 2 years before State Pension age. Q50, its follow-up,
        // gets her own two jobs that ended last, with the employer's name; never the husband's.
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_Ever_Worked_UK__c' => true, 'Work_In_UK_during_2_years__c' => true });
        Claimant_Company__c last = employer(b.Id, false, 'Last Co', '3 Last Street', 1991, 1994);
        last.Address2__c = 'Unit 5';
        insert new List<Claimant_Company__c>{
            employer(b.Id, true, 'Burton Tailoring Co', 'Hudson Road Mills', 1961, 1999),
            employer(b.Id, false, 'First Co', '1 First Street', 1960, 1962), employer(b.Id, false, 'Long Co', '2 Long Street', 1970, 1990), last
        };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals(true, w.q49_yes);
        System.assertEquals('Last Co, 3 Last Street', w.q50a);
        System.assertEquals('Unit 5', w.q50b);
        System.assertEquals('Leeds', w.q50c);
        System.assertEquals('LS9 7DN', w.q50d);
        System.assertEquals('01/01/1991', w.q50f);
        System.assertEquals('31/12/1994', w.q50g);
        System.assertEquals('Long Co, 2 Long Street', w.q50h);
        System.assertEquals('Leeds', w.q50i);
        System.assert(String.isBlank(w.q50j), w.q50j);
        System.assertEquals('LS9 7DN', w.q50k);
        System.assertEquals('01/01/1970', w.q50m);
        System.assertEquals('31/12/1990', w.q50n);
        // Q18 is not touched: the two longest jobs, in their own order
        System.assertEquals('Long Co, 2 Long Street', w.q18a);
        System.assertEquals('Last Co, 3 Last Street', w.q18h);
        System.assert(w.q64.contains('Q18 - Additional Info: \n\nEmployer 3: First Co, 1 First Street,'), w.q64);
        System.assert(w.q64.contains('Husband\'s UK employers: \n\nBurton Tailoring Co, Hudson Road Mills,'), w.q64);
    }

    @IsTest
    static void q50StaysEmptyWhenQ49IsNo() {
        // "49 ... No Go to question 51": her own employers are in Q18 and nowhere else
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_Ever_Worked_UK__c' => true, 'Work_In_UK_during_2_years__c' => false });
        insert new List<Claimant_Company__c>{
            employer(b.Id, true, 'Burton Tailoring Co', 'Hudson Road Mills', 1961, 1999), employer(b.Id, false, 'Last Co', '3 Last Street', 1991, 1993)
        };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals(true, w.q49_no);
        assertEmpty('Q50', q50(w));
        System.assertEquals('Last Co, 3 Last Street', w.q18a);
    }

    // ---------------------------------------------------------------- Other information typed in the editor; the summary

    @IsTest
    static void aTextTypedInTheEditorIsPrintedAsTyped() {
        Basic__c b = newClaim(new Map<String, Object>{ 'BR1_Other_Information__c' => 'Typed by the QC agent.\nSecond line.' });
        insert new List<Claimant_Company__c>{
            address(b.Id, true, '12 Hill Road', 1960), employer(b.Id, true, 'Burton Tailoring Co', 'Hudson Road Mills', 1961, 1964)
        };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('Typed by the QC agent.\nSecond line.', w.q64, 'the typed text, unchanged');
        System.assertEquals('Typed by the QC agent.\nSecond line.', XpBr1OtherInfoEditor.read(b.Id).text);
        assertEmpty('Q15', q15(w));
        assertEmpty('Q50', q50(w));
        // the automatic text, the one the editor falls back to when the box is emptied, has his rows
        String automatic = XpBr1OtherInfoEditor.automatic(b.Id);
        System.assert(automatic.contains('Husband\'s UK addresses: \n\n12 Hill Road,'), automatic);
        System.assert(automatic.contains('Husband\'s UK employers: \n\nBurton Tailoring Co,'), automatic);
    }

    @IsTest
    static void theSummaryAndTheBr1AgreeOnWhoseRowsAreWhose() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_ever_Lived_UK__c' => true });
        insert new List<Claimant_Company__c>{
            address(b.Id, true, '12 Hill Road', 1960), address(b.Id, false, '7 Her Own Street', 1958),
            employer(b.Id, true, 'Burton Tailoring Co', 'Hudson Road Mills', 1961, 1964)
        };
        Test.setCurrentPage(Page.BP_Client_Summary);
        ApexPages.currentPage().getParameters().put('id', b.Id);
        BP_ClientSummaryPdfController summary = new BP_ClientSummaryPdfController();
        // the summary: "UK Addresses Lived At" hers, "Partner's UK Addresses" and "Partner's UK Company Worked In" his
        System.assertEquals(1, summary.ukAddresses.size());
        System.assert(summary.ukAddresses[0].address.startsWith('7 Her Own Street'), summary.ukAddresses[0].address);
        System.assertEquals(1, summary.partnerUkAddresses.size());
        System.assert(summary.partnerUkAddresses[0].address.startsWith('12 Hill Road'), summary.partnerUkAddresses[0].address);
        System.assertEquals('Burton Tailoring Co', summary.partnerUkEmployers[0].name);
        // the IPCBR1: the same rows under the same people
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('7 Her Own Street', w.q15a);
        assertEmpty('Q15, second address', new List<String>{ w.q15g, w.q15h, w.q15i, w.q15j });
        System.assert(w.q64.contains('Husband\'s UK addresses: \n\n12 Hill Road,'), w.q64);
        System.assert(w.q64.contains('Husband\'s UK employers: \n\nBurton Tailoring Co,'), w.q64);
    }
}