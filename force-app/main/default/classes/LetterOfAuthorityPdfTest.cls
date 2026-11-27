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
        System.assertEquals(null, LetterOfAuthorityPdf.formatDate(null));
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
        System.assertEquals(null, LetterOfAuthorityPdf.coverText(null));
        System.assertEquals('<p>Please find enclosed completed CF83, signed Letter of Authority and our client</p> as the enclosed Letter of Authority authorises us to act',
            LetterOfAuthorityPdf.coverText('<p>Please find enclosed completed CF83, 64-8 and our client</p> as the enclosed 64-8 authorises us to act'));
        System.assertEquals('You refused the 64-8 in May', LetterOfAuthorityPdf.coverText('You refused the 64-8 in May'));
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
        System.assertEquals(false, d.needsSignature, 'signed after the last version: nothing to sign');

        // A new version of the letter keeps the signed copy under another name: it has to be signed again.
        LetterOfAuthorityPdf.Draft again = LetterOfAuthorityPdf.rebuild(a.Id);
        System.assertEquals(null, again.signedDocumentId);
        System.assertEquals(true, again.needsSignature);
        System.assertEquals(LetterOfAuthorityPdf.baseTitle(a) + '_LetterOfAuthority_OLD-signed-' + String.valueOf(Date.today()) + '_completed',
            [SELECT Title FROM ContentDocument WHERE Id = :d.signedDocumentId].Title);
    }

    @IsTest
    static void documentsCardListsTheLetterAndNamesTheOld648() {
        Application__c a = app();
        String base = LetterOfAuthorityPdf.baseTitle(a);
        LetterOfAuthorityPdf.rebuild(a.Id);
        insert new List<ContentVersion>{
            new ContentVersion(Title = base + '_CF083_ForSignature', PathOnClient = 'cf83.pdf', VersionData = Blob.valueOf('cf83'), FirstPublishLocationId = a.Id),
            new ContentVersion(Title = base + '_64-8_ForSignature', PathOnClient = '648.pdf', VersionData = Blob.valueOf('648'), FirstPublishLocationId = a.Id)
        };
        // DocuSign's status rows, when the package lets a test create them (the card still lists the letter without).
        try {
            dfsle__EnvelopeStatus__c status = new dfsle__EnvelopeStatus__c(Application__c = a.Id, dfsle__SourceId__c = a.Id, dfsle__Status__c = 'Completed');
            insert status;
            dfsle__Envelope__c envelope = new dfsle__Envelope__c();
            insert envelope;
            insert new dfsle__Document__c(Name = base + '_LetterOfAuthority_ForSignature', dfsle__Envelope__c = envelope.Id, DocuSign_Status__c = status.Id);
        } catch (Exception e) {
            System.debug(e.getMessage());
        }
        Test.startTest();
        DocumentsContentController.DocumentsData data = DocumentsContentController.getContentDocuments(a.Id);
        Test.stopTest();
        Set<String> rows = new Set<String>();
        for (DocumentsContentController.DocumentInfo doc : data.latestDocs) rows.add(doc.title);
        System.assert(rows.contains('Letter of Authority'), String.valueOf(rows));
        System.assert(rows.contains('64-8 (old form, no longer sent)'), String.valueOf(rows));
        System.assert(!rows.contains('Agent Authorisation'), String.valueOf(rows));
        System.assert(rows.contains('Application Form'), String.valueOf(rows));
    }

    @IsTest
    static void theTabDoesNotRebuildWhileOutForSignature() {
        Application__c a = app();
        LetterOfAuthorityPdf.Draft built = LetterOfAuthorityPdf.rebuildFromTab(a.Id);
        System.assertNotEquals(null, built.draftDocumentId);
        update new Application__c(Id = a.Id, Status__c = 'Sent for eSignature');
        Boolean refused = false;
        try {
            LetterOfAuthorityPdf.rebuildFromTab(a.Id);
        } catch (AuraHandledException e) {
            refused = true;
        }
        System.assertEquals(true, refused);
        System.assertEquals(1, [SELECT COUNT() FROM ContentVersion WHERE ContentDocumentId = :built.draftDocumentId]);
    }

    static void addFile(Id appId, String title) {
        insert new ContentVersion(Title = title, PathOnClient = title + '.pdf', VersionData = Blob.valueOf(title), FirstPublishLocationId = appId);
    }

    @IsTest
    static void noPrintingHousePackWithoutTheSignedLetter() {
        Application__c a = app();
        String base = LetterOfAuthorityPdf.baseTitle(a);
        addFile(a.Id, base + '_CF083_ForSignature_completed');
        addFile(a.Id, base + '_64-8_ForSignature_completed');
        addFile(a.Id, base + '_CustomLetter_ForSignature');
        Test.startTest();
        update new Application__c(Id = a.Id, Status__c = 'Printing House');
        Test.stopTest();
        Application__c after = [SELECT Zip_Archive_Error__c FROM Application__c WHERE Id = :a.Id];
        System.assertNotEquals(null, after.Zip_Archive_Error__c, 'a signed 64-8 is not enough any more');
        System.assert(after.Zip_Archive_Error__c.contains('LetterOfAuthority'), after.Zip_Archive_Error__c);
        System.assert(!after.Zip_Archive_Error__c.contains('CF083'), after.Zip_Archive_Error__c);
        System.assertEquals(0, [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :a.Id AND ContentDocument.Title LIKE '%_ZIP']);
    }

    @IsTest
    static void thePackIsBuiltWithTheSignedLetterAndNo648() {
        Application__c a = app();
        String base = LetterOfAuthorityPdf.baseTitle(a);
        addFile(a.Id, base + '_CF083_ForSignature_completed');
        addFile(a.Id, base + '_64-8_ForSignature_completed');
        addFile(a.Id, base + '_LetterOfAuthority_ForSignature_completed');
        addFile(a.Id, base + '_CustomLetter_ForSignature');
        update new Application__c(Id = a.Id, Zip_Archive_Error__c = 'old error');
        Test.startTest();
        update new Application__c(Id = a.Id, Status__c = 'Printing House');
        Test.stopTest();
        Application__c after = [SELECT Zip_Archive_Error__c FROM Application__c WHERE Id = :a.Id];
        System.assertEquals(null, after.Zip_Archive_Error__c);
        List<ContentDocumentLink> zips = [
            SELECT ContentDocument.LatestPublishedVersion.VersionData FROM ContentDocumentLink
            WHERE LinkedEntityId = :a.Id AND ContentDocument.Title = :(base + '_ZIP')
        ];
        System.assertEquals(1, zips.size());
        Set<String> names = new Set<String>();
        for (Compression.ZipEntry entry : new Compression.ZipReader(zips[0].ContentDocument.LatestPublishedVersion.VersionData).getEntries()) {
            names.add(entry.getName());
        }
        System.assert(names.contains(base + '_LetterOfAuthority_ForSignature_completed.pdf'), String.valueOf(names));
        System.assert(names.contains(base + '_CF083_ForSignature_completed.pdf'), String.valueOf(names));
        System.assert(!names.contains(base + '_64-8_ForSignature_completed.pdf'), String.valueOf(names));
    }
}