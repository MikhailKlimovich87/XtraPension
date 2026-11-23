@IsTest
private class XpClaimHelperCopyTest {

    private static final String CLIENT = 'client@test.com';
    private static final String HELPER = 'helper@test.com';

    private static Basic__c newClaim(String email, String helper) {
        Contact c = new Contact(LastName = 'Client', Email = 'contact-' + Crypto.getRandomInteger() + '@test.com');
        insert c;
        Basic__c claim = new Basic__c(
            Email__c = email, Friend_Email__c = helper, Friend_First_Name__c = 'John',
            First_Name__c = 'Barbara', Last_Name__c = 'O\'Brien', Contact__c = c.Id
        );
        insert claim;
        return claim;
    }

    private static EmailMessage email(Id claimId, String status, String fromAddress, String to, String cc) {
        return new EmailMessage(
            RelatedToId = claimId, Status = status, Incoming = false, FromAddress = fromAddress,
            ToAddress = to, CcAddress = cc, Subject = 'Re: your claim', HtmlBody = '<html><body><p>Hi Barbara</p></body></html>'
        );
    }

    @IsTest
    static void whoNeedsACopy() {
        Basic__c claim = new Basic__c(Email__c = ' Client@Test.com ', Friend_Email__c = HELPER);
        System.assertEquals(true, XpClaimHelperCopy.needsCopy(new EmailMessage(ToAddress = CLIENT), claim), 'to the client, no helper');
        System.assertEquals(true, XpClaimHelperCopy.needsCopy(new EmailMessage(ToAddress = 'other@test.com', CcAddress = 'Barbara <' + CLIENT + '>'), claim), 'client in cc');
        System.assertEquals(false, XpClaimHelperCopy.needsCopy(new EmailMessage(ToAddress = CLIENT, CcAddress = 'clients@xtrapension.com; ' + HELPER), claim), 'helper in cc');
        System.assertEquals(false, XpClaimHelperCopy.needsCopy(new EmailMessage(ToAddress = CLIENT, BccAddress = HELPER.toUpperCase()), claim), 'helper in bcc');
        System.assertEquals(false, XpClaimHelperCopy.needsCopy(new EmailMessage(ToAddress = HELPER), claim), 'to the helper alone');
        System.assertEquals(false, XpClaimHelperCopy.needsCopy(new EmailMessage(ToAddress = 'ciara@xtrapension.com'), claim), 'not to the client');
        System.assertEquals(false, XpClaimHelperCopy.needsCopy(new EmailMessage(ToAddress = CLIENT), new Basic__c(Email__c = CLIENT, Friend_Email__c = CLIENT)), 'helper is the client');
        System.assertEquals(false, XpClaimHelperCopy.needsCopy(new EmailMessage(ToAddress = CLIENT), new Basic__c(Email__c = CLIENT)), 'no helper');
        System.assertEquals(false, XpClaimHelperCopy.needsCopy(new EmailMessage(ToAddress = CLIENT), null), 'no claim');
    }

    @IsTest
    static void replyWithoutTheHelperIsCopied() {
        XpClaimHelperCopy.enabledOverride = true;
        Basic__c claim = newClaim(CLIENT, HELPER);

        Test.startTest();
        insert email(claim.Id, '3', 'clients@xtrapension.com', CLIENT, 'clients@xtrapension.com');
        Test.stopTest();

        System.assertEquals(1, XpClaimHelperCopy.prepared, String.valueOf([SELECT Error_Body__c FROM Application_Form_Error__c]));
    }

    @IsTest
    static void emailWithTheHelperIsNotCopied() {
        XpClaimHelperCopy.enabledOverride = true;
        Basic__c claim = newClaim(CLIENT, HELPER);

        Test.startTest();
        insert new List<EmailMessage>{
            email(claim.Id, '3', 'clients@xtrapension.com', CLIENT, HELPER),
            email(claim.Id, '3', 'clients@xtrapension.com', 'ciara@xtrapension.com', null),
            email(claim.Id, '3', CLIENT, 'clients@xtrapension.com', null),
            email(claim.Id, '3', 'clients@xtrapension.com', HELPER, null)
        };
        Test.stopTest();

        System.assertEquals(0, XpClaimHelperCopy.prepared);
        System.assertEquals(0, [SELECT COUNT() FROM AsyncApexJob WHERE ApexClass.Name = 'XpClaimHelperCopy']);
    }

    @IsTest
    static void switchedOffNothingIsCopied() {
        XpClaimHelperCopy.enabledOverride = false;
        Basic__c claim = newClaim(CLIENT, HELPER);

        Test.startTest();
        insert email(claim.Id, '3', 'clients@xtrapension.com', CLIENT, null);
        Test.stopTest();

        System.assertEquals(0, XpClaimHelperCopy.prepared);
    }

    @IsTest
    static void draftIsCopiedOnlyWhenItIsSent() {
        XpClaimHelperCopy.enabledOverride = true;
        Basic__c claim = newClaim(CLIENT, HELPER);
        EmailMessage draft = email(claim.Id, '5', 'clients@xtrapension.com', CLIENT, null);
        insert draft;
        System.assertEquals(0, [SELECT COUNT() FROM AsyncApexJob WHERE ApexClass.Name = 'XpClaimHelperCopy'], 'a draft is not copied');

        // the trigger's own rule for an update, without depending on what Salesforce lets a test change on a saved e-mail
        EmailMessage sent = draft.clone(true, true);
        sent.Status = '3';
        Test.startTest();
        XpClaimHelperCopy.onEmails(new List<EmailMessage>{ sent }, new Map<Id, EmailMessage>{ draft.Id => draft });
        XpClaimHelperCopy.onEmails(new List<EmailMessage>{ sent }, new Map<Id, EmailMessage>{ sent.Id => sent });
        Test.stopTest();

        System.assertEquals(1, XpClaimHelperCopy.prepared, 'sent once, not again on a later update');
    }

    @IsTest
    static void helperRemovedBeforeTheJobRunsGetsNothing() {
        XpClaimHelperCopy.enabledOverride = false;
        Basic__c claim = newClaim(CLIENT, HELPER);
        EmailMessage em = email(claim.Id, '3', 'clients@xtrapension.com', CLIENT, null);
        insert em;
        update new Basic__c(Id = claim.Id, Friend_Email__c = null);

        XpClaimHelperCopy.sendCopies(new List<Id>{ em.Id });

        System.assertEquals(0, XpClaimHelperCopy.prepared);
    }

    @IsTest
    static void copyCarriesTheFilesAndTheNote() {
        XpClaimHelperCopy.enabledOverride = false;
        Basic__c claim = newClaim(CLIENT, HELPER);
        EmailMessage em = email(claim.Id, '3', 'clients@xtrapension.com', CLIENT, null);
        insert em;
        ContentVersion file = new ContentVersion(Title = 'letter', PathOnClient = 'letter.pdf', VersionData = Blob.valueOf('x'));
        insert file;
        insert new ContentDocumentLink(
            ContentDocumentId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :file.Id].ContentDocumentId,
            LinkedEntityId = em.Id, ShareType = 'V'
        );
        insert new Attachment(ParentId = em.Id, Name = 'old.txt', Body = Blob.valueOf('y'));

        XpClaimHelperCopy.sendCopies(new List<Id>{ em.Id });
        System.assertEquals(1, XpClaimHelperCopy.prepared);

        Basic__c full = [SELECT First_Name__c, Last_Name__c, Friend_First_Name__c FROM Basic__c WHERE Id = :claim.Id];
        String html = XpClaimHelperCopy.bodyWithNote(em, full, false);
        System.assert(html.contains('John, this is a copy of the email we sent to Barbara O&#39;Brien.'), html);
        System.assert(html.indexOf('<body>') < html.indexOf('John, this'), 'the note goes inside the body');
        System.assert(html.indexOf('John, this') < html.indexOf('Hi Barbara'), 'and before the text');

        String plain = XpClaimHelperCopy.bodyWithNote(
            new EmailMessage(TextBody = 'Hi <Barbara>\nLine 2'), new Basic__c(), true);
        System.assert(plain.startsWith('<p'), plain);
        System.assert(plain.contains('This is a copy of the email we sent to our client. The attachments were too big for this copy.'), plain);
        System.assert(plain.contains('Hi &lt;Barbara&gt;<br/>Line 2'), plain);
    }

    @IsTest
    static void addressesAreReadWithOrWithoutNames() {
        System.assertEquals(new Set<String>{ 'a@x.com', 'b@y.com' }, XpClaimHelperCopy.addresses('A@x.com; "Bee" <B@Y.com>'));
        System.assertEquals(0, XpClaimHelperCopy.addresses(null).size());
    }
}