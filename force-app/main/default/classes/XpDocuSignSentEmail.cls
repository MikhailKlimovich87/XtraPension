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

    // E-mails built in this transaction (tests cannot see sendEmail, which they skip).
    @TestVisible
    private static Integer prepared = 0;

    /** Sends the e-mail; a failure is logged and never fails the send for signature (the envelope is already out). */
    public static void send(Id claimId) {
        try {
            Basic__c claim = [SELECT Id, Email__c, Friend_Email__c FROM Basic__c WHERE Id = :claimId];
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
            message.setTemplateId(template[0].Id);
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