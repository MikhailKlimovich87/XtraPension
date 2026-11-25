/**
 * Builds a Claim's documents as a user who may change its files (10/11/2026).
 *
 * The devs' generators (BP_GeneratePdfFileController, BP_ClientSummaryPdfService, BP_PortalUtils) run "with sharing", and
 * the claim's files belong to XtraPension Admin, linked to the claim as Viewer. A Senior Agent can then create a new file
 * but not add a version to an existing one (INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY, probed in the org 10/11/2026),
 * so a regeneration or a Send to Validation started by an agent failed silently on any claim that already had documents.
 *
 * request(): a user with Modify All Data (the portal's XtraPension Admin, the admins) queues the job right away, as before;
 * anyone else publishes Claim_Docs_Request__e, whose trigger runs as XtraPension Admin (PlatformEventSubscriberConfig
 * ClaimDocsRequestConfig) and queues the same job there.
 */
public without sharing class XpClaimDocs {

    public static final String PACK = 'pack';             // BP_GeneratePdfFileControllerQueueable: full forms, Summary, DD, Stage 1
    public static final String REGENERATE = 'regenerate'; // BP_RegeneratePackQueueable: the whole pack again after a data change
    public static final String STAGE1 = 'stage1';         // BP_RegeneratePackQueueable: only the Stage 1 documents (XpStage1Pack)
    public static final String MANDATE = 'mandate';       // BP_DirectDebitManadatePdfService.RedoJob: the DD mandate alone (Redo a Form, 24/11/2026)
    // Added to REGENERATE or STAGE1 (18/11/2026): a detail the Stage 1 pack prints changed / the pack already sent to
    // the printing house can still be replaced there
    public static final String FLAG_STAGE1 = ':s';
    public static final String FLAG_REPLACE = ':r';

    @TestVisible
    private static Boolean forceEvent = false;

    public static Boolean request(Id claimId, String job) {
        if (claimId == null) {
            return false;
        }
        job = XpStage1Pack.withStage1(claimId, job);
        if (!forceEvent && canChangeAnyFile()) {
            return enqueue(claimId, job);
        }
        return requestByEvent(claimId, job);
    }

    // Always through the event: for a caller that must not take a queueable slot (a change saved inside a job)
    public static Boolean requestByEvent(Id claimId, String job) {
        if (claimId == null) {
            return false;
        }
        Database.SaveResult res = EventBus.publish(new Claim_Docs_Request__e(Claim_Id__c = claimId, Job__c = job));
        if (!res.isSuccess()) {
            System.debug(LoggingLevel.ERROR, 'Claim_Docs_Request__e not published for ' + claimId + ': ' + res.getErrors());
        }
        return res.isSuccess();
    }

    // Claim_Docs_Request__e trigger (runs as XtraPension Admin): one job per claim and kind
    public static void handle(List<Claim_Docs_Request__e> events) {
        Set<String> done = new Set<String>();
        for (Claim_Docs_Request__e e : events) {
            if (String.isBlank(e.Claim_Id__c) || !done.add(e.Claim_Id__c + '|' + e.Job__c)) {
                continue;
            }
            enqueue(Id.valueOf(e.Claim_Id__c), e.Job__c);
        }
    }

    private static Boolean enqueue(Id claimId, String job) {
        if (Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) {
            return false;
        }
        List<String> parts = (job == null ? '' : job).split(':');
        String kind = parts[0];
        Boolean replaceSent = parts.contains('r');
        if (kind == PACK) {
            System.enqueueJob(new BP_GeneratePdfFileControllerQueueable(claimId));
        } else if (kind == MANDATE) {
            System.enqueueJob(new BP_DirectDebitManadatePdfService.RedoJob(claimId));
        } else if (kind == STAGE1) {
            System.enqueueJob(new BP_RegeneratePackQueueable(claimId).forStage1(replaceSent, true));
        } else if (parts.contains('s')) {
            System.enqueueJob(new BP_RegeneratePackQueueable(claimId).forStage1(replaceSent, false));
        } else {
            System.enqueueJob(new BP_RegeneratePackQueueable(claimId));
        }
        return true;
    }

    // For an action that would rather build the file right away and say how it went (Redo a Form > DD Mandate): true when
    // this user can, false when it has to go through requestByEvent
    public static Boolean canChangeFilesHere() {
        return !forceEvent && canChangeAnyFile();
    }

    // Modify All Data, from the profile or a permission set (the profile's own permission set is in PermissionSetAssignment)
    private static Boolean canChangeAnyFile() {
        return [
            SELECT COUNT() FROM PermissionSetAssignment
            WHERE AssigneeId = :UserInfo.getUserId() AND PermissionSet.PermissionsModifyAllData = true
        ] > 0;
    }
}