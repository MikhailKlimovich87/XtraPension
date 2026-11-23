/**
 * Refund e-mail for Claims (Fernando, 20/11/2026). A refund made in Stripe reaches StripeWebhookHandler as
 * charge.refunded, which only looked for the payment in Payment__c (Sales) and Reapply_Payment__c, so a Claims deposit
 * (Basic_Payment__c, same Stripe account) was refunded with no e-mail and nothing marked in Salesforce.
 * The handler now calls this when it finds no Sales payment. Same behaviour as Sales:
 *  - the client gets the refund e-mail (helper in CC, Fernando 4/11/2026), from clients@, logged on the claim;
 *  - full refund: the payment goes to Refund and, for the deposit, the claim to Deposit Refund;
 *  - partial refund: the e-mail only.
 * Runs as the Stripe site's guest user, so without sharing (like GoCardlessWebhookProcessor).
 * A failure to send is logged in Application_Form_Error__c and never stops the statuses.
 */
public without sharing class XpClaimRefund {

    public static final String TEMPLATE = 'BP_Claim_Refund_Info';
    public static final String TEMPLATE_AU = 'BP_Claim_Refund_Info_AU';
    public static final String TEMPLATE_CA = 'BP_Claim_Refund_Info_CA';
    public static final String DEPOSIT_PRODUCT = 'Claim - Deposit';
    public static final String RESULT_DONE = 'Claim refund';
    public static final String RESULT_PARTIAL = 'Partial refund';
    public static final String RESULT_REPEAT = 'Claim refund already recorded';
    private static final String ORG_WIDE_EMAIL = 'clients@xtrapension.com';

    // E-mails built in this transaction (tests cannot see sendEmail, which they skip).
    @TestVisible
    private static Integer prepared = 0;

    /**
     * Null when the refunded charge is not a Claims payment (the handler then answers as before).
     * Looks the payment up by PaymentIntent, then by charge id.
     */
    public static String handle(String paymentIntentId, String chargeId, String refundMethod, Integer captured, Integer refunded) {
        Basic_Payment__c payment = findPayment(paymentIntentId, chargeId);
        if (payment == null) {
            return null;
        }
        if (payment.Status__c == 'Refund') {
            // Stripe sent the event again, or a second refund on a charge already refunded in full
            return RESULT_REPEAT;
        }
        sendEmail(payment.Basic__c);

        Boolean partial = captured != null && refunded != null && refunded < captured;
        if (partial) {
            return RESULT_PARTIAL;
        }
        List<SObject> updates = new List<SObject>{ new Basic_Payment__c(Id = payment.Id, Status__c = 'Refund') };
        if (payment.Basic__c != null && payment.Product__r?.Name == DEPOSIT_PRODUCT) {
            updates.add(new Basic__c(Id = payment.Basic__c, Status__c = 'Deposit Refund'));
        }
        for (Database.SaveResult r : Database.update(updates, false)) {
            if (!r.isSuccess()) {
                logError(payment.Basic__c, 'refund recorded only in part (' + r.getId() + '): ' + r.getErrors()[0].getMessage());
            }
        }
        return RESULT_DONE;
    }

    private static Basic_Payment__c findPayment(String paymentIntentId, String chargeId) {
        if (String.isNotBlank(paymentIntentId)) {
            for (Basic_Payment__c p : [
                SELECT Id, Status__c, Basic__c, Product__r.Name FROM Basic_Payment__c
                WHERE Payment_Intent__c = :paymentIntentId ORDER BY CreatedDate DESC LIMIT 1
            ]) {
                return p;
            }
        }
        if (String.isNotBlank(chargeId)) {
            for (Basic_Payment__c p : [
                SELECT Id, Status__c, Basic__c, Product__r.Name FROM Basic_Payment__c
                WHERE Source__c = :chargeId ORDER BY CreatedDate DESC LIMIT 1
            ]) {
                return p;
            }
        }
        return null;
    }

    private static void sendEmail(Id claimId) {
        try {
            if (claimId == null) {
                logError(null, 'the payment has no claim');
                return;
            }
            Basic__c claim = [SELECT Id, Name, Contact__c, Email__c, Friend_Email__c, CurrencyIsoCode FROM Basic__c WHERE Id = :claimId];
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
            Id contactId = contactFor(claim);
            if (contactId == null) {
                logError(claimId, 'the claim has no Contact and no Contact matches its e-mail address');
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

    // Same rule as BP_PortalUtils.resolveEmailContactId, here without sharing because the guest user runs it.
    private static Id contactFor(Basic__c claim) {
        if (claim.Contact__c != null) {
            return claim.Contact__c;
        }
        for (Contact c : [SELECT Id FROM Contact WHERE Email = :claim.Email__c.trim() ORDER BY CreatedDate DESC LIMIT 1]) {
            return c.Id;
        }
        return null;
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
        insert new Application_Form_Error__c(
            Error_Body__c = ('Claim refund: ' + (claimId == null ? '' : 'claim ' + claimId + ': ') + why).left(32000),
            Error_Date__c = Date.today()
        );
    }
}