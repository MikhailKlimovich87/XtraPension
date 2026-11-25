/**
 * BP_ClaimPackGuard, 24/11/2026: the fields the documents print that the guard missed (Q54, Other information,
 * remarriage, helper) now regenerate the pack, and all but the helper are stopped while out for eSignature.
 */
@IsTest
private class XpPackGuardFieldsTest {

    private static BasicTriggerHandler handler(Basic__c edited, Basic__c old) {
        return new BasicTriggerHandler(
            new List<Basic__c>{ edited },
            new Map<Id, Basic__c>{ edited.Id => edited },
            new Map<Id, Basic__c>{ old.Id => old }
        );
    }

    @IsTest
    static void q54TextTypedAgainRegeneratesThePack() {
        Basic__c old = new Basic__c(Status__c = 'Form completed', isYourPartnerCurrentlyGetPensionText__c = 'Irish Contrib for both');
        Basic__c edited = new Basic__c(Status__c = 'Form completed',
            isYourPartnerCurrentlyGetPensionText__c = 'Claimant: Irish State Pension (Contributory)\nWife: Irish State Pension (Contributory)');
        System.assertEquals(1, BP_ClaimPackGuard.changedSourceFields(old, edited).size());
    }

    @IsTest
    static void everyPrintedFieldIsWatched() {
        Basic__c old = new Basic__c(Status__c = 'Agent Check');
        Basic__c edited = new Basic__c(
            Status__c = 'Agent Check',
            Is_Your_Partner_Currently_Get_Pension__c = true,
            isYourPartnerCurrentlyGetPensionText__c = 'Claimant: Irish State Pension (Contributory)',
            Notes__c = 'AIB Staff Number = 1',
            BR1_Other_Information__c = 'Please note: typed',
            Previous_Marriage_Ended__c = getPicklistValue(),
            Date_Of_Remarriage__c = Date.newInstance(1990, 5, 1),
            Marriage_Notes__c = 'Married in Cork',
            Current_Spouse_First_Name__c = 'Mary',
            Current_Spouse_Last_Name__c = 'Kelly',
            Current_Spouse_DOB__c = Date.newInstance(1955, 1, 2),
            Current_Spouse_Nino__c = 'AB123456C',
            Friend_First_Name__c = 'Anne',
            Friend_Last_Name__c = 'Murphy',
            Friend_Email__c = 'anne@example.com',
            Friend_Phone__c = '+353865550199',
            Relationship__c = 'Daughter'
        );
        List<String> changed = BP_ClaimPackGuard.changedSourceFields(old, edited);
        System.assertEquals(edited.Previous_Marriage_Ended__c == null ? 15 : 16, changed.size(), String.valueOf(changed));
    }

    @IsTest
    static void notesChangedWhileSigningIsStopped() {
        Basic__c claim = new Basic__c(Status__c = 'Sent for eSignature', Notes__c = 'AIB Staff Number = 1');
        insert claim;
        Basic__c edited = new Basic__c(Id = claim.Id, Status__c = 'Sent for eSignature', Notes__c = 'AIB Staff Number = 2');
        handler(edited, claim).blockEditsWhileOutForSignature();
        System.assert(edited.hasErrors(), 'Other information prints on the BR1 being signed');
    }

    @IsTest
    static void q54ChangedWhileSigningIsStopped() {
        Basic__c claim = new Basic__c(Status__c = 'Sent for eSignature', isYourPartnerCurrentlyGetPensionText__c = 'Irish Contrib');
        insert claim;
        Basic__c edited = new Basic__c(Id = claim.Id, Status__c = 'Sent for eSignature',
            isYourPartnerCurrentlyGetPensionText__c = 'Claimant: Irish State Pension (Contributory)');
        handler(edited, claim).blockEditsWhileOutForSignature();
        System.assert(edited.hasErrors());
    }

    @IsTest
    static void helperFromABookingIsNeverStoppedWhileSigning() {
        Basic__c claim = new Basic__c(Status__c = 'Sent for eSignature');
        insert claim;
        Basic__c edited = new Basic__c(Id = claim.Id, Status__c = 'Sent for eSignature',
            Friend_First_Name__c = 'Anne', Friend_Last_Name__c = 'Murphy', Friend_Email__c = 'anne@example.com',
            Friend_Phone__c = '+353865550199', Relationship__c = 'Daughter');
        handler(edited, claim).blockEditsWhileOutForSignature();
        System.assert(!edited.hasErrors(), String.valueOf(edited.getErrors()));
    }

    @IsTest
    static void helperRegeneratesThePackBeforeSigning() {
        Basic__c old = new Basic__c(Status__c = 'QC Approved');
        Basic__c edited = new Basic__c(Status__c = 'QC Approved', Friend_Email__c = 'anne@example.com');
        System.assertEquals(1, BP_ClaimPackGuard.changedSourceFields(old, edited).size());
    }

    @IsTest
    static void systemDatesStayOut() {
        // written by the payment and DocuSign processes themselves, never a change to re-print
        Basic__c old = new Basic__c(Status__c = 'Sent for eSignature');
        Basic__c edited = new Basic__c(Status__c = 'Sent for eSignature', DocuSign_Date__c = Date.today(), Deposit_Payment_Date__c = Date.today());
        System.assert(BP_ClaimPackGuard.changedSourceFields(old, edited).isEmpty());
    }

    private static String getPicklistValue() {
        for (Schema.PicklistEntry e : Basic__c.Previous_Marriage_Ended__c.getDescribe().getPicklistValues()) {
            if (e.isActive()) return e.getValue();
        }
        return null;
    }
}