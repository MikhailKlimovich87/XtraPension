/**
 * ApexToolkit.sendEnvelopeMethod (Sales DocuSign) refuses a second envelope while DocuSign still has one with the
 * client (25/11/2026). DocuSign is not asked in a test: ApexToolkit.envelopeWithClientForTest says what it would answer.
 */
@IsTest
private class XpSalesEnvelopeWithClientTest {

    private static Application__c app() {
        TestDataFactory.createTestCountry(true);
        Account acc = TestDataFactory.createAccount(true);
        Contact c = [SELECT Id FROM Contact WHERE AccountId = :acc.Id LIMIT 1];
        return TestDataFactory.createApplication(c.Id, true);
    }

    @IsTest
    static void anEnvelopeWithTheClientStopsASecondOne() {
        Application__c a = app();
        ApexToolkit.envelopeWithClientForTest = true;
        ApexToolkit.ResponseWrapper r = ApexToolkit.sendEnvelopeMethod(a.Id);
        System.assertEquals(false, r.isSuccess);
        System.assertEquals(ApexToolkit.ENVELOPE_WITH_CLIENT, r.errorMessage);
        System.assert(r.errorMessage.contains('Void DocuSign'));
    }

    @IsTest
    static void noEnvelopeWithTheClientGoesOnAsBefore() {
        Application__c a = app();
        ApexToolkit.envelopeWithClientForTest = false;
        ApexToolkit.ResponseWrapper r = ApexToolkit.sendEnvelopeMethod(a.Id);
        // past the new check: whatever it says now is about the forms, never the envelope waiting
        System.assertNotEquals(ApexToolkit.ENVELOPE_WITH_CLIENT, r.errorMessage);
    }
}