@IsTest
private class XpWelcomePackEmailTest {

    private static Basic__c newClaim(String email, String helper) {
        Basic__c claim = new Basic__c(Email__c = email, Friend_Email__c = helper);
        insert claim;
        return claim;
    }

    /** A file on the claim with this title; returns its version. */
    private static Id page(Id claimId, String title) {
        ContentVersion cv = new ContentVersion(
            Title = title,
            PathOnClient = title + '.pdf',
            VersionData = Blob.valueOf('PDF ' + title),
            FirstPublishLocationId = claimId
        );
        insert cv;
        return cv.Id;
    }

    @IsTest
    static void notPostedYetUntilTheDateIsSet() {
        Basic__c claim = newClaim('client@test.com', null);
        System.assertEquals(true, XpWelcomePackEmail.notPostedYet(claim.Id));

        update new Basic__c(Id = claim.Id, Big_Envelop_Posted_Date__c = Date.today());
        System.assertEquals(false, XpWelcomePackEmail.notPostedYet(claim.Id), 'A re-post does not send again');
    }

    @IsTest
    static void helperGoesInCcUnlessEmptyOrTheSame() {
        System.assertEquals('helper@test.com', XpWelcomePackEmail.helperCc(new Basic__c(Email__c = 'client@test.com', Friend_Email__c = ' helper@test.com ')));
        System.assertEquals(null, XpWelcomePackEmail.helperCc(new Basic__c(Email__c = 'client@test.com', Friend_Email__c = 'CLIENT@test.com')));
        System.assertEquals(null, XpWelcomePackEmail.helperCc(new Basic__c(Email__c = 'client@test.com', Friend_Email__c = null)));
    }

    @IsTest
    static void australianClaimsGetTheSydneyTemplate() {
        System.assertEquals(XpWelcomePackEmail.TEMPLATE_AU, XpWelcomePackEmail.templateFor('AUD'));
        System.assertEquals(XpWelcomePackEmail.TEMPLATE_CA, XpWelcomePackEmail.templateFor('CAD'));
        System.assertEquals(XpWelcomePackEmail.TEMPLATE, XpWelcomePackEmail.templateFor('EUR'));
        System.assertEquals(XpWelcomePackEmail.TEMPLATE, XpWelcomePackEmail.templateFor(null));
    }

    @IsTest
    static void claimWithoutEmailIsLoggedNotThrown() {
        Basic__c claim = newClaim(null, null);

        Test.startTest();
        XpWelcomePackEmail.send(claim.Id);
        Test.stopTest();

        System.assertEquals(0, XpWelcomePackEmail.prepared);
        List<Application_Form_Error__c> errors = [SELECT Error_Body__c FROM Application_Form_Error__c];
        System.assertEquals(1, errors.size());
        System.assert(errors[0].Error_Body__c.startsWith('Welcome pack e-mail not sent'), errors[0].Error_Body__c);
    }

    @IsTest
    static void claimWithEmailGetsIt() {
        insert new Contact(LastName = 'Client', Email = 'client@test.com');
        Basic__c claim = newClaim('client@test.com', 'helper@test.com');

        Test.startTest();
        XpWelcomePackEmail.send(claim.Id);
        Test.stopTest();

        System.assertEquals(1, XpWelcomePackEmail.prepared, String.valueOf([SELECT Error_Body__c FROM Application_Form_Error__c]));
    }

    @IsTest
    static void thePagesOfThePackGoAttachedInTheOrderOfTheEmail() {
        insert new Contact(LastName = 'Client', Email = 'client@test.com');
        Basic__c claim = newClaim('client@test.com', null);
        // created out of order, and a Mr Yellowlees' mandate that is not the yellow page
        Id pink = page(claim.Id, 'Ann Yellowlees_C1_D2_Pink');
        Id br1 = page(claim.Id, 'Ann Yellowlees_C1_D5_IPCBR1_Wet_Signature');
        page(claim.Id, 'Ann Yellowlees_C1_DD_Mandate');
        Id yellow = page(claim.Id, 'Ann Yellowlees_C1_D1_Yellow');
        Id authority = page(claim.Id, 'Ann Yellowlees_C1_D3_DWP_Authority');
        Id ipc1394 = page(claim.Id, 'Ann Yellowlees_C1_D4_IPC1394_Wet_Signature');
        page(claim.Id, 'Ann Yellowlees_C1_IPCBR1');

        Test.startTest();
        XpWelcomePackEmail.send(claim.Id);
        Test.stopTest();

        System.assertEquals(1, XpWelcomePackEmail.prepared, String.valueOf([SELECT Error_Body__c FROM Application_Form_Error__c]));
        Messaging.SingleEmailMessage sent = XpWelcomePackEmail.lastBuilt;
        System.assertEquals(new List<Id>{ yellow, authority, br1, ipc1394, pink }, sent.getEntityAttachments());
        System.assertNotEquals(null, sent.getTemplateId(), 'With every page, the template goes as it is');
        System.assertEquals(0, [SELECT COUNT() FROM Application_Form_Error__c]);
    }

    @IsTest
    static void theNewestVersionOfAPageGoes() {
        Basic__c claim = newClaim('client@test.com', null);
        Id first = page(claim.Id, 'A B_C1_D1_Yellow');
        Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :first].ContentDocumentId;
        ContentVersion again = new ContentVersion(Title = 'A B_C1_D1_Yellow', PathOnClient = 'A B_C1_D1_Yellow.pdf', VersionData = Blob.valueOf('v2'), ContentDocumentId = docId);
        insert again;

        System.assertEquals(again.Id, XpWelcomePackEmail.packPages(claim.Id).get('_Yellow'));
    }

    @IsTest
    static void aMissingPageSendsTheEmailWithoutTheLinesAboutAttachedPages() {
        insert new Contact(LastName = 'Client', Email = 'client@test.com');
        Basic__c claim = newClaim('client@test.com', null);
        page(claim.Id, 'A B_C1_D1_Yellow');
        page(claim.Id, 'A B_C1_D3_DWP_Authority');

        Test.startTest();
        XpWelcomePackEmail.send(claim.Id);
        Test.stopTest();

        System.assertEquals(1, XpWelcomePackEmail.prepared);
        Messaging.SingleEmailMessage sent = XpWelcomePackEmail.lastBuilt;
        System.assert(sent.getEntityAttachments() == null || sent.getEntityAttachments().isEmpty(), 'Nothing attached');
        String html = sent.getHtmlBody();
        System.assert(html.contains('is in the post'), html);
        System.assert(!html.contains('pack-attached') && !html.contains('as a backup') && !html.contains('the attached'), html);
        System.assert(sent.getSubject().endsWith('Your Signing Pack is in the post'), sent.getSubject());
        String log = [SELECT Error_Body__c FROM Application_Form_Error__c].Error_Body__c;
        System.assert(log.contains('sent without the pages attached') && log.contains('IPCBR1_Wet_Signature') && log.contains('_Pink'), log);
    }

    @IsTest
    static void anAttachmentRefusedStillSendsTheEmailWithoutThePages() {
        insert new Contact(LastName = 'Client', Email = 'client@test.com');
        Basic__c claim = newClaim('client@test.com', null);
        for (String word : new List<String>{ 'D1_Yellow', 'D3_DWP_Authority', 'D5_IPCBR1_Wet_Signature', 'D4_IPC1394_Wet_Signature', 'D2_Pink' }) {
            page(claim.Id, 'A B_C1_' + word);
        }
        XpWelcomePackEmail.attachedSendFails = true;

        Test.startTest();
        XpWelcomePackEmail.send(claim.Id);
        Test.stopTest();

        System.assertEquals(2, XpWelcomePackEmail.prepared);
        System.assert(!XpWelcomePackEmail.lastBuilt.getHtmlBody().contains('as a backup'));
        String log = [SELECT Error_Body__c FROM Application_Form_Error__c].Error_Body__c;
        System.assert(log.contains('could not go attached'), log);
    }

    @IsTest
    static void theThreeLinesComeOutAndNothingElse() {
        String html = '<div class="item-body">in the post.</div>\n  <div class="pack-attached">The same pages.</div>\n'
            + '  <div class="pack-attached item-body">If you&#39;d like.</div>\n  <div>The Pack contains:</div>';
        System.assertEquals('<div class="item-body">in the post.</div>\n  <div>The Pack contains:</div>', XpWelcomePackEmail.withoutAttachedLines(html));
        System.assertEquals(null, XpWelcomePackEmail.withoutAttachedLines(null));
    }
}