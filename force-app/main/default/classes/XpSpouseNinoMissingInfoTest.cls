/**
 * Missing Info, the husband's or wife's "ever had a UK NINO?" never answered (owner's decision of 24/11/2026,
 * docs/claims-audit-2026-11-22/findings-raw.md, section M). On Track B / C (the claim is on the spouse's record) the
 * question never answered (no answer, the old tick box off) with no real NINO on file is treated like "Forgot": one line
 * asks whether they ever had one and the number, and their UK employers are asked. Track A: nothing new.
 * Review of 24/11/2026: the "NINO" number lines (client and spouse) fire when the box holds no real NINO, not only
 * when it is blank.
 * The methods marked "before and after" pass on the code of 24/11/2026 02:50 UTC too: they are what must not change.
 */
@IsTest
private class XpSpouseNinoMissingInfoTest {

    private static final String NUMBER_LINE = 'Husband: NINO: "ever had one?" not answered';
    private static final String NUMBER_TEXT = 'Whether your husband ever had a UK National Insurance number, and the number if you know it. It is on old UK payslips, P60s and letters from HMRC or the DWP';
    private static final String EMPLOYERS_LINE = 'Husband, UK employers: none listed';

    // A married client on her husband's record, with everything about him given except his NINO answer
    private static Basic__c claim(Map<String, Object> fields) {
        Contact c = new Contact(LastName = 'Snow', Email = 'mary.snow@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = 'mary.snow@example.com';
        b.Track__c = 'B';
        b.Claimant_title__c = 'Mrs';
        b.Claimant_marital_Status__c = 'Married';
        b.Claimant_date_Of_Marriage__c = Date.newInstance(1970, 5, 1);
        b.Partner_Title__c = 'Mr';
        b.Partner_First_Name__c = 'John';
        b.Partner_Surname__c = 'Snow';
        b.Partner_DOB__c = Date.newInstance(1945, 3, 3);
        b.Partner_same_as_claimant__c = true;
        b.Partner_State_Pension__c = false;
        b.Partner_Claiming_UK_Pension__c = false;
        b.Partner_Has_Nino_values__c = null;
        b.Partner_Has_Nino__c = false;
        b.Partner_Nino__c = null;
        for (String f : fields.keySet()) b.put(f, fields.get(f));
        insert b;
        return b;
    }

    private static List<BP_MissingInfo.Item> items(Id basicId) {
        return BP_MissingInfo.check(BP_MissingInfo.load(basicId));
    }

    private static Set<String> agent(Id basicId) {
        return new Set<String>(BP_MissingInfo.agentTexts(items(basicId)));
    }

    private static String client(Id basicId) {
        List<String> out = new List<String>();
        for (BP_MissingInfo.Item i : BP_MissingInfo.clientItems(items(basicId))) out.add(i.clientText);
        return String.join(out, ' | ');
    }

    private static void hisEmployer(Id basicId) {
        insert new Claimant_Company__c(Basic__c = basicId, Name = 'Burton Tailoring Co', Is_Partner__c = true, Is_Addresses__c = false,
            Address1__c = 'Hudson Road Mills', City__c = 'Leeds', Postcode__c = 'LS9 7DN', Country__c = 'United Kingdom',
            From_Date__c = Date.newInstance(1961, 1, 1), To_Date__c = Date.newInstance(1964, 12, 31));
    }

    @IsTest
    static void trackBNeverAnsweredAsksTheNumberAndHisEmployers() {
        Basic__c b = claim(new Map<String, Object>());
        Set<String> lines = agent(b.Id);
        System.assert(lines.contains(NUMBER_LINE), lines);
        System.assert(lines.contains(EMPLOYERS_LINE), lines);
        String text = client(b.Id);
        System.assert(text.contains(NUMBER_TEXT), text);
        System.assert(text.contains('The name and address of each employer your husband had in the UK, and the years he worked there'), text);
        // an ordinary line: the client is asked for it in the e-mail, and the claim is not complete while it stands
        Basic__c loaded = BP_MissingInfo.load(b.Id);
        String mail = BP_MissingInfo.text(loaded, BP_MissingInfo.clientItems(BP_MissingInfo.check(loaded)), null, 'Ciara');
        System.assert(mail.contains(NUMBER_TEXT + '.'), mail);
        for (BP_MissingInfo.Item i : items(b.Id)) {
            if (i.agentText == NUMBER_LINE) {
                System.assert(i.optional != true && i.askByDefault == true, 'blocks and is ticked to ask');
                System.assertEquals(new List<String>{ 'Partner_Has_Nino_values__c', 'Partner_Nino__c' }, i.fields);
            }
        }
    }

    @IsTest
    static void trackCWidowWithATextThatIsNotANinoIsAsked() {
        Basic__c b = claim(new Map<String, Object>{ 'Track__c' => 'C', 'Claimant_marital_Status__c' => 'Widowed',
            'Claimant_date_Of_Bereavement__c' => Date.newInstance(2001, 1, 1), 'Partner_Nino__c' => 'NOT KNOWN' });
        Set<String> lines = agent(b.Id);
        System.assert(lines.contains('Late husband: NINO: "ever had one?" not answered'), lines);
        System.assert(client(b.Id).contains('Whether your late husband ever had a UK National Insurance number'), client(b.Id));
    }

    @IsTest
    static void withHisEmployerOnFileOnlyTheNumberIsAsked() {
        Basic__c b = claim(new Map<String, Object>());
        hisEmployer(b.Id);
        Set<String> lines = agent(b.Id);
        System.assert(lines.contains(NUMBER_LINE), lines);
        System.assert(!lines.contains(EMPLOYERS_LINE), lines);
    }

    // before and after: a real NINO on file (typed with spaces) is the answer
    @IsTest
    static void aRealNinoOnFileIsNotAsked() {
        Basic__c b = claim(new Map<String, Object>{ 'Partner_Nino__c' => 'ab 12 34 56 c' });
        Set<String> lines = agent(b.Id);
        System.assert(!lines.contains(NUMBER_LINE), lines);
        System.assert(!lines.contains(EMPLOYERS_LINE), lines);
        System.assert(!lines.contains('Husband: NINO'), lines);
    }

    // before and after: "Forgot" is traced, never asked; his employers are
    @IsTest
    static void forgotIsAsBefore() {
        Basic__c b = claim(new Map<String, Object>{ 'Partner_Has_Nino_values__c' => 'Forgot' });
        Set<String> lines = agent(b.Id);
        System.assert(!lines.contains(NUMBER_LINE) && !lines.contains('Husband: NINO'), lines);
        System.assert(lines.contains(EMPLOYERS_LINE), lines);
    }

    // before and after: "Yes" with the old tick box on and no number asks the number, as before, once
    @IsTest
    static void yesWithoutTheNumberIsAsBefore() {
        Basic__c b = claim(new Map<String, Object>{ 'Partner_Has_Nino_values__c' => 'Yes', 'Partner_Has_Nino__c' => true });
        Set<String> lines = agent(b.Id);
        System.assert(lines.contains('Husband: NINO'), lines);
        System.assert(!lines.contains(NUMBER_LINE), lines);
        System.assert(!lines.contains(EMPLOYERS_LINE), lines);
    }

    // before and after: "Never Had" is an answer
    @IsTest
    static void neverHadIsAsBefore() {
        Basic__c b = claim(new Map<String, Object>{ 'Partner_Has_Nino_values__c' => 'Never Had' });
        Set<String> lines = agent(b.Id);
        System.assert(!lines.contains(NUMBER_LINE) && !lines.contains('Husband: NINO'), lines);
        System.assert(!lines.contains(EMPLOYERS_LINE), lines);
    }

    // before and after: the old tick box on with no answer is an answer ("had one"); the number is asked as before
    @IsTest
    static void theOldTickBoxOnIsAsBefore() {
        Basic__c b = claim(new Map<String, Object>{ 'Partner_Has_Nino__c' => true });
        Set<String> lines = agent(b.Id);
        System.assert(lines.contains('Husband: NINO'), lines);
        System.assert(!lines.contains(NUMBER_LINE), lines);
    }

    // before and after: Track A, the claim is on the client's own record
    @IsTest
    static void trackAAsksNothingNew() {
        Basic__c b = claim(new Map<String, Object>{ 'Track__c' => 'A' });
        Set<String> lines = agent(b.Id);
        System.assert(!lines.contains(NUMBER_LINE), lines);
        System.assert(!lines.contains(EMPLOYERS_LINE), lines);
    }

    // before and after: Single, and no marital status yet
    @IsTest
    static void singleOrNoStatusAsksNothingNew() {
        Basic__c b = claim(new Map<String, Object>{ 'Claimant_marital_Status__c' => 'Single' });
        System.assert(!agent(b.Id).contains(NUMBER_LINE), agent(b.Id));
        b.Claimant_marital_Status__c = null;
        update b;
        System.assert(!agent(b.Id).contains('Husband or wife: NINO: "ever had one?" not answered'), agent(b.Id));
        System.assert(!agent(b.Id).contains(NUMBER_LINE), agent(b.Id));
    }

    // Review of 24/11/2026: the old tick box on, no answer, and text that is not a NINO in the client's box: the forms
    // print Yes with no box, so the number is asked (the line fired only for a blank box)
    @IsTest
    static void theClientsBoxWithNoRealNinoAsksTheNumber() {
        Basic__c b = claim(new Map<String, Object>{ 'Claimant_hasNino__c' => true, 'Has_Nino__c' => null, 'Claimant_nino__c' => 'NA' });
        System.assert(agent(b.Id).contains('NINO'), agent(b.Id));
        System.assert(client(b.Id).contains('Your UK National Insurance number. It is on old UK payslips'), client(b.Id));
    }

    // the same for the husband or wife, on any track
    @IsTest
    static void theSpousesBoxWithNoRealNinoAsksTheNumber() {
        Basic__c b = claim(new Map<String, Object>{ 'Track__c' => 'A', 'Partner_Has_Nino__c' => true, 'Partner_Nino__c' => 'none' });
        Set<String> lines = agent(b.Id);
        System.assert(lines.contains('Husband: NINO'), lines);
        System.assert(!lines.contains(NUMBER_LINE), 'the old tick box is an answer: ' + lines);
    }

    // before and after: a real NINO typed with spaces is not asked, for either of them
    @IsTest
    static void aRealNinoWithSpacesIsNotAskedForEither() {
        Basic__c b = claim(new Map<String, Object>{ 'Claimant_hasNino__c' => true, 'Has_Nino__c' => null, 'Claimant_nino__c' => 'ab 12 34 56 c',
            'Partner_Has_Nino__c' => true, 'Partner_Nino__c' => 'ZX-98-76-54-D' });
        Set<String> lines = agent(b.Id);
        System.assert(!lines.contains('NINO') && !lines.contains('Husband: NINO'), lines);
    }

    // the rule, input by input, on one claim (written through the public methods only, so this compiles on the old code)
    @IsTest
    static void theRuleInputByInput() {
        Basic__c b = claim(new Map<String, Object>{ 'Partner_Nino__c' => 'none' });
        System.assert(agent(b.Id).contains(NUMBER_LINE), 'a text that is not a NINO: ' + agent(b.Id));
        b.Partner_Nino__c = 'TN070355F';
        update b;
        System.assert(!agent(b.Id).contains(NUMBER_LINE), 'a NINO on file (a temporary one counts)');
        b.Partner_Nino__c = 'N/A';
        b.Track__c = 'C';
        update b;
        System.assert(agent(b.Id).contains(NUMBER_LINE), 'track C: ' + agent(b.Id));
        b.Claimant_marital_Status__c = 'Divorced';
        b.Claimant_date_Of_Divorce__c = Date.newInstance(1990, 1, 1);
        update b;
        System.assert(agent(b.Id).contains('Former husband: NINO: "ever had one?" not answered'), agent(b.Id));
        b.Claimant_marital_Status__c = 'Civil Partner';
        update b;
        System.assert(agent(b.Id).contains('Civil partner: NINO: "ever had one?" not answered'), agent(b.Id));
        System.assert(client(b.Id).contains('Whether your civil partner ever had a UK National Insurance number'), client(b.Id));
    }
}