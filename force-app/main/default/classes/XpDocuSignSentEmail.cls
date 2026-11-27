/**
 * "Please Check & Sign" (Fernando, 18 and 20 Nov 2026): when the Claims DocuSign goes out, the client gets one e-mail
 * of ours next to DocuSign's own, saying what the two documents are and what to do. The helper is in CC, as on every
 * Claims e-mail: the helper's welcome says "we will copy you on email regarding the electronic signing", and DocuSign's
 * own e-mail goes to the signer only. Called from BP_DocuSignController.sendEnvelopeMethod after the envelope is sent,
 * once per send. With the account in someone else's name the client still gets it (for the Summary); the account
 * holder only gets DocuSign's e-mail for the Mandate.
 */
public with sharing class XpDocuSignSentEmail {

    public static final String TEMPLATE = 'BP_DocuSign_Sent';
    private static final String ORG_WIDE_EMAIL = 'clients@xtrapension.com';

    // Who the client calls about the documents (John, QC call of 26/11/2026): Fiona, the final check before the
    // documents go out, for Ireland, Canada and the rest; Becky for Australia (time zone). The template has
    // [[CONTACT_NAME]] and [[CONTACT_PHONE]] where they go, and the e-mail is signed by that person.
    @TestVisible
    private static final Map<String, List<String>> CONTACT_BY_COUNTRY = new Map<String, List<String>> {
        'australia' => new List<String> { 'Becky', '+353 (0)91 682 028' }
    };
    @TestVisible
    private static final List<String> DEFAULT_CONTACT = new List<String> { 'Fiona', '+353 (0)91 342 579' };

    /** { name, phone } of the person the client calls, by the country the client lives in. */
    @TestVisible
    private static List<String> contactFor(String country) {
        String key = country == null ? '' : country.trim().toLowerCase();
        return CONTACT_BY_COUNTRY.containsKey(key) ? CONTACT_BY_COUNTRY.get(key) : DEFAULT_CONTACT;
    }

    @TestVisible
    private static String withContact(String text, List<String> contact) {
        return text == null ? null : text.replace('[[CONTACT_NAME]]', contact[0]).replace('[[CONTACT_PHONE]]', contact[1]);
    }

    // E-mails built in this transaction (tests cannot see sendEmail, which they skip).
    @TestVisible
    private static Integer prepared = 0;

    /** Sends the e-mail; a failure is logged and never fails the send for signature (the envelope is already out). */
    public static void send(Id claimId) {
        try {
            Basic__c claim = [SELECT Id, Email__c, Friend_Email__c, Current_Address_Abroad_Country_Name__c FROM Basic__c WHERE Id = :claimId];
            if (String.isBlank(claim.Email__c)) {
                logError(claimId, 'the claim has no e-mail');
                return;
            }
            List<EmailTemplate> template = [SELECT Id FROM EmailTemplate WHERE DeveloperName = :TEMPLATE LIMIT 1];
            if (template.isEmpty()) {
                logError(claimId, 'template ' + TEMPLATE + ' not found');
                return;
            }
            Id contactId = BP_PortalUtils.resolveEmailContactId(claimId, 'DocuSign sent');
            if (contactId == null) {
                return;
            }

            Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
            message.setTargetObjectId(contactId);
            message.setTreatTargetObjectAsRecipient(false);
            message.setToAddresses(new String[] { claim.Email__c.trim() });
            String cc = helperCc(claim);
            if (cc != null) {
                message.setCcAddresses(new String[] { cc });
            }
            // The template is rendered here so the contact person can go in by country
            Messaging.SingleEmailMessage rendered = Messaging.renderStoredEmailTemplate(template[0].Id, contactId, claimId);
            List<String> contact = contactFor(claim.Current_Address_Abroad_Country_Name__c);
            message.setSubject(withContact(rendered.getSubject(), contact));
            message.setHtmlBody(withContact(rendered.getHtmlBody(), contact));
            if (rendered.getPlainTextBody() != null) {
                message.setPlainTextBody(withContact(rendered.getPlainTextBody(), contact));
            }
            message.setWhatId(claimId);
            message.setUseSignature(false);
            message.setBccSender(false);
            message.setSaveAsActivity(true);
            for (OrgWideEmailAddress owa : [SELECT Id FROM OrgWideEmailAddress WHERE Address = :ORG_WIDE_EMAIL LIMIT 1]) {
                message.setOrgWideEmailAddressId(owa.Id);
            }
            prepared++;
            if (!Test.isRunningTest()) {
                Messaging.sendEmail(new List<Messaging.SingleEmailMessage> { message });
            }
        } catch (Exception e) {
            logError(claimId, e.getMessage());
        }
    }

    /** The helper's e-mail for the CC: empty, or the same as the client's, stays out. */
    @TestVisible
    private static String helperCc(Basic__c claim) {
        String cc = claim.Friend_Email__c == null ? '' : claim.Friend_Email__c.trim();
        String to = claim.Email__c == null ? '' : claim.Email__c.trim();
        return cc != '' && !cc.equalsIgnoreCase(to) ? cc : null;
    }

    private static void logError(Id claimId, String why) {
        try {
            insert new Application_Form_Error__c(
                Error_Body__c = ('DocuSign sent e-mail not sent for claim ' + claimId + ': ' + why).left(32000),
                Error_Date__c = Date.today()
            );
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'XpDocuSignSentEmail: ' + why + ' / ' + e.getMessage());
        }
    }
}