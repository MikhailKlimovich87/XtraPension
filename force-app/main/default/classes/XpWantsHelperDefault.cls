/**
 * "Wants a helper?" left blank on the sale counts as No. Call with Sean Byrne, 25/11/2026: "if it's not asked or it's not
 * answered or whatever, just default that it doesn't want one". Fernando: "if nothing is filled on the sale, I can just
 * select automatically doesn't want one".
 *
 * The sale is the claim leaving Form In Progress (the Short Form sends it to Validation Call or Pending Client). On a save
 * that moves the status, or when a claim is created past Form In Progress, a blank answer becomes No when no helper
 * detail was given either. A claim with any helper detail keeps the blank (the validation agent answers it on the long
 * form), and an answer already given is never changed. The field is not printed on the pack (BP_ClaimPackGuard), so
 * nothing is rebuilt. With No, Missing Info stops listing the helper (BP_MissingInfo.helper) and the long form opens
 * on "Doesn't want a helper". Claims saved before this: scripts/claims-fee-helper-sf-deploy.ts --backfill.
 */
public without sharing class XpWantsHelperDefault {
    @TestVisible static final String BEFORE_SALE = 'Form In Progress';

    // BasicTrigger, before insert (oldMap null) and before update
    public static void apply(List<Basic__c> claims, Map<Id, Basic__c> oldMap) {
        for (Basic__c b : claims) {
            Basic__c old = oldMap == null ? null : oldMap.get(b.Id);
            Boolean statusMoved = old == null || old.Status__c != b.Status__c;
            if (statusMoved && needsDefault(b)) {
                b.Wants_Helper__c = 'No';
            }
        }
    }

    public static Boolean needsDefault(Basic__c b) {
        return String.isBlank(b.Wants_Helper__c)
            && String.isNotBlank(b.Status__c) && b.Status__c != BEFORE_SALE
            && String.isBlank(b.Friend_First_Name__c) && String.isBlank(b.Friend_Last_Name__c)
            && String.isBlank(b.Friend_Phone__c) && String.isBlank(b.Friend_Email__c)
            && String.isBlank(b.Relationship__c);
    }
}