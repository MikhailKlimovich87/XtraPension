/**
 * "Email corrected pages" (XpCorrectedPagesEmail, 20 Nov 2026): what is attached, who it goes to, when it is refused.
 */
@IsTest
private class XpCorrectedPagesEmailTest {

    private static Basic__c claim(Map<String, Object> fields) {
        Contact c = new Contact(LastName = 'Snow', Email = 'john.snow@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = 'john.snow@example.com';
        b.Friend_Email__c = 'helper@example.com';
        b.Status__c = 'Form In Progress';
        b.FTP_Claim_Created_Send_Date__c = Date.newInstance(2026, 11, 10);
        b.Big_Envelop_Posted_Date__c = Date.newInstance(2026, 11, 13);
        for (String f : fields.keySet()) b.put(f, fields.get(f));
        insert b;
        return b;
    }

    private static void addPages(Id claimId, List<String> titles) {
        List<ContentVersion> files = new List<ContentVersion>();
        for (String t : titles) {
            files.add(new ContentVersion(Title = t, PathOnClient = t + '.pdf', VersionData = Blob.valueOf('pdf'), FirstPublishLocationId = claimId));
        }
        insert files;
    }

    private static final List<String> PACK = new List<String>{
        'J_S_C1_D3_DWP_Authority', 'J_S_C1_D5_IPCBR1_Wet_Signature', 'J_S_C1_D4_IPC1394_Wet_Signature', 'J_S_C1_D1_Yellow',
        'J_S_C1_D2_Pink', 'J_S_C1_D6_IPC1394_Payment_Notes', 'J_S_C1_D5_IPCBR1'
    };

    @IsTest
    static void theFourPagesGoToTheClientWithTheHelperInCc() {
        Basic__c b = claim(new Map<String, Object>());
        addPages(b.Id, PACK);
        XpCorrectedPagesEmail.Preview p = XpCorrectedPagesEmail.preview(b.Id);
        System.assertEquals(null, p.blocker, 'blocker: ' + p.blocker);
        System.assertEquals(null, p.note, 'posted: nothing to warn about');
        System.assertEquals('john.snow@example.com', p.toAddress);
        System.assertEquals('helper@example.com', p.ccAddress);
        System.assertEquals(4, p.pages.size(), 'authority, two declarations, yellow page: ' + p.pages);
        System.assertEquals(null, p.lastSent);

        // Nothing goes blind: the e-mail comes ready to read and to edit, the pages ready to open
        System.assert(p.subject.endsWith(XpCorrectedPagesEmail.SUBJECT_MARK), p.subject);
        System.assert(p.body.startsWith('Hi '), p.body);
        System.assert(p.body.contains('LETTER OF AUTHORITY') && p.body.contains('\n\n'), p.body);
        System.assert(!p.body.contains('<') && !p.body.contains('Gray Office Park'), 'text only, without the footer: ' + p.body);
        System.assert(p.body.endsWith('Thanks\nXtraPension'), p.body);
        System.assertEquals(4, p.files.size());
        System.assertEquals('Letter of authority', p.files[0].name);
        System.assertEquals('J_S_C1_D3_DWP_Authority', p.files[0].title);
        System.assertNotEquals(null, p.files[0].documentId);

        Test.startTest();
        String went = XpCorrectedPagesEmail.send(b.Id, p.subject, p.body);
        Test.stopTest();
        System.assertEquals(1, XpCorrectedPagesEmail.prepared);
        System.assert(went.contains('john.snow@example.com') && went.contains('helper@example.com'), went);
        // Sent untouched, it is the template's own message, in its layout and with its footer
        String html = XpCorrectedPagesEmail.lastBuilt.getHtmlBody();
        System.assert(html.contains('<div class="item-body">Hi ') && html.contains('Gray Office Park'), html);
        System.assert(html.contains(XpCorrectedPagesEmail.BODY_MARK), 'the mark that finds it later');
        System.assertEquals(p.body, XpCorrectedPagesEmail.textOf(html), 'the text survives the round trip');
    }

    @IsTest
    static void whatTheAgentTypedIsWhatGoesOut() {
        Basic__c b = claim(new Map<String, Object>());
        addPages(b.Id, PACK);
        String typed = 'Hi John\n\nYour date of birth was wrong on two pages <sorry> & we fixed it.\nPlease print them.\n\n\n\nThanks\nBecky';
        XpCorrectedPagesEmail.send(b.Id, ' C1 - A new subject ', typed);
        Messaging.SingleEmailMessage mail = XpCorrectedPagesEmail.lastBuilt;
        System.assertEquals('C1 - A new subject', mail.getSubject());
        String html = mail.getHtmlBody();
        System.assert(html.contains('<div class="item-body">Hi John</div>'), html);
        System.assert(html.contains('&lt;sorry&gt; &amp; we fixed it.<br/>Please print them.</div>'), 'typed text is text, never HTML: ' + html);
        System.assert(html.contains('<div class="item-body">Thanks<br/>Becky</div>'), html);
        System.assert(!html.contains('LETTER OF AUTHORITY'), 'the standard text is gone');
        System.assert(html.contains('Gray Office Park') && html.contains(XpCorrectedPagesEmail.BODY_MARK), 'footer and mark stay');
        System.assert(mail.getPlainTextBody().startsWith('Hi John\n\nYour date of birth'), mail.getPlainTextBody());

        try {
            XpCorrectedPagesEmail.send(b.Id, 'Subject', '   ');
            System.assert(false, 'an empty message must not go');
        } catch (AuraHandledException e) {
            System.assertEquals(1, XpCorrectedPagesEmail.prepared);
        }
    }

    @IsTest
    static void aHelperWithTheClientsOwnAddressIsNotCopied() {
        Basic__c b = claim(new Map<String, Object>{ 'Friend_Email__c' => 'John.Snow@example.com' });
        addPages(b.Id, PACK);
        System.assertEquals(null, XpCorrectedPagesEmail.preview(b.Id).ccAddress);
    }

    @IsTest
    static void refusedWithoutThePagesOrTheEmailOrAfterTheSignature() {
        Basic__c noPages = claim(new Map<String, Object>());
        System.assert(XpCorrectedPagesEmail.preview(noPages.Id).blocker.contains('Short Form'), 'no pages yet');
        try {
            XpCorrectedPagesEmail.send(noPages.Id, 'Subject', 'Message');
            System.assert(false, 'must not send');
        } catch (AuraHandledException e) {
            System.assertEquals(0, XpCorrectedPagesEmail.prepared);
        }

        update new Basic__c(Id = noPages.Id, Email__c = null);
        addPages(noPages.Id, PACK);
        System.assert(XpCorrectedPagesEmail.preview(noPages.Id).blocker.contains('no e-mail'), 'no address');

        update new Basic__c(Id = noPages.Id, Email__c = 'john.snow@example.com', Status__c = 'On Hold');
        System.assert(XpCorrectedPagesEmail.preview(noPages.Id).blocker.contains('On Hold'), 'not waiting for the client');
    }

    @IsTest
    static void aPackThatHasNotLeftYetOnlyGetsANote() {
        Basic__c b = claim(new Map<String, Object>{ 'Big_Envelop_Posted_Date__c' => null });
        addPages(b.Id, PACK);
        XpCorrectedPagesEmail.Preview p = XpCorrectedPagesEmail.preview(b.Id);
        System.assertEquals(null, p.blocker);
        System.assert(p.note.contains('has not said the envelope was posted'), p.note);

        update new Basic__c(Id = b.Id, FTP_Claim_Created_Send_Date__c = null);
        System.assert(XpCorrectedPagesEmail.preview(b.Id).note.contains('has not gone to the printer'), 'not sent at all');
    }

    @IsTest
    static void theNewestVersionOfAPageIsTheOneAttachedAndTheTemplateFollowsTheCurrency() {
        Basic__c b = claim(new Map<String, Object>());
        addPages(b.Id, PACK);
        // The same page built again under the corrected name is a second document on the claim
        addPages(b.Id, new List<String>{ 'Jon_S_C1_D3_DWP_Authority' });
        System.assertEquals(4, XpCorrectedPagesEmail.preview(b.Id).pages.size());
        System.assertEquals(XpCorrectedPagesEmail.TEMPLATE_AU, XpCorrectedPagesEmail.templateFor('AUD'));
        System.assertEquals(XpCorrectedPagesEmail.TEMPLATE_CA, XpCorrectedPagesEmail.templateFor('CAD'));
        System.assertEquals(XpCorrectedPagesEmail.TEMPLATE, XpCorrectedPagesEmail.templateFor('EUR'));
    }
}