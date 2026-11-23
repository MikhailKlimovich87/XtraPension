@IsTest
private class XpDocuSignSentEmailTest {

    private static Basic__c newClaim(String email, String helper) {
        Basic__c claim = new Basic__c(Email__c = email, Friend_Email__c = helper);
        insert claim;
        return claim;
    }

    @IsTest
    static void helperGoesInCcUnlessEmptyOrTheSame() {
        System.assertEquals('helper@test.com', XpDocuSignSentEmail.helperCc(new Basic__c(Email__c = 'client@test.com', Friend_Email__c = ' helper@test.com ')));
        System.assertEquals(null, XpDocuSignSentEmail.helperCc(new Basic__c(Email__c = 'client@test.com', Friend_Email__c = 'CLIENT@test.com')));
        System.assertEquals(null, XpDocuSignSentEmail.helperCc(new Basic__c(Email__c = 'client@test.com', Friend_Email__c = null)));
    }

    @IsTest
    static void claimWithoutEmailIsLoggedNotThrown() {
        Basic__c claim = newClaim(null, null);

        Test.startTest();
        XpDocuSignSentEmail.send(claim.Id);
        Test.stopTest();

        System.assertEquals(0, XpDocuSignSentEmail.prepared);
        List<Application_Form_Error__c> errors = [SELECT Error_Body__c FROM Application_Form_Error__c];
        System.assertEquals(1, errors.size());
        System.assert(errors[0].Error_Body__c.startsWith('DocuSign sent e-mail not sent'), errors[0].Error_Body__c);
    }

    @IsTest
    static void claimThatDoesNotExistIsNotThrown() {
        Basic__c claim = newClaim('client@test.com', null);
        Id gone = claim.Id;
        delete claim;

        Test.startTest();
        XpDocuSignSentEmail.send(gone);
        Test.stopTest();

        System.assertEquals(0, XpDocuSignSentEmail.prepared);
    }

    @IsTest
    static void claimWithEmailGetsIt() {
        insert new Contact(LastName = 'Client', Email = 'client@test.com');
        Basic__c claim = newClaim('client@test.com', 'helper@test.com');

        Test.startTest();
        XpDocuSignSentEmail.send(claim.Id);
        Test.stopTest();

        System.assertEquals(1, XpDocuSignSentEmail.prepared, String.valueOf([SELECT Error_Body__c FROM Application_Form_Error__c]));
    }
}