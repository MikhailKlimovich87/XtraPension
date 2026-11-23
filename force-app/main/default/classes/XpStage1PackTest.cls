/**
 * Stage 1 pack kept equal to the claim while the printing house can still take a replacement (XpStage1Pack,
 * 18/11/2026): the Friday cut-off, the automatic rebuild, the alerts and the ZIP built again by hand.
 * November 2026 is on GMT, so the times below are UK wall-clock times. 10 Nov 2026 is a Tuesday, 13 Nov a Friday.
 */
@IsTest
private class XpStage1PackTest {

    private static Integer people = 0;

    private static final Date TUESDAY = Date.newInstance(2026, 11, 10);
    private static final Date FRIDAY = Date.newInstance(2026, 11, 13);

    private static Datetime at(Date day, Integer hour, Integer minute) {
        return Datetime.newInstanceGmt(day, Time.newInstance(hour, minute, 0, 0));
    }

    // A claim whose Short Form is in (the Stage 1 pack exists from there on)
    private static Basic__c claim(Map<String, Object> fields) {
        people++;
        Contact c = new Contact(LastName = 'Snow' + people, Email = 'john.snow' + people + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = 'john.snow@example.com';
        b.Is_envelope_created__c = true;
        for (String f : fields.keySet()) b.put(f, fields.get(f));
        insert b;
        return b;
    }

    // The pack went up on Tuesday 10 Nov with the 11:00 upload
    private static Basic__c sentOnTuesday(Map<String, Object> fields) {
        Map<String, Object> all = new Map<String, Object>{ 'FTP_Claim_Created_Send_Date__c' => TUESDAY };
        all.putAll(fields);
        XpStage1Pack.zipBuiltOverride = at(TUESDAY, 10, 20);
        return claim(all);
    }

    // ... with its documents and the ZIP that went up (built before the send date is written, as in real life)
    private static Basic__c sentOnTuesdayWithZip() {
        Basic__c b = claim(new Map<String, Object>());
        addStage1Files(b.Id);
        BP_PortalUtils.generateZipArchiveAfterCreatedClaim(b.Id);
        update new Basic__c(Id = b.Id, FTP_Claim_Created_Send_Date__c = TUESDAY);
        XpStage1Pack.zipBuiltOverride = at(TUESDAY, 10, 20);
        return b;
    }

    private static void addStage1Files(Id claimId) {
        List<ContentVersion> files = new List<ContentVersion>();
        for (String t : new List<String>{ 'X_IPC1394_Wet_Signature', 'X_IPCBR1_Wet_Signature', 'X_Pink', 'X_Yellow', 'X_DWP_Authority', 'X_IPC1394_Payment_Notes' }) {
            files.add(new ContentVersion(Title = t, PathOnClient = t + '.pdf', VersionData = Blob.valueOf('pdf'), FirstPublishLocationId = claimId));
        }
        insert files;
    }

    private static Integer jobs() {
        return [SELECT COUNT() FROM AsyncApexJob WHERE ApexClass.Name = 'BP_RegeneratePackQueueable' AND JobType = 'Queueable'];
    }

    private static Boolean logged(String text) {
        for (Application_Form_Error__c e : [SELECT Error_Body__c FROM Application_Form_Error__c]) {
            if (e.Error_Body__c != null && e.Error_Body__c.contains(text)) {
                return true;
            }
        }
        return false;
    }

    private static Integer versions(Id claimId, String titlePattern) {
        Set<Id> documentIds = new Set<Id>();
        for (ContentDocumentLink link : [SELECT ContentDocumentId FROM ContentDocumentLink WHERE LinkedEntityId = :claimId AND ContentDocument.Title LIKE :titlePattern]) {
            documentIds.add(link.ContentDocumentId);
        }
        return [SELECT COUNT() FROM ContentVersion WHERE ContentDocumentId IN :documentIds];
    }

    private static Date sendDate(Id claimId) {
        return [SELECT FTP_Claim_Created_Send_Date__c FROM Basic__c WHERE Id = :claimId].FTP_Claim_Created_Send_Date__c;
    }

    // ---------------------------------------------------------------- the Friday cut-off

    @IsTest
    static void replaceableUntilFridayQuarterToEleven() {
        // Built on Tuesday 10:20, up at 11:00: WDM takes it on Friday 12:00, the 11:00 upload is the last one in time
        System.assertEquals(at(FRIDAY, 10, 45), XpStage1Pack.replaceDeadline(at(TUESDAY, 10, 20), TUESDAY));
        System.assertEquals(at(FRIDAY, 10, 45), XpStage1Pack.replaceDeadline(at(TUESDAY, 10, 20), null), 'not sent yet: same rule');
        // Up on Friday at 11:00: taken an hour later, the deadline is already behind
        System.assertEquals(at(FRIDAY, 10, 45), XpStage1Pack.replaceDeadline(at(FRIDAY, 10, 20), FRIDAY));
        // Up on Friday at 15:00: after WDM's run, it waits for the next Friday
        System.assertEquals(at(FRIDAY.addDays(7), 10, 45), XpStage1Pack.replaceDeadline(at(FRIDAY, 14, 5), FRIDAY));
        // Saturday: next Friday
        System.assertEquals(at(FRIDAY.addDays(7), 10, 45), XpStage1Pack.replaceDeadline(at(FRIDAY.addDays(1), 9, 0), FRIDAY.addDays(1)));
    }

    @IsTest
    static void anUploadAroundTheFridayRunCountsAsTaken() {
        System.assertEquals(null, XpStage1Pack.replaceDeadline(at(FRIDAY, 11, 10), FRIDAY), 'up at 12:00');
        System.assertEquals(null, XpStage1Pack.replaceDeadline(at(FRIDAY, 12, 40), FRIDAY), 'up at 13:00');
        System.assertEquals(null, XpStage1Pack.replaceDeadline(at(FRIDAY, 13, 30), FRIDAY), 'up at 14:00');
    }

    @IsTest
    static void anUploadThatWentOnALaterDayIsKnownByItsDayOnly() {
        // Built on Tuesday, sent on Thursday (the first upload failed): still this Friday
        System.assertEquals(at(FRIDAY, 10, 45), XpStage1Pack.replaceDeadline(at(TUESDAY, 10, 20), FRIDAY.addDays(-1)));
        // Sent on the Friday itself, hour unknown: may or may not be in the run
        System.assertEquals(null, XpStage1Pack.replaceDeadline(at(TUESDAY, 10, 20), FRIDAY));
    }

    @IsTest
    static void summerTimeIsTheUkClock() {
        // Tuesday 7 July 2026, 10:20 in the UK is 09:20 GMT; Friday 10 July 10:45 in the UK is 09:45 GMT
        Date tuesday = Date.newInstance(2026, 7, 7);
        Date friday = Date.newInstance(2026, 7, 10);
        System.assertEquals(at(friday, 9, 45), XpStage1Pack.replaceDeadline(at(tuesday, 9, 20), tuesday));
        System.assertEquals(null, XpStage1Pack.replaceDeadline(at(friday, 10, 10), friday), '11:10 in the UK: up at 12:00');
    }

    // ---------------------------------------------------------------- a printed detail changes

    @IsTest
    static void packNotSentYetIsBuiltAgainWithoutAnAlert() {
        Basic__c b = claim(new Map<String, Object>());
        Test.startTest();
        update new Basic__c(Id = b.Id, Last_Name__c = 'Snowe');
        Test.stopTest();
        System.assertEquals(1, jobs(), 'the Stage 1 documents are queued');
        System.assertEquals(0, XpStage1Pack.alerts);
    }

    @IsTest
    static void nothingHappensBeforeTheShortFormOrAfterTheSignature() {
        Basic__c noPack = claim(new Map<String, Object>{ 'Is_envelope_created__c' => false });
        Basic__c signed = sentOnTuesday(new Map<String, Object>{ 'Status__c' => 'Posted to DWP' });
        XpStage1Pack.nowOverride = at(FRIDAY, 15, 0);
        Test.startTest();
        update new Basic__c(Id = noPack.Id, Last_Name__c = 'Snowe');
        update new Basic__c(Id = signed.Id, Last_Name__c = 'Snowe');
        // Not printed on the pack
        update new Basic__c(Id = sentOnTuesday(new Map<String, Object>()).Id, Bank_Name__c = 'Other');
        Test.stopTest();
        System.assertEquals(0, jobs());
        System.assertEquals(0, XpStage1Pack.alerts);
    }

    @IsTest
    static void packAtThePrinterIsReplacedBeforeTheCutOff() {
        Basic__c b = sentOnTuesdayWithZip();
        System.assertEquals(1, versions(b.Id, '%Stage 1%'));
        XpStage1Pack.nowOverride = at(TUESDAY.addDays(1), 9, 0);

        Test.startTest();
        update new Basic__c(Id = b.Id, Claimant_address1__c = '2 New Road');
        Test.stopTest();
        System.assertEquals(1, jobs());
        System.assertEquals(0, XpStage1Pack.alerts, 'replaceable: nobody is alerted');

        // The job's steps (a test does not chain them): documents, then the ZIP
        BP_RegeneratePackQueueable job = new BP_RegeneratePackQueueable(b.Id).forStage1(true, true);
        job.execute(null);
        System.assertEquals(2, versions(b.Id, '%Yellow%'), 'Yellow page built again');
        System.assertEquals(2, versions(b.Id, '%DWP_Authority%'), 'DWP authority built again');
        System.assertEquals(2, versions(b.Id, '%Pink%'), 'Pink page too: its file is named after the client');
        System.assertEquals(2, versions(b.Id, '%Payment_Notes%'), 'and the payment notes');
        job.next().execute(null);
        System.assertEquals(2, versions(b.Id, '%Stage 1%'), 'a new version of the same ZIP document');
        System.assertEquals(null, sendDate(b.Id), 'the hourly upload sends it again');
        System.assertEquals(1, [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :b.Id AND ContentDocument.Title LIKE '%Stage 1%'], 'same document, same file name');
    }

    @IsTest
    static void nameOrAddressChangedAfterTheCutOffAlertsAndSendsNothing() {
        Basic__c b = sentOnTuesday(new Map<String, Object>());
        XpStage1Pack.nowOverride = at(FRIDAY, 10, 50);
        Test.startTest();
        update new Basic__c(Id = b.Id, First_Name__c = 'Jon');
        Test.stopTest();
        System.assertEquals(1, XpStage1Pack.alerts);
        System.assert(logged('the printed Stage 1 pack is out of date'));
        System.assert(logged('First Name'), 'the alert names what changed');
        System.assertEquals(1, jobs(), 'the documents on the claim are still built again');

        new BP_RegeneratePackQueueable(b.Id, 4).forStage1(false, true).execute(null);
        System.assertEquals(TUESDAY, sendDate(b.Id), 'nothing goes to the printer by itself');
    }

    @IsTest
    static void oneAlertPerClaimAndKindInAnHour() {
        // The long form saves by itself while the client types the new address
        Basic__c b = sentOnTuesday(new Map<String, Object>());
        XpStage1Pack.nowOverride = at(FRIDAY, 15, 0);
        update new Basic__c(Id = b.Id, Claimant_address1__c = '2 New');
        update new Basic__c(Id = b.Id, Claimant_address1__c = '2 New Road', Last_Name__c = 'Snowe');
        System.assertEquals(1, XpStage1Pack.alerts);
        // Another claim is another alert
        Basic__c other = sentOnTuesday(new Map<String, Object>());
        update new Basic__c(Id = other.Id, Claimant_address1__c = '3 Other Road');
        System.assertEquals(2, XpStage1Pack.alerts);
    }

    @IsTest
    static void otherPrintedDetailsNeverAlert() {
        Basic__c b = sentOnTuesday(new Map<String, Object>());
        XpStage1Pack.nowOverride = at(FRIDAY, 15, 0);
        Test.startTest();
        update new Basic__c(Id = b.Id, Phone__c = '+353871234567', Claimant_title__c = 'Dr');
        Test.stopTest();
        System.assertEquals(0, XpStage1Pack.alerts);
        System.assertEquals(1, jobs());
    }

    // 20/11/2026: the team only corrects and saves; the date of birth, the NINO and the middle name alert too
    @IsTest
    static void dateOfBirthNinoOrMiddleNameChangedAfterTheCutOffAlerts() {
        Basic__c b = sentOnTuesday(new Map<String, Object>());
        XpStage1Pack.nowOverride = at(FRIDAY, 15, 0);
        Test.startTest();
        update new Basic__c(Id = b.Id, Claimant_dob__c = Date.newInstance(1945, 3, 2));
        Test.stopTest();
        System.assertEquals(1, XpStage1Pack.alerts);
        System.assert(logged('the printed Stage 1 pack is out of date'));

        Basic__c nino = sentOnTuesday(new Map<String, Object>());
        update new Basic__c(Id = nino.Id, Claimant_nino__c = 'QQ123456C');
        System.assertEquals(2, XpStage1Pack.alerts);

        Basic__c middle = sentOnTuesday(new Map<String, Object>());
        update new Basic__c(Id = middle.Id, Claimant_Middle_Name__c = 'Ned');
        System.assertEquals(3, XpStage1Pack.alerts);
    }

    @IsTest
    static void packPostedToTheClientAlertsEvenBeforeFriday() {
        Basic__c b = sentOnTuesday(new Map<String, Object>{ 'Big_Envelop_Posted_Date__c' => TUESDAY.addDays(1) });
        XpStage1Pack.nowOverride = at(TUESDAY.addDays(2), 9, 0);
        update new Basic__c(Id = b.Id, Eircode__c = 'D04 X2Y3');
        System.assertEquals(1, XpStage1Pack.alerts);
        System.assert(logged('posted to the client on'));

        // The signed pack is back at WDM: the Stage 1 pack has done its job
        Basic__c back = sentOnTuesday(new Map<String, Object>{ 'Big_Envelop_Posted_Date__c' => TUESDAY.addDays(1), 'Claim_Full_Form_ZIP_for_UPLOAD__c' => true });
        update new Basic__c(Id = back.Id, Eircode__c = 'D04 X2Y3');
        System.assertEquals(1, XpStage1Pack.alerts);
    }

    @IsTest
    static void aJobThatRunsTooLateAlertsInsteadOfReplacing() {
        Basic__c b = sentOnTuesdayWithZip();

        // 10:50: inside the job's grace, the 11:00 upload still takes it
        XpStage1Pack.nowOverride = at(FRIDAY, 10, 50);
        System.assert(XpStage1Pack.replaceNow(b.Id));
        System.assertEquals(null, sendDate(b.Id));
        System.assertEquals(0, XpStage1Pack.alerts, 'the cleared send date is not a second file');

        update new Basic__c(Id = b.Id, FTP_Claim_Created_Send_Date__c = TUESDAY);
        XpStage1Pack.nowOverride = at(FRIDAY, 11, 5);
        new BP_RegeneratePackQueueable(b.Id, 4).forStage1(true, true).execute(null);
        System.assertEquals(TUESDAY, sendDate(b.Id), 'not replaced');
        System.assertEquals(1, XpStage1Pack.alerts);
        System.assert(logged('was not replaced'));
    }

    // ---------------------------------------------------------------- the Short Form sent again (20/11/2026)

    @IsTest
    static void aShortFormSentAgainReplacesThePackBeforeTheCutOff() {
        Basic__c b = sentOnTuesdayWithZip();
        XpStage1Pack.nowOverride = at(TUESDAY.addDays(1), 9, 0);

        // Send to Validation: a pack already sent stays as it is
        new BP_GenerateZipArchiveQueueable(b.Id, true).execute(null);
        System.assertEquals(TUESDAY, sendDate(b.Id));
        System.assertEquals(1, versions(b.Id, '%Stage 1%'));

        // After a Short Form: replaced, under the same name
        new BP_GenerateZipArchiveQueueable(b.Id, true, true).execute(null);
        System.assertEquals(2, versions(b.Id, '%Stage 1%'), 'a new version of the same ZIP document');
        System.assertEquals(null, sendDate(b.Id), 'the hourly upload sends it again');
        System.assertEquals(1, [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :b.Id AND ContentDocument.Title LIKE '%Stage 1%'], 'same document, same file name');
        System.assertEquals(0, XpStage1Pack.alerts, 'replaceable: nobody is alerted');
    }

    @IsTest
    static void aShortFormSentAgainAfterTheCutOffAlertsAndSendsNothing() {
        Basic__c b = sentOnTuesdayWithZip();
        XpStage1Pack.nowOverride = at(FRIDAY, 15, 0);
        new BP_GenerateZipArchiveQueueable(b.Id, true, true).execute(null);
        System.assertEquals(TUESDAY, sendDate(b.Id), 'nothing goes to the printer');
        System.assertEquals(1, versions(b.Id, '%Stage 1%'));
        System.assertEquals(1, XpStage1Pack.alerts);
        System.assert(logged('the Short Form was sent again after WDM had the pack'));
        System.assert(logged('Email corrected pages'), 'the alert says what to do');

        // Posted to the client: the same, even before Friday
        Basic__c posted = sentOnTuesday(new Map<String, Object>{ 'Big_Envelop_Posted_Date__c' => TUESDAY.addDays(1) });
        XpStage1Pack.nowOverride = at(TUESDAY.addDays(2), 9, 0);
        System.assertEquals(false, XpStage1Pack.shortFormSentAgain(posted.Id));
        System.assertEquals(2, XpStage1Pack.alerts);

        // The signed pack is back at WDM, or the claim is out for signature: nobody is alerted
        Basic__c back = sentOnTuesday(new Map<String, Object>{ 'Big_Envelop_Posted_Date__c' => TUESDAY.addDays(1), 'Claim_Full_Form_ZIP_for_UPLOAD__c' => true });
        System.assertEquals(false, XpStage1Pack.shortFormSentAgain(back.Id));
        Basic__c signed = sentOnTuesday(new Map<String, Object>{ 'Status__c' => 'Posted to DWP' });
        System.assertEquals(false, XpStage1Pack.shortFormSentAgain(signed.Id));
        // Not sent yet: the usual build takes it
        System.assertEquals(false, XpStage1Pack.shortFormSentAgain(claim(new Map<String, Object>()).Id));
        System.assertEquals(2, XpStage1Pack.alerts);
    }

    // ---------------------------------------------------------------- Redo a Form > Collect Stage 1

    @IsTest
    static void aZipBuiltAgainByHandAfterTheCutOffAlerts() {
        Basic__c b = sentOnTuesdayWithZip();

        // Before the cut-off: the same file is overwritten, nobody needs to know
        XpStage1Pack.nowOverride = at(TUESDAY.addDays(2), 16, 0);
        BP_PortalUtils.generateZipArchiveAfterCreatedClaim(b.Id);
        System.assertEquals(null, sendDate(b.Id));
        System.assertEquals(0, XpStage1Pack.alerts);

        // After it: WDM gets a second file
        update new Basic__c(Id = b.Id, FTP_Claim_Created_Send_Date__c = TUESDAY);
        XpStage1Pack.nowOverride = at(FRIDAY.addDays(3), 9, 0);
        BP_PortalUtils.generateZipArchiveAfterCreatedClaim(b.Id);
        System.assertEquals(null, sendDate(b.Id), 'the manual path still sends');
        System.assertEquals(1, XpStage1Pack.alerts);
        System.assert(logged('a second Stage 1 pack is going to the printer'));
    }

    // ---------------------------------------------------------------- the jobs

    @IsTest
    static void aWholePackRegenerationCarriesTheStage1Change() {
        // Form completed: BasicTriggerHandler queues the whole regeneration; no second job for the Stage 1 documents
        Basic__c b = sentOnTuesday(new Map<String, Object>{ 'Status__c' => 'Form completed' });
        XpStage1Pack.nowOverride = at(TUESDAY.addDays(1), 9, 0);
        Test.startTest();
        update new Basic__c(Id = b.Id, Last_Name__c = 'Snowe');
        Test.stopTest();
        System.assertEquals(1, jobs());
        System.assertEquals(XpClaimDocs.REGENERATE, XpStage1Pack.withStage1(b.Id, XpClaimDocs.REGENERATE), 'taken once');
    }

    @IsTest
    static void aChangeSavedInsideAJobAsksThroughTheEvent() {
        Basic__c b = claim(new Map<String, Object>());
        XpStage1Pack.asyncOverride = true;
        Test.startTest();
        update new Basic__c(Id = b.Id, Last_Name__c = 'Snowe');
        System.assertEquals(0, Limits.getQueueableJobs(), 'the job keeps its only queueable slot');
        Test.getEventBus().deliver();
        Test.stopTest();
        System.assertEquals(1, jobs(), 'queued by the event trigger');
    }

    @IsTest
    static void aPageThatFailsToBuildAlerts() {
        // The wet-signature pages need the PDF service, which a test cannot call: no new version
        Basic__c b = claim(new Map<String, Object>());
        addStage1Files(b.Id);
        BP_PortalUtils.generateZipArchiveAfterCreatedClaim(b.Id);
        BP_RegeneratePackQueueable job = new BP_RegeneratePackQueueable(b.Id).forStage1(false, true);
        Test.startTest();
        job.execute(null);
        job.next().execute(null);
        Test.stopTest();
        System.assertEquals(1, XpStage1Pack.alerts);
        System.assert(logged('could not be built again'));
        System.assertEquals(2, versions(b.Id, '%Stage 1%'), 'not sent yet: the ZIP is still built');
    }

    @IsTest
    static void aPendingClientClaimWithoutFullFormsStillGetsItsStage1Documents() {
        Basic__c b = claim(new Map<String, Object>{ 'Status__c' => 'Pending Client' });
        insert new ContentVersion(Title = 'X_Yellow', PathOnClient = 'y.pdf', VersionData = Blob.valueOf('pdf'), FirstPublishLocationId = b.Id);
        // The plain regeneration stops (no documents until the claim is sent complete)
        new BP_RegeneratePackQueueable(b.Id).execute(null);
        System.assertEquals(1, versions(b.Id, '%Yellow%'));
        new BP_RegeneratePackQueueable(b.Id).forStage1(false, false).execute(null);
        System.assertEquals(2, versions(b.Id, '%Yellow%'));
    }
}