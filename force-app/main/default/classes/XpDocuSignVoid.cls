/**
 * "Void DocuSign" on the Claim (Basic__c, 24/11/2026) and on the Sales Application (Application__c, 25/11/2026),
 * Fernando: cancel the envelope that is out for signature from inside Salesforce, to correct something and send a new one.
 *
 * The dialog (LWC xpDocusignVoid) calls, each in its own transaction:
 *   voidOne() once per envelope still waiting: asks DocuSign to void it. Nothing of ours is saved there, because the
 *            DocuSign package saves its own records inside that call (and may even throw after DocuSign voided:
 *            "INVALID_ID_FIELD" on a dfsle__RecipientStatus__c, seen on the first real void, 24/11/2026 10:42 UTC);
 *   finish() at the end: reads from DocuSign what is really voided (callout first), then
 *            - moves the record to the status picked in the dialog, when it was "Sent for eSignature" and no envelope is
 *              left waiting (see Target below for what each object offers);
 *            - marks those envelope rows Voided with the reason, without waiting for DocuSign's write-back, which for
 *              some senders never comes (envelopes sent as John Ring since 29/10/2026);
 *            - logs a completed Task on the record: who voided, when, why.
 * DocuSign e-mails the reason to the client with the void notice.
 *
 * Claim: QC Approved (fix it and press DocuSign again; that action shows only there) or Pending Client (back to the
 *   validation agent, what DocuSign's own void does via BP_DocuSignEnvelopes; a write-back that got there first counts as
 *   still "Sent for eSignature").
 * Application: back to the status it had before "Sent for eSignature" (field history: QC Approved, Iffy List or
 *   REPEAT(edits); QC Approved when unknown), where the DocuSign action is, or Pending Client. Nothing in Sales moves an
 *   Application off "Sent for eSignature" on a void (the team did it by hand, 10 times in the 30 days to 25/11/2026).
 *   Going back re-stamps "<status> Changed Date / User" (ApplicationTriggerHandler) with whoever voided: the earlier
 *   stamp is put back, so the void does not change who approved it.
 *
 * An envelope DocuSign refuses to void (typically: already signed, the signature just never came back to Salesforce)
 * stays as it is and the record does not take the status picked.
 */
public with sharing class XpDocuSignVoid {

    public static final String OUT_FOR_SIGNATURE = 'Sent for eSignature';
    public static final String QC_APPROVED = 'QC Approved';
    public static final String PENDING_CLIENT = 'Pending Client';
    // Where an Application can go back to (the statuses the DocuSign action is sent from), with their stamp fields
    @TestVisible
    private static final Map<String, List<String>> APPLICATION_BACK = new Map<String, List<String>>{
        'QC Approved' => new List<String>{ 'QC_Approved_Changed_Date__c', 'QC_Approved_Changed_User__c' },
        'Iffy List' => new List<String>{ 'Iffy_List_Changed_Date__c', 'Iffy_List_Changed_User__c' },
        'REPEAT(edits)' => new List<String>{ 'Repeat_Change_Date__c', 'REPEAT_edits_Changed_User__c' }
    };
    // DocuSign keeps at most 200 characters of a void reason
    public static final Integer REASON_MAX = 200;
    private static final Set<String> WAITING = new Set<String>{ 'created', 'sent', 'delivered' };

    public interface DocuSign {
        void voidEnvelope(String docuSignId, String reason);
        /** docuSignId (lower case) => status, as DocuSign has it now */
        Map<String, String> statuses(Id recordId);
    }

    private class LiveDocuSign implements DocuSign {
        public void voidEnvelope(String docuSignId, String reason) {
            Boolean ok = dfsle.StatusService.voidEnvelope(dfsle.UUID.parse(docuSignId), reason);
            if (ok != true) {
                throw new VoidException('DocuSign did not confirm the void.');
            }
        }
        public Map<String, String> statuses(Id recordId) {
            Map<String, String> out = new Map<String, String>();
            for (dfsle.Envelope.Status s : dfsle.StatusService.getStatus(new Set<Id>{ recordId }, 20)) {
                out.put(String.valueOf(s.docuSignId).toLowerCase(), s.status);
            }
            return out;
        }
    }

    public class VoidException extends Exception {}

    @TestVisible
    private static DocuSign docuSign = new LiveDocuSign();
    // Field history is not written in tests: the status an Application had before "Sent for eSignature"
    @TestVisible
    private static String statusBeforeSendingForTest;

    public class Envelope {
        @AuraEnabled public String docuSignId;
        @AuraEnabled public String status;
        @AuraEnabled public Datetime sent;
        @AuraEnabled public String senderName;
        @AuraEnabled public String subject;
    }

    public class Option {
        @AuraEnabled public String label;
        @AuraEnabled public String value;
        Option(String value, String label) {
            this.value = value;
            this.label = label;
        }
    }

    public class State {
        @AuraEnabled public String claimName;
        @AuraEnabled public String claimStatus;
        @AuraEnabled public List<Envelope> envelopes = new List<Envelope>();
        @AuraEnabled public List<Option> afterOptions = new List<Option>();
        @AuraEnabled public String defaultAfter;
    }

    public class Result {
        @AuraEnabled public Integer voided = 0;
        @AuraEnabled public List<String> voidedIds = new List<String>();
        @AuraEnabled public List<Envelope> stillWaiting = new List<Envelope>();
        @AuraEnabled public String claimStatus;
        @AuraEnabled public String note;
    }

    /** The record and its envelopes waiting for signature. */
    @AuraEnabled
    public static State load(Id claimId) {
        SObject rec = record(claimId);
        State state = new State();
        state.claimName = (String) rec.get('Name');
        state.claimStatus = (String) rec.get('Status__c');
        for (dfsle__EnvelopeStatus__c row : new Rows().of(claimId)) {
            if (isWaiting(row.dfsle__Status__c)) state.envelopes.add(envelope(row));
        }
        state.afterOptions = options(claimId);
        state.defaultAfter = state.afterOptions[0].value;
        return state;
    }

    /** Asks DocuSign to void one envelope of the record. null when DocuSign took it, else what it said. */
    @AuraEnabled
    public static String voidOne(Id claimId, String docuSignId, String reason) {
        String why = checkedReason(reason);
        record(claimId);
        Boolean found = false;
        for (dfsle__EnvelopeStatus__c row : new Rows().of(claimId)) {
            found = found || (row.dfsle__DocuSignId__c == docuSignId && isWaiting(row.dfsle__Status__c));
        }
        if (!found) {
            throw new AuraHandledException('That envelope is not waiting for signature on this record.');
        }
        try {
            docuSign.voidEnvelope(docuSignId, why);
            return null;
        } catch (Exception ex) {
            return ex.getMessage();
        }
    }

    /** After voidOne: what DocuSign really voided, then the record, the envelope rows and the Task. */
    @AuraEnabled
    public static Result finish(Id claimId, List<String> docuSignIds, String reason, String afterStatus, String startStatus) {
        String why = checkedReason(reason);
        Boolean allowed = false;
        for (Option o : options(claimId)) {
            allowed = allowed || o.value == afterStatus;
        }
        if (!allowed) {
            throw new AuraHandledException('Pick where it goes after the void.');
        }
        SObject rec = record(claimId);
        String status = (String) rec.get('Status__c');
        Boolean isClaim = claimId.getSobjectType() == Basic__c.SObjectType;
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
        result.claimStatus = status;
        if (voided.isEmpty()) {
            return result;
        }

        // 2. the record, before the envelope rows: once a claim has left "Sent for eSignature" the envelope trigger
        // leaves it alone. A claim already in Pending Client when the dialog opened on "Sent for eSignature": DocuSign's
        // write-back got there first.
        Boolean wasOut = status == OUT_FOR_SIGNATURE
            || (isClaim && startStatus == OUT_FOR_SIGNATURE && status == PENDING_CLIENT);
        // every envelope tried was voided (one DocuSign refused may be signed) and none is left waiting
        Boolean clean = voided.size() == triedHere && result.stillWaiting.isEmpty();
        if (clean && wasOut && status != afterStatus) {
            moveTo(claimId, afterStatus);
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
        result.claimStatus = (String) record(claimId).get('Status__c');

        // 4. who, when, why (a failure here must not undo what DocuSign already did)
        try {
            new Rows().add(new Task(
                WhatId = claimId,
                OwnerId = UserInfo.getUserId(),
                Subject = 'DocuSign voided',
                Status = 'Completed',
                ActivityDate = Date.today(),
                Description = 'Voided by ' + UserInfo.getName() + '.\nReason sent to the client: ' + why
                    + '\nEnvelope(s): ' + String.join(ids, ', ')
                    + '\nStatus: ' + (startStatus == null ? status : startStatus) + ' -> ' + result.claimStatus
                    + (clean ? '' : '\nNot voided: ' + (triedHere - voided.size()) + ' refused by DocuSign (maybe already signed), '
                        + result.stillWaiting.size() + ' still waiting. The status picked was not applied.')
            ));
        } catch (Exception ex) {
            result.note = 'Voided, but the Task could not be saved: ' + ex.getMessage();
        }
        return result;
    }

    /** Where the record can go after the void; the first is the default. */
    private static List<Option> options(Id recordId) {
        if (recordId.getSobjectType() == Basic__c.SObjectType) {
            return new List<Option>{
                new Option(QC_APPROVED, 'QC Approved - fix it and send a new DocuSign'),
                new Option(PENDING_CLIENT, 'Pending Client - back to the validation agent')
            };
        }
        String back = statusBeforeSending(recordId);
        if (!APPLICATION_BACK.containsKey(back)) back = QC_APPROVED;
        return new List<Option>{
            new Option(back, back + ' - where it was: fix it and send a new DocuSign'),
            new Option(PENDING_CLIENT, 'Pending Client - back to the agent')
        };
    }

    // Application: the status before the last move to "Sent for eSignature" (dynamic: field history may be off in an org)
    private static String statusBeforeSending(Id appId) {
        if (Test.isRunningTest()) return statusBeforeSendingForTest;
        try {
            String parent = String.valueOf(appId);
            for (SObject h : Database.query('SELECT OldValue, NewValue FROM Application__History WHERE ParentId = :parent'
                    + ' AND Field = \'Status__c\' ORDER BY CreatedDate DESC LIMIT 50')) {
                if (String.valueOf(h.get('NewValue')) == OUT_FOR_SIGNATURE) return String.valueOf(h.get('OldValue'));
            }
        } catch (Exception ignored) {
            System.debug(LoggingLevel.WARN, 'No status history for ' + appId + ': ' + ignored.getMessage());
        }
        return null;
    }

    private static void moveTo(Id recordId, String status) {
        SObject move = recordId.getSobjectType().newSObject(recordId);
        move.put('Status__c', status);
        List<String> stamps = recordId.getSobjectType() == Application__c.SObjectType ? APPLICATION_BACK.get(status) : null;
        if (stamps == null) {
            new Rows().save(new List<SObject>{ move });
            return;
        }
        // the stamps of that status as they were, to put back after the trigger re-stamps them
        SObject before = Database.query('SELECT ' + String.join(stamps, ', ') + ' FROM Application__c WHERE Id = :recordId');
        new Rows().save(new List<SObject>{ move });
        SObject restore = recordId.getSobjectType().newSObject(recordId);
        Boolean restoring = false;
        for (String f : stamps) {
            if (before.get(f) != null) {
                restore.put(f, before.get(f));
                restoring = true;
            }
        }
        if (restoring) new Rows().save(new List<SObject>{ restore });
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

    private static SObject record(Id recordId) {
        // with sharing: only a record this user can see
        List<SObject> found;
        if (recordId.getSobjectType() == Basic__c.SObjectType) {
            found = [SELECT Id, Name, Status__c FROM Basic__c WHERE Id = :recordId LIMIT 1];
        } else if (recordId.getSobjectType() == Application__c.SObjectType) {
            found = [SELECT Id, Name, Status__c FROM Application__c WHERE Id = :recordId LIMIT 1];
        } else {
            throw new AuraHandledException('Void DocuSign works on a Claim or an Application.');
        }
        if (found.isEmpty()) {
            throw new AuraHandledException('Record not found.');
        }
        return found[0];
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
        List<dfsle__EnvelopeStatus__c> of(Id recordId) {
            return [
                SELECT Id, dfsle__DocuSignId__c, dfsle__Status__c, dfsle__Sent__c, dfsle__SenderName__c, dfsle__EmailSubject__c
                FROM dfsle__EnvelopeStatus__c
                WHERE dfsle__SourceId__c = :String.valueOf(recordId) AND dfsle__DocuSignId__c != null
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