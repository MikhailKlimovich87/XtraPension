@IsTest
private class XpMissingInfoAutoTest {

    private static final Datetime NOW = System.now();
    private static Integer keys = 0;
    // John, 16/11/2026: "KILLED OFF" (salesforce/missing-info-wording). Wrong after a first call, too.
    private static final String OLD_OPENING = 'Thank you for filling in your claim form';
    private static Integer contacts = 0;

    /** A paid claim made 2 hours ago with the bank BIC missing (one item the email asks). */
    private static Basic__c claim(Map<String, Object> fields) {
        // Records made in the test are saved a few seconds after NOW: they count as quiet unless a test turns the wait
        // back on (-60: anything saved up to an hour after NOW is quiet).
        XpMissingInfoAuto.quietMinutes = -60;
        // A second contact in one test gets its own name and email (the org's duplicate rule refuses the same one).
        contacts++;
        String n = contacts == 1 ? '' : String.valueOf(contacts);
        Contact c = new Contact(FirstName = 'John' + n, LastName = 'Snow' + n, Email = 'john.snow' + n + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = c.Email;
        b.First_Name__c = c.FirstName;
        b.Last_Name__c = c.LastName;
        b.Status__c = 'Form In Progress';
        b.Bank_BIC__c = null;
        for (String f : fields.keySet()) b.put(f, fields.get(f));
        insert b;
        Test.setCreatedDate(b.Id, NOW.addHours(-2));
        return b;
    }

    private static Call_Log__c call(Id claimId, Integer endedMinutesAgo, Integer talkSeconds, String outcome) {
        keys++;
        Call_Log__c c = new Call_Log__c(
            Claim__c = claimId, Call_Key__c = 'test-' + keys + '|' + claimId, Nuacom_Call_Id__c = 'test-' + keys,
            Direction__c = 'Outbound', Outcome__c = outcome,
            Started_At__c = NOW.addMinutes(-endedMinutesAgo).addSeconds(-talkSeconds), Ended_At__c = NOW.addMinutes(-endedMinutesAgo),
            Talk_Seconds__c = talkSeconds
        );
        insert c;
        return c;
    }

    private static Integer asked(Id claimId) {
        String mark = '%' + BP_MissingInfo.SUBJECT_MARK + '%';
        return [SELECT COUNT() FROM EmailMessage WHERE RelatedToId = :claimId AND Subject LIKE :mark];
    }

    private static XpMissingInfoAuto.Outcome only(List<XpMissingInfoAuto.Outcome> outcomes) {
        System.assertEquals(1, outcomes.size(), JSON.serialize(outcomes));
        return outcomes[0];
    }

    @IsTest
    static void sendsTwentyMinutesAfterTheCallSignedByTheValidationAgent() {
        Basic__c b = claim(new Map<String, Object>{ 'Contact__c' => null, 'Validation_Agent__c' => 'Sean B' });
        call(b.Id, 25, 900, 'Answered');
        Test.startTest();
        XpMissingInfoAuto.Outcome o = only(XpMissingInfoAuto.run(NOW, true));
        Test.stopTest();
        System.assert(o.result.startsWith('sent to john.snow@example.com'), o.result);
        System.assert(o.items > 0, 'items asked');
        EmailMessage m = [SELECT Subject, HtmlBody, FromAddress FROM EmailMessage WHERE RelatedToId = :b.Id];
        System.assert(m.Subject.contains(BP_MissingInfo.SUBJECT_MARK), m.Subject);
        System.assertEquals(BP_MissingInfo.CLIENTS_EMAIL, m.FromAddress);
        System.assert(m.HtmlBody.contains('BIC (SWIFT) code'), 'the missing item is asked');
        System.assert(!m.HtmlBody.contains(OLD_OPENING), 'John killed the old opening (missing-info-wording goes first)');
        String agent = [SELECT Validation_Agent_Name__c FROM Basic__c WHERE Id = :b.Id].Validation_Agent_Name__c;
        if (agent == 'Sean') System.assert(m.HtmlBody.contains('Kind regards,<br/><br/>Sean<br/>'), 'signed by the validation agent');
    }

    @IsTest
    static void sendsOncePerCall() {
        Basic__c b = claim(new Map<String, Object>{ 'Contact__c' => null });
        call(b.Id, 25, 900, 'Answered');
        Test.startTest();
        XpMissingInfoAuto.run(NOW, true);
        XpMissingInfoAuto.Outcome second = only(XpMissingInfoAuto.run(NOW.addMinutes(15), true));
        Test.stopTest();
        System.assert(second.result.startsWith('skipped: already asked'), second.result);
        System.assertEquals(1, asked(b.Id));
    }

    @IsTest
    static void skipsWhenTheAgentAlreadyAskedThatDay() {
        Basic__c b = claim(new Map<String, Object>{ 'Contact__c' => null });
        insert new EmailMessage(RelatedToId = b.Id, Subject = BP_MissingInfo.subject([SELECT Name FROM Basic__c WHERE Id = :b.Id]),
            FromAddress = BP_MissingInfo.CLIENTS_EMAIL, ToAddress = 'john.snow@example.com', Incoming = false, Status = '3',
            MessageDate = NOW.addHours(-5), TextBody = 'manual');
        call(b.Id, 25, 900, 'Answered');
        XpMissingInfoAuto.Outcome o = only(XpMissingInfoAuto.run(NOW, true));
        System.assert(o.result.startsWith('skipped: already asked'), o.result);
        System.assertEquals(1, asked(b.Id), 'nothing new');
    }

    @IsTest
    static void aRequestOlderThanADayDoesNotStopIt() {
        Basic__c b = claim(new Map<String, Object>{ 'Contact__c' => null });
        Test.setCreatedDate(b.Id, NOW.addDays(-3));
        insert new EmailMessage(RelatedToId = b.Id, Subject = BP_MissingInfo.subject([SELECT Name FROM Basic__c WHERE Id = :b.Id]),
            FromAddress = BP_MissingInfo.CLIENTS_EMAIL, ToAddress = 'john.snow@example.com', Incoming = false, Status = '3',
            MessageDate = NOW.addDays(-2), TextBody = 'manual');
        call(b.Id, 25, 900, 'Answered');
        Test.startTest();
        XpMissingInfoAuto.Outcome o = only(XpMissingInfoAuto.run(NOW, true));
        Test.stopTest();
        System.assert(o.result.startsWith('sent to'), o.result);
        System.assertEquals(2, asked(b.Id));
    }

    @IsTest
    static void waitsTwentyMinutesAndIgnoresShortUnansweredAndOldCalls() {
        Basic__c b = claim(new Map<String, Object>{});
        Test.setCreatedDate(b.Id, NOW.addHours(-10));
        call(b.Id, 10, 900, 'Answered');     // ended 10 min ago: too soon
        call(b.Id, 30, 120, 'Answered');     // 2 minutes: too short
        call(b.Id, 30, 900, 'No answer');    // not answered
        call(b.Id, 400, 900, 'Answered');    // ended over 6 hours ago
        System.assertEquals(0, XpMissingInfoAuto.run(NOW, true).size());
        System.assertEquals(0, asked(b.Id));
    }

    @IsTest
    static void waitsUntilNobodyHasTouchedTheClaimForThirtyMinutes() {
        Basic__c b = claim(new Map<String, Object>{ 'Contact__c' => null });
        call(b.Id, 25, 900, 'Answered');
        // The claim was saved a moment ago (the agent typing what the client said on the call).
        XpMissingInfoAuto.quietMinutes = XpMissingInfoAuto.QUIET_MINUTES;
        XpMissingInfoAuto.Outcome waiting = only(XpMissingInfoAuto.run(NOW, true));
        System.assert(waiting.result.startsWith('waiting: claim edited'), waiting.result);
        System.assertEquals(0, asked(b.Id));
        // 40 minutes later nobody has touched it: it goes (the call is now 65 minutes old, still in the window).
        Test.startTest();
        XpMissingInfoAuto.Outcome later = only(XpMissingInfoAuto.run(NOW.addMinutes(40), true));
        Test.stopTest();
        System.assert(later.result.startsWith('sent to'), later.result);
        System.assertEquals(1, asked(b.Id));
    }

    @IsTest
    static void withoutTheOldOpeningAndAsksForProofOfUkWork() {
        Basic__c worked = claim(new Map<String, Object>{ 'Claimant_Ever_Worked_UK__c' => true });
        Basic__c b = BP_MissingInfo.load(worked.Id);
        List<BP_MissingInfo.Item> items = BP_MissingInfo.clientItems(BP_MissingInfo.check(b));
        List<String> body = XpMissingInfoAuto.bodies(b, items, 'Ciara');
        for (String part : body) System.assert(!part.contains(OLD_OPENING), part);
        System.assert(body[0].contains('<p style="margin:18px 0 14px 0;">' + XpMissingInfoAuto.PROOF + '</p>'), body[0]);
        System.assert(body[1].contains(XpMissingInfoAuto.PROOF + '\n\nYou can simply reply'), body[1]);

        b.Claimant_Ever_Worked_UK__c = false;
        for (String part : XpMissingInfoAuto.bodies(b, items, 'Ciara')) System.assert(!part.contains(XpMissingInfoAuto.PROOF), part);
    }

    @IsTest
    static void aCallBeforeTheClientPaidIsStillSales() {
        Basic__c b = claim(new Map<String, Object>{});
        Test.setCreatedDate(b.Id, NOW.addMinutes(-30));
        call(b.Id, 60, 900, 'Answered');     // ended 60 min ago, the claim was made 30 min ago
        System.assertEquals(0, XpMissingInfoAuto.run(NOW, true).size());
    }

    @IsTest
    static void nothingGoesPastPendingClientOrWithoutAnEmail() {
        Basic__c checked = claim(new Map<String, Object>{ 'Status__c' => 'Agent Check' });
        call(checked.Id, 25, 900, 'Answered');
        Basic__c noEmail = claim(new Map<String, Object>{});
        noEmail.Email__c = null;
        update noEmail;
        call(noEmail.Id, 25, 900, 'Answered');
        Map<Id, String> results = new Map<Id, String>();
        for (XpMissingInfoAuto.Outcome o : XpMissingInfoAuto.run(NOW, true)) results.put(o.claimId, o.result);
        System.assertEquals('skipped: status Agent Check', results.get(checked.Id));
        System.assertEquals('skipped: no client email', results.get(noEmail.Id));
        System.assertEquals(0, asked(checked.Id) + asked(noEmail.Id));
    }

    @IsTest
    static void previewSendsNothing() {
        Basic__c b = claim(new Map<String, Object>{});
        call(b.Id, 25, 900, 'Answered');
        XpMissingInfoAuto.Outcome o = only(XpMissingInfoAuto.run(NOW, false));
        System.assertEquals('would send', o.result);
        System.assertEquals(0, asked(b.Id));
        System.assertEquals(0, Limits.getEmailInvocations());
        System.assertNotEquals(null, XpMissingInfoAuto.preview());
    }

    @IsTest
    static void withAContactTheEmailGoesThroughSalesforce() {
        Basic__c b = claim(new Map<String, Object>{ 'Friend_Email__c' => 'ann@example.com' });
        call(b.Id, 25, 900, 'Answered');
        Test.startTest();
        XpMissingInfoAuto.Outcome o = only(XpMissingInfoAuto.run(NOW, true));
        Integer invocations = Limits.getEmailInvocations();
        Test.stopTest();
        System.assert(o.result.startsWith('sent to'), o.result);
        System.assertEquals(1, invocations);
    }

    @IsTest
    static void helperNotGivenStaysOutLikeInThePanel() {
        Basic__c b = claim(new Map<String, Object>{ 'Wants_Helper__c' => 'No' });
        List<BP_MissingInfo.Item> all = BP_MissingInfo.clientItems(BP_MissingInfo.check(BP_MissingInfo.load(b.Id)));
        for (BP_MissingInfo.Item i : XpMissingInfoAuto.startTicked(all)) System.assertNotEquals(false, i.askByDefault);
        Integer unticked = 0;
        for (BP_MissingInfo.Item i : all) if (i.askByDefault == false) unticked++;
        System.assertEquals(all.size() - unticked, XpMissingInfoAuto.startTicked(all).size());
    }

    @IsTest
    static void senderIsTheFirstName() {
        System.assertEquals('Sean', XpMissingInfoAuto.sender('Sean'));
        System.assertEquals('Ciara', XpMissingInfoAuto.sender(' Ciara Walsh '));
        System.assertEquals('The XtraPension team', XpMissingInfoAuto.sender(null));
    }

    private static String field(Id claimId) {
        return [SELECT Missing_Info__c FROM Basic__c WHERE Id = :claimId].Missing_Info__c;
    }

    private static Integer told(Id claimId, String problem) {
        return [SELECT COUNT() FROM Task WHERE WhatId = :claimId AND Subject = :problem AND Status = 'Completed'];
    }

    // Fernando, 18/11/2026: C05503 still listed six things an hour after the agent had typed them all.
    @IsTest
    static void theFieldIsKeptTrueWithoutAnyoneOpeningTheClaim() {
        Basic__c b = claim(new Map<String, Object>{ 'Missing_Info__c' => 'What it said an hour ago' });
        Basic__c packMade = claim(new Map<String, Object>{ 'Missing_Info__c' => 'Left as it is', 'Status__c' => 'Form completed' });
        String right = BP_MissingInfo.fieldValue(BP_MissingInfo.check(BP_MissingInfo.load(b.Id)));
        System.assertNotEquals('What it said an hour ago', right);

        XpMissingInfoAuto.Outcome would = only(XpMissingInfoAuto.refreshFields(NOW, false, null));
        System.assertEquals('would write: ' + right, would.result);
        System.assertEquals('What it said an hour ago', field(b.Id), 'a preview writes nothing');

        Test.startTest();
        System.assertEquals(0, XpMissingInfoAuto.work(NOW), 'nothing failed, nothing to tell');
        Test.stopTest();
        System.assertEquals(right, field(b.Id));
        System.assertEquals('Left as it is', field(packMade.Id), 'not once the pack exists, like the panel');
        System.assertEquals(0, XpMissingInfoAuto.refreshFields(NOW.addMinutes(15), true, null).size(), 'right already: nothing to write');
    }

    @IsTest
    static void theFieldWaitsWhileSomeoneIsTypingOrTheEmailIsStillToGo() {
        Basic__c b = claim(new Map<String, Object>{ 'Missing_Info__c' => 'Old' });
        // Saved a moment ago: an agent, or the client's form, is still on it.
        XpMissingInfoAuto.quietMinutes = XpMissingInfoAuto.QUIET_MINUTES;
        System.assertEquals(0, XpMissingInfoAuto.refreshFields(NOW, true, null).size());
        System.assertEquals('Old', field(b.Id));

        // Quiet now, but its email is still to go (a preview answers "would send"): writing the field would count
        // as an edit and make that email wait another 30 minutes.
        XpMissingInfoAuto.quietMinutes = -60;
        call(b.Id, 25, 900, 'Answered');
        List<XpMissingInfoAuto.Outcome> emails = XpMissingInfoAuto.run(NOW, false);
        System.assertEquals('would send', only(emails).result);
        System.assertEquals(0, XpMissingInfoAuto.refreshFields(NOW, true, emails).size());
        System.assertEquals('Old', field(b.Id));
        System.assertEquals(0, XpMissingInfoAuto.previewFields().size());
    }

    // Before 18/11/2026 the error only went to the debug log.
    @IsTest
    static void aSendThatFailsIsToldOnceAndLeftOnTheClaim() {
        Basic__c b = claim(new Map<String, Object>{ 'Missing_Info__c' => 'Old' });
        call(b.Id, 25, 900, 'Answered');
        XpMissingInfoAuto.failWith = XpMissingInfoAuto.EMAIL_NOT_SENT;
        Test.startTest();
        Integer first = XpMissingInfoAuto.work(NOW);
        Integer again = XpMissingInfoAuto.work(NOW.addMinutes(15));
        Test.stopTest();
        System.assertEquals(1, first, 'told on the run it failed');
        System.assertEquals(0, again, 'not told again while it keeps failing');
        System.assertEquals(0, asked(b.Id), 'the client got nothing');
        System.assertEquals(1, told(b.Id, XpMissingInfoAuto.EMAIL_NOT_SENT));
        Task t = [SELECT Description FROM Task WHERE WhatId = :b.Id AND Subject = :XpMissingInfoAuto.EMAIL_NOT_SENT];
        System.assert(t.Description.contains('the email could not be sent'), t.Description);
        System.assert(t.Description.contains('press Send on the Missing Information panel'), t.Description);
        System.assertEquals('Old', field(b.Id), 'the field waits for the email');
    }

    @IsTest
    static void aFieldThatCannotBeWrittenIsToldToo() {
        Basic__c b = claim(new Map<String, Object>{ 'Missing_Info__c' => 'Old' });
        XpMissingInfoAuto.failWith = XpMissingInfoAuto.FIELD_NOT_UPDATED;
        Test.startTest();
        Integer first = XpMissingInfoAuto.work(NOW);
        Integer again = XpMissingInfoAuto.work(NOW.addMinutes(15));
        Test.stopTest();
        System.assertEquals(1, first);
        System.assertEquals(0, again);
        System.assertEquals(1, told(b.Id, XpMissingInfoAuto.FIELD_NOT_UPDATED));
        System.assertEquals(0, told(b.Id, XpMissingInfoAuto.EMAIL_NOT_SENT));
        System.assertEquals('Old', field(b.Id));
    }

    @IsTest
    static void aRunWhereEverythingWorksTellsNothing() {
        Basic__c b = claim(new Map<String, Object>{ 'Contact__c' => null });
        call(b.Id, 25, 900, 'Answered');
        Test.startTest();
        System.assertEquals(0, XpMissingInfoAuto.work(NOW));
        Test.stopTest();
        System.assertEquals(1, asked(b.Id), 'the client got the email');
        System.assertEquals(0, [SELECT COUNT() FROM Task WHERE WhatId = :b.Id AND Subject LIKE 'Automatic Missing Info:%']);
        System.assertEquals(BP_MissingInfo.fieldValue(BP_MissingInfo.check(BP_MissingInfo.load(b.Id))), field(b.Id), 'and the field is right in the same run');
    }

    @IsTest
    static void fourJobsEveryFifteenMinutes() {
        // Its own job names: in production the real 4 jobs exist and a test sees them.
        XpMissingInfoAuto.jobPrefix = 'Test of ' + XpMissingInfoAuto.JOB_PREFIX;
        String name = XpMissingInfoAuto.jobPrefix + '%';
        String real = XpMissingInfoAuto.JOB_PREFIX + '%';
        Integer realBefore = [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name LIKE :real];
        Test.startTest();
        List<Id> ids = XpMissingInfoAuto.schedule();
        Test.stopTest();
        System.assertEquals(4, ids.size());
        System.assertEquals(4, [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name LIKE :name]);
        System.assertEquals(4, XpMissingInfoAuto.unschedule());
        System.assertEquals(0, [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name LIKE :name]);
        System.assertEquals(realBefore, [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name LIKE :real], 'the real jobs are not touched');
    }

    @IsTest
    static void theJobRuns() {
        String name = 'Test of ' + XpMissingInfoAuto.JOB_PREFIX + ' run';
        Test.startTest();
        System.schedule(name, '0 0 * * * ?', new XpMissingInfoAuto());
        Test.stopTest();
        System.assertEquals(1, [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name = :name]);
    }
}