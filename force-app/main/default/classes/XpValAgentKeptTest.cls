/**
 * Audit of 22/11/2026, A10 (owner's decision of 25/11/2026): Validation_Agent__c and Val_Form_Complete__c are written
 * only by the agent form, and Validation_Agent__c only when the form sends a name. The client's form posts the agent the
 * tab loaded with every save; before this, step 1's Continue, the Save button and SEND wrote it back (and the bank
 * step and SEND wrote Val_Form_Complete__c from it), so an agent the team changed in Salesforce while the client had the
 * form open was put back, or cleared when the tab had loaded none.
 * Every test goes through BP_PortalApplicationHelper.updateApplicationDetails with the JSON the forms post (the long
 * form's whole formData, or the autosave's changed sections), on a claim whose agent the "team" changed after the tab
 * loaded. The tests named client... fail on the code before the change; the agent... ones describe what the agent
 * form did and keeps doing, plus agentFormWithNoAgentClearsNothing (failed before: it cleared the agent).
 */
@IsTest
private class XpValAgentKeptTest {

    private static Integer people = 0;

    // A claim in Form In Progress whose agent and "Val Form Complete?" are what the team set in Salesforce
    private static Basic__c claim(String agent, Boolean valFormComplete) {
        people++;
        Contact c = new Contact(LastName = 'ValAgent' + people, Email = 'val.agent' + people + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = 'val.agent' + people + '@example.com';
        b.Validation_Agent__c = agent;
        b.Val_Form_Complete__c = valFormComplete;
        insert b;
        return b;
    }

    // What the long form posts: every section with its defaults, and the agent the tab loaded
    private static Map<String, Object> wholeForm(String agentTheTabLoaded) {
        Map<String, Object> application = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(new BP_RequestWrappers.ApplicationFullWrapper()));
        application.put('agent', agentTheTabLoaded);
        Map<String, Object> claimant = (Map<String, Object>) application.get('claimant');
        claimant.putAll(new Map<String, Object>{ 'firstName' => 'John', 'surname' => 'Snow', 'country' => 'IE', 'everWorkedUK' => false, 'everLivedUK' => false });
        application.put('otherInformation', new Map<String, Object>{ 'isAccountant' => false });
        return application;
    }

    private static Map<String, Object> post(Id claimId, Boolean agentForm, Map<String, Object> application, Boolean autosave, Integer step) {
        Map<String, Object> body = new Map<String, Object>{
            'applicationId' => claimId, 'currentStep' => step, 'isAgentForm' => agentForm,
            'isAutoSave' => autosave, 'isPartial' => autosave, 'application' => application
        };
        Map<String, Object> result = BP_PortalApplicationHelper.updateApplicationDetails(new BP_RequestWrappers.ApplicationDetailsDataWrapper(JSON.serialize(body)));
        System.assertEquals('success', result.get('status'), String.valueOf(result));
        return result;
    }

    private static Basic__c read(Id claimId) {
        return [SELECT Validation_Agent__c, Val_Form_Complete__c, Friend_First_Name__c, Step__c, Agent_Form_Step__c, First_Name__c FROM Basic__c WHERE Id = :claimId];
    }

    // ------------------------------------------------------------------------------------------- the client's form

    @IsTest
    static void clientStep1ContinueKeepsTheAgentChangedInSalesforce() {
        Basic__c b = claim('Ciara', false);
        Map<String, Object> application = wholeForm('Sean B');
        ((Map<String, Object>) application.get('contactCommunication')).put('firstName', 'Mary');
        post(b.Id, false, application, false, 1);
        Basic__c after = read(b.Id);
        System.assertEquals('Ciara', after.Validation_Agent__c, 'the tab loaded Sean B; the team changed it to Ciara');
        System.assertEquals('Mary', after.Friend_First_Name__c, 'the rest of step 1 is still saved');
        System.assertEquals('About the Claimant', after.Step__c);
    }

    @IsTest
    static void clientStep1ContinueDoesNotClearAnAgentSetAfterTheTabLoaded() {
        Basic__c b = claim('Becky', false);
        post(b.Id, false, wholeForm(''), false, 1);
        System.assertEquals('Becky', read(b.Id).Validation_Agent__c, 'the tab loaded no agent; the team set Becky');
    }

    @IsTest
    static void clientSaveButtonKeepsTheAgent() {
        // The Save button: the autosave call with the whole form (every section sent, the agent among them)
        Basic__c b = claim('Ciara', true);
        Map<String, Object> application = wholeForm('Sean B');
        ((Map<String, Object>) application.get('claimant')).put('firstName', 'Johnny');
        post(b.Id, false, application, true, 2);
        Basic__c after = read(b.Id);
        System.assertEquals('Ciara', after.Validation_Agent__c);
        System.assertEquals(true, after.Val_Form_Complete__c);
        System.assertEquals('Johnny', after.First_Name__c, 'the rest of the form is still saved');
    }

    @IsTest
    static void clientAutosaveCarryingTheAgentKeepsIt() {
        Basic__c b = claim('Ciara', false);
        post(b.Id, false, new Map<String, Object>{ 'agent' => 'Sean B', 'contactCommunication' => new Map<String, Object>{ 'firstName' => 'Mary' } }, true, 1);
        Basic__c after = read(b.Id);
        System.assertEquals('Ciara', after.Validation_Agent__c);
        System.assertEquals('Mary', after.Friend_First_Name__c);
    }

    @IsTest
    static void clientBankStepLeavesValFormComplete() {
        Basic__c b = claim('Ciara', false);
        Map<String, Object> application = wholeForm('Ciara');
        application.put('bank', new Map<String, Object>{ 'bankName' => 'AIB' });
        post(b.Id, false, application, false, 8);
        System.assertEquals(false, read(b.Id).Val_Form_Complete__c, 'the client\'s bank step with an agent loaded wrote true');

        Basic__c done = claim('Ciara', true);
        post(done.Id, false, wholeForm(''), false, 8);
        System.assertEquals(true, read(done.Id).Val_Form_Complete__c, 'the client\'s bank step with no agent loaded wrote false');
    }

    @IsTest
    static void clientSendKeepsTheAgentAndValFormComplete() {
        Basic__c b = claim('Ciara', false);
        BP_PortalApplicationHelper.runSubmitInTests = true;
        Test.startTest();
        post(b.Id, false, wholeForm('Sean B'), false, 9);
        Test.stopTest();
        Basic__c after = read(b.Id);
        System.assertEquals('Ciara', after.Validation_Agent__c);
        System.assertEquals(false, after.Val_Form_Complete__c);
    }

    @IsTest
    static void clientSendWithNoAgentLoadedKeepsBoth() {
        Basic__c b = claim('Becky', true);
        BP_PortalApplicationHelper.runSubmitInTests = true;
        Test.startTest();
        post(b.Id, false, wholeForm(''), false, 9);
        Test.stopTest();
        Basic__c after = read(b.Id);
        System.assertEquals('Becky', after.Validation_Agent__c);
        System.assertEquals(true, after.Val_Form_Complete__c);
    }

    // ------------------------------------------------------------------------------------------- the agent form

    @IsTest
    static void agentStep1WritesTheAgentItSends() {
        Basic__c b = claim('Sean B', false);
        post(b.Id, true, wholeForm('Ciara'), false, 1);
        Basic__c after = read(b.Id);
        System.assertEquals('Ciara', after.Validation_Agent__c);
        System.assertEquals('About the Claimant', after.Agent_Form_Step__c);
    }

    @IsTest
    static void agentFormWithNoAgentClearsNothing() {
        Basic__c b = claim('Ciara', false);
        post(b.Id, true, wholeForm(''), false, 1);
        System.assertEquals('Ciara', read(b.Id).Validation_Agent__c, 'step 1');
        post(b.Id, true, wholeForm(''), true, 2);
        System.assertEquals('Ciara', read(b.Id).Validation_Agent__c, 'the Save button');
    }

    @IsTest
    static void agentSaveButtonWritesTheAgent() {
        Basic__c b = claim('Sean B', false);
        post(b.Id, true, wholeForm('Becky'), true, 3);
        System.assertEquals('Becky', read(b.Id).Validation_Agent__c);
    }

    @IsTest
    static void agentAutosaveWithoutTheAgentSectionLeavesIt() {
        Basic__c b = claim('Ciara', false);
        post(b.Id, true, new Map<String, Object>{ 'contactCommunication' => new Map<String, Object>{ 'firstName' => 'Mary' } }, true, 1);
        Basic__c after = read(b.Id);
        System.assertEquals('Ciara', after.Validation_Agent__c);
        System.assertEquals('Mary', after.Friend_First_Name__c);
    }

    @IsTest
    static void agentBankStepMarksValFormCompleteAsBefore() {
        Basic__c b = claim('Ciara', false);
        Map<String, Object> application = wholeForm('Ciara');
        application.put('bank', new Map<String, Object>{ 'bankName' => 'AIB' });
        post(b.Id, true, application, false, 8);
        System.assertEquals(true, read(b.Id).Val_Form_Complete__c);

        // As before: the agent form's bank step with no agent sent says "not complete"
        Basic__c none = claim('Ciara', true);
        post(none.Id, true, wholeForm(''), false, 8);
        System.assertEquals(false, read(none.Id).Val_Form_Complete__c);
        System.assertEquals('Ciara', read(none.Id).Validation_Agent__c);
    }

    @IsTest
    static void agentSendWritesBoth() {
        Basic__c b = claim('Sean B', false);
        BP_PortalApplicationHelper.runSubmitInTests = true;
        Test.startTest();
        post(b.Id, true, wholeForm('Becky'), false, 9);
        Test.stopTest();
        Basic__c after = read(b.Id);
        System.assertEquals('Becky', after.Validation_Agent__c);
        System.assertEquals(true, after.Val_Form_Complete__c);
    }

    // ------------------------------------------------------------------------------------------- the Short Form

    @IsTest
    static void shortFormSaveNeverWritesEither() {
        Basic__c b = claim('Ciara', true);
        Map<String, Object> client = new Map<String, Object>{ 'firstName' => 'John', 'lastName' => 'Snow', 'email' => 'val.agent@example.com', 'maritalStatus' => 'Single', 'everLivedUK' => true };
        String body = JSON.serialize(new Map<String, Object>{ 'applicationId' => b.Id, 'isAutoSave' => true, 'agent' => 'Sean B',
            'application' => new Map<String, Object>{ 'track' => 'A', 'client' => client, 'agent' => 'Sean B', 'trackA' => new Map<String, Object>{ 'hasNino' => 'Forgot' } } });
        Map<String, Object> result = BP_PortalApplicationHelper.updateApplicationDetailsEnvelope(new BP_RequestWrappers.ShortApplicationDataWrapper(body));
        System.assertEquals('success', result.get('status'), String.valueOf(result));
        Basic__c after = read(b.Id);
        System.assertEquals('Ciara', after.Validation_Agent__c);
        System.assertEquals(true, after.Val_Form_Complete__c);
    }
}