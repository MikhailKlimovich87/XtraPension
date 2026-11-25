/**
 * "Ever had a UK NINO?" on the four documents and in Missing Info (owner's decisions of 23-24/11/2026; audit of
 * 22-23/11/2026, B2 / E9 / F10; docs/claims-audit-2026-11-22/findings-raw.md section L; salesforce/claims-br1-own-rows).
 *
 * The answer is the picklist Has_Nino__c (Yes, Forgot, Never Had) beside the old tick box Claimant_hasNino__c, which
 * the forms set together with it and the Claim page does not. The same pair exists for the husband or wife
 * (Partner_Has_Nino_values__c / Partner_Has_Nino__c). One rule, XpClaimNino.answerToPrint, read by the IPCBR1 (Q5a),
 * the IPC1394 (Q5), the Client Summary and Missing Info:
 *   "Forgot"                                          -> Forgot, as before
 *   "Yes", whatever the old tick box says             -> Yes (with the tick box off the forms ticked "No")
 *   a real NINO in the field, with "Never Had" or with no answer -> Yes, with that number (they ticked "No" beside it)
 *   no answer, the old tick box on                    -> Yes, as before
 *   no answer, the old tick box off, no real NINO     -> not answered: no box anywhere, Missing Info asks ("No" before)
 *   "Never Had" with no real NINO                     -> No, as before
 * "Yes" prints no box on the two forms (the box is for "if you do not know your NI number") and the Yes box on the
 * summary. The DWP letter prints a real NINO clean ("AB123456C") whatever the answer.
 *
 * The methods not marked "before and after" fail on production's classes of 23/11/2026 and pass on the package's.
 * This class names nothing the package adds (the summary's new values are read by name from the controller as JSON),
 * so it also compiles against production's classes as they were.
 */
@IsTest
private class XpClaimNinoAnswerTest {

    private static final String ASKED = 'NINO: "ever had one?" not answered';

    private static Basic__c newClaim(String answer, Boolean oldTickBox, String nino, String partnerAnswer, Boolean partnerOldTickBox, String partnerNino) {
        Contact c = new Contact(LastName = 'Nino', Email = 'xp.ninoanswer.' + Crypto.getRandomInteger() + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = c.Email;
        b.Claimant_title__c = 'Mrs';
        b.Claimant_marital_Status__c = 'Married';
        b.Has_Nino__c = answer;
        b.Claimant_hasNino__c = oldTickBox;
        b.Claimant_nino__c = nino;
        b.Partner_Has_Nino_values__c = partnerAnswer;
        b.Partner_Has_Nino__c = partnerOldTickBox;
        b.Partner_Nino__c = partnerNino;
        insert b;
        return b;
    }

    // The claimant's answer alone; the husband's is a plain "Yes" with a number
    private static Basic__c newClaim(String answer, Boolean oldTickBox, String nino) {
        return newClaim(answer, oldTickBox, nino, 'Yes', true, 'ZX987654D');
    }

    private static BP_BR1_Wrapper.ApplicationDataWrapper br1(Id claimId) {
        return new BP_BR1_Wrapper.ApplicationDataWrapper(BP_PortalUtils.getApplication(claimId)[0]);
    }

    private static BP_IPC1394_Wrapper.ApplicationDataWrapper ipc1394(Id claimId) {
        return new BP_IPC1394_Wrapper.ApplicationDataWrapper(BP_PortalUtils.getApplication(claimId)[0]);
    }

    private static BP_ClientSummaryPdfController summaryOf(Id claimId) {
        Test.setCurrentPage(Page.BP_Client_Summary);
        ApexPages.currentPage().getParameters().put('id', claimId);
        return new BP_ClientSummaryPdfController();
    }

    // The values of the controller by name: the page's "no box ticked" flags are new with this package
    private static Map<String, Object> valuesOf(BP_ClientSummaryPdfController summary) {
        return (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(summary));
    }

    private static String agentLines(Id claimId) {
        return String.join(BP_MissingInfo.agentTexts(BP_MissingInfo.check(BP_MissingInfo.load(claimId))), ' | ');
    }

    // The boxes ticked on the two forms, as one text: "BR1 yes=... no=... / 1394 yes=... no=..."
    private static String ticks(Id claimId) {
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(claimId);
        BP_IPC1394_Wrapper.ApplicationDataWrapper f = ipc1394(claimId);
        return 'BR1 yes=' + (w.q5a_yes == true) + ' no=' + (w.q5a_no == true) + ' / 1394 yes=' + (f.Q5_check_Yes == true) + ' no=' + (f.Q5_check_No == true);
    }

    private static final String NEITHER = 'BR1 yes=false no=false / 1394 yes=false no=false';
    private static final String NO = 'BR1 yes=false no=true / 1394 yes=false no=true';
    private static final String YES = 'BR1 yes=true no=false / 1394 yes=true no=false';

    // ---------------------------------------------------------------- never answered, no number on file

    @IsTest
    static void notAnsweredWithNoNumberTicksNeitherBoxOnTheForms() {
        System.assertEquals(NEITHER, ticks(newClaim(null, false, null).Id), 'no answer, no number');
        // a text that is not a NINO is not a number on file
        System.assertEquals(NEITHER, ticks(newClaim(null, false, 'NA').Id), 'no answer, "NA" in the field');
    }

    @IsTest
    static void notAnsweredWithNoNumberTicksNoBoxOnTheSummary() {
        BP_ClientSummaryPdfController summary = summaryOf(newClaim(null, false, null, null, false, null).Id);
        Map<String, Object> values = valuesOf(summary);
        System.assertEquals(true, values.get('claimantNinoNotAnswered'), 'claimant: no box ticked');
        System.assertEquals(true, values.get('partnerNinoNotAnswered'), 'husband or wife: no box ticked');
        // the Yes box is not ticked either
        System.assertEquals(false, summary.claimantHadNino);
        System.assertEquals(false, summary.partnerHadNino);
        // the DWP letter has no box: it prints what it printed
        System.assertEquals('N/A', summary.ninoString);
    }

    @IsTest
    static void notAnsweredWithNoNumberIsAskedInMissingInfo() {
        Id claimId = newClaim(null, false, null).Id;
        String agent = agentLines(claimId);
        System.assert(agent.contains(ASKED), agent);
        List<String> client = new List<String>();
        for (BP_MissingInfo.Item item : BP_MissingInfo.clientItems(BP_MissingInfo.check(BP_MissingInfo.load(claimId)))) client.add(item.clientText);
        System.assert(String.join(client, ' | ').contains('Whether you ever had a UK National Insurance number, and the number if you know it'), String.join(client, ' | '));
        // it is a line of Missing_Info__c, so the claim is not "Form Fully Completed" while it stands
        System.assert(BP_MissingInfo.fieldValue(BP_MissingInfo.check(BP_MissingInfo.load(claimId))).contains(ASKED));
    }

    // ---------------------------------------------------------------- "Yes", whatever the old tick box says

    @IsTest
    static void yesWithTheOldTickBoxOffPrintsAsYes() {
        // The Claim page edits the picklist alone: the tick box stays off. The forms ticked "No" and the summary "No".
        Id withNumber = newClaim('Yes', false, 'AB123456C', 'Yes', false, 'ZX987654D').Id;
        Id tickBoxOn = newClaim('Yes', true, 'AB123456C').Id;
        System.assertEquals(NEITHER, ticks(withNumber), 'Yes with the number, tick box off');
        System.assertEquals(ticks(tickBoxOn), ticks(withNumber), 'the tick box changes nothing');
        System.assertEquals(NEITHER, ticks(newClaim('Yes', false, null).Id), 'Yes, number not given yet, tick box off');
        BP_ClientSummaryPdfController summary = summaryOf(newClaim('Yes', false, null, 'Yes', false, null).Id);
        System.assertEquals(true, summary.claimantHadNino, 'summary, claimant: Yes with no number yet');
        System.assertEquals(true, summary.partnerHadNino, 'summary, husband or wife');
        System.assertNotEquals(true, valuesOf(summary).get('claimantNinoNotAnswered'));
    }

    // ---------------------------------------------------------------- a real number in the field is a Yes

    @IsTest
    static void aRealNumberPrintsOnTheFormsAsYesWithThatNumber() {
        Id yes = newClaim('Yes', true, 'qq 12 34 56 a').Id;
        System.assertEquals(NEITHER, ticks(yes), 'what "Yes" with a number prints');
        for (List<Object> shape : new List<List<Object>>{
            new List<Object>{ 'Never Had', false }, new List<Object>{ null, false }, new List<Object>{ null, true }
        }) {
            Id claimId = newClaim((String) shape[0], (Boolean) shape[1], 'qq 12 34 56 a').Id;
            System.assertEquals(ticks(yes), ticks(claimId), 'the boxes of Q5a (IPCBR1) and Q5 (IPC1394) for ' + shape);
            System.assertEquals('QQ123456A', br1(claimId).q5, 'IPCBR1 Q5 for ' + shape);
            System.assertEquals('QQ123456A', ipc1394(claimId).Q5_NINO, 'IPC1394 Q5 for ' + shape);
        }
    }

    @IsTest
    static void aRealNumberPrintsOnTheSummaryAsYesWithThatNumber() {
        BP_ClientSummaryPdfController yes = summaryOf(newClaim('Yes', true, 'qq 12 34 56 a', 'Yes', true, 'ZX-98-76-54-D').Id);
        for (List<Object> shape : new List<List<Object>>{ new List<Object>{ 'Never Had', false }, new List<Object>{ null, false } }) {
            BP_ClientSummaryPdfController summary = summaryOf(
                newClaim((String) shape[0], (Boolean) shape[1], 'qq 12 34 56 a', (String) shape[0], (Boolean) shape[1], 'ZX-98-76-54-D').Id);
            System.assertEquals(true, summary.claimantHadNino, 'UK NINO? of the claimant for ' + shape);
            System.assertEquals(yes.claimantNinoText, summary.claimantNinoText);
            System.assertEquals(true, summary.partnerHadNino, 'UK NINO? of the husband or wife for ' + shape);
            System.assertEquals(yes.partnerNinoText, summary.partnerNinoText);
            System.assertNotEquals(true, valuesOf(summary).get('claimantNinoNotAnswered'), 'a number on file is an answer');
            System.assertEquals(yes.ninoString, summary.ninoString, 'DWP letter, Nat Ins No, for ' + shape);
        }
    }

    @IsTest
    static void theDwpLetterPrintsARealNumberCleanWhateverTheAnswer() {
        // "Yes" printed it as typed, "Never Had" printed "None" over it
        for (String answer : new List<String>{ 'Yes', 'Never Had', 'Forgot', null }) {
            System.assertEquals('QQ123456A', summaryOf(newClaim(answer, answer == 'Yes', 'qq 12 34 56 a').Id).ninoString, 'answer ' + answer);
        }
    }

    @IsTest
    static void theDwpLetterPrintsATextThatIsNotANumberAsBefore() {
        // before and after
        System.assertEquals('NA', summaryOf(newClaim('Yes', true, 'NA').Id).ninoString);
        System.assertEquals('None', summaryOf(newClaim('Never Had', false, 'NA').Id).ninoString);
        System.assertEquals('Not known', summaryOf(newClaim('Forgot', false, 'NA').Id).ninoString);
        System.assertEquals('NA', summaryOf(newClaim(null, false, 'NA').Id).ninoString);
        System.assertEquals('N/A', summaryOf(newClaim('Yes', true, null).Id).ninoString);
    }

    // ---------------------------------------------------------------- what does not change

    @IsTest
    static void theOtherAnswersPrintOnTheFormsAsBefore() {
        // before and after
        System.assertEquals(NEITHER, ticks(newClaim('Yes', true, 'AB123456C').Id), 'Yes with the number: the number is in Q5, no box');
        System.assertEquals(NEITHER, ticks(newClaim('Yes', true, null).Id), 'Yes, number not given yet');
        System.assertEquals(YES, ticks(newClaim('Forgot', false, null).Id), 'Forgot');
        System.assertEquals(YES, ticks(newClaim('Forgot', false, 'AB123456C').Id), 'Forgot, number found since');
        System.assertEquals(NO, ticks(newClaim('Never Had', false, null).Id), 'Never Had');
        System.assertEquals(NO, ticks(newClaim('Never Had', false, 'none').Id), 'Never Had, "none" in the field');
        // the old tick box on with no answer in the picklist
        System.assertEquals(NEITHER, ticks(newClaim(null, true, null).Id), 'old tick box on, no answer');
    }

    @IsTest
    static void theOtherAnswersTickTheSummaryAsBefore() {
        // before and after: the new "no box ticked" never hides a real answer
        for (List<Object> shape : new List<List<Object>>{
            new List<Object>{ 'Yes', true, 'AB123456C', true }, new List<Object>{ 'Forgot', false, null, true },
            new List<Object>{ 'Never Had', false, null, false }, new List<Object>{ 'Never Had', false, 'none', false },
            new List<Object>{ null, true, null, true }, new List<Object>{ null, false, 'AB123456C', true }
        }) {
            BP_ClientSummaryPdfController summary = summaryOf(newClaim((String) shape[0], (Boolean) shape[1], (String) shape[2]).Id);
            System.assertEquals((Boolean) shape[3], summary.claimantHadNino, 'UK NINO? for ' + shape);
            System.assertNotEquals(true, valuesOf(summary).get('claimantNinoNotAnswered'), 'answered, or a number on file: ' + shape);
            System.assertNotEquals(true, valuesOf(summary).get('partnerNinoNotAnswered'), 'the husband answered Yes');
        }
    }

    @IsTest
    static void missingInfoAsksNothingNewWhenThereIsAnAnswerOrANumber() {
        // before and after
        for (List<Object> shape : new List<List<Object>>{
            new List<Object>{ 'Yes', true, 'AB123456C' }, new List<Object>{ 'Yes', false, null }, new List<Object>{ 'Forgot', false, null },
            new List<Object>{ 'Never Had', false, null }, new List<Object>{ 'Never Had', false, 'AB123456C' }, new List<Object>{ null, false, 'AB123456C' }
        }) {
            String agent = agentLines(newClaim((String) shape[0], (Boolean) shape[1], (String) shape[2]).Id);
            System.assert(!agent.contains(ASKED), shape + ': ' + agent);
        }
        // the old tick box on with no number is still asked for the number, as before, and not twice
        String agent = agentLines(newClaim(null, true, null).Id);
        System.assert(agent.contains('NINO') && !agent.contains(ASKED), agent);
    }
}