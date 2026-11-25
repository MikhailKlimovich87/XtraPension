/**
 * The "Fix" stage of the Claim (QC training call of 23/11/2026, salesforce/claims-fix-stage): QC sends a claim back to
 * the validation agent, and in Fix it is worked like a claim in Pending Client.
 */
@IsTest
private class XpClaimFixStageTest {

    @IsTest
    static void everyRuleKnowsTheStage() {
        System.assert(BasicTriggerHandler.PACK_EDIT_STATUSES.contains('Fix'), 'a change in Fix rebuilds the pack');
        System.assert(BP_MissingInfo.STAGES.contains('Fix'), 'the Missing Info panel works in Fix');
        System.assert(XpClaimSendToValidation.FROM_STAGES.contains('Fix'), 'Send to Validation works from Fix');
        System.assert(XpMissingInfoAuto.FIELD_STATUSES.contains('Fix'), 'Missing_Info__c is kept up to date in Fix');
        System.assert(!XpMissingInfoAuto.STATUSES.contains('Fix'), 'no automatic e-mail to the client from Fix');
        System.assert(ClaimsPriorityQueueController.PACK_STAGES.contains('Fix'));
        System.assert(ClaimsPriorityQueueController.NEXT_STEPS.get('Fix').contains('QC sent this claim back'));
    }

    @IsTest
    static void aClaimInFixIsStillTheValidationAgentsToComplete() {
        Contact c = new Contact(LastName = 'Fix', Email = 'xp.fix.stage@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = c.Email;
        // a married claimant: State Pension = GRB is not applied to a single one (the factory's default)
        b.Claimant_marital_Status__c = 'Married';
        b.Partner_State_Pension__c = true;
        b.Partner_Graduated_Retirement_Benefit__c = false;
        insert b;
        update new Basic__c(Id = b.Id, Status__c = 'Fix', Partner_Graduated_Retirement_Benefit__c = false);

        Basic__c saved = [SELECT Status__c, Partner_Graduated_Retirement_Benefit__c FROM Basic__c WHERE Id = :b.Id];
        System.assertEquals('Fix', saved.Status__c);
        // the rules of an open claim still apply in Fix (State Pension claimed = GRB claimed)
        System.assertEquals(true, saved.Partner_Graduated_Retirement_Benefit__c);

        Map<String, Object> panel = BP_MissingInfo.refresh(b.Id, false);
        System.assertEquals(true, panel.get('inStage'));
        // the list is written on the claim in Fix, as it is in Pending Client
        System.assertNotEquals(null, [SELECT Missing_Info__c FROM Basic__c WHERE Id = :b.Id].Missing_Info__c);
    }
}