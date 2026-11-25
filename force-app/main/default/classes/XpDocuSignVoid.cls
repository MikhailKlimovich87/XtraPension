/**
 * "Void DocuSign" on the Claim (Fernando, 24/11/2026): cancel the envelope that is out for signature from inside
 * Salesforce, to correct something and send a new one. Before, the DocuSign action only said "Void it in DocuSign".
 *
 * The dialog (LWC xpDocusignVoid) calls, each in its own transaction:
 *   voidOne() once per envelope still waiting: asks DocuSign to void it. Nothing of ours is saved there, because the
 *            DocuSign package saves its own records inside that call (and may even throw after DocuSign voided:
 *            "INVALID_ID_FIELD" on a dfsle__RecipientStatus__c, seen on the first real void, 24/11/2026 10:42 UTC);
 *   finish() at the end: reads from DocuSign what is really voided (callout first), then
 *            - moves the claim to the status picked in the dialog, when it was "Sent for eSignature" and no envelope is
 *              left waiting: QC Approved (fix it and press DocuSign again; that action shows only there) or Pending
 *              Client (back to the validation agent). A void written back by DocuSign in between has already moved it
 *              to Pending Client (BP_DocuSignEnvelopes): that counts as still "Sent for eSignature" here;
 *            - marks those envelope rows Voided with the reason, without waiting for DocuSign's write-back, which for
 *              some senders never comes (envelopes sent as John Ring since 29/10/2026);
 *            - logs a completed Task on the claim: who voided, when, why.
 * DocuSign e-mails the reason to the client with the void notice.
 *
 * An envelope DocuSign refuses to void (typically: already signed, the signature just never came back to Salesforce)
 * stays as it is and the claim does not take the status picked (DocuSign's own rule may still apply to the ones voided).
 */
public with sharing class XpDocuSignVoid {

    public static final String OUT_FOR_SIGNATURE = 'Sent for eSignature';
    public static final String QC_APPROVED = 'QC Approved';
    public static final String PENDING_CLIENT = 'Pending Client';
    public static final Set<String> AFTER_STATUSES = new Set<String>{ QC_APPROVED, PENDING_CLIENT };
    // DocuSign keeps at most 200 characters of a void reason
    public static final Integer REASON_MAX = 200;
    private static final Set<String> WAITING = new Set<String>{ 'created', 'sent', 'delivered' };

    public interface DocuSign {
        void voidEnvelope(String docuSignId, String reason);
        /** docuSignId (lower case) => status, as DocuSign has it now */
        Map<String, String> statuses(Id claimId);
    }

    private class LiveDocuSign implements DocuSign {
        public void voidEnvelope(String docuSignId, String reason) {
            Boolean ok = dfsle.StatusService.voidEnvelope(dfsle.UUID.parse(docuSignId), reason);
            if (ok != true) {
                throw new VoidException('DocuSign did not confirm the void.');
            }
        }
        public Map<String, String> statuses(Id claimId) {
            Map<String, String> out = new Map<String, String>();
            for (dfsle.Envelope.Status s : dfsle.StatusService.getStatus(new Set<Id>{ claimId }, 20)) {
                out.put(String.valueOf(s.docuSignId).toLowerCase(), s.status);
            }
            return out;
        }
    }

    public class VoidException extends Exception {}

    @TestVisible
    private static DocuSign docuSign = new LiveDocuSign();

    public class Envelope {
        @AuraEnabled public String docuSignId;
        @AuraEnabled public String status;
        @AuraEnabled public Datetime sent;
        @AuraEnabled public String senderName;
        @AuraEnabled public String subject;
    }

    public class State {
        @AuraEnabled public String claimName;
        @AuraEnabled public String claimStatus;
        @AuraEnabled public List<Envelope> envelopes = new List<Envelope>();
    }

    public class Result {
        @AuraEnabled public Integer voided = 0;
        @AuraEnabled public List<String> voidedIds = new List<String>();
        @AuraEnabled public List<Envelope> stillWaiting = new List<Envelope>();
        @AuraEnabled public String claimStatus;
        @AuraEnabled public String note;
    }

    /** The claim and its envelopes waiting for signature. */
    @AuraEnabled
    public static State load(Id claimId) {
        Basic__c claim = claim(claimId);
        State state = new State();
        state.claimName = claim.Name;
        state.claimStatus = claim.Status__c;
        for (dfsle__EnvelopeStatus__c row : new Rows().of(claimId)) {
            if (isWaiting(row.dfsle__Status__c)) state.envelopes.add(envelope(row));
        }
        return state;
    }

    /** Asks DocuSign to void one envelope of the claim. null when DocuSign took it, else what it said. */
    @AuraEnabled
    public static String voidOne(Id claimId, String docuSignId, String reason) {
        String why = checkedReason(reason);
        claim(claimId);
        Boolean found = false;
        for (dfsle__EnvelopeStatus__c row : new Rows().of(claimId)) {
            found = found || (row.dfsle__DocuSignId__c == docuSignId && isWaiting(row.dfsle__Status__c));
        }
        if (!found) {
            throw new AuraHandledException('That envelope is not waiting for signature on this claim.');
        }
        try {
            docuSign.voidEnvelope(docuSignId, why);
            return null;
        } catch (Exception ex) {
            return ex.getMessage();
        }
    }

    /** After voidOne: what DocuSign really voided, then the claim, the envelope rows and the Task. */
    @AuraEnabled
    public static Result finish(Id claimId, List<String> docuSignIds, String reason, String afterStatus, String startStatus) {
        String why = checkedReason(reason);
        if (!AFTER_STATUSES.contains(afterStatus)) {
            throw new AuraHandledException('Pick where the claim goes after the void: QC Approved or Pending Client.');
        }
        Basic__c claim = claim(claimId);
        Set<String> tried = new Set<String>();
        for (String id : docuSignIds == null ? new List<String>() : docuSignIds) {
            if (String.isNotBlank(id)) tried.add(id.toLowerCase());
        }
        List<dfsle__EnvelopeStatus__c> rows = new Rows().of(claimId);

        // 1. the callout before anything is saved
        Result result = new Result();
        Map<String, String> live;
        try {
            live = docuSign.statuses(claimId);
        } catch (Exception ex) {
            live = new Map<String, String>();
            result.note = 'DocuSign could not be asked what it voided (' + ex.getMessage() + '). Nothing was changed here.';
        }

        List<dfsle__EnvelopeStatus__c> voided = new List<dfsle__EnvelopeStatus__c>();
        Integer triedHere = 0;
        for (dfsle__EnvelopeStatus__c row : rows) {
            String id = row.dfsle__DocuSignId__c == null ? '' : row.dfsle__DocuSignId__c.toLowerCase();
            String now = live.get(id);
            if (tried.contains(id)) triedHere++;
            if (tried.contains(id) && now != null && now.equalsIgnoreCase('voided')) {
                voided.add(row);
                result.voidedIds.add(row.dfsle__DocuSignId__c);
            } else if (isWaiting(now) || (now == null && isWaiting(row.dfsle__Status__c))) {
                result.stillWaiting.add(envelope(row));
            }
        }
        result.voided = voided.size();
        result.claimStatus = claim.Status__c;
        if (voided.isEmpty()) {
            return result;
        }

        // 2. the claim, before the rows: once it has left "Sent for eSignature" the envelope trigger leaves it alone.
        // Pending Client too when the dialog opened on "Sent for eSignature": DocuSign's write-back got there first.
        Boolean wasOut = claim.Status__c == OUT_FOR_SIGNATURE
            || (startStatus == OUT_FOR_SIGNATURE && claim.Status__c == PENDING_CLIENT);
        // every envelope tried was voided (one DocuSign refused may be signed) and none is left waiting
        Boolean clean = voided.size() == triedHere && result.stillWaiting.isEmpty();
        if (clean && wasOut && claim.Status__c != afterStatus) {
            new Rows().save(new List<SObject>{ new Basic__c(Id = claim.Id, Status__c = afterStatus) });
        }

        // 3. the envelope rows, without waiting for DocuSign's write-back
        List<SObject> updates = new List<SObject>();
        List<String> ids = new List<String>();
        for (dfsle__EnvelopeStatus__c row : voided) {
            ids.add(row.dfsle__DocuSignId__c);
            updates.add(new dfsle__EnvelopeStatus__c(Id = row.Id, dfsle__Status__c = 'Voided', dfsle__Reason__c = why,
                dfsle__LastStatusUpdate__c = Datetime.now()));
        }
        new Rows().save(updates);
        result.claimStatus = claim(claimId).Status__c;

        // 4. who, when, why
        new Rows().add(new Task(
            WhatId = claim.Id,
            OwnerId = UserInfo.getUserId(),
            Subject = 'DocuSign voided',
            Status = 'Completed',
            ActivityDate = Date.today(),
            Description = 'Voided by ' + UserInfo.getName() + '.\nReason sent to the client: ' + why
                + '\nEnvelope(s): ' + String.join(ids, ', ')
                + '\nClaim: ' + (startStatus == null ? claim.Status__c : startStatus) + ' -> ' + result.claimStatus
                + (clean ? '' : '\nNot voided: ' + (triedHere - voided.size()) + ' refused by DocuSign (maybe already signed), '
                    + result.stillWaiting.size() + ' still waiting. The claim did not take the status picked.')
        ));
        return result;
    }

    private static String checkedReason(String reason) {
        String why = reason == null ? '' : reason.normalizeSpace();
        if (String.isBlank(why)) {
            throw new AuraHandledException('Write the reason: DocuSign sends it to the client.');
        }
        if (why.length() > REASON_MAX) {
            throw new AuraHandledException('The reason can have up to ' + REASON_MAX + ' characters.');
        }
        return why;
    }

    private static Boolean isWaiting(String status) {
        return status != null && WAITING.contains(status.toLowerCase());
    }

    private static Basic__c claim(Id claimId) {
        // with sharing: only a claim this user can see
        List<Basic__c> claims = [SELECT Id, Name, Status__c FROM Basic__c WHERE Id = :claimId LIMIT 1];
        if (claims.isEmpty()) {
            throw new AuraHandledException('Claim not found.');
        }
        return claims[0];
    }

    private static Envelope envelope(dfsle__EnvelopeStatus__c row) {
        Envelope e = new Envelope();
        e.docuSignId = row.dfsle__DocuSignId__c;
        e.status = row.dfsle__Status__c;
        e.sent = row.dfsle__Sent__c;
        e.senderName = row.dfsle__SenderName__c;
        e.subject = row.dfsle__EmailSubject__c;
        return e;
    }

    // The envelope rows belong to whoever sent them, and an agent may void a colleague's envelope
    private without sharing class Rows {
        List<dfsle__EnvelopeStatus__c> of(Id claimId) {
            return [
                SELECT Id, dfsle__DocuSignId__c, dfsle__Status__c, dfsle__Sent__c, dfsle__SenderName__c, dfsle__EmailSubject__c
                FROM dfsle__EnvelopeStatus__c
                WHERE dfsle__SourceId__c = :String.valueOf(claimId) AND dfsle__DocuSignId__c != null
                ORDER BY dfsle__Sent__c DESC NULLS LAST
            ];
        }

        void save(List<SObject> records) {
            update records;
        }

        void add(SObject record) {
            insert record;
        }
    }
}