/**
 * Redo a Form > DD Mandate (24/11/2026): BP_DirectDebitManadatePdfService.regenerate / build / RedoJob, the "mandate"
 * job of XpClaimDocs and the DD tab of BP_DocumentsContentController.
 */
@IsTest
private class XpDdMandateRedoTest {

    private class PdfMock implements HttpCalloutMock {
        private Integer status;
        private String body;
        PdfMock(Integer status, String body) {
            this.status = status;
            this.body = body;
        }
        public HttpResponse respond(HttpRequest request) {
            HttpResponse response = new HttpResponse();
            response.setStatusCode(status);
            response.setHeader('Content-Type', 'application/json');
            response.setBody(body);
            return response;
        }
    }

    private static PdfMock pdfOk() {
        return new PdfMock(200, '{"base64":"' + EncodingUtil.base64Encode(Blob.valueOf('PDF')) + '"}');
    }

    @TestSetup
    static void setup() {
        XtraPension_Data__c settings = TestDataFactory.createXtraPensionDataCustomSetting(false);
        settings.SetupOwnerId = UserInfo.getOrganizationId();
        settings.BP_DD_Mandate_Pdf_File_Link__c = 'https://example.test/api/v1/pdf/fill-dd-mandate';
        settings.BP_DD_Mandate_Australia_Pdf_File_Link__c = 'https://example.test/api/v1/pdf/fill-dd-mandate-australia';
        settings.BR_X_Api_Key__c = 'test-key';
        insert settings;

        TestDataFactory.createTestCountry(true);
        Account account = TestDataFactory.createAccount(true);
        Contact contact = [SELECT Id FROM Contact WHERE AccountId = :account.Id LIMIT 1];

        List<Basic__c> claims = new List<Basic__c>();
        for (String code : new List<String>{ 'EUR', 'AUD', 'GBP' }) {
            Basic__c claim = BP_TestDataFactory.createBasic(contact.Id, false);
            claim.CurrencyIsoCode = code;
            claim.First_Name__c = 'Redo' + code;
            if (code == 'AUD') {
                claim.Bank_IBAN__c = 'IE98 AIBK 9343 4864 7000 09';
            }
            claims.add(claim);
        }
        insert claims;
    }

    private static Basic__c claimIn(String code) {
        return [SELECT Id FROM Basic__c WHERE First_Name__c = :('Redo' + code) LIMIT 1];
    }

    private static String refusal(Id claimId) {
        try {
            BP_DirectDebitManadatePdfService.regenerate(claimId);
        } catch (AuraHandledException ex) {
            return ex.getMessage();
        }
        return null;
    }

    @IsTest
    static void rebuildsAndSaysWhichMandate() {
        Test.setMock(HttpCalloutMock.class, pdfOk());
        Test.startTest();
        BP_DirectDebitManadatePdfService.RedoResult result = BP_DirectDebitManadatePdfService.regenerate(claimIn('EUR').Id);
        Test.stopTest();
        System.assertEquals('success', result.variant, result.message);
        System.assertEquals('EUR (SEPA) mandate rebuilt.', result.message);
    }

    @IsTest
    static void warnsWhenTheCurrencyDoesNotMatchTheBank() {
        Test.setMock(HttpCalloutMock.class, pdfOk());
        Test.startTest();
        BP_DirectDebitManadatePdfService.RedoResult result = BP_DirectDebitManadatePdfService.regenerate(claimIn('AUD').Id);
        Test.stopTest();
        System.assertEquals('warning', result.variant);
        System.assert(result.message.startsWith('Australian (AUD) mandate rebuilt.'), result.message);
        System.assert(result.message.contains('change the claim currency to EUR'), result.message);
    }

    @IsTest
    static void refusesACurrencyWithoutMandate() {
        String message = refusal(claimIn('GBP').Id);
        System.assert(message != null && message.contains('no Direct Debit Mandate for a claim in GBP'), message);
        System.assert(refusal(null).contains('Claim not found'));
    }

    @IsTest
    static void saysWhenThePdfServiceFails() {
        Test.setMock(HttpCalloutMock.class, new PdfMock(500, 'boom'));
        Test.startTest();
        String message = refusal(claimIn('EUR').Id);
        Test.stopTest();
        System.assert(message != null && message.startsWith('The PDF service did not build the mandate'), message);
    }

    @IsTest
    static void saysWhenTheAnswerHasNoPdf() {
        Test.setMock(HttpCalloutMock.class, new PdfMock(200, '{"ok":true}'));
        Test.startTest();
        String message = refusal(claimIn('EUR').Id);
        Test.stopTest();
        System.assert(message != null && message.contains('no PDF'), message);
    }

    @IsTest
    static void refusesWhileTheMandateIsOutForSignature() {
        Basic__c claim = claimIn('EUR');
        insert new dfsle__EnvelopeStatus__c(dfsle__DocuSignId__c = 'DS-DD-1', dfsle__Status__c = 'Sent', dfsle__SourceId__c = String.valueOf(claim.Id));
        dfsle__Envelope__c envelope = new dfsle__Envelope__c(dfsle__DocuSignId__c = 'DS-DD-1');
        insert envelope;
        insert new dfsle__Document__c(dfsle__Envelope__c = envelope.Id, dfsle__FullName__c = 'Redo_EUR_C1_ddMandate');

        String message = refusal(claim.Id);
        System.assert(message != null && message.contains('out for signature in DocuSign'), message);
    }

    @IsTest
    static void keepsTheSignedCopyAndSaysSo() {
        Basic__c claim = claimIn('EUR');
        insert new dfsle__EnvelopeStatus__c(dfsle__DocuSignId__c = 'DS-DD-2', dfsle__Status__c = 'Completed', dfsle__SourceId__c = String.valueOf(claim.Id));
        dfsle__Envelope__c envelope = new dfsle__Envelope__c(dfsle__DocuSignId__c = 'DS-DD-2');
        insert envelope;
        insert new dfsle__Document__c(dfsle__Envelope__c = envelope.Id, dfsle__FullName__c = 'Redo_EUR_C1_ddMandate');

        Test.setMock(HttpCalloutMock.class, pdfOk());
        Test.startTest();
        BP_DirectDebitManadatePdfService.RedoResult result = BP_DirectDebitManadatePdfService.regenerate(claim.Id);
        Test.stopTest();
        System.assert(result.message.contains('signed in DocuSign stays as it is'), result.message);
    }

    @IsTest
    static void anAgentGoesThroughXtraPensionAdmin() {
        XpClaimDocs.forceEvent = true;
        Test.setMock(HttpCalloutMock.class, pdfOk());
        Test.startTest();
        BP_DirectDebitManadatePdfService.RedoResult result = BP_DirectDebitManadatePdfService.regenerate(claimIn('EUR').Id);
        Test.stopTest();
        System.assertEquals('info', result.variant);
        System.assert(result.message.startsWith('Rebuilding the EUR (SEPA) mandate.'), result.message);
    }

    @IsTest
    static void theMandateJobQueuesTheRedoJob() {
        Basic__c claim = claimIn('EUR');
        Integer errorsBefore = [SELECT COUNT() FROM Application_Form_Error__c];
        Test.setMock(HttpCalloutMock.class, pdfOk());
        Test.startTest();
        XpClaimDocs.handle(new List<Claim_Docs_Request__e>{
            new Claim_Docs_Request__e(Claim_Id__c = claim.Id, Job__c = XpClaimDocs.MANDATE)
        });
        System.assertEquals(1, [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable' AND ApexClass.Name = 'BP_DirectDebitManadatePdfService']);
        Test.stopTest();
        System.assertEquals(errorsBefore, [SELECT COUNT() FROM Application_Form_Error__c]);
    }

    @IsTest
    static void theRedoJobLogsWhatWentWrong() {
        Test.setMock(HttpCalloutMock.class, new PdfMock(500, 'boom'));
        Test.startTest();
        System.enqueueJob(new BP_DirectDebitManadatePdfService.RedoJob(claimIn('EUR').Id));
        Test.stopTest();
        Integer logged = 0;
        for (Application_Form_Error__c error : [SELECT Error_Body__c FROM Application_Form_Error__c]) {
            if (error.Error_Body__c != null && error.Error_Body__c.contains('DD Mandate (Redo a Form)')) logged++;
        }
        System.assertEquals(1, logged);
    }

    @IsTest
    static void packGenerationStillLogsOnlyServiceFailures() {
        Integer before = [SELECT COUNT() FROM Application_Form_Error__c];
        Test.setMock(HttpCalloutMock.class, new PdfMock(500, 'boom'));
        Test.startTest();
        BP_DirectDebitManadatePdfService.generatePdf(claimIn('GBP').Id);
        System.assertEquals(before, [SELECT COUNT() FROM Application_Form_Error__c]);
        BP_DirectDebitManadatePdfService.generatePdf(claimIn('EUR').Id);
        Test.stopTest();
        System.assertEquals(before + 1, [SELECT COUNT() FROM Application_Form_Error__c]);
    }

    @IsTest
    static void bankWarnings() {
        Basic__c eurNoIban = new Basic__c(CurrencyIsoCode = 'EUR');
        System.assert(BP_DirectDebitManadatePdfService.bankWarning(eurNoIban, 'EUR (SEPA) mandate').contains('no IBAN'));
        Basic__c eurIban = new Basic__c(CurrencyIsoCode = 'EUR', Bank_IBAN__c = 'IE00');
        System.assertEquals(null, BP_DirectDebitManadatePdfService.bankWarning(eurIban, 'EUR (SEPA) mandate'));
        Basic__c cad = new Basic__c(CurrencyIsoCode = 'CAD');
        System.assertEquals(null, BP_DirectDebitManadatePdfService.bankWarning(cad, 'Canadian (CAD) pre-authorized debit agreement'));
    }

    @IsTest
    static void theRedoTabListsTheUnsignedMandateOnly() {
        Id claimId = claimIn('EUR').Id;
        List<ContentVersion> versions = new List<ContentVersion>{
            new ContentVersion(Title = 'Redo_EUR_C1_ddMandate', PathOnClient = 'a.pdf', VersionData = Blob.valueOf('A')),
            new ContentVersion(Title = 'Redo_EUR_C1_ddMandate_completed', PathOnClient = 'b.pdf', VersionData = Blob.valueOf('B'))
        };
        insert versions;
        List<ContentDocumentLink> links = new List<ContentDocumentLink>();
        for (ContentVersion v : [SELECT ContentDocumentId FROM ContentVersion WHERE Id IN :versions]) {
            links.add(new ContentDocumentLink(LinkedEntityId = claimId, ContentDocumentId = v.ContentDocumentId, ShareType = 'V'));
        }
        insert links;

        Map<String, Integer> byRedoGroup = new Map<String, Integer>();
        for (BP_DocumentsContentController.DocumentInfo info : BP_DocumentsContentController.getContentDocuments(claimId).latestDocs) {
            System.assertEquals('DD Mandate', info.title);
            System.assertEquals('DocuSign', info.typeGroup);
            Integer seen = byRedoGroup.get(info.redoGroup);
            byRedoGroup.put(info.redoGroup, seen == null ? 1 : seen + 1);
        }
        System.assertEquals(1, byRedoGroup.get('DD'));
        System.assertEquals(1, byRedoGroup.get(''));
    }
}