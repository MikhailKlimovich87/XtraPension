/**
 * The helper gets every e-mail the client gets (Fernando, 4 Nov 2026; this part 20 Nov 2026). The automatic e-mails
 * and the claim's Email button put the helper in CC themselves. An answer written from an e-mail on the claim (Reply,
 * Reply All, Forward), or any other send, does not, and a trigger cannot add the CC: Salesforce sends what the composer
 * has, whatever a trigger changes on the saved record (seen with the NICS signature, 29 Oct 2026).
 *
 * So: when an e-mail from us to the claim's client is saved on the claim as sent and the helper is not among its
 * recipients, the helper is sent a copy of it (same subject, same text, same files, one line on top saying what it is),
 * from clients@, logged on the claim. The copy goes to the helper alone, so it never asks for a copy of itself.
 *
 * Left alone: an e-mail that already has the helper, one that does not go to the client (a forward to a colleague,
 * the sale e-mail to the team), one not from an @xtrapension.com address (a client's e-mail saved by the handler, the
 * NICS box), a claim with no helper or with the client's own address as the helper's.
 *
 * Off without a deploy: Custom Label Claim_Helper_Copy = off.
 */
public without sharing class XpClaimHelperCopy implements Queueable {

    private static final String SENT = '3';
    private static final String OUR_DOMAIN = '@xtrapension.com';
    private static final String ORG_WIDE_EMAIL = 'clients@xtrapension.com';
    // Files go along while they are small enough for one e-mail; over this the copy says they were left out.
    private static final Integer MAX_FILES_BYTES = 10 * 1024 * 1024;

    // Copies built in this transaction (tests cannot see sendEmail, which they skip).
    @TestVisible
    private static Integer prepared = 0;
    // Tests switch the label's answer.
    @TestVisible
    private static Boolean enabledOverride;

    private final List<Id> emailIds;

    public XpClaimHelperCopy(List<Id> emailIds) {
        this.emailIds = emailIds;
    }

    private static Boolean enabled() {
        if (enabledOverride != null) {
            return enabledOverride;
        }
        return String.valueOf(System.Label.Claim_Helper_Copy).trim().toLowerCase() != 'off';
    }

    /** From the trigger: the e-mails that have just become "sent" and need a copy are handed to one job. */
    public static void onEmails(List<EmailMessage> rows, Map<Id, EmailMessage> oldMap) {
        try {
            if (!enabled()) {
                return;
            }
            Map<Id, Id> claimByEmail = new Map<Id, Id>();
            for (EmailMessage em : rows) {
                if (em.Status != SENT || em.Incoming == true || !fromUs(em.FromAddress)) {
                    continue;
                }
                if (oldMap != null && oldMap.get(em.Id).Status == SENT) {
                    continue;
                }
                if (em.RelatedToId != null && em.RelatedToId.getSObjectType() == Basic__c.SObjectType) {
                    claimByEmail.put(em.Id, em.RelatedToId);
                }
            }
            if (claimByEmail.isEmpty()) {
                return;
            }
            Map<Id, Basic__c> claims = new Map<Id, Basic__c>([
                SELECT Id, Email__c, Friend_Email__c
                FROM Basic__c
                WHERE Id IN :claimByEmail.values() AND Friend_Email__c != null AND Email__c != null
            ]);
            List<Id> toCopy = new List<Id>();
            for (EmailMessage em : rows) {
                Id claimId = claimByEmail.get(em.Id);
                if (claimId != null && needsCopy(em, claims.get(claimId))) {
                    toCopy.add(em.Id);
                }
            }
            if (toCopy.isEmpty()) {
                return;
            }
            if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
                System.enqueueJob(new XpClaimHelperCopy(toCopy));
            } else {
                logError('no room for the job in this transaction, e-mails ' + String.join(toCopy, ', '));
            }
        } catch (Exception e) {
            // the e-mail being saved never fails because of the copy
            logError(e.getMessage());
        }
    }

    /** True when the e-mail goes to the claim's client (To or Cc) and the helper, a different address, is not on it. */
    @TestVisible
    private static Boolean needsCopy(EmailMessage em, Basic__c claim) {
        if (claim == null) {
            return false;
        }
        String helper = clean(claim.Friend_Email__c);
        String client = clean(claim.Email__c);
        if (helper == '' || client == '' || helper == client) {
            return false;
        }
        Set<String> to = addresses(em.ToAddress);
        to.addAll(addresses(em.CcAddress));
        if (!to.contains(client)) {
            return false;
        }
        to.addAll(addresses(em.BccAddress));
        return !to.contains(helper);
    }

    private static Boolean fromUs(String address) {
        return clean(address).endsWith(OUR_DOMAIN);
    }

    private static String clean(String s) {
        return s == null ? '' : s.trim().toLowerCase();
    }

    /** The addresses of a To / Cc / Bcc field ("a@x.com; b@y.com", with or without names), lower case. */
    @TestVisible
    private static Set<String> addresses(String field) {
        Set<String> out = new Set<String>();
        if (String.isBlank(field)) {
            return out;
        }
        for (String part : field.toLowerCase().split('[;,\\s<>"\']+')) {
            if (part.contains('@')) {
                out.add(part);
            }
        }
        return out;
    }

    public void execute(QueueableContext context) {
        try {
            sendCopies(emailIds);
        } catch (Exception e) {
            logError(e.getMessage() + ' (e-mails ' + String.join(emailIds, ', ') + ')');
        }
    }

    @TestVisible
    private static void sendCopies(List<Id> ids) {
        List<EmailMessage> emails = [
            SELECT Id, Subject, HtmlBody, TextBody, ToAddress, CcAddress, BccAddress, RelatedToId
            FROM EmailMessage
            WHERE Id IN :ids
        ];
        Set<Id> claimIds = new Set<Id>();
        for (EmailMessage em : emails) {
            claimIds.add(em.RelatedToId);
        }
        Map<Id, Basic__c> claims = new Map<Id, Basic__c>([
            SELECT Id, Name, Contact__c, Email__c, First_Name__c, Last_Name__c, Friend_Email__c, Friend_First_Name__c
            FROM Basic__c
            WHERE Id IN :claimIds
        ]);
        Map<Id, List<Id>> filesByEmail = new Map<Id, List<Id>>();
        Map<Id, Integer> bytesByEmail = new Map<Id, Integer>();
        for (ContentDocumentLink link : [
            SELECT LinkedEntityId, ContentDocument.LatestPublishedVersionId, ContentDocument.ContentSize
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :ids
        ]) {
            addFile(filesByEmail, bytesByEmail, link.LinkedEntityId, link.ContentDocument.LatestPublishedVersionId, link.ContentDocument.ContentSize);
        }
        for (Attachment a : [SELECT Id, ParentId, BodyLength FROM Attachment WHERE ParentId IN :ids]) {
            addFile(filesByEmail, bytesByEmail, a.ParentId, a.Id, a.BodyLength);
        }
        Id sender;
        for (OrgWideEmailAddress owa : [SELECT Id FROM OrgWideEmailAddress WHERE Address = :ORG_WIDE_EMAIL LIMIT 1]) {
            sender = owa.Id;
        }

        List<Messaging.SingleEmailMessage> copies = new List<Messaging.SingleEmailMessage>();
        List<Id> copied = new List<Id>();
        for (EmailMessage em : emails) {
            Basic__c claim = claims.get(em.RelatedToId);
            // read again: the helper may have been added, changed or removed since the e-mail was saved
            if (!needsCopy(em, claim)) {
                continue;
            }
            List<Id> files = filesByEmail.get(em.Id);
            Boolean filesLeftOut = files != null && bytesByEmail.get(em.Id) > MAX_FILES_BYTES;

            Messaging.SingleEmailMessage copy = new Messaging.SingleEmailMessage();
            copy.setToAddresses(new List<String>{ claim.Friend_Email__c.trim() });
            copy.setSubject(String.isBlank(em.Subject) ? claim.Name : em.Subject);
            copy.setHtmlBody(bodyWithNote(em, claim, filesLeftOut));
            copy.setUseSignature(false);
            copy.setBccSender(false);
            if (sender != null) {
                copy.setOrgWideEmailAddressId(sender);
            }
            if (files != null && !filesLeftOut) {
                copy.setEntityAttachments(files);
            }
            if (claim.Contact__c != null) {
                copy.setTargetObjectId(claim.Contact__c);
                copy.setTreatTargetObjectAsRecipient(false);
                copy.setWhatId(claim.Id);
                copy.setSaveAsActivity(true);
            } else {
                copy.setSaveAsActivity(false);
            }
            copies.add(copy);
            copied.add(em.Id);
        }
        prepared += copies.size();
        if (copies.isEmpty() || Test.isRunningTest()) {
            return;
        }
        List<Messaging.SendEmailResult> results = Messaging.sendEmail(copies, false);
        for (Integer i = 0; i < results.size(); i++) {
            if (!results[i].isSuccess()) {
                String why = results[i].getErrors().isEmpty() ? 'unknown error' : results[i].getErrors()[0].getMessage();
                logError('e-mail ' + copied[i] + ': ' + why);
            }
        }
    }

    private static void addFile(Map<Id, List<Id>> files, Map<Id, Integer> bytes, Id emailId, Id fileId, Integer size) {
        if (fileId == null) {
            return;
        }
        if (!files.containsKey(emailId)) {
            files.put(emailId, new List<Id>());
            bytes.put(emailId, 0);
        }
        files.get(emailId).add(fileId);
        bytes.put(emailId, bytes.get(emailId) + (size == null ? 0 : size));
    }

    /** The e-mail as it went, with one grey line on top: whose copy this is and who the e-mail went to. */
    @TestVisible
    private static String bodyWithNote(EmailMessage em, Basic__c claim, Boolean filesLeftOut) {
        String clientName = ((claim.First_Name__c == null ? '' : claim.First_Name__c) + ' ' + (claim.Last_Name__c == null ? '' : claim.Last_Name__c)).trim();
        String line = (String.isBlank(claim.Friend_First_Name__c) ? 'This' : claim.Friend_First_Name__c.trim().escapeHtml4() + ', this')
            + ' is a copy of the email we sent to ' + (clientName == '' ? 'our client' : clientName.escapeHtml4()) + '.'
            + (filesLeftOut ? ' The attachments were too big for this copy.' : '');
        String note = '<p style="font-family:Arial,Helvetica,sans-serif;font-size:13px;color:#666666;border-bottom:1px solid #d9d9d9;padding-bottom:10px;margin-bottom:16px;">'
            + line + '</p>';
        String body = String.isNotBlank(em.HtmlBody)
            ? em.HtmlBody
            : '<div style="font-family:Arial,Helvetica,sans-serif;font-size:14px;">'
                + (em.TextBody == null ? '' : em.TextBody.escapeHtml4().replace('\r\n', '\n').replace('\n', '<br/>')) + '</div>';
        Matcher bodyTag = Pattern.compile('(?i)<body[^>]*>').matcher(body);
        if (bodyTag.find()) {
            return body.substring(0, bodyTag.end()) + note + body.substring(bodyTag.end());
        }
        return note + body;
    }

    private static void logError(String why) {
        try {
            insert new Application_Form_Error__c(
                Error_Body__c = ('Helper copy of a claim e-mail not sent: ' + why).left(32000),
                Error_Date__c = Date.today()
            );
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'XpClaimHelperCopy: ' + why + ' / ' + e.getMessage());
        }
    }
}