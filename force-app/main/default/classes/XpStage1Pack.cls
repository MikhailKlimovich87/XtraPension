/**
 * Keeps the Stage 1 pack (the big envelope WDM prints: wet-signature pages, Yellow page, DWP authority) equal to the
 * claim while it can still be replaced at the printing house, and says so when it no longer can (18/11/2026).
 *
 * Agreed with Jon Beasley (WDM) on 18/11/2026: a file uploaded with the same name overwrites the one in the folder.
 * WDM downloads the folder on Friday between 12:00 and 13:00 (UK time) and moves the files to "Processed by WDM".
 * We may overwrite up to 12:00 on Friday; after that we email him. The file name never changes for a claim: a new
 * version of the ZIP keeps the document's first title, even when the client's name is corrected.
 *
 * What happens when a detail printed on the pack changes on a claim whose Short Form was sent and that is not out for
 * signature yet:
 *   - the wet-signature pages, the Yellow page and the DWP authority are built again (BP_RegeneratePackQueueable);
 *   - pack not uploaded yet, or uploaded and still replaceable: the ZIP is built again and the hourly upload
 *     overwrites the file at WDM;
 *   - WDM has taken the pack (or may have): nothing is uploaded. When the name or the address changed, an alert
 *     e-mail goes out, because the printed pack is now wrong and a second one is a decision (and an e-mail to Jon).
 * A ZIP built again by hand (Redo a Form > Collect Stage 1) after WDM took the first one also raises the alert: WDM
 * gets a second file and has to be told.
 *
 * The upload moment is not stored (FTP_Claim_Created_Send_Date__c is a date): it is taken from the ZIP version's
 * CreatedDate and the hourly upload (minute :00). When that leaves a doubt, the pack counts as taken.
 */
public without sharing class XpStage1Pack {

    // Jon's clock
    private static final String TIME_ZONE = 'Europe/London';
    // WDM's download starts at 12:00 on Friday. A ZIP built again up to 10:45 is at WDM with the 11:00 upload.
    private static final Integer TAKE_HOUR = 12;
    private static final Integer DEADLINE_MINUTES_BEFORE = 75;
    // "Usually between 12 and 1": an upload from 11:30 to 14:00 on a Friday may or may not be in that week's run
    private static final Time DOUBT_FROM = Time.newInstance(11, 30, 0, 0);
    private static final Time DOUBT_TO = Time.newInstance(14, 0, 0, 0);
    // The job runs a minute or two after the save that decided "replaceable"
    private static final Integer JOB_GRACE_MINUTES = 10;
    // A version this recent is the rebuild in progress, not the file WDM has
    private static final Integer SAME_TRANSACTION_SECONDS = 20;
    private static final Integer ALERT_QUIET_MINUTES = 60;
    // 1900-01-05 was a Friday
    private static final Date A_FRIDAY = Date.newInstance(1900, 1, 5);

    // Who e-mails Jon
    private static final List<String> ALERT_TO = new List<String>{ 'fernando@xtrapension.com' };
    private static final String SENDER = 'no-reply@xtrapension.com';

    // The Short Form is in and the claim has not gone out for signature
    private static final Set<String> LIVE_STATUSES = new Set<String>{
        'Form In Progress', 'Validation Call', 'Form completed', 'Pending Client', 'Fix', 'Agent Check', 'QC Approved'
    };

    // Name, address, date of birth and NINO: a pack printed with the old ones is wrong for the client (these raise the
    // alert). The middle name, the date of birth and the NINO joined on 20/11/2026 so that the team never has to
    // report a correction: whoever corrects a detail just saves, and the alert says when the printed pack is behind.
    private static final List<Schema.SObjectField> NAME_AND_ADDRESS = new List<Schema.SObjectField>{
        Basic__c.First_Name__c, Basic__c.Claimant_Middle_Name__c, Basic__c.Last_Name__c,
        Basic__c.Claimant_address1__c, Basic__c.Claimant_address2__c, Basic__c.Claimant_City__c,
        Basic__c.Current_Address_Abroad_State_Name__c, Basic__c.Eircode__c, Basic__c.Current_Address_Abroad_Country_Name__c,
        Basic__c.Claimant_dob__c, Basic__c.Claimant_nino__c
    };
    // Also printed (BR1 signature page, Yellow page, DWP authority): the documents are built again, nobody is alerted
    private static final List<Schema.SObjectField> ALSO_PRINTED = new List<Schema.SObjectField>{
        Basic__c.Claimant_title__c, Basic__c.Claimant_marital_Status__c,
        Basic__c.Phone__c, Basic__c.Email__c, Basic__c.Has_Nino__c
    };

    // Claims whose printed details changed in this transaction and still wait for their job
    private static Set<Id> pending = new Set<Id>();
    // ... of those, the ones whose pack at WDM can still be replaced
    private static Set<Id> replaceable = new Set<Id>();
    // One alert of each kind per claim and transaction
    private static Set<String> alerted = new Set<String>();
    // The ZIP is being built by replaceNow(): the cleared send date is not a second file
    private static Boolean replacing = false;

    @TestVisible
    private static Datetime nowOverride;
    @TestVisible
    private static Datetime zipBuiltOverride;
    @TestVisible
    private static Integer alerts = 0;
    @TestVisible
    private static Boolean asyncOverride;

    // ------------------------------------------------------------------ BasicTrigger (after update)

    /** Before BasicTriggerHandler.regeneratePackOnSourceChange. Never stops the save. */
    public static void onUpdate(List<Basic__c> claims, Map<Id, Basic__c> oldMap) {
        try {
            note(claims, oldMap);
        } catch (Exception ex) {
            logError('Stage 1 pack check failed: ' + ex.getMessage() + '\n' + ex.getStackTraceString());
        }
    }

    /** After regeneratePackOnSourceChange: the claims it did not take get the Stage 1 documents alone. */
    public static void flush() {
        try {
            for (Id claimId : pending.clone()) {
                String job = XpClaimDocs.STAGE1 + (replaceable.contains(claimId) ? XpClaimDocs.FLAG_REPLACE : '');
                pending.remove(claimId);
                replaceable.remove(claimId);
                // Inside a job the only queueable slot belongs to that job: ask through the event instead
                if (isAsync()) {
                    XpClaimDocs.requestByEvent(claimId, job);
                } else {
                    XpClaimDocs.request(claimId, job);
                }
            }
        } catch (Exception ex) {
            logError('Stage 1 pack refresh was not queued: ' + ex.getMessage() + '\n' + ex.getStackTraceString());
        }
    }

    /** XpClaimDocs.request: a whole-pack regeneration queued for this claim carries the Stage 1 change with it. */
    public static String withStage1(Id claimId, String job) {
        if (job != XpClaimDocs.REGENERATE || !pending.contains(claimId)) {
            return job;
        }
        job += XpClaimDocs.FLAG_STAGE1 + (replaceable.contains(claimId) ? XpClaimDocs.FLAG_REPLACE : '');
        pending.remove(claimId);
        replaceable.remove(claimId);
        return job;
    }

    private static void note(List<Basic__c> claims, Map<Id, Basic__c> oldMap) {
        if (claims == null || oldMap == null) {
            return;
        }
        Map<Id, List<String>> alertChanges = new Map<Id, List<String>>();
        List<Basic__c> changed = new List<Basic__c>();
        List<Basic__c> builtAgain = new List<Basic__c>();
        for (Basic__c claim : claims) {
            Basic__c old = oldMap.get(claim.Id);
            if (old == null) {
                continue;
            }
            // The ZIP builder clears the send date: a pack already sent is going up again
            if (!replacing && old.FTP_Claim_Created_Send_Date__c != null && claim.FTP_Claim_Created_Send_Date__c == null) {
                builtAgain.add(claim);
            }
            // The Short Form's own save turns Is_envelope_created__c on: there is no pack before it
            if (old.Is_envelope_created__c != true || !LIVE_STATUSES.contains(claim.Status__c)) {
                continue;
            }
            List<String> nameAddress = changedLabels(old, claim, NAME_AND_ADDRESS);
            List<String> others = changedLabels(old, claim, ALSO_PRINTED);
            if (nameAddress.isEmpty() && others.isEmpty()) {
                continue;
            }
            changed.add(claim);
            alertChanges.put(claim.Id, nameAddress);
        }
        if (changed.isEmpty() && builtAgain.isEmpty()) {
            return;
        }
        Set<Id> ids = new Set<Id>();
        for (Basic__c claim : changed) ids.add(claim.Id);
        for (Basic__c claim : builtAgain) ids.add(claim.Id);
        Map<Id, Datetime> built = zipBuiltAt(ids);
        Datetime now = now();

        for (Basic__c claim : builtAgain) {
            Basic__c old = oldMap.get(claim.Id);
            if (!canReplace(old, built.get(claim.Id), now, 0) && alerted.add(claim.Id + '|again')) {
                alert(claim, 'a second Stage 1 pack is going to the printer', new List<String>{
                    'The Stage 1 pack was built again by ' + UserInfo.getName() + ' after WDM had the first one (' + whereItIs(old) + ').',
                    'The new file goes up at the next hourly upload. WDM will not know it replaces the first one.',
                    'Email Jon at WDM so he knows which pack to post.'
                });
            }
        }
        for (Basic__c claim : changed) {
            Boolean sent = claim.FTP_Claim_Created_Send_Date__c != null;
            Boolean can = !sent || canReplace(claim, built.get(claim.Id), now, 0);
            pending.add(claim.Id);
            if (sent && can) {
                replaceable.add(claim.Id);
            }
            List<String> what = alertChanges.get(claim.Id);
            if (sent && !can && !what.isEmpty() && !docsBack(claim) && alerted.add(claim.Id + '|stale')) {
                alert(claim, 'the printed Stage 1 pack is out of date', new List<String>{
                    String.join(what, ', ') + ' changed by ' + UserInfo.getName() + ' after WDM had the pack (' + whereItIs(claim) + ').',
                    'The documents on the claim are up to date. The printed pack is not, and nothing was sent to WDM.',
                    'If the client needs a new pack: Redo a Form > Collect Stage 1 (wet-signature pack) to SFTP, then email Jon at WDM.'
                });
            }
        }
    }

    // ------------------------------------------------------------------ BP_RegeneratePackQueueable (step 4)

    /** The pack was sent and the save that changed it found it replaceable: build the ZIP again if that still holds. */
    public static Boolean replaceNow(Id claimId) {
        Basic__c claim = [
            SELECT Id, Name, First_Name__c, Last_Name__c, FTP_Claim_Created_Send_Date__c, Big_Envelop_Posted_Date__c
            FROM Basic__c WHERE Id = :claimId
        ];
        if (!canReplace(claim, zipBuiltAt(new Set<Id>{ claimId }).get(claimId), now(), JOB_GRACE_MINUTES)) {
            alert(claim, 'the Stage 1 pack at the printer was not replaced', new List<String>{
                'A detail printed on the pack changed, and by the time the documents were built again WDM had the pack (' + whereItIs(claim) + ').',
                'The documents on the claim are up to date. The printed pack is not, and nothing was sent to WDM.',
                'If the client needs a new pack: Redo a Form > Collect Stage 1 (wet-signature pack) to SFTP, then email Jon at WDM.'
            });
            return false;
        }
        replacing = true;
        try {
            // Clears the send date: the hourly upload sends the file again, under the same name
            BP_PortalUtils.generateZipArchiveAfterCreatedClaim(claimId);
        } finally {
            replacing = false;
        }
        return true;
    }

    // ------------------------------------------------------------------ BP_GenerateZipArchiveQueueable (after a Short Form)

    /**
     * The Short Form was sent again (an agent reopened it to correct a sensitive detail) on a claim whose pack had
     * already gone up. The trigger never sees that correction: the Short Form saves with Is_envelope_created__c off.
     * Fernando, 20/11/2026: while WDM has not taken the pack, the file is replaced; after that nothing goes to WDM and
     * the corrected pages go to the client by e-mail, by hand (Big Envelope & DWP card > Email corrected pages).
     */
    public static Boolean shortFormSentAgain(Id claimId) {
        Basic__c claim = [
            SELECT Id, Name, First_Name__c, Last_Name__c, Status__c, FTP_Claim_Created_Send_Date__c, Big_Envelop_Posted_Date__c,
                Claim_Full_Form_ZIP_for_UPLOAD__c, FTP_Claim_Full_Form_Created_Send_Date__c
            FROM Basic__c WHERE Id = :claimId
        ];
        if (claim.FTP_Claim_Created_Send_Date__c == null || !LIVE_STATUSES.contains(claim.Status__c)) {
            return false;
        }
        if (!canReplace(claim, zipBuiltAt(new Set<Id>{ claimId }).get(claimId), now(), 0)) {
            if (!docsBack(claim)) {
                alert(claim, 'the Short Form was sent again after WDM had the pack', new List<String>{
                    'The Short Form was sent again after WDM had the Stage 1 pack (' + whereItIs(claim) + ').',
                    'The documents on the claim are up to date. The printed pack is not, and nothing was sent to WDM.',
                    'If a detail printed on the pack was corrected: when everything on the claim is right, press "Email corrected pages" on the Big Envelope & DWP card, once.'
                });
            }
            return false;
        }
        replacing = true;
        try {
            // Clears the send date: the hourly upload sends the file again, under the same name
            BP_PortalUtils.generateZipArchiveAfterCreatedClaim(claimId);
        } finally {
            replacing = false;
        }
        return true;
    }

    /** A document of the pack could not be built again after a change: the ZIP may still carry the old one. */
    public static void alertNotRebuilt(Id claimId) {
        Basic__c claim = [SELECT Id, Name, First_Name__c, Last_Name__c FROM Basic__c WHERE Id = :claimId];
        alert(claim, 'the Stage 1 pack could not be built again', new List<String>{
            'A detail printed on the pack changed, but one of its documents failed to build (see the Application Form Errors).',
            'The pack may still show the old detail. Build it again: Redo a Form > WET Signature, then Collect Stage 1.'
        });
    }

    // ------------------------------------------------------------------ can the file at WDM still be replaced?

    @TestVisible
    private static Boolean canReplace(Basic__c claim, Datetime zipBuilt, Datetime now, Integer graceMinutes) {
        if (claim.Big_Envelop_Posted_Date__c != null || zipBuilt == null) {
            return false;
        }
        Datetime deadline = replaceDeadline(zipBuilt, claim.FTP_Claim_Created_Send_Date__c);
        return deadline != null && now < deadline.addMinutes(graceMinutes);
    }

    /**
     * Until when a ZIP built again still reaches WDM before they take the one they have. null: the upload fell where
     * we cannot tell which Friday run got it, so the pack counts as taken.
     */
    @TestVisible
    private static Datetime replaceDeadline(Datetime zipBuilt, Date sendDate) {
        // Wall-clock time in the UK, held in the GMT fields
        Datetime lo = toWall(zipBuilt);
        // The hourly upload after the ZIP was built
        Datetime hi = Datetime.newInstanceGmt(lo.dateGmt(), Time.newInstance(lo.hourGmt(), 0, 0, 0)).addHours(1);
        // Sent on a later day (an upload that failed and went on another day): only the day is known
        if (sendDate != null && sendDate > hi.dateGmt()) {
            lo = Datetime.newInstanceGmt(sendDate, Time.newInstance(0, 0, 0, 0));
            hi = Datetime.newInstanceGmt(sendDate, Time.newInstance(23, 59, 59, 0));
        }
        for (Date each = lo.dateGmt(); each <= hi.dateGmt(); each = each.addDays(1)) {
            if (isFriday(each) && lo <= Datetime.newInstanceGmt(each, DOUBT_TO) && hi >= Datetime.newInstanceGmt(each, DOUBT_FROM)) {
                return null;
            }
        }
        Date friday = hi.dateGmt();
        while (!isFriday(friday) || Datetime.newInstanceGmt(friday, Time.newInstance(TAKE_HOUR, 0, 0, 0)) < hi) {
            friday = friday.addDays(1);
        }
        return fromWall(Datetime.newInstanceGmt(friday, Time.newInstance(TAKE_HOUR, 0, 0, 0)).addMinutes(-DEADLINE_MINUTES_BEFORE));
    }

    private static Boolean isFriday(Date day) {
        return Math.mod(A_FRIDAY.daysBetween(day), 7) == 0;
    }

    private static Datetime toWall(Datetime t) {
        return t.addSeconds(TimeZone.getTimeZone(TIME_ZONE).getOffset(t) / 1000);
    }

    // The clocks change on a Sunday at 01:00, never near these times
    private static Datetime fromWall(Datetime wall) {
        return wall.addSeconds(-TimeZone.getTimeZone(TIME_ZONE).getOffset(wall) / 1000);
    }

    /** When the ZIP that WDM has was built, per claim (the newest version that is not this transaction's own). */
    private static Map<Id, Datetime> zipBuiltAt(Set<Id> claimIds) {
        Map<Id, Datetime> built = new Map<Id, Datetime>();
        if (claimIds.isEmpty()) {
            return built;
        }
        if (zipBuiltOverride != null) {
            for (Id claimId : claimIds) built.put(claimId, zipBuiltOverride);
            return built;
        }
        Map<Id, Id> claimByDocument = new Map<Id, Id>();
        for (ContentDocumentLink link : [
            SELECT LinkedEntityId, ContentDocumentId FROM ContentDocumentLink
            WHERE LinkedEntityId IN :claimIds AND ContentDocument.Title LIKE '%Stage 1%'
        ]) {
            claimByDocument.put(link.ContentDocumentId, link.LinkedEntityId);
        }
        if (claimByDocument.isEmpty()) {
            return built;
        }
        Datetime before = Datetime.now().addSeconds(-SAME_TRANSACTION_SECONDS);
        for (ContentVersion version : [
            SELECT ContentDocumentId, CreatedDate FROM ContentVersion
            WHERE ContentDocumentId IN :claimByDocument.keySet() AND CreatedDate <= :before
            ORDER BY CreatedDate DESC
        ]) {
            Id claimId = claimByDocument.get(version.ContentDocumentId);
            if (!built.containsKey(claimId)) {
                built.put(claimId, version.CreatedDate);
            }
        }
        return built;
    }

    // ------------------------------------------------------------------ helpers

    private static List<String> changedLabels(Basic__c old, Basic__c claim, List<Schema.SObjectField> fields) {
        List<String> labels = new List<String>();
        for (Schema.SObjectField field : fields) {
            if (!same(old.get(field), claim.get(field))) {
                labels.add(field.getDescribe().getLabel());
            }
        }
        return labels;
    }

    // A change of capitals alone is a change too ("o'brien" -> "O'Brien")
    private static Boolean same(Object a, Object b) {
        String x = a == null ? '' : String.valueOf(a).trim();
        String y = b == null ? '' : String.valueOf(b).trim();
        return x.equals(y);
    }

    // The signed pack is back at WDM: the Stage 1 pack has done its job
    private static Boolean docsBack(Basic__c claim) {
        return claim.Claim_Full_Form_ZIP_for_UPLOAD__c == true || claim.FTP_Claim_Full_Form_Created_Send_Date__c != null;
    }

    private static String whereItIs(Basic__c claim) {
        String sent = claim.FTP_Claim_Created_Send_Date__c == null ? '' : 'sent on ' + day(claim.FTP_Claim_Created_Send_Date__c);
        if (claim.Big_Envelop_Posted_Date__c != null) {
            return (sent == '' ? '' : sent + ', ') + 'posted to the client on ' + day(claim.Big_Envelop_Posted_Date__c);
        }
        return (sent == '' ? '' : sent + ', ') + 'past the Friday 12:00 cut-off or too close to it';
    }

    private static String day(Date d) {
        return Datetime.newInstance(d, Time.newInstance(12, 0, 0, 0)).format('dd/MM/yyyy');
    }

    private static Datetime now() {
        return nowOverride != null ? nowOverride : Datetime.now();
    }

    private static Boolean isAsync() {
        return asyncOverride != null ? asyncOverride : (System.isQueueable() || System.isBatch() || System.isFuture());
    }

    /**
     * One e-mail to who deals with WDM, and a record in Application Form Errors (in production nothing e-mails that
     * record; in the devsuccess sandbox the devs' ApplicationFormErrorTrigger sends it to them). Never throws.
     */
    private static void alert(Basic__c claim, String what, List<String> lines) {
        if (alertedLately(claim.Name + ' - ' + what)) {
            return;
        }
        alerts++;
        String who = (((claim.First_Name__c == null ? '' : claim.First_Name__c) + ' ' + (claim.Last_Name__c == null ? '' : claim.Last_Name__c)).trim() + ' - ' + claim.Name).trim();
        String subject = who + ' - ' + what;
        String body = String.join(lines, '\n\n') + '\n\n' + URL.getOrgDomainUrl().toExternalForm() + '/' + claim.Id;
        logError(subject + '\n' + body);
        Id sender;
        for (OrgWideEmailAddress address : [SELECT Id FROM OrgWideEmailAddress WHERE Address = :SENDER LIMIT 1]) {
            sender = address.Id;
        }
        // The org-wide address is not open to every profile: a refused send goes again from the user
        String failure = send(subject, body, sender);
        if (failure != null && sender != null) {
            failure = send(subject, body, null);
        }
        if (failure != null) {
            logError('Stage 1 pack alert e-mail not sent (' + failure + '): ' + subject);
        }
    }

    // The long form saves by itself every two minutes while an address is being typed: one alert of each kind per
    // claim in an hour
    private static Boolean alertedLately(String claimAndKind) {
        Datetime since = Datetime.now().addMinutes(-ALERT_QUIET_MINUTES);
        for (Application_Form_Error__c earlier : [
            SELECT Error_Body__c FROM Application_Form_Error__c WHERE CreatedDate >= :since ORDER BY CreatedDate DESC LIMIT 200
        ]) {
            // The first line is the alert's subject
            if (earlier.Error_Body__c != null && earlier.Error_Body__c.substringBefore('\n').contains(claimAndKind)) {
                return true;
            }
        }
        return false;
    }

    private static String send(String subject, String body, Id sender) {
        try {
            Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
            mail.setToAddresses(ALERT_TO);
            mail.setSubject(subject.abbreviate(200));
            mail.setPlainTextBody(body);
            mail.setSaveAsActivity(false);
            mail.setUseSignature(false);
            if (sender != null) {
                mail.setOrgWideEmailAddressId(sender);
            }
            for (Messaging.SendEmailResult result : Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail }, false)) {
                if (!result.isSuccess()) {
                    return result.getErrors().isEmpty() ? 'refused' : result.getErrors()[0].getMessage();
                }
            }
            return null;
        } catch (Exception ex) {
            return ex.getMessage();
        }
    }

    private static void logError(String text) {
        try {
            insert new Application_Form_Error__c(Error_Body__c = text.left(32000), Error_Date__c = Date.today());
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'Stage 1 pack: ' + text + ' / ' + ex.getMessage());
        }
    }
}