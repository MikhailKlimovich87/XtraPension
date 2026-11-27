// Short Form Finish, Track B, "Is your husband getting a UK State Pension now?" left blank (C05649 on the sandbox,
// 26/11/2026): the answer came as null, a checkbox cannot take null, and the Finish failed with
// INVALID_TYPE_ON_FIELD_IN_RECORD [Partner_State_Pension__c]. Now null keeps what the claim has, as the Save does.
@IsTest
private class XpClaimFinishHusbandPensionTest {

    private static Integer people = 0;

    // The Finish writes the form links from this setting (BP_PortalApplicationHelper.XTRAPENSION_LINK)
    @TestSetup
    static void setup() {
        insert new XtraPension_Data__c(BP_Registration_template__c = 'TestTemplate', BP_Pdf_File_Link__c = 'test',
            BP_Pdf_File_IPC1394_Link__c = 'test', BP_PDF_IPCBR1_Wet__c = 'test', BP_PDF_IPC1394_Wet__c = 'test',
            BP_Form_Link__c = 'https://claim.example.com/form/');
    }

    private static Basic__c claim(Map<String, Object> fields) {
        people++;
        Contact c = new Contact(LastName = 'Finishnull' + people, Email = 'finish.null' + people + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = 'finish.null' + people + '@example.com';
        b.Is_envelope_created__c = false;
        for (String f : fields.keySet()) b.put(f, fields.get(f));
        insert b;
        return b;
    }

    private static Map<String, Object> finish(Id claimId, Map<String, Object> trackB) {
        Map<String, Object> client = new Map<String, Object>{
            'firstName' => 'Megan', 'lastName' => 'Test', 'email' => 'finish.null@example.com', 'maritalStatus' => 'Married',
            'everLivedUK' => true, 'country' => 'CA' };
        String body = JSON.serialize(new Map<String, Object>{ 'applicationId' => claimId, 'isAutoSave' => false,
            'application' => new Map<String, Object>{ 'track' => 'B', 'client' => client, 'trackB' => trackB } });
        return BP_PortalApplicationHelper.updateApplicationDetailsEnvelope(new BP_RequestWrappers.ShortApplicationDataWrapper(body));
    }

    private static Map<String, Object> husband(Object pension) {
        return new Map<String, Object>{
            'husbandAlive' => 'Yes', 'husbandGettinStatePensionNow' => pension, 'youGettinStatePensionNow' => null,
            'sameAddress' => true, 'country' => 'CA', 'title' => 'Mr', 'husbandFirstName' => 'John', 'husbandSurname' => 'Snow',
            'husbandHasNino' => 'Yes', 'husbandNino' => 'AS451245A' };
    }

    @IsTest
    static void unansweredHusbandPensionStillFinishes() {
        Basic__c b = claim(new Map<String, Object>{ 'Track__c' => 'B' });
        Test.startTest();
        Map<String, Object> result = finish(b.Id, husband(null));
        Test.stopTest();
        System.assertEquals('success', result.get('status'), '' + result.get('message'));
        Basic__c after = [SELECT Is_envelope_created__c, Partner_State_Pension__c, Partner_First_Name__c, Partner_Nino__c FROM Basic__c WHERE Id = :b.Id];
        System.assertEquals(true, after.Is_envelope_created__c, 'the Finish goes in');
        System.assertEquals(false, after.Partner_State_Pension__c);
        System.assertEquals('John', after.Partner_First_Name__c);
        System.assertEquals('AS451245A', after.Partner_Nino__c);
    }

    @IsTest
    static void unansweredKeepsWhatTheClaimHas() {
        Basic__c b = claim(new Map<String, Object>{ 'Track__c' => 'B', 'Partner_State_Pension__c' => true });
        Test.startTest();
        Map<String, Object> result = finish(b.Id, husband(null));
        Test.stopTest();
        System.assertEquals('success', result.get('status'), '' + result.get('message'));
        System.assertEquals(true, [SELECT Partner_State_Pension__c FROM Basic__c WHERE Id = :b.Id].Partner_State_Pension__c);
    }

    @IsTest
    static void answersAreStillWritten() {
        Basic__c yes = claim(new Map<String, Object>{ 'Track__c' => 'B' });
        Basic__c no = claim(new Map<String, Object>{ 'Track__c' => 'B', 'Partner_State_Pension__c' => true });
        Test.startTest();
        Map<String, Object> r1 = finish(yes.Id, husband(true));
        Map<String, Object> r2 = finish(no.Id, husband(false));
        Test.stopTest();
        System.assertEquals('success', r1.get('status'), '' + r1.get('message'));
        System.assertEquals('success', r2.get('status'), '' + r2.get('message'));
        System.assertEquals(true, [SELECT Partner_State_Pension__c FROM Basic__c WHERE Id = :yes.Id].Partner_State_Pension__c, 'a Yes is written');
        System.assertEquals(false, [SELECT Partner_State_Pension__c FROM Basic__c WHERE Id = :no.Id].Partner_State_Pension__c, 'a No is written');
    }
}