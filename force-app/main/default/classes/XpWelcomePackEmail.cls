/**
 * "Your welcome pack is in the post" (John and Megan on the 6 Nov 2026 call): when the printer's BIG ENV POSTED
 * e-mail marks the Stage 1 pack as posted, the client gets one e-mail saying what is in the pack and what to do
 * with it. The helper is always in CC (Fernando, 4 Nov 2026). Called from XtraPensionEmailServiceHandler; a second
 * BIG ENV POSTED for the same claim (a re-post) does not send it again.
 *
 * Since 25 Nov 2026 (Fernando's e-mail "Signing Pack Email - Pack Attached", John: "Good"): the pages of the pack go
 * attached as a backup, and the template says so in three lines (class "pack-attached"). The client still waits for
 * the envelope, which has the stamped addressed envelope: no address to post to is given (John: it would only
 * confuse them). Without every page, the e-mail goes as it went before, without those three lines, and the gap is
 * logged in Application_Form_Error__c.
 */
public with sharing class XpWelcomePackEmail {

    public static final String TEMPLATE = 'BP_Welcome_Pack_Posted';
    // Australian claims get the Sydney office in the footer, like the devs' BP_AU_Claim (CurrencyIsoCode AUD).
    public static final String TEMPLATE_AU = 'BP_Welcome_Pack_Posted_AU';
    // Canadian claims (CurrencyIsoCode CAD): the toll-free number, and no Garda in the list of who can stamp a copy.
    public static final String TEMPLATE_CA = 'BP_Welcome_Pack_Posted_CA';
    private static final String ORG_WIDE_EMAIL = 'clients@xtrapension.com';

    // The pages attached, in the order the e-mail lists them: a) yellow page, b) letter of authority, c) the two
    // declarations, d) pink page. Picked as the Stage 1 ZIP picks them (BP_PortalUtils.generateZipArchiveAfterCreatedClaim):
    // the yellow / pink page is the document whose title ENDS in "_Yellow" / "_Pink" (a Mr Yellowlees or a Mrs Spinks
    // has the word in every title), the others the document whose title has the word. The newest version of each.
    @TestVisible
    private static final List<String> PACK_PAGES = new List<String>{ '_Yellow', 'DWP_Authority', 'IPCBR1_Wet_Signature', 'IPC1394_Wet_Signature', '_Pink' };
    private static final Set<String> TITLE_ENDS = new Set<String>{ '_Yellow', '_Pink' };
    // The template's lines about the attached pages
    private static final String ATTACHED_LINES = '(?s)\\s*<div class="pack-attached[^"]*">.*?</div>';

    // E-mails built in this transaction (tests cannot see sendEmail, which they skip).
    @TestVisible
    private static Integer prepared = 0;
    // The last e-mail built, for the tests to read
    @TestVisible
    private static Messaging.SingleEmailMessage lastBuilt;
    // Tests only: the send with the pages attached fails, as an attachment Salesforce refuses would
    @TestVisible
    private static Boolean attachedSendFails = false;

    private class SendException extends Exception {}

    /** True while the claim has no posted date yet: read before the handler writes today's date. */
    public static Boolean notPostedYet(Id claimId) {
        for (Basic__c b : [SELECT Big_Envelop_Posted_Date__c FROM Basic__c WHERE Id = :claimId]) {
            return b.Big_Envelop_Posted_Date__c == null;
        }
        return false;
    }

    /** Sends the e-mail; a failure is logged and never fails the printer's e-mail (the posting is already saved). */
    public static void send(Id claimId) {
        try {
            Basic__c claim = [SELECT Id, Email__c, Friend_Email__c, CurrencyIsoCode FROM Basic__c WHERE Id = :claimId];
            if (String.isBlank(claim.Email__c)) {
                logError(claimId, 'the claim has no e-mail');
                return;
            }
            String templateName = templateFor(claim.CurrencyIsoCode);
            List<EmailTemplate> template = [SELECT Id FROM EmailTemplate WHERE DeveloperName = :templateName LIMIT 1];
            if (template.isEmpty()) {
                logError(claimId, 'template ' + templateName + ' not found');
                return;
            }
            Id contactId = BP_PortalUtils.resolveEmailContactId(claimId, 'Welcome pack posted');
            if (contactId == null) {
                return;
            }

            Map<String, Id> pages = packPages(claimId);
            List<String> missing = new List<String>();
            List<Id> attachments = new List<Id>();
            for (String word : PACK_PAGES) {
                if (pages.containsKey(word)) {
                    attachments.add(pages.get(word));
                } else {
                    missing.add(word);
                }
            }
            if (missing.isEmpty()) {
                try {
                    deliver(build(claim, contactId, template[0].Id, attachments));
                    return;
                } catch (Exception e) {
                    log('Welcome pack e-mail for claim ' + claimId + ': the pages could not go attached (' + e.getMessage() + '), sent without them');
                }
            } else {
                // The Stage 1 ZIP is never built without these pages, so this should not happen
                log('Welcome pack e-mail for claim ' + claimId + ' sent without the pages attached, missing: ' + String.join(missing, ', '));
            }
            deliver(build(claim, contactId, template[0].Id, null));
        } catch (Exception e) {
            logError(claimId, e.getMessage());
        }
    }

    /**
     * The e-mail with the pages attached (the template as it is), or, with no pages, the template merged for the
     * claim without its lines about the attached pages.
     */
    private static Messaging.SingleEmailMessage build(Basic__c claim, Id contactId, Id templateId, List<Id> attachments) {
        Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
        message.setTargetObjectId(contactId);
        message.setTreatTargetObjectAsRecipient(false);
        message.setToAddresses(new String[] { claim.Email__c });
        String cc = helperCc(claim);
        if (cc != null) {
            message.setCcAddresses(new String[] { cc });
        }
        if (attachments != null) {
            message.setTemplateId(templateId);
            message.setEntityAttachments(attachments);
        } else {
            Messaging.SingleEmailMessage merged = Messaging.renderStoredEmailTemplate(templateId, null, claim.Id);
            message.setSubject(merged.getSubject());
            message.setHtmlBody(withoutAttachedLines(merged.getHtmlBody()));
        }
        message.setWhatId(claim.Id);
        message.setUseSignature(false);
        message.setBccSender(false);
        message.setSaveAsActivity(true);
        for (OrgWideEmailAddress owa : [SELECT Id FROM OrgWideEmailAddress WHERE Address = :ORG_WIDE_EMAIL LIMIT 1]) {
            message.setOrgWideEmailAddressId(owa.Id);
        }
        return message;
    }

    private static void deliver(Messaging.SingleEmailMessage message) {
        prepared++;
        lastBuilt = message;
        if (attachedSendFails && message.getEntityAttachments() != null && !message.getEntityAttachments().isEmpty()) {
            throw new SendException('attachment refused (test)');
        }
        if (!Test.isRunningTest()) {
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage> { message });
        }
    }

    @TestVisible
    private static String withoutAttachedLines(String html) {
        return html == null ? null : html.replaceAll(ATTACHED_LINES, '');
    }

    /** The newest version of each page of PACK_PAGES that the claim has, by its word. */
    @TestVisible
    private static Map<String, Id> packPages(Id claimId) {
        Map<String, Id> versionOf = new Map<String, Id>();
        Map<String, Datetime> builtAt = new Map<String, Datetime>();
        for (ContentDocumentLink link : [
            SELECT ContentDocument.Title, ContentDocument.LatestPublishedVersionId, ContentDocument.LatestPublishedVersion.CreatedDate
            FROM ContentDocumentLink WHERE LinkedEntityId = :claimId
        ]) {
            String title = link.ContentDocument.Title;
            if (title == null) {
                continue;
            }
            Datetime built = link.ContentDocument.LatestPublishedVersion.CreatedDate;
            for (String word : PACK_PAGES) {
                Boolean isThisPage = TITLE_ENDS.contains(word) ? title.endsWith(word) : title.contains(word);
                if (isThisPage && (!builtAt.containsKey(word) || built > builtAt.get(word))) {
                    builtAt.put(word, built);
                    versionOf.put(word, link.ContentDocument.LatestPublishedVersionId);
                }
            }
        }
        return versionOf;
    }

    /** The Australian template for AUD claims, the Canadian one for CAD, the Irish one for every other. */
    @TestVisible
    private static String templateFor(String currencyCode) {
        if (currencyCode == 'AUD') {
            return TEMPLATE_AU;
        }
        return currencyCode == 'CAD' ? TEMPLATE_CA : TEMPLATE;
    }

    /** The helper's e-mail for the CC: empty, or the same as the client's, stays out. */
    @TestVisible
    private static String helperCc(Basic__c claim) {
        String cc = claim.Friend_Email__c == null ? '' : claim.Friend_Email__c.trim();
        String to = claim.Email__c == null ? '' : claim.Email__c.trim();
        return cc != '' && !cc.equalsIgnoreCase(to) ? cc : null;
    }

    private static void logError(Id claimId, String why) {
        log('Welcome pack e-mail not sent for claim ' + claimId + ': ' + why);
    }

    private static void log(String body) {
        insert new Application_Form_Error__c(
            Error_Body__c = body.left(32000),
            Error_Date__c = Date.today()
        );
    }
}