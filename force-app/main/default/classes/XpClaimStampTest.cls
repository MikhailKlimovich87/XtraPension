/**
 * The married woman's stamp (owner's decision of 23/11/2026; audit of 22-23/11/2026, A2 / D1 / E6;
 * docs/claims-audit-2026-11-22/findings-raw.md section L; salesforce/claims-br1-own-rows).
 *
 * The forms ask it twice: step 2 writes Claimant_Ever_Paid_Married_Woman_s_Stam__c and step 6 writes
 * Ever_Pay_Reduced_UK_nino__c. IPCBR1 Q48 ("Have you been paying reduced rate NI contributions?") read step 6 alone
 * and the Client Summary ("Ever Paid Married Woman's Stamp?") step 2 alone. Both now say Yes when EITHER is Yes.
 *
 * The methods not marked "before and after" fail on production's classes of 23/11/2026 and pass on the package's.
 * This class names nothing the package adds (the summary's new value is read by its name from the controller as
 * JSON), so it also compiles against production's classes as they were.
 */
@IsTest
private class XpClaimStampTest {

    private static Basic__c newClaim(Boolean step2, Boolean step6) {
        Contact c = new Contact(LastName = 'Stamp', Email = 'xp.stamp.' + Crypto.getRandomInteger() + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = c.Email;
        b.Claimant_title__c = 'Mrs';
        b.Claimant_marital_Status__c = 'Married';
        b.Claimant_Ever_Paid_Married_Woman_s_Stam__c = step2;
        b.Ever_Pay_Reduced_UK_nino__c = step6;
        insert b;
        return b;
    }

    private static BP_BR1_Wrapper.ApplicationDataWrapper br1(Id claimId) {
        return new BP_BR1_Wrapper.ApplicationDataWrapper(BP_PortalUtils.getApplication(claimId)[0]);
    }

    // What the Client Summary ticks for "Ever Paid Married Woman's Stamp?" (the page reads this value of its controller)
    private static Object summaryAnswer(Id claimId) {
        Test.setCurrentPage(Page.BP_Client_Summary);
        ApexPages.currentPage().getParameters().put('id', claimId);
        Map<String, Object> values = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(new BP_ClientSummaryPdfController()));
        return values.get('paidMarriedWomansStamp');
    }

    @IsTest
    static void q48IsYesWhenOnlyStep2SaysYes() {
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(newClaim(true, false).Id);
        System.assertEquals(true, w.q48_yes, 'Q48 Yes');
        System.assertEquals(false, w.q48_no, 'Q48 No');
        // Q47 is another question (self-employed in the UK since 6 April 1978): not touched
        System.assertEquals(true, w.q47_no);
        System.assertEquals(false, w.q47_yes);
    }

    @IsTest
    static void q48IsYesWhenOnlyStep6SaysYes() {
        // before and after
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(newClaim(false, true).Id);
        System.assertEquals(true, w.q48_yes);
        System.assertEquals(false, w.q48_no);
    }

    @IsTest
    static void q48IsNoWhenNeitherSaysYes() {
        // before and after
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(newClaim(false, false).Id);
        System.assertEquals(false, w.q48_yes);
        System.assertEquals(true, w.q48_no);
    }

    @IsTest
    static void theSummarySaysYesWhenOnlyStep6SaysYes() {
        System.assertEquals(true, summaryAnswer(newClaim(false, true).Id), 'Ever Paid Married Woman\'s Stamp?');
    }

    @IsTest
    static void theSummarySaysYesWhenOnlyStep2SaysYes() {
        System.assertEquals(true, summaryAnswer(newClaim(true, false).Id), 'Ever Paid Married Woman\'s Stamp?');
    }

    @IsTest
    static void theSummarySaysNoWhenNeitherSaysYes() {
        System.assertEquals(false, summaryAnswer(newClaim(false, false).Id), 'Ever Paid Married Woman\'s Stamp?');
    }

    @IsTest
    static void theTwoDocumentsAlwaysAgree() {
        for (List<Boolean> answers : new List<List<Boolean>>{
            new List<Boolean>{ false, false }, new List<Boolean>{ true, false }, new List<Boolean>{ false, true }, new List<Boolean>{ true, true }
        }) {
            Id claimId = newClaim(answers[0], answers[1]).Id;
            System.assertEquals(br1(claimId).q48_yes, summaryAnswer(claimId), 'step 2 ' + answers[0] + ', step 6 ' + answers[1]);
        }
    }
}