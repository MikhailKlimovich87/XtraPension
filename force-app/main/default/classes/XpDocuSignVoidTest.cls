@IsTest
private class XpDocuSignVoidTest {

    // DocuSign as the tests want it: what it voids, what it refuses, and what it says afterwards
    private class FakeDocuSign implements XpDocuSignVoid.DocuSign {
        Map<String, String> live = new Map<String, String>();
        Set<String> refuse = new Set<String>();
        Set<String> throwAfterVoid = new Set<String>();
        Boolean statusDown = false;
        public void voidEnvelope(String docuSignId, String reason) {
            if (refuse.contains(docuSignId)) {
                throw new XpDocuSignVoid.VoidException('Only envelopes in the \'Sent\' or \'Delivered\' states may be voided.');
            }
            live.put(docuSignId, 'Voided');
            if (throwAfterVoid.contains(docuSignId)) {
                throw new XpDocuSignVoid.VoidException('Update failed. INVALID_ID_FIELD, invalid record id: []');
            }
        }
        public Map<String, String> statuses(Id claimId) {
            if (statusDown) throw new XpDocuSignVoid.VoidException('Read timed out');
            return live;
        }
    }

    private static final String ONE = '11111111-1111-1111-1111-111111111111';
    private static final String TWO = '22222222-2222-2222-2222-222222222222';
    private static final String DONE = '33333333-3333-3333-3333-333333333333';
    private static final String OUT = 'Sent for eSignature';

    private static Basic__c claimOut() {
        Basic__c claim = new Basic__c(Status__c = OUT, First_Name__c = 'Megan', Last_Name__c = 'Test');
        insert claim;
        return claim;
    }

    private static dfsle__EnvelopeStatus__c row(Id claimId, String docuSignId, String status) {
        return new dfsle__EnvelopeStatus__c(dfsle__SourceId__c = String.valueOf(claimId), dfsle__DocuSignId__c = docuSignId,
            dfsle__Status__c = status, dfsle__Sent__c = Datetime.now().addHours(-2), dfsle__SenderName__c = 'Fiona');
    }

    private static FakeDocuSign fake(Map<String, String> live) {
        FakeDocuSign f = new FakeDocuSign();
        f.live.putAll(live);
        XpDocuSignVoid.docuSign = f;
        return f;
    }

    // the dialog: voidOne per envelope, then finish
    private static XpDocuSignVoid.Result run(Id claimId, String reason, String after) {
        XpDocuSignVoid.State s = XpDocuSignVoid.load(claimId);
        List<String> ids = new List<String>();
        for (XpDocuSignVoid.Envelope e : s.envelopes) {
            XpDocuSignVoid.voidOne(claimId, e.docuSignId, reason);
            ids.add(e.docuSignId);
        }
        return XpDocuSignVoid.finish(claimId, ids, reason, after, s.claimStatus);
    }

    private static String status(Id claimId) {
        return [SELECT Status__c FROM Basic__c WHERE Id = :claimId].Status__c;
    }

    @IsTest
    static void loadListsOnlyTheEnvelopesWaiting() {
        Basic__c claim = claimOut();
        // "sent" in lower case: the row of an envelope whose write-back never came
        insert new List<dfsle__EnvelopeStatus__c>{ row(claim.Id, ONE, 'sent'), row(claim.Id, DONE, 'Completed') };
        XpDocuSignVoid.State state = XpDocuSignVoid.load(claim.Id);
        System.assertEquals(1, state.envelopes.size());
        System.assertEquals(ONE, state.envelopes[0].docuSignId);
        System.assertEquals(OUT, state.claimStatus);
    }

    @IsTest
    static void voidGoesBackToQcApprovedToSendAgain() {
        Basic__c claim = claimOut();
        insert new List<dfsle__EnvelopeStatus__c>{ row(claim.Id, ONE, 'Sent'), row(claim.Id, TWO, 'Delivered'), row(claim.Id, DONE, 'Completed') };
        fake(new Map<String, String>{ ONE => 'Sent', TWO => 'Delivered', DONE => 'Completed' });

        XpDocuSignVoid.Result r = run(claim.Id, '  We need to correct your address.  ', 'QC Approved');

        System.assertEquals(2, r.voided);
        System.assert(r.stillWaiting.isEmpty());
        System.assertEquals('QC Approved', status(claim.Id), 'not Pending Client');
        System.assertEquals('QC Approved', r.claimStatus);
        for (dfsle__EnvelopeStatus__c s : [SELECT dfsle__DocuSignId__c, dfsle__Status__c, dfsle__Reason__c FROM dfsle__EnvelopeStatus__c]) {
            if (s.dfsle__DocuSignId__c == DONE) {
                System.assertEquals('Completed', s.dfsle__Status__c);
            } else {
                System.assertEquals('Voided', s.dfsle__Status__c);
                System.assertEquals('We need to correct your address.', s.dfsle__Reason__c);
            }
        }
        Task t = [SELECT Subject, Status, Description FROM Task WHERE WhatId = :claim.Id];
        System.assertEquals('DocuSign voided', t.Subject);
        System.assert(t.Description.contains('Sent for eSignature -> QC Approved'), t.Description);
        System.assert(XpDocuSignVoid.load(claim.Id).envelopes.isEmpty(), 'nothing left waiting');
    }

    @IsTest
    static void voidCanSendTheClaimBackToTheAgent() {
        Basic__c claim = claimOut();
        insert row(claim.Id, ONE, 'Sent');
        fake(new Map<String, String>{ ONE => 'Sent' });
        XpDocuSignVoid.Result r = run(claim.Id, 'Wrong bank account', 'Pending Client');
        System.assertEquals('Pending Client', r.claimStatus);
        System.assertEquals('Pending Client', status(claim.Id));
    }

    @IsTest
    static void thePackageThrowsAfterDocuSignVoidedAndItStillCounts() {
        // the first real void (24/11/2026): DocuSign voided, then the DocuSign package failed saving its own records
        Basic__c claim = claimOut();
        insert row(claim.Id, ONE, 'sent');
        FakeDocuSign f = fake(new Map<String, String>{ ONE => 'Sent' });
        f.throwAfterVoid.add(ONE);
        String said = XpDocuSignVoid.voidOne(claim.Id, ONE, 'Correction');
        System.assert(said.contains('INVALID_ID_FIELD'), said);
        XpDocuSignVoid.Result r = XpDocuSignVoid.finish(claim.Id, new List<String>{ ONE }, 'Correction', 'QC Approved', OUT);
        System.assertEquals(1, r.voided);
        System.assertEquals('QC Approved', status(claim.Id));
    }

    @IsTest
    static void docuSignWriteBackArrivingFirstStillEndsInQcApproved() {
        Basic__c claim = claimOut();
        insert row(claim.Id, ONE, 'Sent');
        fake(new Map<String, String>{ ONE => 'Sent' });
        System.assertEquals(null, XpDocuSignVoid.voidOne(claim.Id, ONE, 'Correction'));
        // DocuSign writes the void back before finish: the claim goes to Pending Client by BP_DocuSignEnvelopes
        update new dfsle__EnvelopeStatus__c(Id = [SELECT Id FROM dfsle__EnvelopeStatus__c].Id, dfsle__Status__c = 'Voided');
        System.assertEquals('Pending Client', status(claim.Id));
        XpDocuSignVoid.Result r = XpDocuSignVoid.finish(claim.Id, new List<String>{ ONE }, 'Correction', 'QC Approved', OUT);
        System.assertEquals(1, r.voided);
        System.assertEquals('QC Approved', status(claim.Id));
    }

    @IsTest
    static void anEnvelopeDocuSignRefusesKeepsThePickFromApplying() {
        Basic__c claim = claimOut();
        insert new List<dfsle__EnvelopeStatus__c>{ row(claim.Id, ONE, 'Sent'), row(claim.Id, TWO, 'sent') };
        FakeDocuSign f = fake(new Map<String, String>{ ONE => 'Sent', TWO => 'Completed' });
        f.refuse.add(TWO);

        XpDocuSignVoid.Result r = run(claim.Id, 'Correction', 'QC Approved');

        System.assertEquals(1, r.voided);
        // TWO is signed in DocuSign: not waiting, and the claim does not take QC Approved (DocuSign's own rule applies)
        System.assertNotEquals('QC Approved', status(claim.Id));
        System.assertEquals('sent', [SELECT dfsle__Status__c FROM dfsle__EnvelopeStatus__c WHERE dfsle__DocuSignId__c = :TWO].dfsle__Status__c);
    }

    @IsTest
    static void oneStillWaitingIsReported() {
        Basic__c claim = claimOut();
        insert new List<dfsle__EnvelopeStatus__c>{ row(claim.Id, ONE, 'Sent'), row(claim.Id, TWO, 'Sent') };
        FakeDocuSign f = fake(new Map<String, String>{ ONE => 'Sent', TWO => 'Delivered' });
        f.refuse.add(TWO);
        XpDocuSignVoid.Result r = run(claim.Id, 'Correction', 'QC Approved');
        System.assertEquals(1, r.voided);
        System.assertEquals(1, r.stillWaiting.size());
        System.assertEquals(TWO, r.stillWaiting[0].docuSignId);
        System.assert([SELECT Description FROM Task WHERE WhatId = :claim.Id].Description.contains('1 still waiting'));
    }

    @IsTest
    static void nothingVoidedNothingSaved() {
        Basic__c claim = claimOut();
        insert row(claim.Id, ONE, 'Sent');
        fake(new Map<String, String>{ ONE => 'Sent' }).refuse.add(ONE);
        XpDocuSignVoid.Result r = run(claim.Id, 'Correction', 'QC Approved');
        System.assertEquals(0, r.voided);
        System.assertEquals(0, [SELECT COUNT() FROM Task WHERE WhatId = :claim.Id]);
        System.assertEquals('Sent', [SELECT dfsle__Status__c FROM dfsle__EnvelopeStatus__c].dfsle__Status__c);
        System.assertEquals(OUT, status(claim.Id));
    }

    @IsTest
    static void docuSignUnreachableChangesNothing() {
        Basic__c claim = claimOut();
        insert row(claim.Id, ONE, 'Sent');
        FakeDocuSign f = fake(new Map<String, String>{ ONE => 'Sent' });
        XpDocuSignVoid.voidOne(claim.Id, ONE, 'Correction');
        f.statusDown = true;
        XpDocuSignVoid.Result r = XpDocuSignVoid.finish(claim.Id, new List<String>{ ONE }, 'Correction', 'QC Approved', OUT);
        System.assertEquals(0, r.voided);
        System.assert(r.note.contains('Read timed out'));
        System.assertEquals(OUT, status(claim.Id));
    }

    @IsTest
    static void wrongInputIsRefused() {
        Basic__c claim = claimOut();
        insert new List<dfsle__EnvelopeStatus__c>{ row(claim.Id, ONE, 'Sent'), row(claim.Id, DONE, 'Completed') };
        fake(new Map<String, String>());
        List<String> refused = new List<String>();
        try { XpDocuSignVoid.voidOne(claim.Id, ONE, '   '); } catch (AuraHandledException e) { refused.add('blank'); }
        try { XpDocuSignVoid.voidOne(claim.Id, ONE, 'x'.repeat(201)); } catch (AuraHandledException e) { refused.add('long'); }
        try { XpDocuSignVoid.voidOne(claim.Id, DONE, 'Correction'); } catch (AuraHandledException e) { refused.add('signed'); }
        try { XpDocuSignVoid.voidOne(claim.Id, TWO, 'Correction'); } catch (AuraHandledException e) { refused.add('not this claim'); }
        try { XpDocuSignVoid.finish(claim.Id, new List<String>{ ONE }, 'Correction', 'Signed - Waiting Docs at WDM', OUT); } catch (AuraHandledException e) { refused.add('status'); }
        Id nobody = Basic__c.SObjectType.getDescribe().getKeyPrefix() + '000000000000';
        try { XpDocuSignVoid.load(nobody); } catch (AuraHandledException e) { refused.add('no claim'); }
        System.assertEquals(6, refused.size(), String.valueOf(refused));
    }

    // ---- Sales: Application__c (25/11/2026) ----

    private static Application__c app(String status) {
        TestDataFactory.createTestCountry(true);
        Account acc = TestDataFactory.createAccount(true);
        Contact c = [SELECT Id FROM Contact WHERE AccountId = :acc.Id LIMIT 1];
        Application__c a = TestDataFactory.createApplication(c.Id, true);
        // earlier stamps of the statuses it can go back to: a void must not change who approved it, or when
        update new Application__c(Id = a.Id, Status__c = status,
            QC_Approved_Changed_Date__c = Date.newInstance(2026, 11, 2), QC_Approved_Changed_User__c = UserInfo.getUserId(),
            Iffy_List_Changed_Date__c = Date.newInstance(2026, 11, 3));
        return a;
    }

    private static String appStatus(Id appId) {
        return [SELECT Status__c FROM Application__c WHERE Id = :appId].Status__c;
    }

    @IsTest
    static void applicationGoesBackWhereItWasBeforeSending() {
        Application__c a = app(OUT);
        insert row(a.Id, ONE, 'Sent');
        fake(new Map<String, String>{ ONE => 'Sent' });
        XpDocuSignVoid.statusBeforeSendingForTest = 'Iffy List';

        XpDocuSignVoid.State s = XpDocuSignVoid.load(a.Id);
        System.assertEquals('Iffy List', s.defaultAfter);
        System.assertEquals(2, s.afterOptions.size());
        XpDocuSignVoid.Result r = run(a.Id, 'Correction', s.defaultAfter);

        System.assertEquals(1, r.voided);
        System.assertEquals('Iffy List', appStatus(a.Id));
        Application__c after = [SELECT Iffy_List_Changed_Date__c FROM Application__c WHERE Id = :a.Id];
        System.assertEquals(Date.newInstance(2026, 11, 3), after.Iffy_List_Changed_Date__c, 'the earlier stamp is put back');
        System.assertEquals('Voided', [SELECT dfsle__Status__c FROM dfsle__EnvelopeStatus__c].dfsle__Status__c);
        // an Application gets other Tasks of its own automation
        System.assert([SELECT Description FROM Task WHERE WhatId = :a.Id AND Subject = 'DocuSign voided'].Description.contains('Sent for eSignature -> Iffy List'));
    }

    @IsTest
    static void applicationWithNoHistoryGoesBackToQcApproved() {
        Application__c a = app(OUT);
        insert row(a.Id, ONE, 'Delivered');
        fake(new Map<String, String>{ ONE => 'Delivered' });
        XpDocuSignVoid.Result r = run(a.Id, 'Correction', 'QC Approved');
        System.assertEquals('QC Approved', appStatus(a.Id));
        Application__c after = [SELECT QC_Approved_Changed_Date__c, QC_Approved_Changed_User__c FROM Application__c WHERE Id = :a.Id];
        System.assertEquals(Date.newInstance(2026, 11, 2), after.QC_Approved_Changed_Date__c);
        System.assertEquals(UserInfo.getUserId(), after.QC_Approved_Changed_User__c);
    }

    @IsTest
    static void applicationCanGoToPendingClient() {
        Application__c a = app(OUT);
        insert row(a.Id, ONE, 'Sent');
        fake(new Map<String, String>{ ONE => 'Sent' });
        run(a.Id, 'Correction', 'Pending Client');
        System.assertEquals('Pending Client', appStatus(a.Id));
    }

    @IsTest
    static void applicationNeverFlippedByABrokenWriteBackStaysPut() {
        // sent by a user whose DocuSign write-back is broken: the Application never left QC Approved
        Application__c a = app('QC Approved');
        insert row(a.Id, ONE, 'sent');
        fake(new Map<String, String>{ ONE => 'Sent' });
        XpDocuSignVoid.Result r = run(a.Id, 'Correction', 'QC Approved');
        System.assertEquals(1, r.voided);
        System.assertEquals('QC Approved', appStatus(a.Id));
        System.assertEquals('Voided', [SELECT dfsle__Status__c FROM dfsle__EnvelopeStatus__c].dfsle__Status__c);
    }

    @IsTest
    static void applicationOnlyTakesTheStatusesOffered() {
        Application__c a = app(OUT);
        insert row(a.Id, ONE, 'Sent');
        fake(new Map<String, String>{ ONE => 'Sent' });
        XpDocuSignVoid.statusBeforeSendingForTest = 'Iffy List';
        try {
            XpDocuSignVoid.finish(a.Id, new List<String>{ ONE }, 'Correction', 'REPEAT(edits)', OUT);
            System.assert(false, 'REPEAT(edits) was not offered');
        } catch (AuraHandledException expected) {
            System.assertEquals(OUT, appStatus(a.Id));
        }
    }

    @IsTest
    static void onlyClaimsAndApplications() {
        Account acc = TestDataFactory.createAccount(true);
        try {
            XpDocuSignVoid.load(acc.Id);
            System.assert(false, 'an Account has no Void DocuSign');
        } catch (AuraHandledException expected) {
            System.assert(true);
        }
    }

    @IsTest
    static void theLiveDocuSignIsAskedForReal() {
        Basic__c claim = claimOut();
        insert row(claim.Id, ONE, 'Sent');
        // no DocuSign in a test: the real calls fail, are reported, and nothing moves
        String said = XpDocuSignVoid.voidOne(claim.Id, ONE, 'Correction');
        System.assertNotEquals(null, said);
        XpDocuSignVoid.Result r = XpDocuSignVoid.finish(claim.Id, new List<String>{ ONE }, 'Correction', 'QC Approved', OUT);
        System.assertEquals(0, r.voided);
        System.assertEquals(OUT, status(claim.Id));
    }
}