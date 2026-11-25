@IsTest
private class LetterOfAuthorityPdfTest {
    @TestSetup
    static void makeData() {
        TestDataFactory.createTestCountry(true);
        Account account = TestDataFactory.createAccount(true);
        Contact con = [SELECT Id FROM Contact WHERE AccountId = :account.Id LIMIT 1];
        Application__c app = TestDataFactory.createApplication(con.Id, false);
        app.National_Insurance_Number__c = 'qq123456c';
        app.Full_Maiden_Previous_Name__c = ' Jane Specimen ';
        app.Date_Of_Birth__c = Date.newInstance(1962, 3, 14);
        insert app;
    }

    static Application__c app() {
        return [SELECT Id, Name, First_Name__c, Second_Name__c FROM Application__c LIMIT 1];
    }

    @IsTest
    static void controllerReadsTheRecord() {
        Application__c a = app();
        LetterOfAuthorityPdf c = new LetterOfAuthorityPdf(new ApexPages.StandardController(a));
        System.assertEquals(a.First_Name__c + ' ' + a.Second_Name__c, c.clientName);
        System.assertEquals('QQ 12 34 56 C', c.nino);
        System.assertEquals('Jane Specimen', c.maidenName);
        System.assertEquals('14 March 1962', c.dateOfBirth);
        System.assertEquals(a.Name, c.clientReference);
        System.assertEquals('JGBA Ltd', c.agentName);
        System.assertEquals('LARN 000 3159', c.agentArn);
        System.assertEquals('J6547W', c.agentSaCode);
        System.assertEquals('0141 301 1480', c.agentTel);
        System.assert(c.agentAddress.endsWith('G52 4RU'));
        System.assertNotEquals(null, c.addressLines);
    }

    @IsTest
    static void formatsAndCleans() {
        System.assertEquals(null, LetterOfAuthorityPdf.formatNino(' '));
        System.assertEquals('AB 12 34 56 D', LetterOfAuthorityPdf.formatNino('ab 12 34 56 d'));
        System.assertEquals('AB123', LetterOfAuthorityPdf.formatNino(' AB123 '));
        List<String> parts = LetterOfAuthorityPdf.addressParts(new List<String>{ '83 Elm Park Avenue,\n Flat 2 ', null, ' London', '', 'N15 6UZ' });
        System.assertEquals(new List<String>{ '83 Elm Park Avenue', 'Flat 2', 'London', 'N15 6UZ' }, parts);
    }

    @IsTest
    static void rebuildKeepsOneDraftAndTheSignedCopyApart() {
        Application__c a = app();
        Test.startTest();
        LetterOfAuthorityPdf.Draft first = LetterOfAuthorityPdf.rebuild(a.Id);
        LetterOfAuthorityPdf.Draft second = LetterOfAuthorityPdf.rebuild(a.Id);
        Test.stopTest();
        System.assertNotEquals(null, first.draftDocumentId);
        System.assertEquals(first.draftDocumentId, second.draftDocumentId, 'the draft is rebuilt in place');
        System.assertEquals(2, [SELECT COUNT() FROM ContentVersion WHERE ContentDocumentId = :first.draftDocumentId]);
        System.assertEquals(LetterOfAuthorityPdf.baseTitle(a) + '_LetterOfAuthority_ForSignature',
            [SELECT Title FROM ContentDocument WHERE Id = :first.draftDocumentId].Title);
        System.assertEquals(true, second.needsSignature);
        System.assertEquals(null, second.signedDocumentId);
    }

    @IsTest
    static void signedCopyNewerThanTheDraftMeansNothingToSign() {
        Application__c a = app();
        LetterOfAuthorityPdf.rebuild(a.Id);
        ContentVersion signed = new ContentVersion(
            Title = LetterOfAuthorityPdf.baseTitle(a) + '_LetterOfAuthority_ForSignature_completed',
            PathOnClient = 'signed.pdf', VersionData = Blob.valueOf('signed'), FirstPublishLocationId = a.Id);
        insert signed;
        LetterOfAuthorityPdf.Draft d = LetterOfAuthorityPdf.getDraft(a.Id);
        System.assertNotEquals(null, d.signedDocumentId);
        System.assertEquals(d.signedOn >= d.draftBuiltOn, !d.needsSignature);
    }
}