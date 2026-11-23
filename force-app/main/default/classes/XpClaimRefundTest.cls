@IsTest
private class XpClaimRefundTest {

    private static Basic_Payment__c newDeposit(String email, String helper, String productName) {
        insert new Contact(LastName = 'Client', Email = 'client@test.com');
        Basic__c claim = new Basic__c(Email__c = email, Friend_Email__c = helper, CurrencyIsoCode = 'EUR');
        insert claim;
        Product2 product = new Product2(Name = productName, IsActive = true);
        insert product;
        Basic_Payment__c payment = new Basic_Payment__c(
            Basic__c = claim.Id,
            Product__c = product.Id,
            Amount__c = 50,
            Status__c = 'Paid',
            Payment_Intent__c = 'pi_claim_test_1',
            Source__c = 'ch_claim_test_1',
            CurrencyIsoCode = 'EUR'
        );
        insert payment;
        return payment;
    }

    private static String stripeRefund(String paymentIntent, String chargeId, Integer captured, Integer refunded) {
        RestRequest request = new RestRequest();
        request.requestURI = '/StripeWebhookApi';
        request.httpMethod = 'POST';
        request.requestBody = Blob.valueOf(
            '{"type":"charge.refunded","data":{"object":{' +
                '"description":"Claim - Deposit",' +
                '"payment_method":"pm_claim_test",' +
                '"amount_captured":' + captured + ',' +
                '"amount_refunded":' + refunded + ',' +
                '"payment_intent":"' + paymentIntent + '",' +
                '"id":"' + chargeId + '"' +
            '}}}'
        );
        RestContext.request = request;
        RestContext.response = new RestResponse();
        return StripeWebhookHandler.invokeRestResponse();
    }

    private static String errors() {
        return String.valueOf([SELECT Error_Body__c FROM Application_Form_Error__c]);
    }

    @IsTest
    static void fullRefundOfTheDepositSendsTheEmailAndMarksPaymentAndClaim() {
        Basic_Payment__c payment = newDeposit('client@test.com', 'helper@test.com', XpClaimRefund.DEPOSIT_PRODUCT);

        Test.startTest();
        String result = stripeRefund('pi_claim_test_1', 'ch_claim_test_1', 5000, 5000);
        Test.stopTest();

        System.assertEquals(XpClaimRefund.RESULT_DONE, result);
        System.assertEquals(1, XpClaimRefund.prepared, errors());
        System.assertEquals('Refund', [SELECT Status__c FROM Basic_Payment__c WHERE Id = :payment.Id].Status__c);
        System.assertEquals('Deposit Refund', [SELECT Status__c FROM Basic__c WHERE Id = :payment.Basic__c].Status__c, errors());
    }

    @IsTest
    static void foundByTheChargeWhenThePaymentIntentDoesNotMatch() {
        Basic_Payment__c payment = newDeposit('client@test.com', null, XpClaimRefund.DEPOSIT_PRODUCT);

        Test.startTest();
        String result = XpClaimRefund.handle('pi_other', 'ch_claim_test_1', 'pm_claim_test', 5000, 5000);
        Test.stopTest();

        System.assertEquals(XpClaimRefund.RESULT_DONE, result);
        System.assertEquals('Refund', [SELECT Status__c FROM Basic_Payment__c WHERE Id = :payment.Id].Status__c);
    }

    @IsTest
    static void partialRefundOnlySendsTheEmail() {
        Basic_Payment__c payment = newDeposit('client@test.com', null, XpClaimRefund.DEPOSIT_PRODUCT);
        String before = [SELECT Status__c FROM Basic__c WHERE Id = :payment.Basic__c].Status__c;

        Test.startTest();
        String result = stripeRefund('pi_claim_test_1', 'ch_claim_test_1', 5000, 2000);
        Test.stopTest();

        System.assertEquals(XpClaimRefund.RESULT_PARTIAL, result);
        System.assertEquals(1, XpClaimRefund.prepared, errors());
        System.assertEquals('Paid', [SELECT Status__c FROM Basic_Payment__c WHERE Id = :payment.Id].Status__c);
        System.assertEquals(before, [SELECT Status__c FROM Basic__c WHERE Id = :payment.Basic__c].Status__c);
    }

    @IsTest
    static void aRepeatedEventDoesNotSendAgain() {
        Basic_Payment__c payment = newDeposit('client@test.com', null, XpClaimRefund.DEPOSIT_PRODUCT);
        update new Basic_Payment__c(Id = payment.Id, Status__c = 'Refund');

        Test.startTest();
        String result = stripeRefund('pi_claim_test_1', 'ch_claim_test_1', 5000, 5000);
        Test.stopTest();

        System.assertEquals(XpClaimRefund.RESULT_REPEAT, result);
        System.assertEquals(0, XpClaimRefund.prepared);
    }

    @IsTest
    static void anotherProductKeepsTheClaimStatus() {
        Basic_Payment__c payment = newDeposit('client@test.com', null, 'Claim - Other');
        String before = [SELECT Status__c FROM Basic__c WHERE Id = :payment.Basic__c].Status__c;

        Test.startTest();
        XpClaimRefund.handle('pi_claim_test_1', null, null, 5000, 5000);
        Test.stopTest();

        System.assertEquals('Refund', [SELECT Status__c FROM Basic_Payment__c WHERE Id = :payment.Id].Status__c);
        System.assertEquals(before, [SELECT Status__c FROM Basic__c WHERE Id = :payment.Basic__c].Status__c);
    }

    @IsTest
    static void claimWithoutEmailIsLoggedAndStillMarked() {
        Basic_Payment__c payment = newDeposit(null, null, XpClaimRefund.DEPOSIT_PRODUCT);

        Test.startTest();
        String result = XpClaimRefund.handle('pi_claim_test_1', 'ch_claim_test_1', null, 5000, 5000);
        Test.stopTest();

        System.assertEquals(XpClaimRefund.RESULT_DONE, result);
        System.assertEquals(0, XpClaimRefund.prepared);
        System.assertEquals('Refund', [SELECT Status__c FROM Basic_Payment__c WHERE Id = :payment.Id].Status__c);
        List<Application_Form_Error__c> logged = [SELECT Error_Body__c FROM Application_Form_Error__c];
        System.assertEquals(1, logged.size());
        System.assert(logged[0].Error_Body__c.contains('the claim has no e-mail'), logged[0].Error_Body__c);
    }

    @IsTest
    static void notAClaimPaymentAnswersAsBefore() {
        Test.startTest();
        System.assertEquals(null, XpClaimRefund.handle('pi_nothing', 'ch_nothing', null, 100, 100));
        System.assertEquals(null, XpClaimRefund.handle(null, null, null, 100, 100));
        System.assertEquals('Don\'t found current payment', stripeRefund('pi_nothing', 'ch_nothing', 100, 100));
        Test.stopTest();
    }

    @IsTest
    static void templateByCurrencyAndHelperInCc() {
        System.assertEquals(XpClaimRefund.TEMPLATE_AU, XpClaimRefund.templateFor('AUD'));
        System.assertEquals(XpClaimRefund.TEMPLATE_CA, XpClaimRefund.templateFor('CAD'));
        System.assertEquals(XpClaimRefund.TEMPLATE, XpClaimRefund.templateFor('EUR'));
        System.assertEquals(XpClaimRefund.TEMPLATE, XpClaimRefund.templateFor(null));
        System.assertEquals('helper@test.com', XpClaimRefund.helperCc(new Basic__c(Email__c = 'client@test.com', Friend_Email__c = ' helper@test.com ')));
        System.assertEquals(null, XpClaimRefund.helperCc(new Basic__c(Email__c = 'client@test.com', Friend_Email__c = 'CLIENT@test.com')));
        System.assertEquals(null, XpClaimRefund.helperCc(new Basic__c(Email__c = 'client@test.com', Friend_Email__c = null)));
    }
}