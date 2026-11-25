/**
 * The Missing Info email by itself after a call with a client who already paid (Fernando, 13/11/2026).
 *
 * A claim (Basic__c) only exists once the client has paid the EUR 50 on the portal, so every claim here is a paying
 * client; before that it is still sales and nothing goes. Every 15 minutes (4 scheduled jobs, "XP Missing Info auto
 * :00 / :15 / :30 / :45") this looks at answered calls on a claim (Call_Log__c, written from Nuacom by the automations
 * server) of at least 5 minutes that ended between 20 minutes and 6 hours ago, after the claim was created. For each
 * claim it sends the same email the validation agent sends from the Missing Information panel: same rules and same
 * list (BP_MissingInfo), from clients@, helper in copy, logged on the claim. It asks what the panel starts ticked
 * ("Helper: none given" stays out unless the client wants a helper) and is signed by the claim's validation agent.
 * No AI: the list comes from the claim's fields.
 *
 * John, 16/11/2026 ("can we be sure we're asking for exactly the right info if automated?"):
 * - it waits until nobody has touched the claim (or its countries, employers and children) for 30 minutes, so what the
 *   agent types after the call is in before the list is made and the client is not asked for what they just said;
 * - when the client worked in the UK it adds John's "any proof of UK employment if available" line.
 * The email's wording is BP_MissingInfo's, with John's edits of 16/11/2026 (salesforce/missing-info-wording): that
 * package goes to production first, the tests here fail on the old "Thank you for filling in your claim form." opening.
 *
 * Nothing goes when: the claim is past Pending Client (Agent Check and later), it has no client email, nothing is
 * missing, or a missing-information email (manual or automatic) went out in the 24 hours before the call ended or
 * since. The last rule also makes it once per call, because the automatic email is sent after the call.
 *
 * In practice the email goes about an hour after the call: long calls reach Salesforce on the server's "late" pass 20
 * to 40 minutes after they end, and that touches the claim (Last Contact), so the 30 quiet minutes start then.
 *
 * Fernando, 18/11/2026, after the first real call (C05503: nothing was missing and nothing went, correctly):
 * - the same run keeps Missing_Info__c true. Until then the field was only rewritten when someone opened the Missing
 *   Information panel, and C05503 still listed six things an hour after the agent had typed them all;
 * - an email that could not be sent, or a field that could not be written, is told to Fernando and left as a
 *   completed task on the claim. Before, the error only went to the debug log and nobody knew.
 * Stop it: XpMissingInfoAuto.unschedule() (the deploy script's --unschedule). See salesforce/missing-info-auto/README.md.
 */
public without sharing class XpMissingInfoAuto implements Schedulable {

    public static final Integer WAIT_MINUTES = 20;
    public static final Integer MIN_TALK_SECONDS = 300;
    // 6 hours: room for the 30 quiet minutes after an agent who keeps editing the claim after the call.
    public static final Integer LOOK_BACK_HOURS = 6;
    public static final Integer QUIET_MINUTES = 30;
    public static final Integer RECENT_EMAIL_HOURS = 24;
    // Messaging.sendEmail can be called 10 times per transaction: 9 for clients (a send that fails counts too), 1 kept
    // for telling about a failure. The rest goes on the next run.
    public static final Integer MAX_PER_RUN = 9;

    // Missing_Info__c is rewritten in the statuses where the panel rewrites it (BP_MissingInfo.EDITABLE_STATUSES,
    // private there). Not in "Form completed": the pack exists by then.
    public static final Set<String> FIELD_STATUSES = new Set<String>{ 'Form In Progress', 'Validation Call', 'Pending Client', 'Fix' };
    // Claims saved in the last 3 hours are looked at: a claim becomes quiet 30 minutes after its last save, so each
    // one gets about ten runs before it leaves the window.
    public static final Integer FIELD_LOOK_BACK_HOURS = 3;
    public static final Integer MAX_FIELD_CHECKS = 40;

    public static final String ALERT_EMAIL = 'fernando@xtrapension.com';
    public static final String PROBLEM_PREFIX = 'Automatic Missing Info: ';
    public static final String EMAIL_NOT_SENT = PROBLEM_PREFIX + 'email not sent';
    public static final String FIELD_NOT_UPDATED = PROBLEM_PREFIX + 'field not updated';
    // The same problem on the same claim is told once in this many hours.
    public static final Integer TELL_AGAIN_HOURS = 24;
    // Tests set it to one of the two problems above to make that step fail.
    @TestVisible private static String failWith;

    public class AutoException extends Exception {}
    public static final String JOB_PREFIX = 'XP Missing Info auto';
    // The names schedule() and unschedule() work with. A test sets its own: the org's real jobs are visible to a test,
    // and scheduling a second job under the same name fails ("already scheduled"), which broke the test in production.
    @TestVisible private static String jobPrefix = JOB_PREFIX;
    public static final Set<String> STATUSES = new Set<String>{ 'Form In Progress', 'Validation Call', 'Form completed', 'Pending Client' };
    public static final String PROOF = 'If you have anything that shows you worked in the UK, such as old payslips, a P60 or P45, or letters from '
        + 'an employer or HMRC, please send us a photo of it too. It is not essential, but it helps.';
    // Tests set it below 0 so the records they have just made count as quiet.
    @TestVisible private static Integer quietMinutes = QUIET_MINUTES;

    public class Outcome {
        public String claim;
        public Id claimId;
        public Datetime callEnded;
        public String result;
        public Integer items;
        /** EMAIL_NOT_SENT or FIELD_NOT_UPDATED when this step failed; null otherwise. */
        public String problem;
        public String error;
    }

    public void execute(SchedulableContext sc) {
        work(System.now());
    }

    /**
     * One run: the emails, then the field, then telling about what failed. Returns how many problems were told.
     * The emails come first and nothing after them may undo them: an error in the other two steps is caught here.
     */
    public static Integer work(Datetime now) {
        List<Outcome> all = run(now, true);
        try {
            all.addAll(refreshFields(now, true, all));
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'XpMissingInfoAuto field refresh: ' + e.getMessage());
        }
        try {
            return tell(now, all);
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'XpMissingInfoAuto could not tell about a failure: ' + e.getMessage());
            return 0;
        }
    }

    /** What a run would do now, without sending (the deploy script's --preview). */
    public static List<Outcome> preview() {
        return run(System.now(), false);
    }

    /** The Missing_Info__c values a run would rewrite now, without writing (the deploy script's --preview). */
    public static List<Outcome> previewFields() {
        Datetime now = System.now();
        return refreshFields(now, false, run(now, false));
    }

    public static List<Outcome> run(Datetime now, Boolean send) {
        List<Outcome> out = new List<Outcome>();
        Datetime endedBefore = now.addMinutes(-WAIT_MINUTES);
        Datetime endedAfter = now.addHours(-LOOK_BACK_HOURS);

        // The latest qualifying call of each claim (ascending, so the last one wins).
        Map<Id, Call_Log__c> lastCall = new Map<Id, Call_Log__c>();
        for (Call_Log__c c : [
            SELECT Claim__c, Ended_At__c, Talk_Seconds__c, Claim__r.CreatedDate
            FROM Call_Log__c
            WHERE Claim__c != null AND Outcome__c = 'Answered' AND Talk_Seconds__c >= :MIN_TALK_SECONDS
              AND Ended_At__c <= :endedBefore AND Ended_At__c >= :endedAfter
            ORDER BY Ended_At__c ASC
        ]) {
            // A call that ended before the claim existed was a sales call (the number's history comes in when the claim is made).
            if (c.Ended_At__c <= c.Claim__r.CreatedDate) continue;
            lastCall.put(c.Claim__c, c);
        }
        if (lastCall.isEmpty()) return out;

        Datetime oldest = now.addHours(-LOOK_BACK_HOURS - RECENT_EMAIL_HOURS);
        String mark = '%' + BP_MissingInfo.SUBJECT_MARK + '%';
        Map<Id, Datetime> lastAsked = new Map<Id, Datetime>();
        for (EmailMessage m : [
            SELECT RelatedToId, MessageDate FROM EmailMessage
            WHERE RelatedToId IN :lastCall.keySet() AND Incoming = false AND Subject LIKE :mark AND MessageDate >= :oldest
        ]) {
            Datetime seen = lastAsked.get(m.RelatedToId);
            if (seen == null || m.MessageDate > seen) lastAsked.put(m.RelatedToId, m.MessageDate);
        }

        // The latest edit to the claim or its rows (the agent typing what the client said on the call).
        Map<Id, Basic__c> claims = new Map<Id, Basic__c>([
            SELECT Id, Name, Status__c, Email__c, Validation_Agent_Name__c, LastModifiedDate,
                   (SELECT LastModifiedDate FROM ClaimantCountrieslived__r ORDER BY LastModifiedDate DESC LIMIT 1),
                   (SELECT LastModifiedDate FROM Claimant_Companies__r ORDER BY LastModifiedDate DESC LIMIT 1),
                   (SELECT LastModifiedDate FROM Clamant_Children__r ORDER BY LastModifiedDate DESC LIMIT 1)
            FROM Basic__c WHERE Id IN :lastCall.keySet()
        ]);
        List<OrgWideEmailAddress> owea = [SELECT Id FROM OrgWideEmailAddress WHERE Address = :BP_MissingInfo.CLIENTS_EMAIL LIMIT 1];

        Integer tried = 0;
        for (Id claimId : lastCall.keySet()) {
            Basic__c head = claims.get(claimId);
            Call_Log__c call = lastCall.get(claimId);
            Outcome o = new Outcome();
            o.claimId = claimId;
            o.claim = head == null ? null : head.Name;
            o.callEnded = call.Ended_At__c;
            out.add(o);
            if (head == null) { o.result = 'claim not found'; continue; }
            if (!STATUSES.contains(head.Status__c)) { o.result = 'skipped: status ' + head.Status__c; continue; }
            if (String.isBlank(head.Email__c)) { o.result = 'skipped: no client email'; continue; }
            Datetime asked = lastAsked.get(claimId);
            if (asked != null && asked >= call.Ended_At__c.addHours(-RECENT_EMAIL_HOURS)) {
                o.result = 'skipped: already asked ' + asked.formatGmt('dd/MM HH:mm') + ' UTC';
                continue;
            }
            Datetime edited = lastEdit(head);
            if (edited > now.addMinutes(-quietMinutes)) {
                o.result = 'waiting: claim edited ' + edited.formatGmt('dd/MM HH:mm') + ' UTC, goes ' + quietMinutes + ' min after the last edit';
                continue;
            }
            if (tried >= MAX_PER_RUN) { o.result = 'next run (' + MAX_PER_RUN + ' emails per run)'; continue; }
            try {
                Basic__c b = BP_MissingInfo.load(claimId);
                List<BP_MissingInfo.Item> items = startTicked(BP_MissingInfo.clientItems(BP_MissingInfo.check(b)));
                o.items = items.size();
                if (items.isEmpty()) { o.result = 'skipped: nothing missing'; continue; }
                if (!send) { o.result = 'would send'; continue; }
                tried++;
                deliver(b, items, sender(head.Validation_Agent_Name__c), owea.isEmpty() ? null : owea[0].Id);
                o.result = 'sent to ' + b.Email__c;
            } catch (Exception e) {
                // One bad claim must not stop the others (an exception here would cancel every email of the run).
                o.result = 'failed: ' + e.getMessage();
                o.problem = EMAIL_NOT_SENT;
                o.error = e.getMessage();
                System.debug(LoggingLevel.ERROR, 'XpMissingInfoAuto ' + o.claim + ': ' + e.getMessage());
            }
        }
        return out;
    }

    // ------------------------------------------------------------------ the Missing_Info__c field

    /**
     * Keeps Missing_Info__c true without anyone opening the claim: the same value the Missing Information panel
     * writes when it is opened (BP_MissingInfo.fieldValue), in the same statuses. Only claims saved in the last 3 hours
     * are looked at, and only once nobody has touched them for 30 minutes, so it never writes under an agent or under
     * the client's form, which saves by itself every minute. Only a value that differs is written and returned.
     *
     * `emails` is what run() answered in this same run. A claim whose email is still to go is left for a later run:
     * writing the field counts as an edit and would start that email's 30 quiet minutes again.
     */
    public static List<Outcome> refreshFields(Datetime now, Boolean write, List<Outcome> emails) {
        List<Outcome> out = new List<Outcome>();
        Set<Id> emailToGo = new Set<Id>();
        if (emails != null) {
            for (Outcome e : emails) {
                String r = e.result == null ? '' : e.result;
                if (r.startsWith('waiting') || r.startsWith('next run') || r.startsWith('failed') || r == 'would send') emailToGo.add(e.claimId);
            }
        }

        Datetime since = now.addHours(-FIELD_LOOK_BACK_HOURS);
        Set<Id> ids = new Set<Id>();
        for (Basic__c b : [SELECT Id FROM Basic__c WHERE Status__c IN :FIELD_STATUSES AND LastModifiedDate >= :since ORDER BY LastModifiedDate DESC LIMIT 200]) ids.add(b.Id);
        // A country, an employer or a child saved on its own does not touch the claim's own date.
        for (Claimant_Country_lived__c r : [SELECT Basic__c FROM Claimant_Country_lived__c WHERE Basic__c != null AND LastModifiedDate >= :since ORDER BY LastModifiedDate DESC LIMIT 200]) ids.add(r.Basic__c);
        for (Claimant_Company__c r : [SELECT Basic__c FROM Claimant_Company__c WHERE Basic__c != null AND LastModifiedDate >= :since ORDER BY LastModifiedDate DESC LIMIT 200]) ids.add(r.Basic__c);
        for (Claimant_Child__c r : [SELECT Basic__c FROM Claimant_Child__c WHERE Basic__c != null AND LastModifiedDate >= :since ORDER BY LastModifiedDate DESC LIMIT 200]) ids.add(r.Basic__c);
        if (ids.isEmpty()) return out;

        Datetime quietSince = now.addMinutes(-quietMinutes);
        Integer checked = 0;
        for (Basic__c head : [
            SELECT Id, Name, Missing_Info__c, LastModifiedDate,
                   (SELECT LastModifiedDate FROM ClaimantCountrieslived__r ORDER BY LastModifiedDate DESC LIMIT 1),
                   (SELECT LastModifiedDate FROM Claimant_Companies__r ORDER BY LastModifiedDate DESC LIMIT 1),
                   (SELECT LastModifiedDate FROM Clamant_Children__r ORDER BY LastModifiedDate DESC LIMIT 1)
            FROM Basic__c WHERE Id IN :ids AND Status__c IN :FIELD_STATUSES ORDER BY LastModifiedDate DESC
        ]) {
            if (emailToGo.contains(head.Id)) continue;
            if (lastEdit(head) > quietSince) continue;
            // Each check is one query: stop well short of the limits, the next run takes the rest.
            if (checked >= MAX_FIELD_CHECKS || Limits.getQueries() >= 70 || Limits.getDmlStatements() >= 100) break;
            checked++;
            Outcome o = new Outcome();
            o.claimId = head.Id;
            o.claim = head.Name;
            try {
                String value = BP_MissingInfo.fieldValue(BP_MissingInfo.check(BP_MissingInfo.load(head.Id)));
                if (value.equals(head.Missing_Info__c)) continue;
                if (!write) { o.result = 'would write: ' + value; out.add(o); continue; }
                if (failWith == FIELD_NOT_UPDATED) throw new AutoException('test: the claim could not be saved');
                update new Basic__c(Id = head.Id, Missing_Info__c = value);
                o.result = 'field updated: ' + value;
            } catch (Exception e) {
                // One claim that cannot be saved (a validation rule, a lock) must not stop the others.
                o.result = 'failed: ' + e.getMessage();
                o.problem = FIELD_NOT_UPDATED;
                o.error = e.getMessage();
                System.debug(LoggingLevel.ERROR, 'XpMissingInfoAuto field ' + o.claim + ': ' + e.getMessage());
            }
            out.add(o);
        }
        return out;
    }

    // ------------------------------------------------------------------ telling about a failure

    /**
     * Tells Fernando by email what failed in this run and leaves a completed task on each claim, so whoever opens
     * the claim sees it too. The task is also the memory: the same problem on the same claim is told once in 24
     * hours, however many runs repeat it (a failed email is tried again every 15 minutes for up to 6 hours).
     * Returns how many problems were told.
     */
    @TestVisible
    private static Integer tell(Datetime now, List<Outcome> outcomes) {
        List<Outcome> failed = new List<Outcome>();
        Set<Id> ids = new Set<Id>();
        for (Outcome o : outcomes) {
            if (o.problem != null && o.claimId != null) { failed.add(o); ids.add(o.claimId); }
        }
        if (failed.isEmpty()) return 0;
        // No sendEmail call left in this transaction: say nothing and write no task, so the next run tells.
        if (Limits.getEmailInvocations() >= Limits.getLimitEmailInvocations()) return 0;

        Datetime since = now.addHours(-TELL_AGAIN_HOURS);
        String ours = PROBLEM_PREFIX + '%';
        Set<String> told = new Set<String>();
        for (Task t : [SELECT WhatId, Subject FROM Task WHERE WhatId IN :ids AND Subject LIKE :ours AND CreatedDate >= :since]) {
            told.add(t.WhatId + '|' + t.Subject);
        }
        List<Outcome> fresh = new List<Outcome>();
        List<Task> tasks = new List<Task>();
        for (Outcome o : failed) {
            if (told.contains(o.claimId + '|' + o.problem)) continue;
            told.add(o.claimId + '|' + o.problem);
            fresh.add(o);
            tasks.add(new Task(WhatId = o.claimId, Subject = o.problem, Status = 'Completed', ActivityDate = now.dateGmt(),
                Description = (o.error == null ? '' : o.error.left(1000) + '\n\n') + whatToDo(o.problem)));
        }
        if (fresh.isEmpty()) return 0;

        Boolean remembered = true;
        for (Database.SaveResult r : Database.insert(tasks, false)) {
            if (!r.isSuccess()) remembered = false;
        }
        // Without the task nothing remembers it was told: then only the run at the top of the hour tells.
        if (!remembered && now.minuteGmt() >= 15) return 0;

        String base = URL.getOrgDomainUrl().toExternalForm();
        List<String> names = new List<String>();
        Set<String> kinds = new Set<String>();
        String body = 'The automatic Missing Info job could not finish this:\n';
        for (Outcome o : fresh) {
            if (!names.contains(o.claim)) names.add(o.claim);
            kinds.add(o.problem);
            body += '\n' + o.claim + ': ' + o.problem.removeStart(PROBLEM_PREFIX) + '\n' + (o.error == null ? '' : o.error.left(1000) + '\n') + base + '/' + o.claimId + '\n';
        }
        for (String kind : kinds) body += '\n' + whatToDo(kind);
        body += '\n\nEach claim is told once in ' + TELL_AGAIN_HOURS + ' hours and has a completed task with the same text.';

        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setSubject('Claims: automatic Missing Info failed on ' + String.join(names, ', '));
        mail.setPlainTextBody(body);
        // To the user when there is one: an email to a user does not count in the org's daily limit, which may be
        // the very reason the client's email failed.
        List<User> who = [SELECT Id FROM User WHERE Email = :ALERT_EMAIL AND IsActive = true LIMIT 1];
        if (who.isEmpty()) {
            mail.setToAddresses(new List<String>{ ALERT_EMAIL });
        } else {
            mail.setTargetObjectId(who[0].Id);
            mail.setSaveAsActivity(false);
        }
        try {
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
        } catch (Exception e) {
            // The tasks stay on the claims either way.
            System.debug(LoggingLevel.ERROR, 'XpMissingInfoAuto could not email ' + ALERT_EMAIL + ': ' + e.getMessage());
        }
        return fresh.size();
    }

    private static String whatToDo(String problem) {
        if (problem == EMAIL_NOT_SENT) {
            return 'Email not sent: the client did not get the Missing Info email. It is tried again every 15 minutes for up to '
                + LOOK_BACK_HOURS + ' hours after the call. To send it now, open the claim and press Send on the Missing Information panel.';
        }
        return 'Field not updated: the Missing Info field on the claim may be out of date. Opening the Missing Information panel on the claim updates it.';
    }

    /** The last time the claim, or one of its countries, employers or children, was saved. */
    private static Datetime lastEdit(Basic__c head) {
        Datetime last = head.LastModifiedDate;
        List<SObject> rows = new List<SObject>();
        rows.addAll((List<SObject>) head.ClaimantCountrieslived__r);
        rows.addAll((List<SObject>) head.Claimant_Companies__r);
        rows.addAll((List<SObject>) head.Clamant_Children__r);
        for (SObject r : rows) {
            Datetime d = (Datetime) r.get('LastModifiedDate');
            if (d != null && (last == null || d > last)) last = d;
        }
        return last;
    }

    /**
     * The panel's email plus, when the client worked in the UK, the proof line before "You can simply reply".
     * [0] html, [1] text. A test checks the line is in, so a new panel wording cannot drop it silently.
     */
    public static List<String> bodies(Basic__c b, List<BP_MissingInfo.Item> items, String sender) {
        String htmlBody = BP_MissingInfo.html(b, items, null, sender);
        String textBody = BP_MissingInfo.text(b, items, null, sender);
        if (b.Claimant_Ever_Worked_UK__c == true) {
            String reply = 'You can simply reply to this email';
            htmlBody = htmlBody.replace('<p style="margin:18px 0 14px 0;">' + reply,
                '<p style="margin:18px 0 14px 0;">' + PROOF.escapeHtml4() + '</p><p style="margin:0 0 14px 0;">' + reply);
            textBody = textBody.replace('\n' + reply, '\n' + PROOF + '\n\n' + reply);
        }
        return new List<String>{ htmlBody, textBody };
    }

    /** The items the panel starts ticked: what the agent would send without unticking anything. */
    @TestVisible
    private static List<BP_MissingInfo.Item> startTicked(List<BP_MissingInfo.Item> items) {
        List<BP_MissingInfo.Item> out = new List<BP_MissingInfo.Item>();
        for (BP_MissingInfo.Item i : items) {
            if (i.askByDefault != false) out.add(i);
        }
        return out;
    }

    /** The validation agent's first name, as the client knows them from the welcome email. */
    @TestVisible
    private static String sender(String validationAgentName) {
        if (String.isBlank(validationAgentName)) return 'The XtraPension team';
        return validationAgentName.trim().split('\\s+')[0];
    }

    /** Same email as BP_MissingInfo.sendAsking (the panel's Send), with the sender given and the changes of bodies(). */
    private static void deliver(Basic__c b, List<BP_MissingInfo.Item> items, String sender, Id oweaId) {
        if (failWith == EMAIL_NOT_SENT) throw new AutoException('test: the email could not be sent');
        String subject = BP_MissingInfo.subject(b);
        List<String> body = bodies(b, items, sender);
        String htmlBody = body[0];
        String textBody = body[1];
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setSubject(subject);
        mail.setHtmlBody(htmlBody);
        mail.setPlainTextBody(textBody);
        if (oweaId != null) mail.setOrgWideEmailAddressId(oweaId);
        String cc = ccAddress(b);
        if (cc != null) mail.setCcAddresses(new List<String>{ cc });

        // With a contact the email is saved on the claim by Salesforce; without one it is logged below.
        Boolean logged = false;
        if (b.Contact__c != null) {
            List<Contact> contacts = [SELECT Email FROM Contact WHERE Id = :b.Contact__c LIMIT 1];
            mail.setTargetObjectId(b.Contact__c);
            mail.setWhatId(b.Id);
            mail.setSaveAsActivity(true);
            Boolean sameAddress = !contacts.isEmpty() && contacts[0].Email != null && contacts[0].Email.equalsIgnoreCase(b.Email__c);
            if (!sameAddress) {
                mail.setTreatTargetObjectAsRecipient(false);
                mail.setToAddresses(new List<String>{ b.Email__c });
            }
            logged = true;
        } else {
            mail.setToAddresses(new List<String>{ b.Email__c });
        }
        Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
        if (!logged) {
            insert new EmailMessage(
                RelatedToId = b.Id, Subject = subject, HtmlBody = htmlBody, TextBody = textBody,
                ToAddress = b.Email__c, CcAddress = cc, FromAddress = BP_MissingInfo.CLIENTS_EMAIL, FromName = 'XtraPension',
                Incoming = false, Status = '3', MessageDate = System.now()
            );
        }
    }

    // Same rule as BP_MissingInfo.ccAddress (private there): the helper in copy when they have an email that is not the client's.
    private static String ccAddress(Basic__c b) {
        if (String.isBlank(b.Friend_Email__c)) return null;
        String cc = b.Friend_Email__c.trim();
        return cc.equalsIgnoreCase(String.isBlank(b.Email__c) ? '' : b.Email__c.trim()) ? null : cc;
    }

    // ------------------------------------------------------------------ the 4 jobs

    public static List<Id> schedule() {
        List<Id> ids = new List<Id>();
        for (Integer minute : new List<Integer>{ 0, 15, 30, 45 }) {
            String name = jobPrefix + ' :' + String.valueOf(minute).leftPad(2, '0');
            ids.add(System.schedule(name, '0 ' + minute + ' * * * ?', new XpMissingInfoAuto()));
        }
        return ids;
    }

    public static Integer unschedule() {
        Integer n = 0;
        String name = jobPrefix + '%';
        for (CronTrigger t : [SELECT Id FROM CronTrigger WHERE CronJobDetail.Name LIKE :name]) {
            System.abortJob(t.Id);
            n++;
        }
        return n;
    }
}