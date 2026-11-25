/**
 * "Email corrected pages" on the Big Envelope & DWP card of the Claim (Fernando, 20 Nov 2026).
 *
 * A sensitive detail of the Short Form was wrong (name, date of birth, NINO...) and the Signing Pack has already gone
 * to the client, or is on its way. We do not post a second pack: the client gets the corrected pages by e-mail,
 * prints them, signs them and posts them back in the stamped addressed envelope of the pack they have.
 *
 * Never automatic: a correction is often made in two or three saves (the date of birth, then the NINO), and the
 * client must get the corrected pages once. The validation agent presses the button when the claim is right. The
 * card shows when it was last sent.
 *
 * Nothing is sent blind (Fernando, 20 Nov 2026, evening): the card opens the e-mail first, with the subject and the
 * message ready to edit and the attached pages to open. The message starts as the template's text (BP_Corrected_Pages
 * and its AU / CA twins) with the claim's details merged in; what the agent leaves on the screen is what goes out, in
 * the template's own layout and with its footer.
 *
 * The pages are the newest versions on the claim: the letter of authority, the two declarations and the yellow
 * requirements page. The helper is in CC, as on every Claims e-mail.
 */
public with sharing class XpCorrectedPagesEmail {

    public static final String TEMPLATE = 'BP_Corrected_Pages';
    public static final String TEMPLATE_AU = 'BP_Corrected_Pages_AU';
    public static final String TEMPLATE_CA = 'BP_Corrected_Pages_CA';
    // The end of the subject of the three templates: one of the two ways an e-mail already sent is found
    public static final String SUBJECT_MARK = 'Corrected pages to sign';
    // ... the other one, for a subject the agent changed: a mark on the footer of every e-mail this class sends
    @TestVisible
    private static final String BODY_MARK = 'data-xp="corrected-pages"';
    private static final String FOOTER_OPEN = '<div class="footer"';
    private static final String ORG_WIDE_EMAIL = 'clients@xtrapension.com';

    // What goes attached, in this order: a word of the file's title and what the page is called on the card
    private static final String YELLOW = '_Yellow';
    private static final List<String> PAGE_WORDS = new List<String>{ 'DWP_Authority', 'IPCBR1_Wet_Signature', 'IPC1394_Wet_Signature', '_Yellow' };
    private static final Map<String, String> PAGE_NAMES = new Map<String, String>{
        'DWP_Authority' => 'Letter of authority',
        'IPCBR1_Wet_Signature' => 'Declaration (IPCBR1)',
        'IPC1394_Wet_Signature' => 'Declaration (IPC1394)',
        '_Yellow' => 'Yellow requirements page'
    };
    // While the pack is the client's to sign: from the Short Form to the DocuSign
    private static final Set<String> STATUSES = new Set<String>{
        'Form In Progress', 'Validation Call', 'Form completed', 'Pending Client', 'Fix', 'Agent Check', 'QC Approved'
    };

    // E-mails built in this transaction (tests cannot see sendEmail, which they skip)
    @TestVisible
    private static Integer prepared = 0;
    // The last e-mail built, for the tests to read
    @TestVisible
    private static Messaging.SingleEmailMessage lastBuilt;

    /** One attached page: what it is, the file's own name and the document to open it. */
    public class PageFile {
        @AuraEnabled public String name;
        @AuraEnabled public String title;
        @AuraEnabled public Id documentId;
        public Id versionId;
    }

    public class Preview {
        @AuraEnabled public String toAddress;
        @AuraEnabled public String ccAddress;
        @AuraEnabled public List<String> pages = new List<String>();
        @AuraEnabled public List<PageFile> files = new List<PageFile>();
        // The e-mail as it would go, ready to edit: the template's subject and message with the claim merged in
        @AuraEnabled public String subject;
        @AuraEnabled public String body;
        // "20 Nov 2026 at 15:40 by Becky McAllister", or null when it was never sent
        @AuraEnabled public String lastSent;
        // Why it cannot be sent (null = it can)
        @AuraEnabled public String blocker;
        // Said before sending; does not stop it
        @AuraEnabled public String note;
        // The template merged for this claim: its head and its footer wrap the message that is sent
        public String templateHtml;
    }

    @AuraEnabled
    public static Preview preview(Id claimId) {
        Basic__c claim = load(claimId);
        Preview p = new Preview();
        p.toAddress = clean(claim.Email__c);
        p.ccAddress = helperCc(claim);
        Map<String, PageFile> newest = newestPages(claimId);
        for (String word : PAGE_WORDS) {
            if (newest.containsKey(word)) {
                p.pages.add(PAGE_NAMES.get(word));
                p.files.add(newest.get(word));
            }
        }
        for (EmailMessage sent : [
            SELECT MessageDate, CreatedBy.Name, Subject, HtmlBody FROM EmailMessage
            WHERE RelatedToId = :claimId ORDER BY MessageDate DESC LIMIT 40
        ]) {
            if ((sent.Subject != null && sent.Subject.endsWith(SUBJECT_MARK)) || (sent.HtmlBody != null && sent.HtmlBody.contains(BODY_MARK))) {
                p.lastSent = sent.MessageDate.format('d MMM yyyy \'at\' HH:mm') + ' by ' + sent.CreatedBy.Name;
                break;
            }
        }
        if (!STATUSES.contains(claim.Status__c)) {
            p.blocker = 'The claim is in "' + claim.Status__c + '": the Signing Pack is no longer waiting for the client.';
        } else if (p.toAddress == null) {
            p.blocker = 'The claim has no e-mail address for the client.';
        } else if (newest.size() < PAGE_WORDS.size()) {
            p.blocker = 'The claim does not have the pages of the Signing Pack yet (the Short Form has not been sent).';
        } else if (claim.FTP_Claim_Created_Send_Date__c == null) {
            p.note = 'The Signing Pack has not gone to the printer yet: the envelope will already carry the corrected pages.';
        } else if (claim.Big_Envelop_Posted_Date__c == null) {
            p.note = 'The printer has not said the envelope was posted yet. If it has not left, it may still carry the corrected pages.';
        }
        if (p.blocker == null) {
            try {
                String templateName = templateFor(claim.CurrencyIsoCode);
                List<EmailTemplate> template = [SELECT Id FROM EmailTemplate WHERE DeveloperName = :templateName LIMIT 1];
                if (template.isEmpty()) {
                    p.blocker = 'The e-mail template ' + templateName + ' is missing.';
                } else {
                    Messaging.SingleEmailMessage merged = Messaging.renderStoredEmailTemplate(template[0].Id, null, claimId);
                    p.subject = merged.getSubject();
                    p.templateHtml = merged.getHtmlBody();
                    p.body = textOf(p.templateHtml);
                }
            } catch (Exception e) {
                p.blocker = 'The e-mail could not be prepared: ' + e.getMessage();
            }
        }
        return p;
    }

    /**
     * Sends the e-mail the agent saw (and may have edited) and returns who it went to. Throws what stopped it, for
     * the card to show.
     */
    @AuraEnabled
    public static String send(Id claimId, String subject, String body) {
        Preview p = preview(claimId);
        if (p.blocker != null) {
            throw new AuraHandledException(p.blocker);
        }
        if (String.isBlank(subject) || String.isBlank(body)) {
            AuraHandledException empty = new AuraHandledException('The e-mail needs a subject and a message.');
            empty.setMessage('The e-mail needs a subject and a message.');
            throw empty;
        }
        Id contactId = BP_PortalUtils.resolveEmailContactId(claimId, 'Corrected pages');
        if (contactId == null) {
            throw new AuraHandledException('The claim has no contact to write to.');
        }
        List<Id> attachments = new List<Id>();
        for (PageFile file : p.files) {
            attachments.add(file.versionId);
        }

        Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
        message.setTargetObjectId(contactId);
        message.setTreatTargetObjectAsRecipient(false);
        message.setToAddresses(new String[] { p.toAddress });
        if (p.ccAddress != null) {
            message.setCcAddresses(new String[] { p.ccAddress });
        }
        message.setSubject(subject.trim().abbreviate(250));
        message.setHtmlBody(htmlOf(body, p.templateHtml));
        message.setPlainTextBody(paragraphs(body) + footerText(p.templateHtml));
        message.setWhatId(claimId);
        message.setEntityAttachments(attachments);
        message.setUseSignature(false);
        message.setBccSender(false);
        message.setSaveAsActivity(true);
        for (OrgWideEmailAddress owa : [SELECT Id FROM OrgWideEmailAddress WHERE Address = :ORG_WIDE_EMAIL LIMIT 1]) {
            message.setOrgWideEmailAddressId(owa.Id);
        }
        prepared++;
        lastBuilt = message;
        if (!Test.isRunningTest()) {
            try {
                Messaging.sendEmail(new List<Messaging.SingleEmailMessage> { message });
            } catch (Exception e) {
                throw new AuraHandledException('The e-mail was not sent: ' + e.getMessage());
            }
        }
        return p.toAddress + (p.ccAddress != null ? ' (cc ' + p.ccAddress + ')' : '');
    }

    // ------------------------------------------------------------------ the message as text, and back

    /**
     * The template's message as plain text for the agent to edit: one paragraph per block, a blank line between
     * paragraphs, without the footer (which is always the template's).
     */
    @TestVisible
    private static String textOf(String html) {
        if (String.isBlank(html)) {
            return '';
        }
        String top = html;
        Integer foot = top.indexOf(FOOTER_OPEN);
        if (foot >= 0) {
            top = top.substring(0, foot);
        }
        Integer head = top.indexOf('</head>');
        if (head >= 0) {
            top = top.substring(head + 7);
        }
        // The line breaks between the template's blocks are layout, not text
        top = top.replaceAll('>\\s+<', '><');
        top = top.replaceAll('(?is)<div class="item-body">(.*?)</div>', '$1\n\n');
        top = top.replaceAll('(?is)<div>(.*?)</div>', '$1\n');
        top = top.replaceAll('(?i)<br\\s*/?>', '\n');
        top = top.replaceAll('<[^>]+>', '').unescapeHtml4();
        return paragraphs(top);
    }

    /** Lines trimmed, one blank line at most between paragraphs, none at the ends. */
    private static String paragraphs(String text) {
        List<String> lines = new List<String>();
        for (String line : text.replace('\r\n', '\n').replace('\r', '\n').split('\n')) {
            lines.add(line.trim());
        }
        return String.join(lines, '\n').replaceAll('\n{3,}', '\n\n').trim();
    }

    /**
     * The message on the screen in the template's layout: its head (the styles), one block per paragraph, its footer.
     * The text is escaped: whatever is typed goes out as text, never as HTML.
     */
    @TestVisible
    private static String htmlOf(String body, String templateHtml) {
        String template = templateHtml == null ? '' : templateHtml;
        Integer headEnd = template.indexOf('</head>');
        String html = headEnd >= 0 ? template.substring(0, headEnd + 7) : '<html>';
        for (String paragraph : paragraphs(body).split('\n\n')) {
            if (String.isNotBlank(paragraph)) {
                html += '\n  <div class="item-body">' + paragraph.escapeHtml4().replace('\n', '<br/>') + '</div>';
            }
        }
        return html + '\n  ' + footerOf(template) + '\n</html>';
    }

    /** The template's footer, carrying the mark that tells an e-mail of this class from any other. */
    private static String footerOf(String template) {
        Integer foot = template.indexOf(FOOTER_OPEN);
        if (foot < 0) {
            return '<div ' + BODY_MARK + '></div>';
        }
        String footer = template.substring(foot);
        Integer htmlEnd = footer.lastIndexOf('</html>');
        if (htmlEnd >= 0) {
            footer = footer.substring(0, htmlEnd);
        }
        return (FOOTER_OPEN + ' ' + BODY_MARK + footer.substring(FOOTER_OPEN.length())).trim();
    }

    private static String footerText(String template) {
        if (template == null || template.indexOf(FOOTER_OPEN) < 0) {
            return '';
        }
        String footer = template.substring(template.indexOf(FOOTER_OPEN)).replaceAll('(?i)</div>', '\n').replaceAll('<[^>]+>', '').unescapeHtml4();
        return '\n\n' + paragraphs(footer);
    }

    // ------------------------------------------------------------------ the claim and its pages

    private static Basic__c load(Id claimId) {
        return [
            SELECT Id, Name, Status__c, Email__c, Friend_Email__c, CurrencyIsoCode,
                   FTP_Claim_Created_Send_Date__c, Big_Envelop_Posted_Date__c
            FROM Basic__c WHERE Id = :claimId
        ];
    }

    /** The newest version of each page of PAGE_WORDS that the claim has. */
    private static Map<String, PageFile> newestPages(Id claimId) {
        Map<String, PageFile> newest = new Map<String, PageFile>();
        Map<String, Datetime> builtAt = new Map<String, Datetime>();
        for (ContentDocumentLink link : [
            SELECT ContentDocumentId, ContentDocument.Title, ContentDocument.LatestPublishedVersionId, ContentDocument.LatestPublishedVersion.CreatedDate
            FROM ContentDocumentLink WHERE LinkedEntityId = :claimId
        ]) {
            String title = link.ContentDocument.Title;
            for (String word : PAGE_WORDS) {
                // Audit of 22/11/2026 (D2): the Yellow page is the document whose title ENDS in "_Yellow", as the Stage 1
                // ZIP and BP_ClientSummaryPdfService pick it. With "_Yellow" anywhere in the title, the ZIP and the DD
                // mandate of a Mr Yellowlees ("<first>_Yellowlees_<C number>_...") passed for it, and the newest of the
                // three went to the client as the "Yellow requirements page".
                Boolean isThisPage = title != null && (word == YELLOW ? title.endsWith(word) : title.contains(word));
                if (!isThisPage) {
                    continue;
                }
                Datetime built = link.ContentDocument.LatestPublishedVersion.CreatedDate;
                if (!builtAt.containsKey(word) || built > builtAt.get(word)) {
                    builtAt.put(word, built);
                    PageFile file = new PageFile();
                    file.name = PAGE_NAMES.get(word);
                    file.title = title;
                    file.documentId = link.ContentDocumentId;
                    file.versionId = link.ContentDocument.LatestPublishedVersionId;
                    newest.put(word, file);
                }
            }
        }
        return newest;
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
    private static String helperCc(Basic__c claim) {
        String cc = clean(claim.Friend_Email__c);
        return cc != null && !cc.equalsIgnoreCase(clean(claim.Email__c)) ? cc : null;
    }

    private static String clean(String value) {
        return String.isBlank(value) ? null : value.trim();
    }
}