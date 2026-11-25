/**
 * Audit of 22/11/2026, A5: the UK employer / UK address rows of a claim saved by Id when the form knows its rows
 * (XpPortalRows). Every test goes through the entry points the portal calls (BP_PortalApplicationHelper, with the
 * JSON the forms post) and reads the rows back, so the class also compiles and runs against the code before the fix.
 * Run there on 24/11/2026 (sandbox holding production's BP_PortalUtils, BP_RequestWrappers and BP_ResponseWrappers;
 * run 707RR00001gBXpN): 29 of the 35 tests failed. The six that passed describe what a save already did and must keep
 * doing: the two "...AsBefore" tests (a form that sends no Ids), aRowEmptiedInTheFormKeepsWhatSalesforceHas,
 * aRowEditedInTheFormAfterItWasDeletedInSalesforceIsSavedAsNew, anIdThatIsNotARowOfThisClaimIsNotBelieved (another
 * claim's row is never touched) and aBinnedRowNeverTakesARowThatOnlyHasItsName (a row the form did not load is never
 * deleted).
 * The seven tests under "second review, 24/11/2026" were also run on this package as it was before that review (name
 * alone found a row; run 707RR00001gC6x9): six failed. aStaleRowEditedTwiceIsFoundByWhatSalesforceLastGot passed: the
 * class already read every "was", it was the form that did not send the unconfirmed ones.
 * Round 4 (third review, 24/11/2026): a row is never found by its name alone, only by its picture and only among the
 * rows the portal made; a row the person emptied is deleted like a binned one; an edit never changes whose row it is.
 * The tests under "third review" were run on round 3 (production of 24/11/2026 09:30 UTC) before round 4 went up.
 * Round 5 (fourth review, 24/11/2026): nothing the form sends in its list is deleted, whatever it holds. A row that is
 * not a whole row (an employer without a name, an address without a country or a start date) is neither written nor
 * deleted; only the bin ("Removed", "Dropped") and a row whose every field the person cleared ("Dropped" with its Id and
 * pictures) delete. A Dropped row with a good Id goes by that Id only (never a second row of its picture), and only as
 * the form knew it. The five round-4 tests about an "emptied" row were rewritten to that rule; the tests under "fourth
 * review" are new. Run on round 4 (sandbox, round 4's XpPortalRows with this class; run 707RR00001gExQL): 7 of the 50
 * fail, the new behaviours (the not-whole rows x4, a team row cleared of everything, a second row of a binned row's
 * picture, the address with its start date cleared); the 43 others pass there.
 */
@IsTest
private class XpPortalRowsTest {

    private static Integer people = 0;

    private static Basic__c claim(String track) {
        people++;
        Contact c = new Contact(LastName = 'Rows' + people, Email = 'portal.rows' + people + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = 'portal.rows' + people + '@example.com';
        b.Track__c = track;
        insert b;
        return b;
    }

    // A row as it is on the claim. origin: 'short' = saved by the Short Form's Save, 'long' = by the long form,
    // anything else = the Short Form's Finish or the Claim page (no mark)
    private static Claimant_Company__c row(Id claimId, String name, Boolean partner, Boolean address, String origin) {
        Claimant_Company__c r = new Claimant_Company__c(
            Basic__c = claimId, Name = name, Is_Partner__c = partner, Is_Addresses__c = address,
            Country__c = 'United Kingdom', Country_Type__c = 'GBR', City__c = 'Leeds',
            From_Date__c = Date.newInstance(1970, 1, 5), To_Date__c = Date.newInstance(1975, 6, 30),
            Saved_By_Short_Form__c = origin == 'short', isFullForm__c = origin == 'long'
        );
        insert r;
        return r;
    }

    // A row as the forms post it: what the form shows, plus what a form that knows its rows adds
    private static Map<String, Object> sent(Id recordId, String clientKey, Boolean changed, String name, String city) {
        Map<String, Object> m = new Map<String, Object>{
            'name' => name, 'country' => 'GBR', 'postcode' => '', 'address1' => '', 'address2' => '', 'city' => city,
            'fromDate' => '1970-01-05T00:00:00.000Z', 'toDate' => '1975-06-30T00:00:00.000Z',
            'addressValidated' => null, 'verificationStatus' => null, 'wasCleansed' => false,
            'verifiedReference' => null, 'verificationDetails' => null
        };
        if (recordId != null) m.put('recordId', recordId);
        if (clientKey != null) m.put('clientKey', clientKey);
        if (changed != null) m.put('changed', changed);
        return m;
    }

    private static Map<String, Object> defaults() {
        return (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(new BP_RequestWrappers.ApplicationFullWrapper()));
    }

    // The long form's claimant section: worked in the UK, these rows, these removed (null = a form that sends no Ids)
    private static Map<String, Object> claimant(List<Object> rows, List<Object> removed) {
        Map<String, Object> c = (Map<String, Object>) defaults().get('claimant');
        c.putAll(new Map<String, Object>{ 'firstName' => 'John', 'surname' => 'Snow', 'everWorkedUK' => true, 'ukCompanies' => rows });
        if (removed != null) c.put('ukCompaniesRemoved', removed);
        return c;
    }

    private static Map<String, Object> partner(List<Object> rows, List<Object> removed) {
        Map<String, Object> p = (Map<String, Object>) defaults().get('partner');
        p.putAll(new Map<String, Object>{ 'firstName' => 'Mary', 'ukCompanies' => rows });
        if (removed != null) p.put('ukCompaniesRemoved', removed);
        return p;
    }

    private static Map<String, Object> post(Id claimId, Map<String, Object> application, Boolean autosave, Integer step) {
        Map<String, Object> body = new Map<String, Object>{
            'applicationId' => claimId, 'currentStep' => step, 'isAgentForm' => false,
            'isAutoSave' => autosave, 'isPartial' => autosave, 'application' => application
        };
        Map<String, Object> result = BP_PortalApplicationHelper.updateApplicationDetails(new BP_RequestWrappers.ApplicationDetailsDataWrapper(JSON.serialize(body)));
        System.assertEquals('success', result.get('status'), String.valueOf(result));
        // as the portal's server receives it
        return (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(result));
    }

    private static Map<String, Object> autosave(Id claimId, Map<String, Object> application) {
        return post(claimId, application, true, 2);
    }

    // The Short Form's Save / autosave (never its Finish)
    private static Map<String, Object> shortSave(Id claimId, String track, Map<String, Object> trackBody) {
        Map<String, Object> client = new Map<String, Object>{ 'firstName' => 'John', 'lastName' => 'Snow', 'email' => 'portal.rows@example.com', 'maritalStatus' => 'Married', 'everLivedUK' => true };
        String body = JSON.serialize(new Map<String, Object>{ 'applicationId' => claimId, 'isAutoSave' => true,
            'application' => new Map<String, Object>{ 'track' => track, 'client' => client, 'track' + track => trackBody } });
        Map<String, Object> result = BP_PortalApplicationHelper.updateApplicationDetailsEnvelope(new BP_RequestWrappers.ShortApplicationDataWrapper(body));
        System.assertEquals('success', result.get('status'), String.valueOf(result));
        return (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(result));
    }

    private static List<Claimant_Company__c> rows(Id claimId) {
        return [SELECT Id, Name, City__c, Is_Partner__c, Is_Addresses__c, isFullForm__c, Saved_By_Short_Form__c, From_Date__c, To_Date__c, Postcode__c, Address1__c
                FROM Claimant_Company__c WHERE Basic__c = :claimId ORDER BY Is_Addresses__c, Is_Partner__c, Name, From_Date__c, Id];
    }

    private static Set<Id> ids(List<Claimant_Company__c> rs) {
        return new Map<Id, Claimant_Company__c>(rs).keySet();
    }

    private static List<Object> answered(Map<String, Object> result, String section, String listName) {
        Map<String, Object> application = (Map<String, Object>) result.get('application');
        return (List<Object>) ((Map<String, Object>) application.get(section)).get(listName);
    }

    // ------------------------------------------------------------------------------------------- the long form

    @IsTest
    static void renameOfAShortFormEmployerUpdatesTheRow() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = row(b.Id, 'Tesko Stores', false, false, 'short');
        Claimant_Company__c rail = row(b.Id, 'British Rail', false, false, 'finish');
        Test.startTest();
        // "Did you mean ... Use it": company.name = 'Tesco Stores Ltd', then the autosave
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            sent(tesko.Id, 'k1', true, 'Tesco Stores Ltd', 'Leeds'), sent(rail.Id, 'k2', false, 'British Rail', 'Leeds') }, new List<Object>()) });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(2, after.size(), 'no second row for the renamed employer: ' + after);
        System.assertEquals(new Set<Id>{ tesko.Id, rail.Id }, ids(after), 'the same two rows, not new ones');
        System.assertEquals('British Rail', after[0].Name);
        System.assertEquals('Tesco Stores Ltd', after[1].Name);
        System.assertEquals(tesko.Id, after[1].Id);
        System.assert(after[1].Saved_By_Short_Form__c && !after[1].isFullForm__c, 'who first saved the row is kept');
    }

    @IsTest
    static void renameOnContinueOfStep2UpdatesTheRow() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = row(b.Id, 'Tesko Stores', false, false, 'finish');
        Map<String, Object> application = defaults();
        application.put('claimant', claimant(new List<Object>{ sent(tesko.Id, 'k1', true, 'Tesco Stores Ltd', 'York') }, new List<Object>()));
        Test.startTest();
        post(b.Id, application, false, 2);
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(1, after.size(), String.valueOf(after));
        System.assertEquals(tesko.Id, after[0].Id);
        System.assertEquals('Tesco Stores Ltd', after[0].Name);
        System.assertEquals('York', after[0].City__c);
    }

    @IsTest
    static void renameAndRemovalOnSendToValidation() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = row(b.Id, 'Tesko Stores', false, false, 'short');
        Claimant_Company__c rail = row(b.Id, 'British Rail', false, false, 'long');
        Claimant_Company__c rowntree = row(b.Id, 'Rowntree', true, false, 'finish');
        BP_PortalApplicationHelper.runSubmitInTests = true;
        Map<String, Object> application = defaults();
        application.put('claimant', claimant(new List<Object>{ sent(tesko.Id, 'k1', true, 'Tesco Stores Ltd', 'Leeds') }, new List<Object>{ rail.Id }));
        application.put('partner', partner(new List<Object>{ sent(rowntree.Id, 'k2', true, 'Rowntree Mackintosh', 'York') }, new List<Object>()));
        application.put('otherInformation', new Map<String, Object>{ 'isAccountant' => false });
        Test.startTest();
        post(b.Id, application, false, 9);
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(2, after.size(), String.valueOf(after));
        System.assertEquals(new Set<Id>{ tesko.Id, rowntree.Id }, ids(after));
        System.assertEquals('Tesco Stores Ltd', after[0].Name);
        System.assertEquals('Rowntree Mackintosh', after[1].Name);
        System.assert(after[1].Is_Partner__c, 'the spouse\'s row is still the spouse\'s');
    }

    @IsTest
    static void binButtonDeletesTheRowAndOnlyThatRow() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = row(b.Id, 'Tesko Stores', false, false, 'short');
        Claimant_Company__c rail = row(b.Id, 'British Rail', false, false, 'short');
        Claimant_Company__c boots = row(b.Id, 'Boots', false, false, 'finish');
        Test.startTest();
        // the first thing done after the form loaded: the bin on British Rail
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            sent(tesko.Id, 'k1', false, 'Tesko Stores', 'Leeds'), sent(boots.Id, 'k3', false, 'Boots', 'Leeds') }, new List<Object>{ rail.Id }) });
        Test.stopTest();
        System.assertEquals(new Set<Id>{ tesko.Id, boots.Id }, ids(rows(b.Id)), 'British Rail is gone, the other two are the same rows');
    }

    @IsTest
    static void aRowTheFormDidNotLoadIsNeverDeleted() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = row(b.Id, 'Tesko Stores', false, false, 'long');
        // added after the form loaded: by another tab of the long form, by the Short Form, on the Claim page
        Claimant_Company__c otherTab = row(b.Id, 'Marks & Spencer', false, false, 'long');
        Claimant_Company__c shortForm = row(b.Id, 'Boots', false, false, 'short');
        Claimant_Company__c claimPage = row(b.Id, 'Woolworths', false, false, 'page');
        Test.startTest();
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ sent(tesko.Id, 'k1', true, 'Tesco Stores', 'Leeds') }, new List<Object>()) });
        Map<String, Object> application = defaults();
        application.put('claimant', claimant(new List<Object>{ sent(tesko.Id, 'k1', true, 'Tesco Stores Ltd', 'Leeds') }, new List<Object>()));
        post(b.Id, application, false, 2);
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(new Set<Id>{ tesko.Id, otherTab.Id, shortForm.Id, claimPage.Id }, ids(after), String.valueOf(after));
        System.assertEquals('Tesco Stores Ltd', new Map<Id, Claimant_Company__c>(after).get(tesko.Id).Name);
    }

    @IsTest
    static void aNewRowIsCreatedOnceAndItsIdIsAnswered() {
        Basic__c b = claim('A');
        Test.startTest();
        Map<String, Object> first = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ sent(null, 'new-1', null, 'Marks', 'London') }, new List<Object>()) });
        List<Claimant_Company__c> created = rows(b.Id);
        System.assertEquals(1, created.size());
        System.assert(created[0].isFullForm__c, 'a new row of the long form is marked as before');
        // the answer carries the row with the form's key and the new Id
        List<Object> list1 = answered(first, 'claimant', 'ukCompanies');
        System.assertEquals(1, list1.size());
        Map<String, Object> answer = (Map<String, Object>) list1[0];
        System.assertEquals('new-1', answer.get('clientKey'), 'the form finds its row in the answer');
        System.assertEquals(String.valueOf(created[0].Id), answer.get('recordId'));
        // the name finished after the autosave, now sent with the Id
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ sent(created[0].Id, 'new-1', true, 'Marks & Spencer', 'London') }, new List<Object>()) });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(1, after.size(), 'half a name saved by the autosave is not a second row: ' + after);
        System.assertEquals(created[0].Id, after[0].Id);
        System.assertEquals('Marks & Spencer', after[0].Name);
    }

    @IsTest
    static void theSameSaveTwiceDoesNotDoubleANewRow() {
        Basic__c b = claim('A');
        Map<String, Object> application = new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            sent(null, 'new-1', null, 'Marks & Spencer', 'London'), sent(null, 'new-2', null, 'Boots', 'Hull') }, new List<Object>()) };
        Test.startTest();
        autosave(b.Id, application);
        Set<Id> first = ids(rows(b.Id));
        // the answer was lost, or the autosave fired again before it came back: the same rows, still without Ids
        Map<String, Object> second = autosave(b.Id, application);
        autosave(b.Id, application);
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(2, after.size(), String.valueOf(after));
        System.assertEquals(first, ids(after), 'the rows of the first save, not new ones');
        Set<String> keys = new Set<String>();
        for (Object o : answered(second, 'claimant', 'ukCompanies')) keys.add((String) ((Map<String, Object>) o).get('clientKey'));
        System.assertEquals(new Set<String>{ 'new-1', 'new-2' }, keys, 'the second answer names the rows too');
    }

    @IsTest
    static void twoRowsWithTheSameNameStayTwoRows() {
        Basic__c b = claim('A');
        Claimant_Company__c nhs1 = row(b.Id, 'NHS', false, false, 'short');
        Claimant_Company__c nhs2 = row(b.Id, 'NHS', false, false, 'short');
        Test.startTest();
        // the second job is renamed; two more jobs of one new name are added, and that save runs twice
        Map<String, Object> application = new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            sent(nhs1.Id, 'k1', false, 'NHS', 'Leeds'), sent(nhs2.Id, 'k2', true, 'NHS Trust', 'Hull'),
            sent(null, 'new-1', null, 'Co-op', 'York'), sent(null, 'new-2', null, 'Co-op', 'Hull') }, new List<Object>()) };
        autosave(b.Id, application);
        autosave(b.Id, application);
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(4, after.size(), String.valueOf(after));
        Map<Id, Claimant_Company__c> byId = new Map<Id, Claimant_Company__c>(after);
        System.assertEquals('NHS', byId.get(nhs1.Id).Name);
        System.assertEquals('NHS Trust', byId.get(nhs2.Id).Name);
        System.assertEquals('Hull', byId.get(nhs2.Id).City__c);
        System.assertEquals('Co-op', after[0].Name);
        System.assertEquals('Co-op', after[1].Name);
        System.assertEquals(new Set<String>{ 'York', 'Hull' }, new Set<String>{ after[0].City__c, after[1].City__c }, 'each new row kept its own details');
    }

    @IsTest
    static void spouseRowsAndClaimantRowsAreKeptApart() {
        Basic__c b = claim('B');
        Claimant_Company__c mine = row(b.Id, 'Rowntree', false, false, 'finish');
        Claimant_Company__c his = row(b.Id, 'Rowntree', true, false, 'finish');
        Test.startTest();
        // the claimant's list names the spouse's row as removed and as one of its own: neither is believed
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            sent(mine.Id, 'k1', false, 'Rowntree', 'Leeds'), sent(his.Id, 'k9', false, 'Rowntree', 'Leeds') }, new List<Object>{ his.Id }) });
        List<Claimant_Company__c> afterClaimant = rows(b.Id);
        System.assertEquals(new Set<Id>{ mine.Id, his.Id }, ids(afterClaimant), String.valueOf(afterClaimant));
        // the spouse's list renames the spouse's row; Continue on step 3 saves it
        Map<String, Object> application = defaults();
        application.put('partner', partner(new List<Object>{ sent(his.Id, 'k2', true, 'Rowntree Mackintosh', 'York') }, new List<Object>{ mine.Id }));
        post(b.Id, application, false, 3);
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(new Set<Id>{ mine.Id, his.Id }, ids(after), String.valueOf(after));
        Map<Id, Claimant_Company__c> byId = new Map<Id, Claimant_Company__c>(after);
        System.assertEquals('Rowntree', byId.get(mine.Id).Name, 'the claimant\'s row is not the spouse\'s to remove or rename');
        System.assert(!byId.get(mine.Id).Is_Partner__c);
        System.assertEquals('Rowntree Mackintosh', byId.get(his.Id).Name);
        System.assert(byId.get(his.Id).Is_Partner__c);
    }

    @IsTest
    static void addressRowsAreNotTheEmployerListsToTouch() {
        Basic__c b = claim('A');
        Claimant_Company__c employer = row(b.Id, 'United Kingdom', false, false, 'finish');
        Claimant_Company__c address = row(b.Id, 'United Kingdom', false, true, 'finish');
        Test.startTest();
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            sent(employer.Id, 'k1', true, 'UK Coal', 'Leeds'), sent(address.Id, 'k2', true, 'Not an employer', 'Hull') }, new List<Object>{ address.Id }) });
        Test.stopTest();
        Map<Id, Claimant_Company__c> byId = new Map<Id, Claimant_Company__c>(rows(b.Id));
        System.assert(byId.containsKey(address.Id), 'the UK address row is still there');
        System.assertEquals('United Kingdom', byId.get(address.Id).Name);
        System.assertEquals('Leeds', byId.get(address.Id).City__c);
        System.assert(byId.get(address.Id).Is_Addresses__c);
        System.assertEquals('UK Coal', byId.get(employer.Id).Name);
    }

    @IsTest
    static void aRowCorrectedInSalesforceWhileTheFormWasOpenIsKept() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = row(b.Id, 'Tesko Stores', false, false, 'short');
        Claimant_Company__c rail = row(b.Id, 'British Rail', false, false, 'short');
        // the form loaded both; then the validation agent corrects one in the IPCBR1 Editor and deletes the other
        update new Claimant_Company__c(Id = tesko.Id, Name = 'Tesco Stores Ltd', City__c = 'Cheshunt');
        delete rail;
        Map<String, Object> application = defaults();
        // the client changes something else on the page and presses Continue: both rows go back as loaded, untouched
        application.put('claimant', claimant(new List<Object>{
            sent(tesko.Id, 'k1', false, 'Tesko Stores', 'Leeds'), sent(rail.Id, 'k2', false, 'British Rail', 'Leeds') }, new List<Object>()));
        Test.startTest();
        post(b.Id, application, false, 2);
        autosave(b.Id, new Map<String, Object>{ 'claimant' => application.get('claimant') });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(1, after.size(), 'the deleted row is not brought back, the corrected one is not doubled: ' + after);
        System.assertEquals(tesko.Id, after[0].Id);
        System.assertEquals('Tesco Stores Ltd', after[0].Name, 'the correction made in Salesforce stays');
        System.assertEquals('Cheshunt', after[0].City__c);
    }

    @IsTest
    static void aRowEditedInTheFormAfterItWasDeletedInSalesforceIsSavedAsNew() {
        Basic__c b = claim('A');
        Claimant_Company__c rail = row(b.Id, 'British Rail', false, false, 'short');
        Id gone = rail.Id;
        delete rail;
        Test.startTest();
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ sent(gone, 'k1', true, 'British Rail Engineering', 'Derby') }, new List<Object>{ gone }) });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(1, after.size(), 'what the person typed is not lost: ' + after);
        System.assertEquals('British Rail Engineering', after[0].Name);
        System.assertEquals('Derby', after[0].City__c);
    }

    @IsTest
    static void aRowEmptiedInTheFormKeepsWhatSalesforceHas() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = row(b.Id, 'Tesko Stores', false, false, 'short');
        Test.startTest();
        // the name cleared by a form that does not say what the row was (round 5: whatever it says, a row that is not a
        // whole row is never deleted, see aRowThatIsNotWholeIsNeitherWrittenNorDeleted), and "Ever worked in the UK?" No
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ sent(tesko.Id, 'k1', true, '', 'Leeds') }, new List<Object>()) });
        Map<String, Object> no = claimant(new List<Object>(), new List<Object>{ tesko.Id });
        no.put('everWorkedUK', false);
        autosave(b.Id, new Map<String, Object>{ 'claimant' => no });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(1, after.size(), String.valueOf(after));
        System.assertEquals('Tesko Stores', after[0].Name, 'as before: a row without a name is not a row, and No keeps the list');
    }

    @IsTest
    static void anIdThatIsNotARowOfThisClaimIsNotBelieved() {
        Basic__c b = claim('A');
        Basic__c other = claim('A');
        Claimant_Company__c theirs = row(other.Id, 'Their Employer', false, false, 'short');
        // a row of another claim, the claim's own Id and a text that is no Id, as recordId and in the removed list
        Map<String, Object> odd = sent(null, 'k3', true, 'Third', 'Leeds');
        odd.put('recordId', 'not-an-id');
        Test.startTest();
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            sent(theirs.Id, 'k1', true, 'First', 'Leeds'), sent(b.Id, 'k2', true, 'Second', 'Leeds'), odd },
            new List<Object>{ theirs.Id, 'not-an-id', '', b.Id }) });
        Test.stopTest();
        List<Claimant_Company__c> theirRows = rows(other.Id);
        System.assertEquals(1, theirRows.size(), 'the other claim keeps its row');
        System.assertEquals(theirs.Id, theirRows[0].Id);
        System.assertEquals('Their Employer', theirRows[0].Name, 'and nobody renamed it');
        List<Claimant_Company__c> mine = rows(b.Id);
        System.assertEquals(3, mine.size(), 'what was typed is saved on this claim, as new rows: ' + mine);
        System.assertEquals('First', mine[0].Name);
        System.assertEquals('Second', mine[1].Name);
        System.assertEquals('Third', mine[2].Name);
    }

    // ------------------------------------------------------------------------------------------- review of 24/11/2026

    // The clientKey -> recordId pairs of a list in an answer
    private static Map<String, String> keysOf(Map<String, Object> result, String section, String listName) {
        Map<String, String> out = new Map<String, String>();
        for (Object o : answered(result, section, listName)) {
            Map<String, Object> answer = (Map<String, Object>) o;
            if (answer.get('clientKey') != null) out.put((String) answer.get('clientKey'), (String) answer.get('recordId'));
        }
        return out;
    }

    @IsTest
    static void theAnswerNamesTheNewRowOfAStaleOne() {
        Basic__c b = claim('A');
        Claimant_Company__c boots = row(b.Id, 'Boots', false, false, 'short');
        Id gone = boots.Id;
        delete boots;
        Test.startTest();
        // the team deleted the row; the form, still showing it, sends it edited under the Id it knows
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ sent(gone, 'k-boots', true, 'Boots', 'Derby') }, new List<Object>()) });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(1, after.size(), String.valueOf(after));
        System.assertNotEquals(gone, after[0].Id);
        // the form has to learn the row's new Id from the answer, or its next save could not find the row
        System.assertEquals(String.valueOf(after[0].Id), keysOf(result, 'claimant', 'ukCompanies').get('k-boots'), 'the answer names the new row with the form\'s key');
    }

    @IsTest
    static void aRowBuiltAgainByAFormWithoutIdsIsFoundAgain() {
        Basic__c b = claim('A');
        Claimant_Company__c boots = row(b.Id, 'Boots', false, false, 'short');
        Claimant_Company__c tesco = row(b.Id, 'Tesco', false, false, 'short');
        Id oldBoots = boots.Id;
        Id oldTesco = tesco.Id;
        // a tab of the portal of before saves the page: every row deleted and created again, by name
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ sent(null, null, null, 'Boots', 'Leeds'), sent(null, null, null, 'Tesco', 'Leeds') }, null) });
        Map<String, Claimant_Company__c> rebuilt = new Map<String, Claimant_Company__c>();
        for (Claimant_Company__c r : rows(b.Id)) rebuilt.put(r.Name, r);
        System.assertNotEquals(oldBoots, rebuilt.get('Boots').Id, 'the old path made the rows again');
        Test.startTest();
        // the new form still holds the old Ids: Boots renamed (it says what the row was), Tesco untouched
        Map<String, Object> renamed = sent(oldBoots, 'k-boots', true, 'Boots UK Ltd', 'Nottingham');
        renamed.put('was', new List<Object>{ sent(null, null, null, 'Boots', 'Leeds') });
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            renamed, sent(oldTesco, 'k-tesco', false, 'Tesco', 'Leeds') }, new List<Object>()) });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(2, after.size(), 'renamed in place, not doubled: ' + after);
        Map<Id, Claimant_Company__c> byId = new Map<Id, Claimant_Company__c>(after);
        System.assertEquals('Boots UK Ltd', byId.get(rebuilt.get('Boots').Id).Name, 'found by what it was');
        System.assertEquals('Leeds', byId.get(rebuilt.get('Tesco').Id).City__c, 'the untouched row is as it was');
        Map<String, String> keys = keysOf(result, 'claimant', 'ukCompanies');
        System.assertEquals(String.valueOf(rebuilt.get('Boots').Id), keys.get('k-boots'));
        System.assertEquals(String.valueOf(rebuilt.get('Tesco').Id), keys.get('k-tesco'), 'the form is told the new Id of the untouched row too');
    }

    @IsTest
    static void aNewRowRenamedBeforeItsIdArrivedStaysOneRow() {
        Basic__c b = claim('A');
        Test.startTest();
        // "Marks" is saved; the answer is lost (or still on its way); the name is finished and saved again without an Id
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ sent(null, 'new-1', null, 'Marks', 'London') }, new List<Object>()) });
        Id first = rows(b.Id)[0].Id;
        Map<String, Object> finished = sent(null, 'new-1', null, 'Marks & Spencer', 'London');
        finished.put('was', new List<Object>{ sent(null, null, null, 'Marks', 'London') });
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ finished }, new List<Object>()) });
        // and once more with two earlier states, the one Salesforce holds being the older
        Map<String, Object> again = sent(null, 'new-1', null, 'M&S', 'London');
        again.put('was', new List<Object>{ sent(null, null, null, 'Marks and Sparks', 'London'), sent(null, null, null, 'Marks & Spencer', 'London') });
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ again }, new List<Object>()) });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(1, after.size(), 'one employer typed, one row: ' + after);
        System.assertEquals(first, after[0].Id);
        System.assertEquals('M&S', after[0].Name);
        System.assertEquals(String.valueOf(first), keysOf(result, 'claimant', 'ukCompanies').get('new-1'));
    }

    @IsTest
    static void aNewRowBinnedBeforeItsIdArrivedIsDeleted() {
        Basic__c b = claim('B');
        Claimant_Company__c keep = row(b.Id, 'Boots', false, false, 'short');
        Test.startTest();
        // the claimant's "Marks" and the spouse's "Rowntree" are saved, the answer is lost, both are binned
        Map<String, Object> application = defaults();
        application.put('claimant', claimant(new List<Object>{ sent(keep.Id, 'k1', false, 'Boots', 'Leeds'), sent(null, 'new-1', null, 'Marks', 'London') }, new List<Object>()));
        application.put('partner', partner(new List<Object>{ sent(null, 'new-2', null, 'Rowntree', 'York') }, new List<Object>()));
        post(b.Id, application, false, 2);
        System.assertEquals(3, rows(b.Id).size());
        Map<String, Object> mine = claimant(new List<Object>{ sent(keep.Id, 'k1', false, 'Boots', 'Leeds') }, new List<Object>());
        // dropped rows: found, they are deleted; not found (never saved, or deleted already), nothing is created
        mine.put('ukCompaniesDropped', new List<Object>{ sent(null, null, null, 'Marks', 'London'), sent(null, null, null, 'Never Saved', 'London'), sent(null, null, null, 'Boots', 'Leeds') });
        Map<String, Object> theirs = partner(new List<Object>(), new List<Object>());
        Map<String, Object> wasRowntree = sent(null, null, null, 'Rowntree Mackintosh', 'York');
        wasRowntree.put('was', new List<Object>{ sent(null, null, null, 'Rowntree', 'York') });
        theirs.put('ukCompaniesDropped', new List<Object>{ wasRowntree });
        application.put('claimant', mine);
        application.put('partner', theirs);
        post(b.Id, application, false, 2);
        post(b.Id, application, false, 2);
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(1, after.size(), 'the two binned rows are gone and nothing was created: ' + after);
        System.assertEquals(keep.Id, after[0].Id, 'a row the form still shows is never taken for one it binned, whatever its name');
    }

    @IsTest
    static void shortFormRowsFoundByWhatTheyWereAndDropped() {
        Basic__c b = claim('A');
        Test.startTest();
        Map<String, Object> flat = sent(null, 'a-1', null, null, 'Hull');
        flat.putAll(new Map<String, Object>{ 'address1' => '2 Dock Road', 'postcode' => 'HU1 1AA' });
        shortSave(b.Id, 'A', new Map<String, Object>{ 'hasNino' => 'Forgot',
            'employers' => new List<Object>{ sent(null, 'e-1', null, 'Boots', 'Hull'), sent(null, 'e-2', null, 'Tesco', 'Leeds') }, 'employersRemoved' => new List<Object>(),
            'addresses' => new List<Object>{ flat }, 'addressesRemoved' => new List<Object>() });
        Set<Id> first = ids(rows(b.Id));
        System.assertEquals(3, first.size());
        // no answer came: the address gets its postcode corrected, Boots is renamed, Tesco is binned
        Map<String, Object> corrected = flat.clone();
        corrected.put('postcode', 'HU1 2BB');
        corrected.put('was', new List<Object>{ flat });
        Map<String, Object> renamed = sent(null, 'e-1', null, 'Boots UK', 'Hull');
        renamed.put('was', new List<Object>{ sent(null, null, null, 'Boots', 'Hull') });
        shortSave(b.Id, 'A', new Map<String, Object>{ 'hasNino' => 'Forgot',
            'employers' => new List<Object>{ renamed }, 'employersRemoved' => new List<Object>(), 'employersDropped' => new List<Object>{ sent(null, null, null, 'Tesco', 'Leeds') },
            'addresses' => new List<Object>{ corrected }, 'addressesRemoved' => new List<Object>(), 'addressesDropped' => new List<Object>() });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(2, after.size(), String.valueOf(after));
        System.assert(first.containsAll(ids(after)), 'the rows of the first Save, no new one');
        System.assertEquals('Boots UK', after[0].Name);
        System.assertEquals('HU1 2BB', after[1].Postcode__c);
        System.assert(after[1].Is_Addresses__c);
    }

    @IsTest
    static void theSameIdOnTwoRowsAndAnIdBothSentAndRemoved() {
        Basic__c b = claim('A');
        Claimant_Company__c tesco = row(b.Id, 'Tesco', false, false, 'short');
        Claimant_Company__c boots = row(b.Id, 'Boots', false, false, 'short');
        Test.startTest();
        // the first row carrying an Id is that row; a second one with the same Id is a row of its own.
        // An Id that is on a row of the form and in the removed list: the form shows the row, it stays.
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            sent(tesco.Id, 'k1', true, 'Tesco Stores', 'Leeds'), sent(tesco.Id, 'k2', true, 'Tesco Express', 'Hull'), sent(tesco.Id, 'k3', false, 'Tesco', 'Leeds'),
            sent(boots.Id, 'k4', true, 'Boots UK', 'Hull') }, new List<Object>{ boots.Id, tesco.Id }) });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(3, after.size(), String.valueOf(after));
        Map<Id, Claimant_Company__c> byId = new Map<Id, Claimant_Company__c>(after);
        System.assertEquals('Tesco Stores', byId.get(tesco.Id).Name);
        System.assertEquals('Boots UK', byId.get(boots.Id).Name, 'sent and removed: kept, and saved');
        Map<String, String> keys = keysOf(result, 'claimant', 'ukCompanies');
        System.assertEquals(String.valueOf(tesco.Id), keys.get('k1'));
        System.assertNotEquals(null, keys.get('k2'), 'the second row is saved as a row of its own');
        System.assertNotEquals(String.valueOf(tesco.Id), keys.get('k2'));
        System.assertEquals(null, keys.get('k3'), 'the untouched third is not a row');
    }

    @IsTest
    static void claimantRowsWithIdsAndSpouseRowsWithout() {
        Basic__c b = claim('B');
        Claimant_Company__c mine = row(b.Id, 'Tesko Stores', false, false, 'short');
        Claimant_Company__c his = row(b.Id, 'Rowntree', true, false, 'long');
        Claimant_Company__c hisOther = row(b.Id, 'Terrys', true, false, 'short');
        Map<String, Object> application = defaults();
        // the claimant's list from a form that knows its rows, the spouse's list as the portal of before sends it
        application.put('claimant', claimant(new List<Object>{ sent(mine.Id, 'k1', true, 'Tesco Stores Ltd', 'Leeds') }, new List<Object>()));
        application.put('partner', partner(new List<Object>{ sent(null, null, null, 'Rowntree Mackintosh', 'York') }, null));
        Test.startTest();
        post(b.Id, application, false, 2);
        autosave(b.Id, new Map<String, Object>{ 'claimant' => application.get('claimant'), 'partner' => application.get('partner') });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(3, after.size(), String.valueOf(after));
        System.assertEquals(mine.Id, after[0].Id, 'the claimant\'s row by its Id');
        System.assertEquals('Tesco Stores Ltd', after[0].Name);
        // the old path for the spouse: its own row replaced by the renamed one, the Short Form row left
        System.assertEquals('Rowntree Mackintosh', after[1].Name);
        System.assert(after[1].isFullForm__c && after[1].Is_Partner__c);
        System.assertEquals(hisOther.Id, after[2].Id);
        System.assert(!ids(after).contains(his.Id));
    }

    @IsTest
    static void textsThatLookLikeIdsDoNotStopTheSave() {
        Basic__c b = claim('A');
        Claimant_Company__c tesco = row(b.Id, 'Tesco', false, false, 'short');
        Claimant_Company__c boots = row(b.Id, 'Boots', false, false, 'short');
        String fifteen = String.valueOf(tesco.Id).left(15);
        // shaped like an Id, of no object this org has
        Map<String, Object> unknown = sent(null, 'k2', true, 'Marks', 'London');
        unknown.put('recordId', '0ZZ000000000001AAA');
        Map<String, Object> short15 = sent(null, 'k1', true, 'Tesco Stores', 'Leeds');
        short15.put('recordId', fifteen);
        Test.startTest();
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ short15, unknown, sent(boots.Id, 'k3', false, 'Boots', 'Leeds') },
            new List<Object>{ '0ZZ000000000001AAA', 'zzz000000000001', String.valueOf(boots.Id).left(15) + 'zzz', '   ', String.valueOf(b.Id).left(15) }) });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(3, after.size(), String.valueOf(after));
        Map<Id, Claimant_Company__c> byId = new Map<Id, Claimant_Company__c>(after);
        System.assertEquals('Tesco Stores', byId.get(tesco.Id).Name, 'the 15-character Id is the row');
        System.assert(byId.containsKey(boots.Id));
        System.assertEquals(String.valueOf(tesco.Id), keysOf(result, 'claimant', 'ukCompanies').get('k1'));
    }

    // ------------------------------------------------------------------------------------------- second review, 24/11/2026

    // A row on the claim with its own town and dates (the helper row() gives every row the same ones)
    private static Claimant_Company__c rowAt(Id claimId, String name, String city, Integer fromYear, Boolean partner, String origin) {
        Claimant_Company__c r = new Claimant_Company__c(
            Basic__c = claimId, Name = name, Is_Partner__c = partner, Is_Addresses__c = false,
            Country__c = 'United Kingdom', Country_Type__c = 'GBR', City__c = city,
            From_Date__c = Date.newInstance(fromYear, 1, 1), To_Date__c = Date.newInstance(fromYear + 1, 1, 1),
            Saved_By_Short_Form__c = origin == 'short', isFullForm__c = origin == 'long'
        );
        insert r;
        return r;
    }

    // The same row as a form posts it
    private static Map<String, Object> sentAt(Id recordId, String clientKey, Boolean changed, String name, String city, Integer fromYear) {
        Map<String, Object> m = sent(recordId, clientKey, changed, name, city);
        m.put('fromDate', fromYear == null ? '' : fromYear + '-01-01T00:00:00.000Z');
        m.put('toDate', fromYear == null ? '' : (fromYear + 1) + '-01-01T00:00:00.000Z');
        return m;
    }

    private static Map<String, String> cityOf(List<Claimant_Company__c> rs) {
        Map<String, String> out = new Map<String, String>();
        for (Claimant_Company__c r : rs) out.put(r.Id, r.Name + '/' + r.City__c + '/' + (r.From_Date__c == null ? null : String.valueOf(r.From_Date__c.year())));
        return out;
    }

    @IsTest
    static void aBinnedRowNeverTakesARowThatOnlyHasItsName() {
        Basic__c b = claim('A');
        Claimant_Company__c boots = row(b.Id, 'Boots', false, false, 'short');
        // added on the Claim page after the form loaded: the form never saw it
        Claimant_Company__c team = rowAt(b.Id, 'NHS', 'Leeds', 1984, false, 'page');
        Test.startTest();
        // the form typed "NHS" (nothing else), binned it, and is not sure Salesforce ever had it
        Map<String, Object> mine = claimant(new List<Object>{ sent(boots.Id, 'k1', false, 'Boots', 'Leeds') }, new List<Object>());
        Map<String, Object> wasNhs = sentAt(null, null, null, 'N.H.S.', null, null);
        wasNhs.put('was', new List<Object>{ sentAt(null, null, null, 'NHS', null, null) });
        mine.put('ukCompaniesDropped', new List<Object>{ sentAt(null, null, null, 'NHS', null, null), wasNhs });
        autosave(b.Id, new Map<String, Object>{ 'claimant' => mine });
        Map<String, Object> application = defaults();
        application.put('claimant', mine);
        post(b.Id, application, false, 2);
        Test.stopTest();
        Map<String, String> after = cityOf(rows(b.Id));
        System.assertEquals(2, after.size(), String.valueOf(after));
        System.assertEquals('NHS/Leeds/1984', after.get(team.Id), 'the employer the team added is still there, as it was');
    }

    @IsTest
    static void aRowTypedNewIsNotPutOnARowThatOnlyHasItsName() {
        Basic__c b = claim('A');
        Claimant_Company__c boots = row(b.Id, 'Boots', false, false, 'short');
        Claimant_Company__c team = rowAt(b.Id, 'NHS', 'Leeds', 1984, false, 'page');
        Test.startTest();
        // "NHS" typed in the form, nothing else yet; saved twice (the first answer never came)
        Map<String, Object> application = new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            sent(boots.Id, 'k1', false, 'Boots', 'Leeds'), sentAt(null, 'new-1', null, 'NHS', null, null) }, new List<Object>()) };
        autosave(b.Id, application);
        Map<String, Object> result = autosave(b.Id, application);
        List<Claimant_Company__c> saved = rows(b.Id);
        System.assertEquals(3, saved.size(), 'the form\'s row beside the team\'s, once: ' + saved);
        System.assertEquals('NHS/Leeds/1984', cityOf(saved).get(team.Id), 'the team\'s row keeps its town and dates');
        String mineId = keysOf(result, 'claimant', 'ukCompanies').get('new-1');
        System.assertNotEquals(String.valueOf(team.Id), mineId);
        // binned before its Id arrived: the form's own row goes, by its picture; the team's stays
        Map<String, Object> binned = claimant(new List<Object>{ sent(boots.Id, 'k1', false, 'Boots', 'Leeds') }, new List<Object>());
        binned.put('ukCompaniesDropped', new List<Object>{ sentAt(null, null, null, 'NHS', null, null) });
        autosave(b.Id, new Map<String, Object>{ 'claimant' => binned });
        Test.stopTest();
        Map<String, String> after = cityOf(rows(b.Id));
        System.assertEquals(2, after.size(), String.valueOf(after));
        System.assertEquals('NHS/Leeds/1984', after.get(team.Id));
        System.assert(!after.containsKey(mineId), 'the row the form typed and binned is gone');
    }

    @IsTest
    static void twoRowsOfOneNameWithStaleIdsEachFoundByItsPicture() {
        Basic__c b = claim('A');
        Claimant_Company__c leeds = rowAt(b.Id, 'NHS', 'Leeds', 1984, false, 'long');
        Claimant_Company__c hull = rowAt(b.Id, 'NHS', 'Hull', 1986, false, 'long');
        Id oldLeeds = leeds.Id;
        Id oldHull = hull.Id;
        // a tab of the portal of before saves the page: both rows deleted and created again
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            sentAt(null, null, null, 'NHS', 'Leeds', 1984), sentAt(null, null, null, 'NHS', 'Hull', 1986) }, null) });
        Map<String, Id> rebuilt = new Map<String, Id>();
        for (Claimant_Company__c r : rows(b.Id)) rebuilt.put(r.City__c, r.Id);
        System.assertNotEquals(oldHull, rebuilt.get('Hull'));
        Test.startTest();
        // this form loaded them in the other order and corrects Hull to York
        Map<String, Object> york = sentAt(oldHull, 'k-hull', true, 'NHS', 'York', 1986);
        york.put('was', new List<Object>{ sentAt(null, null, null, 'NHS', 'Hull', 1986) });
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            york, sentAt(oldLeeds, 'k-leeds', false, 'NHS', 'Leeds', 1984) }, new List<Object>()) });
        Test.stopTest();
        Map<String, String> after = cityOf(rows(b.Id));
        System.assertEquals(2, after.size(), String.valueOf(after));
        System.assertEquals('NHS/York/1986', after.get(rebuilt.get('Hull')), 'the correction is on the 1986 job');
        System.assertEquals('NHS/Leeds/1984', after.get(rebuilt.get('Leeds')), 'the 1984 job is untouched: no employer lost');
        Map<String, String> keys = keysOf(result, 'claimant', 'ukCompanies');
        System.assertEquals(String.valueOf(rebuilt.get('Hull')), keys.get('k-hull'));
        System.assertEquals(String.valueOf(rebuilt.get('Leeds')), keys.get('k-leeds'));
    }

    @IsTest
    static void twoNewRowsOfOneNameOneBinned() {
        Basic__c b = claim('A');
        Test.startTest();
        // two jobs at "NHS" typed and saved; the answer never came; the Leeds one is binned
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            sentAt(null, 'new-1', null, 'NHS', 'Leeds', null), sentAt(null, 'new-2', null, 'NHS', 'Hull', null) }, new List<Object>()) });
        Map<String, Id> first = new Map<String, Id>();
        for (Claimant_Company__c r : rows(b.Id)) first.put(r.City__c, r.Id);
        Map<String, Object> mine = claimant(new List<Object>{ sentAt(null, 'new-2', null, 'NHS', 'Hull', null) }, new List<Object>());
        mine.put('ukCompaniesDropped', new List<Object>{ sentAt(null, null, null, 'NHS', 'Leeds', null) });
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => mine });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(1, after.size(), String.valueOf(after));
        System.assertEquals(first.get('Hull'), after[0].Id, 'the Hull row is the Hull row, the Leeds one was the one deleted');
        System.assertEquals(String.valueOf(first.get('Hull')), keysOf(result, 'claimant', 'ukCompanies').get('new-2'));
    }

    @IsTest
    static void aStaleRowIsNeverFoundByItsNameAlone() {
        Basic__c b = claim('A');
        Claimant_Company__c tesco = rowAt(b.Id, 'Tesco', 'Leeds', 1970, false, 'short');
        Claimant_Company__c nhs1 = rowAt(b.Id, 'NHS', 'Leeds', 1984, false, 'short');
        Claimant_Company__c nhs2 = rowAt(b.Id, 'NHS', 'Hull', 1986, false, 'short');
        Id staleTesco = tesco.Id;
        Id staleNhs = nhs1.Id;
        // the three rows are made again elsewhere, each with a detail changed: no picture the form holds is on the claim
        delete new List<Claimant_Company__c>{ tesco, nhs1, nhs2 };
        Claimant_Company__c tescoNow = rowAt(b.Id, 'Tesco', 'Cheshunt', 1970, false, 'long');
        Claimant_Company__c nhsA = rowAt(b.Id, 'NHS', 'Bradford', 1984, false, 'long');
        Claimant_Company__c nhsB = rowAt(b.Id, 'NHS', 'Goole', 1986, false, 'long');
        Test.startTest();
        Map<String, Object> renamed = sentAt(staleTesco, 'k-tesco', true, 'Tesco Stores Ltd', 'Leeds', 1970);
        renamed.put('was', new List<Object>{ sentAt(null, null, null, 'Tesco', 'Leeds', 1970) });
        Map<String, Object> edited = sentAt(staleNhs, 'k-nhs', true, 'NHS', 'York', 1984);
        edited.put('was', new List<Object>{ sentAt(null, null, null, 'NHS', 'Leeds', 1984) });
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ renamed, edited }, new List<Object>()) });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        Map<String, String> seen = cityOf(after);
        // round 4: never by the name alone, not even when one row of that name is left (it may be a row this form never
        // loaded: review of 24/11/2026, round 3). Each edit is a row of its own; nothing made elsewhere is overwritten
        System.assertEquals('Tesco/Cheshunt/1970', seen.get(tescoNow.Id), 'the Tesco made elsewhere is not overwritten');
        System.assertEquals('NHS/Bradford/1984', seen.get(nhsA.Id), 'neither NHS row is overwritten');
        System.assertEquals('NHS/Goole/1986', seen.get(nhsB.Id));
        System.assertEquals(5, after.size(), 'the renamed Tesco and the edited NHS job are rows of their own: ' + after);
        Map<String, String> keys = keysOf(result, 'claimant', 'ukCompanies');
        System.assertEquals('Tesco Stores Ltd/Leeds/1970', seen.get(keys.get('k-tesco')));
        System.assertEquals('NHS/York/1984', seen.get(keys.get('k-nhs')));
    }

    @IsTest
    static void shortFormNeverPutsOnePersonsRowOnTheOthers() {
        Basic__c b = claim('B');
        // husband and wife both worked for "NHS"; the Short Form of track B shows the two rows in one list
        Claimant_Company__c wife = rowAt(b.Id, 'NHS', 'Leeds', 1984, false, 'page');
        Claimant_Company__c husband = rowAt(b.Id, 'NHS', 'Hull', 1986, true, 'short');
        Id staleWife = wife.Id;
        Id staleHusband = husband.Id;
        // the husband's row is made again by another tab, the wife's is deleted on the Claim page
        delete new List<Claimant_Company__c>{ wife, husband };
        Claimant_Company__c husbandNow = rowAt(b.Id, 'NHS', 'Hull', 1986, true, 'short');
        Test.startTest();
        Map<String, Object> body = new Map<String, Object>{ 'husbandFirstName' => 'Bob', 'sameAddress' => true,
            'employers' => new List<Object>{ sentAt(staleWife, 'k-wife', false, 'NHS', 'Leeds', 1984), sentAt(staleHusband, 'k-husband', false, 'NHS', 'Hull', 1986) },
            'employersRemoved' => new List<Object>(), 'addresses' => new List<Object>(), 'addressesRemoved' => new List<Object>() };
        Map<String, String> keys = keysOf(shortSave(b.Id, 'B', body), 'trackB', 'employers');
        System.assertEquals(String.valueOf(husbandNow.Id), keys.get('k-husband'), 'the husband\'s row is found again by its picture');
        System.assertEquals(null, keys.get('k-wife'), 'the wife\'s row is gone: it is not the husband\'s');
        // the wife's row edited in the form
        Map<String, Object> derby = sentAt(staleWife, 'k-wife', true, 'NHS', 'Derby', 1984);
        derby.put('was', new List<Object>{ sentAt(null, null, null, 'NHS', 'Leeds', 1984) });
        body.put('employers', new List<Object>{ derby, sentAt(husbandNow.Id, 'k-husband', false, 'NHS', 'Hull', 1986) });
        shortSave(b.Id, 'B', body);
        // and once more, the husband's Id stale again and first in the list: still not by name
        body.put('employers', new List<Object>{ derby, sentAt(staleHusband, 'k-husband', false, 'NHS', 'Hull', 1986) });
        shortSave(b.Id, 'B', body);
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        Map<String, String> seen = cityOf(after);
        System.assertEquals('NHS/Hull/1986', seen.get(husbandNow.Id), 'the husband\'s job keeps its town and dates');
        System.assertEquals(2, after.size(), 'the wife\'s edited job is saved as a row of its own: ' + after);
    }

    @IsTest
    static void aStaleRowEditedTwiceIsFoundByWhatSalesforceLastGot() {
        Basic__c b = claim('A');
        Claimant_Company__c boots = rowAt(b.Id, 'Boots', 'Hull', 1981, false, 'short');
        Id stale = boots.Id;
        // the row is made again elsewhere (new Id); the form still holds the old one
        delete boots;
        Claimant_Company__c now = rowAt(b.Id, 'Boots', 'Hull', 1981, false, 'long');
        Test.startTest();
        // first rename: found by what it was; the answer never reaches the form, which keeps the old Id
        Map<String, Object> first = sentAt(stale, 'k1', true, 'Boots UK', 'Hull', 1981);
        first.put('was', new List<Object>{ sentAt(null, null, null, 'Boots', 'Hull', 1981) });
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ first }, new List<Object>()) });
        // second rename: what Salesforce last got (not confirmed) comes first, then what was last confirmed
        Map<String, Object> second = sentAt(stale, 'k1', true, 'Boots the Chemist', 'Hull', 1981);
        second.put('was', new List<Object>{ sentAt(null, null, null, 'Boots UK', 'Hull', 1981), sentAt(null, null, null, 'Boots', 'Hull', 1981) });
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ second }, new List<Object>()) });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(1, after.size(), 'one employer, one row: ' + after);
        System.assertEquals(now.Id, after[0].Id);
        System.assertEquals('Boots the Chemist', after[0].Name);
        System.assertEquals(String.valueOf(now.Id), keysOf(result, 'claimant', 'ukCompanies').get('k1'));
    }

    @IsTest
    static void theDetailsAnswerCarriesEachRowsId() {
        Basic__c b = claim('A');
        Claimant_Company__c mine = row(b.Id, 'Tesko Stores', false, false, 'short');
        Claimant_Company__c his = row(b.Id, 'Rowntree', true, false, 'finish');
        Test.startTest();
        Map<String, Object> result = BP_PortalApplicationHelper.getApplicationDetail(
            new BP_RequestWrappers.ApplicationDetailsDataWrapper(JSON.serialize(new Map<String, Object>{ 'applicationId' => b.Id, 'isAgentForm' => false })));
        Test.stopTest();
        Map<String, Object> answer = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(result));
        Map<String, Object> claimantRow = (Map<String, Object>) answered(answer, 'claimant', 'ukCompanies')[0];
        Map<String, Object> partnerRow = (Map<String, Object>) answered(answer, 'partner', 'ukCompanies')[0];
        System.assertEquals(String.valueOf(mine.Id), claimantRow.get('recordId'));
        System.assertEquals(String.valueOf(his.Id), partnerRow.get('recordId'));
        System.assertEquals(null, claimantRow.get('clientKey'), 'the form\'s own key only comes back with a save');
    }

    // ------------------------------------------------------------------------------------------- third review, 24/11/2026

    private static User team;

    // A row a member of the team adds on the Claim page: made by another user than the one the portal runs as
    private static User teamUser() {
        if (team == null) {
            Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
            String key = String.valueOf(Math.abs(Crypto.getRandomInteger()));
            team = new User(
                LastName = 'Team ' + key, Alias = ('tm' + key).left(8), Email = 'portal.rows.team' + key + '@example.com',
                Username = 'portal.rows.team.' + key + '@example.com.xptest', ProfileId = p.Id, TimeZoneSidKey = 'Europe/Dublin',
                LocaleSidKey = 'en_IE_EURO', EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US'
            );
            System.runAs(new User(Id = UserInfo.getUserId())) {
                insert team;
            }
        }
        return team;
    }

    private static Claimant_Company__c teamRow(Id claimId, String name, String city, Integer fromYear) {
        teamUser();
        Claimant_Company__c r = new Claimant_Company__c(
            Basic__c = claimId, Name = name, Is_Partner__c = false, Is_Addresses__c = false,
            Country__c = 'United Kingdom', Country_Type__c = 'GBR', City__c = city,
            From_Date__c = fromYear == null ? null : Date.newInstance(fromYear, 1, 1),
            To_Date__c = fromYear == null ? null : Date.newInstance(fromYear + 1, 1, 1)
        );
        System.runAs(team) {
            insert r;
        }
        return r;
    }

    private static Map<String, Object> withWas(Map<String, Object> row, Map<String, Object> was) {
        row.put('was', new List<Object>{ was });
        return row;
    }

    @IsTest
    static void aStaleEditNeverLandsOnARowTheFormNeverLoaded() {
        Basic__c b = claim('A');
        Claimant_Company__c boots = rowAt(b.Id, 'Boots', 'Hull', 1981, false, 'short');
        Claimant_Company__c nhs = rowAt(b.Id, 'NHS', 'Leeds', 1984, false, 'short');
        // after the form loaded, the team adds NHS / York on the Claim page
        Claimant_Company__c team = teamRow(b.Id, 'NHS', 'York', 1995);
        Map<String, Object> bootsSent = sentAt(boots.Id, 'k1', false, 'Boots', 'Hull', 1981);
        Test.startTest();
        // the person edits NHS / Leeds (-> Bradford); that autosave is overtaken by the Continue that carries its bin
        Map<String, Object> application = defaults();
        application.put('claimant', claimant(new List<Object>{ bootsSent }, new List<Object>{ nhs.Id }));
        post(b.Id, application, false, 2);
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            bootsSent, withWas(sentAt(nhs.Id, 'k2', true, 'NHS', 'Bradford', 1984), sentAt(null, null, null, 'NHS', 'Leeds', 1984)) }, new List<Object>()) });
        String stray = keysOf(result, 'claimant', 'ukCompanies').get('k2');
        System.assertNotEquals(String.valueOf(team.Id), stray, 'the late edit is not written on the team\'s row');
        System.assertEquals('NHS/York/1995', cityOf(rows(b.Id)).get(team.Id));
        // the row being binned, the form sends the Id it learnt as removed with its next save
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ bootsSent }, new List<Object>{ nhs.Id, stray }) });
        Test.stopTest();
        Map<String, String> after = cityOf(rows(b.Id));
        System.assertEquals(2, after.size(), String.valueOf(after));
        System.assertEquals('NHS/York/1995', after.get(team.Id), 'the employer the team added is there, as the team typed it');
        System.assertEquals('Boots/Hull/1981', after.get(boots.Id));
    }

    @IsTest
    static void anotherTabsCorrectionIsNotOverwrittenByAStaleEdit() {
        Basic__c b = claim('A');
        Claimant_Company__c boots = rowAt(b.Id, 'Boots', 'Hull', 1981, false, 'short');
        Claimant_Company__c leeds = rowAt(b.Id, 'NHS', 'Leeds', 1984, false, 'short');
        Test.startTest();
        // the agent's tab bins NHS / Leeds and types NHS / York with the same dates (a row the portal makes)
        Map<String, Object> york = sentAt(null, 'agent-1', null, 'NHS', 'York', 1984);
        york.put('postcode', 'YO1 1AA');
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ sentAt(boots.Id, 'a1', false, 'Boots', 'Hull', 1981), york }, new List<Object>{ leeds.Id }) });
        Id agentRow;
        for (Claimant_Company__c r : rows(b.Id)) {
            if (r.City__c == 'York') agentRow = r.Id;
        }
        // the client's tab, opened before, moves the start of NHS / Leeds to March 1984
        Map<String, Object> moved = withWas(sentAt(leeds.Id, 'client-2', true, 'NHS', 'Leeds', 1984), sentAt(null, null, null, 'NHS', 'Leeds', 1984));
        moved.put('fromDate', '1984-03-01T00:00:00.000Z');
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ sentAt(boots.Id, 'c1', false, 'Boots', 'Hull', 1981), moved }, new List<Object>()) });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(3, after.size(), 'the client\'s edit is a row of its own, which the person can see and bin: ' + after);
        Map<Id, Claimant_Company__c> byId = new Map<Id, Claimant_Company__c>(after);
        System.assertEquals('York', byId.get(agentRow).City__c, 'the agent\'s correction is not overwritten');
        System.assertEquals(Date.newInstance(1984, 1, 1), byId.get(agentRow).From_Date__c);
        System.assertEquals('YO1 1AA', byId.get(agentRow).Postcode__c);
        Id clientRow = (Id) keysOf(result, 'claimant', 'ukCompanies').get('client-2');
        System.assertNotEquals(agentRow, clientRow);
        System.assertEquals('Leeds', byId.get(clientRow).City__c);
        System.assertEquals(Date.newInstance(1984, 3, 1), byId.get(clientRow).From_Date__c);
    }

    @IsTest
    static void aBinnedRowNeverTakesARowTheTeamAdded() {
        Basic__c b = claim('A');
        Claimant_Company__c boots = rowAt(b.Id, 'Boots', 'Hull', 1981, false, 'short');
        Map<String, Object> bootsSent = sentAt(boots.Id, 'k1', false, 'Boots', 'Hull', 1981);
        Map<String, Object> binned = claimant(new List<Object>{ bootsSent }, new List<Object>());
        binned.put('ukCompaniesDropped', new List<Object>{ sentAt(null, null, null, 'NHS', null, null) });
        Test.startTest();
        // the person typed "NHS" (nothing else); the save carrying it never reached Salesforce. Meanwhile the team adds
        // an employer "NHS" with nothing else on the Claim page: exactly the picture the form binned
        Claimant_Company__c team = teamRow(b.Id, 'NHS', null, null);
        autosave(b.Id, new Map<String, Object>{ 'claimant' => binned });
        System.assertEquals(new Set<Id>{ boots.Id, team.Id }, ids(rows(b.Id)), 'the team\'s row is not taken for the form\'s');
        // typed once more, saved this time (the answer lost), binned again: the form's own row goes, the team's stays
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ bootsSent, sentAt(null, 'new-2', null, 'NHS', null, null) }, new List<Object>()) });
        System.assertEquals(3, rows(b.Id).size());
        autosave(b.Id, new Map<String, Object>{ 'claimant' => binned });
        Test.stopTest();
        System.assertEquals(new Set<Id>{ boots.Id, team.Id }, ids(rows(b.Id)));
    }

    @IsTest
    static void aStaleRowIsNeverPutOnARowTheTeamAdded() {
        Basic__c b = claim('A');
        Claimant_Company__c boots = rowAt(b.Id, 'Boots', 'Hull', 1981, false, 'short');
        Id stale = boots.Id;
        // the team deletes the row and types it again on the Claim page, the same in every detail
        delete boots;
        Claimant_Company__c team = teamRow(b.Id, 'Boots', 'Hull', 1981);
        Test.startTest();
        // the form still holds the old Id and corrects the town
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            withWas(sentAt(stale, 'k1', true, 'Boots', 'Derby', 1981), sentAt(null, null, null, 'Boots', 'Hull', 1981)) }, new List<Object>()) });
        Test.stopTest();
        Map<String, String> after = cityOf(rows(b.Id));
        System.assertEquals(2, after.size(), 'a row of its own beside the team\'s: ' + after);
        System.assertEquals('Boots/Hull/1981', after.get(team.Id), 'the team\'s row is not written');
        System.assertEquals('Boots/Derby/1981', after.get(keysOf(result, 'claimant', 'ukCompanies').get('k1')));
    }

    @IsTest
    static void aRowThatIsNotWholeIsNeitherWrittenNorDeleted() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = rowAt(b.Id, 'Tesko Stores', 'Leeds', 1970, false, 'short');
        Claimant_Company__c rail = rowAt(b.Id, 'British Rail', 'Derby', 1976, false, 'long');
        Claimant_Company__c boots = rowAt(b.Id, 'Boots', 'Hull', 1981, false, 'short');
        // round 5: the agent clears the name of Tesko Stores (its town and dates stay): not a whole row, so not written
        // and not deleted. British Rail is cleared completely: the form sends it as Dropped, with its Id and picture
        Map<String, Object> noName = withWas(sentAt(tesko.Id, 'k1', true, '', 'Leeds', 1970), sentAt(null, null, null, 'Tesko Stores', 'Leeds', 1970));
        Map<String, Object> blank = sentAt(null, 'k2', null, '', '', null);
        blank.put('country', '');
        Map<String, Object> bootsSent = sentAt(boots.Id, 'k3', false, 'Boots', 'Hull', 1981);
        Map<String, Object> own = claimant(new List<Object>{ noName, blank, bootsSent }, new List<Object>());
        own.put('ukCompaniesDropped', new List<Object>{ sentAt(rail.Id, null, null, 'British Rail', 'Derby', 1976) });
        Test.startTest();
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => own });
        System.assertEquals(new Set<Id>{ tesko.Id, boots.Id }, ids(rows(b.Id)), 'only the row cleared of everything is gone');
        System.assertEquals('Tesko Stores/Leeds/1970', cityOf(rows(b.Id)).get(tesko.Id), 'the row without a name is as Salesforce had it');
        System.assertEquals(String.valueOf(tesko.Id), keysOf(result, 'claimant', 'ukCompanies').get('k1'), 'and still the form\'s row');
        // the same save once more (its answer lost), then Continue on step 2 and SEND with the name still empty
        autosave(b.Id, new Map<String, Object>{ 'claimant' => own });
        Map<String, Object> application = defaults();
        application.put('claimant', claimant(new List<Object>{ noName, bootsSent }, new List<Object>()));
        post(b.Id, application, false, 2);
        post(b.Id, application, false, 9);
        System.assertEquals('Tesko Stores/Leeds/1970', cityOf(rows(b.Id)).get(tesko.Id), 'Continue and SEND do not write or delete it either');
        // a name typed in again: renamed in place
        Map<String, Object> named = withWas(sentAt(tesko.Id, 'k1', true, 'Tesco Stores Ltd', 'Leeds', 1970), sentAt(null, null, null, 'Tesko Stores', 'Leeds', 1970));
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ named, bootsSent }, new List<Object>()) });
        Test.stopTest();
        Map<String, String> after = cityOf(rows(b.Id));
        System.assertEquals(2, after.size(), String.valueOf(after));
        System.assertEquals('Tesco Stores Ltd/Leeds/1970', after.get(tesko.Id));
        System.assertEquals('Boots/Hull/1981', after.get(boots.Id));
    }

    @IsTest
    static void aRowClearedOfEverythingIsDeletedOnlyAsTheFormKnewIt() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = rowAt(b.Id, 'Tesko Stores', 'Leeds', 1970, false, 'short');
        Claimant_Company__c rail = rowAt(b.Id, 'British Rail', 'Derby', 1976, false, 'long');
        // the validation agent corrects Tesko's name in the IPCBR1 Editor while the form is open
        update new Claimant_Company__c(Id = tesko.Id, Name = 'Tesco Stores Ltd');
        Map<String, Object> blank = sentAt(null, 'k1', null, '', '', null);
        Map<String, Object> own = claimant(new List<Object>{ blank, blank.clone() }, new List<Object>());
        own.put('ukCompaniesDropped', new List<Object>{ sentAt(tesko.Id, null, null, 'Tesko Stores', 'Leeds', 1970), sentAt(rail.Id, null, null, 'British Rail', 'Derby', 1976) });
        Test.startTest();
        autosave(b.Id, new Map<String, Object>{ 'claimant' => own });
        Test.stopTest();
        Map<String, String> after = cityOf(rows(b.Id));
        System.assertEquals('Tesco Stores Ltd/Leeds/1970', after.get(tesko.Id), 'a row changed in Salesforce since the form knew it is not deleted');
        System.assert(!after.containsKey(rail.Id), 'the one Salesforce still holds as the form knew it is');
    }

    @IsTest
    static void anEmptiedRowTypedAgainByALaterSaveIsNotDeleted() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = rowAt(b.Id, 'Tesko Stores', 'Leeds', 1970, false, 'short');
        Map<String, Object> was = sentAt(null, null, null, 'Tesko Stores', 'Leeds', 1970);
        Test.startTest();
        // two requests of one tab overtake each other: the later one (the new name typed) reaches Salesforce first
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ withWas(sentAt(tesko.Id, 'k1', true, 'Tesco Stores Ltd', 'Leeds', 1970), was) }, new List<Object>()) });
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ withWas(sentAt(tesko.Id, 'k1', true, '', 'Leeds', 1970), was) }, new List<Object>()) });
        Test.stopTest();
        System.assertEquals('Tesco Stores Ltd/Leeds/1970', cityOf(rows(b.Id)).get(tesko.Id), 'the name typed last is kept');
    }

    @IsTest
    static void aRowNotWholeWhoseIdWentStaleIsFoundByWhatItWasAndKept() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = rowAt(b.Id, 'Tesko Stores', 'Leeds', 1970, false, 'short');
        // the team has typed the same employer, identical in every detail, on the Claim page
        Claimant_Company__c team = teamRow(b.Id, 'Tesko Stores', 'Leeds', 1970);
        Id stale = tesko.Id;
        // a tab of the portal of before saves the page: the form's row is deleted and made again under a new Id
        delete tesko;
        Claimant_Company__c remade = rowAt(b.Id, 'Tesko Stores', 'Leeds', 1970, false, 'long');
        Test.startTest();
        // the form, still holding the old Id, has the name cleared: nothing is written or deleted, the form learns the
        // Id of its row (the portal's copy, never the team's)
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            withWas(sentAt(stale, 'k1', true, '', 'Leeds', 1970), sentAt(null, null, null, 'Tesko Stores', 'Leeds', 1970)) }, new List<Object>()) });
        System.assertEquals(new Set<Id>{ team.Id, remade.Id }, ids(rows(b.Id)), 'nothing deleted');
        System.assertEquals(String.valueOf(remade.Id), keysOf(result, 'claimant', 'ukCompanies').get('k1'));
        // the form, still holding the old Id (that answer was lost), clears every field: the portal's copy goes
        Map<String, Object> own = claimant(new List<Object>{ sentAt(null, 'k1', null, '', '', null) }, new List<Object>());
        own.put('ukCompaniesDropped', new List<Object>{ sentAt(stale, null, null, 'Tesko Stores', 'Leeds', 1970) });
        autosave(b.Id, new Map<String, Object>{ 'claimant' => own });
        Test.stopTest();
        System.assertEquals(new Set<Id>{ team.Id }, ids(rows(b.Id)), 'the portal\'s copy of the cleared row is deleted, the team\'s identical row is not');
    }

    @IsTest
    static void shortFormEditKeepsWhoseRowItIs() {
        Basic__c b = claim('B');
        // the Short Form of track B shows the wife's own employer and the husband's in one list
        Claimant_Company__c wife = rowAt(b.Id, 'Tesco', 'Leeds', 1970, false, 'page');
        Claimant_Company__c husband = rowAt(b.Id, 'Rowntree', 'York', 1960, true, 'short');
        Test.startTest();
        shortSave(b.Id, 'B', new Map<String, Object>{ 'husbandFirstName' => 'Bob', 'sameAddress' => true,
            'employers' => new List<Object>{
                withWas(sentAt(wife.Id, 'k-wife', true, 'Tesco', 'Leeds West', 1970), sentAt(null, null, null, 'Tesco', 'Leeds', 1970)),
                withWas(sentAt(husband.Id, 'k-husband', true, 'Rowntree Mackintosh', 'York', 1960), sentAt(null, null, null, 'Rowntree', 'York', 1960)) },
            'employersRemoved' => new List<Object>(), 'addresses' => new List<Object>(), 'addressesRemoved' => new List<Object>() });
        Test.stopTest();
        Map<Id, Claimant_Company__c> byId = new Map<Id, Claimant_Company__c>(rows(b.Id));
        System.assertEquals(2, byId.size());
        System.assertEquals('Leeds West', byId.get(wife.Id).City__c);
        System.assertEquals(false, byId.get(wife.Id).Is_Partner__c, 'the wife\'s row edited in the husband\'s list is still the wife\'s');
        System.assertEquals('Rowntree Mackintosh', byId.get(husband.Id).Name);
        System.assertEquals(true, byId.get(husband.Id).Is_Partner__c);
    }

    // A past UK address as the Short Form posts it
    private static Map<String, Object> addressSent(Id recordId, String clientKey, Boolean changed, String city, String postcode, String line1, String fromDay, String toDay) {
        Map<String, Object> m = sent(recordId, clientKey, changed, null, city);
        m.putAll(new Map<String, Object>{ 'postcode' => postcode, 'address1' => line1, 'fromDate' => fromDay, 'toDate' => toDay });
        return m;
    }

    @IsTest
    static void shortFormAddressWithoutItsStartDateIsKeptAndOneClearedOfEverythingGoes() {
        Basic__c b = claim('A');
        Claimant_Company__c flat = new Claimant_Company__c(Basic__c = b.Id, Name = 'United Kingdom', Is_Partner__c = false, Is_Addresses__c = true,
            Country__c = 'United Kingdom', Country_Type__c = 'GBR', City__c = 'Hull', Postcode__c = 'HU1 1AA', Address1__c = '2 Dock Road',
            From_Date__c = Date.newInstance(1976, 1, 1), To_Date__c = Date.newInstance(1980, 1, 1), Saved_By_Short_Form__c = true);
        Claimant_Company__c house = new Claimant_Company__c(Basic__c = b.Id, Name = 'United Kingdom', Is_Partner__c = false, Is_Addresses__c = true,
            Country__c = 'United Kingdom', Country_Type__c = 'GBR', City__c = 'York', Postcode__c = 'YO1 9ZZ', Address1__c = '9 Mill Lane',
            From_Date__c = Date.newInstance(1981, 1, 1), To_Date__c = Date.newInstance(1985, 1, 1), Saved_By_Short_Form__c = true);
        // added on the Claim page with no start date: never a whole row for the forms
        Claimant_Company__c undated = new Claimant_Company__c(Basic__c = b.Id, Name = 'United Kingdom', Is_Partner__c = false, Is_Addresses__c = true,
            Country__c = 'United Kingdom', Country_Type__c = 'GBR', City__c = 'Selby');
        insert new List<Claimant_Company__c>{ flat, house, undated };
        Map<String, Object> flatWas = addressSent(null, null, null, 'Hull', 'HU1 1AA', '2 Dock Road', '1976-01-01T00:00:00.000Z', '1980-01-01T00:00:00.000Z');
        // fourth review, M3: only the start date cleared (country, postcode, lines and town still shown)
        Map<String, Object> flatNoDate = addressSent(flat.Id, 'a-1', true, 'Hull', 'HU1 1AA', '2 Dock Road', '', '1980-01-01T00:00:00.000Z');
        flatNoDate.put('was', new List<Object>{ flatWas });
        Map<String, Object> undatedWas = addressSent(null, null, null, 'Selby', '', '', '', '');
        Map<String, Object> undatedEdited = addressSent(undated.Id, 'a-2', true, 'Tadcaster', '', '', '', '');
        undatedEdited.put('was', new List<Object>{ undatedWas });
        Map<String, Object> cleared = addressSent(null, 'a-3', null, '', '', '', '', '');
        Test.startTest();
        shortSave(b.Id, 'A', new Map<String, Object>{ 'hasNino' => 'Forgot', 'employers' => new List<Object>(), 'employersRemoved' => new List<Object>(),
            'addresses' => new List<Object>{ flatNoDate, undatedEdited, cleared }, 'addressesRemoved' => new List<Object>(),
            'addressesDropped' => new List<Object>{ addressSent(house.Id, null, null, 'York', 'YO1 9ZZ', '9 Mill Lane', '1981-01-01T00:00:00.000Z', '1985-01-01T00:00:00.000Z') } });
        Test.stopTest();
        Map<Id, Claimant_Company__c> byId = new Map<Id, Claimant_Company__c>(rows(b.Id));
        System.assert(byId.containsKey(flat.Id), 'the address whose start date was cleared is still on the claim');
        System.assertEquals(Date.newInstance(1976, 1, 1), byId.get(flat.Id).From_Date__c, 'with the start date Salesforce had');
        System.assertEquals('Selby', byId.get(undated.Id).City__c, 'an address that never had a start date is left as Salesforce has it');
        System.assert(!byId.containsKey(house.Id), 'the address cleared of everything is gone');
        System.assertEquals(2, byId.size());
    }

    // ------------------------------------------------------------------------------------------- the Short Form

    @IsTest
    static void shortFormSaveKeepsTheRowsItLoaded() {
        Basic__c b = claim('B');
        // the husband's employers: one from an earlier Save, one added on the Claim page; and a past UK address
        Claimant_Company__c saved = row(b.Id, 'Tesko Stores', true, false, 'short');
        Claimant_Company__c page = row(b.Id, 'British Rail', true, false, 'page');
        Claimant_Company__c address = row(b.Id, 'United Kingdom', true, true, 'short');
        Map<String, Object> addressSent = sent(address.Id, 'a1', false, null, 'Leeds');
        Test.startTest();
        Map<String, Object> body = new Map<String, Object>{
            'husbandFirstName' => 'Bob', 'sameAddress' => true,
            'employers' => new List<Object>{ sent(saved.Id, 'k1', true, 'Tesco Stores Ltd', 'Leeds'), sent(page.Id, 'k2', false, 'British Rail', 'Leeds') },
            'employersRemoved' => new List<Object>(),
            'addresses' => new List<Object>{ addressSent },
            'addressesRemoved' => new List<Object>()
        };
        shortSave(b.Id, 'B', body);
        shortSave(b.Id, 'B', body);
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(new Set<Id>{ saved.Id, page.Id, address.Id }, ids(after), 'the same three rows after two Saves: ' + after);
        System.assertEquals(3, after.size());
        Map<Id, Claimant_Company__c> byId = new Map<Id, Claimant_Company__c>(after);
        System.assertEquals('Tesco Stores Ltd', byId.get(saved.Id).Name);
        System.assert(!byId.get(page.Id).Saved_By_Short_Form__c, 'the Claim page row is still the Claim page\'s');
    }

    @IsTest
    static void shortFormBinButtonAndNewRows() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = row(b.Id, 'Tesko Stores', false, false, 'short');
        Claimant_Company__c rail = row(b.Id, 'British Rail', false, false, 'page');
        Claimant_Company__c address = row(b.Id, 'United Kingdom', false, true, 'short');
        // two new addresses in the same country: an address has no name of its own
        Map<String, Object> flat = sent(null, 'a-1', null, null, 'Hull');
        flat.putAll(new Map<String, Object>{ 'address1' => '2 Dock Road', 'postcode' => 'HU1 1AA' });
        Map<String, Object> house = sent(null, 'a-2', null, null, 'York');
        house.putAll(new Map<String, Object>{ 'address1' => '9 Mill Lane', 'postcode' => 'YO1 9ZZ', 'fromDate' => '1976-01-01', 'toDate' => '1980-01-01' });
        Map<String, Object> body = new Map<String, Object>{
            'hasNino' => 'Forgot',
            'employers' => new List<Object>{ sent(tesko.Id, 'k1', false, 'Tesko Stores', 'Leeds'), sent(null, 'e-1', null, 'Boots', 'Hull') },
            'employersRemoved' => new List<Object>{ rail.Id },
            'addresses' => new List<Object>{ flat, house },
            'addressesRemoved' => new List<Object>{ address.Id }
        };
        Test.startTest();
        Map<String, Object> first = shortSave(b.Id, 'A', body);
        Set<Id> afterFirst = ids(rows(b.Id));
        shortSave(b.Id, 'A', body);
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(4, after.size(), 'Tesko, Boots and the two new addresses: ' + after);
        System.assertEquals(afterFirst, ids(after), 'the second Save created nothing');
        System.assert(!ids(after).contains(rail.Id) && !ids(after).contains(address.Id), 'the two rows removed with the bin are gone');
        System.assert(ids(after).contains(tesko.Id));
        for (Claimant_Company__c r : after) {
            if (r.Id != tesko.Id) System.assert(r.Saved_By_Short_Form__c, 'a new row of the Short Form is marked as before: ' + r);
        }
        Set<String> keys = new Set<String>();
        for (String listName : new List<String>{ 'employers', 'addresses' }) {
            for (Object o : answered(first, 'trackA', listName)) {
                Map<String, Object> answer = (Map<String, Object>) o;
                System.assertNotEquals(null, answer.get('recordId'));
                keys.add((String) answer.get('clientKey'));
            }
        }
        System.assertEquals(new Set<String>{ 'k1', 'e-1', 'a-1', 'a-2' }, keys, 'the answer names every row the form sent');
    }

    @IsTest
    static void shortFormAndLongFormOnTheSameClaim() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = row(b.Id, 'Tesko Stores', false, false, 'short');
        Claimant_Company__c rail = row(b.Id, 'British Rail', false, false, 'short');
        Test.startTest();
        // both forms have loaded the two rows. The Short Form renames one and saves
        shortSave(b.Id, 'A', new Map<String, Object>{ 'hasNino' => 'Forgot',
            'employers' => new List<Object>{ sent(tesko.Id, 's1', true, 'Tesco Stores Ltd', 'Leeds'), sent(rail.Id, 's2', false, 'British Rail', 'Leeds') },
            'employersRemoved' => new List<Object>(), 'addresses' => new List<Object>(), 'addressesRemoved' => new List<Object>() });
        // the long form, still showing what it loaded, autosaves its page with the other row edited
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            sent(tesko.Id, 'f1', false, 'Tesko Stores', 'Leeds'), sent(rail.Id, 'f2', true, 'British Rail', 'York') }, new List<Object>()) });
        // and the Short Form saves once more with what it has
        shortSave(b.Id, 'A', new Map<String, Object>{ 'hasNino' => 'Forgot',
            'employers' => new List<Object>{ sent(tesko.Id, 's1', false, 'Tesco Stores Ltd', 'Leeds'), sent(rail.Id, 's2', false, 'British Rail', 'Leeds') },
            'employersRemoved' => new List<Object>(), 'addresses' => new List<Object>(), 'addressesRemoved' => new List<Object>() });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(new Set<Id>{ tesko.Id, rail.Id }, ids(after), 'two forms, two rows: ' + after);
        System.assertEquals(2, after.size());
        Map<Id, Claimant_Company__c> byId = new Map<Id, Claimant_Company__c>(after);
        System.assertEquals('Tesco Stores Ltd', byId.get(tesko.Id).Name, 'the Short Form\'s rename is not undone by the long form');
        System.assertEquals('York', byId.get(rail.Id).City__c, 'the long form\'s edit is not undone by the Short Form');
    }

    // ------------------------------------------------------------------------------------------- fourth review, 24/11/2026

    // A past UK address the team adds on the Claim page or in Lived & Worked (another user), with no start date
    private static Claimant_Company__c teamAddress(Id claimId, String city) {
        Claimant_Company__c r = new Claimant_Company__c(Basic__c = claimId, Name = 'United Kingdom', Is_Partner__c = false, Is_Addresses__c = true,
            Country__c = 'United Kingdom', Country_Type__c = 'GBR', City__c = city, Postcode__c = 'HU1', Address1__c = '2 Low St');
        System.runAs(teamUser()) {
            insert r;
        }
        return r;
    }

    @IsTest
    static void aTeamAddressWithoutADateDatedThenUndatedKeepsTheDateLastSaved() {
        Basic__c b = claim('A');
        Claimant_Company__c becky = teamAddress(b.Id, 'Hull');
        Map<String, Object> loaded = addressSent(null, null, null, 'Hull', 'HU1', '2 Low St', '', '');
        Map<String, Object> dated = addressSent(becky.Id, 'a-1', true, 'Hull', 'HU1', '2 Low St', '1975-01-01', '');
        dated.put('was', new List<Object>{ loaded });
        Test.startTest();
        shortSave(b.Id, 'A', new Map<String, Object>{ 'hasNino' => 'Forgot', 'employers' => new List<Object>(), 'employersRemoved' => new List<Object>(),
            'addresses' => new List<Object>{ dated }, 'addressesRemoved' => new List<Object>() });
        System.assertEquals(Date.newInstance(1975, 1, 1), [SELECT From_Date__c FROM Claimant_Company__c WHERE Id = :becky.Id].From_Date__c);
        // the agent clears the date again
        Map<String, Object> undated = addressSent(becky.Id, 'a-1', true, 'Hull', 'HU1', '2 Low St', '', '');
        undated.put('was', new List<Object>{ addressSent(null, null, null, 'Hull', 'HU1', '2 Low St', '1975-01-01', ''), loaded });
        shortSave(b.Id, 'A', new Map<String, Object>{ 'hasNino' => 'Forgot', 'employers' => new List<Object>(), 'employersRemoved' => new List<Object>(),
            'addresses' => new List<Object>{ undated }, 'addressesRemoved' => new List<Object>() });
        Test.stopTest();
        List<Claimant_Company__c> after = [SELECT Id, From_Date__c FROM Claimant_Company__c WHERE Basic__c = :b.Id];
        System.assertEquals(1, after.size(), 'the team\'s address is still on the claim: ' + after);
        System.assertEquals(Date.newInstance(1975, 1, 1), after[0].From_Date__c, 'with the date last saved');
    }

    @IsTest
    static void aRowTypedThenItsNameClearedBeforeItsIdArrivedIsToldItsId() {
        Basic__c b = claim('A');
        Test.startTest();
        // "Wool" typed and saved; the answer is lost; then its name is cleared (town and dates stay)
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ sentAt(null, 'k-wool', null, 'Wool', 'Hull', 1970) }, new List<Object>()) });
        Id wool = rows(b.Id)[0].Id;
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{
            withWas(sentAt(null, 'k-wool', null, '', 'Hull', 1970), sentAt(null, null, null, 'Wool', 'Hull', 1970)) }, new List<Object>()) });
        Test.stopTest();
        System.assertEquals('Wool/Hull/1970', cityOf(rows(b.Id)).get(wool), 'not written, not deleted');
        System.assertEquals(1, rows(b.Id).size());
        System.assertEquals(String.valueOf(wool), keysOf(result, 'claimant', 'ukCompanies').get('k-wool'), 'the form learns its Id');
    }

    @IsTest
    static void aBinOnAStaleIdDeletesTheRowMadeAgainWithItsPicture() {
        Basic__c b = claim('A');
        Claimant_Company__c boots = rowAt(b.Id, 'Boots', 'Hull', 1981, false, 'short');
        Claimant_Company__c nhs = rowAt(b.Id, 'NHS', 'Leeds', 1984, false, 'short');
        // the Short Form's Finish in another tab builds every row again: same content, new Ids, made by the portal
        delete new List<Claimant_Company__c>{ boots, nhs };
        Claimant_Company__c bootsNow = rowAt(b.Id, 'Boots', 'Hull', 1981, false, 'finish');
        Claimant_Company__c nhsNow = rowAt(b.Id, 'NHS', 'Leeds', 1984, false, 'finish');
        Test.startTest();
        // the long form, still holding the old Ids, bins NHS: its Id in Removed, its Id and picture in Dropped
        Map<String, Object> own = claimant(new List<Object>{ sentAt(boots.Id, 'k-boots', false, 'Boots', 'Hull', 1981) }, new List<Object>{ nhs.Id });
        own.put('ukCompaniesDropped', new List<Object>{ sentAt(nhs.Id, null, null, 'NHS', 'Leeds', 1984) });
        Map<String, Object> result = autosave(b.Id, new Map<String, Object>{ 'claimant' => own });
        System.assertEquals(new Set<Id>{ bootsNow.Id }, ids(rows(b.Id)), 'NHS, made again, is gone; Boots stays');
        System.assertEquals(String.valueOf(bootsNow.Id), keysOf(result, 'claimant', 'ukCompanies').get('k-boots'));
        // the same on the Short Form (a tab opened before the Finish)
        Claimant_Company__c tesco = rowAt(b.Id, 'Tesco', 'Leeds', 1970, false, 'short');
        Id staleTesco = tesco.Id;
        delete tesco;
        Claimant_Company__c tescoNow = rowAt(b.Id, 'Tesco', 'Leeds', 1970, false, 'finish');
        shortSave(b.Id, 'A', new Map<String, Object>{ 'hasNino' => 'Forgot',
            'employers' => new List<Object>{ sentAt(bootsNow.Id, 'k-boots', false, 'Boots', 'Hull', 1981) }, 'employersRemoved' => new List<Object>{ staleTesco },
            'employersDropped' => new List<Object>{ sentAt(staleTesco, null, null, 'Tesco', 'Leeds', 1970) },
            'addresses' => new List<Object>(), 'addressesRemoved' => new List<Object>{ staleTesco } });
        Test.stopTest();
        System.assertEquals(new Set<Id>{ bootsNow.Id }, ids(rows(b.Id)), 'Tesco, made again, is gone too');
        System.assert(!ids(rows(b.Id)).contains(tescoNow.Id));
    }

    @IsTest
    static void aBinWithAGoodIdNeverDeletesASecondRowOfItsPicture() {
        Basic__c b = claim('A');
        Claimant_Company__c nhs = rowAt(b.Id, 'NHS', 'Leeds', 1984, false, 'long');
        // another tab of the portal typed exactly the same employer meanwhile: the form never loaded that one
        Claimant_Company__c twin = rowAt(b.Id, 'NHS', 'Leeds', 1984, false, 'long');
        Test.setCreatedDate(twin.Id, Datetime.now().addHours(-1));
        Map<String, Object> own = claimant(new List<Object>(), new List<Object>{ nhs.Id });
        own.put('ukCompaniesDropped', new List<Object>{ sentAt(nhs.Id, null, null, 'NHS', 'Leeds', 1984) });
        Test.startTest();
        autosave(b.Id, new Map<String, Object>{ 'claimant' => own });
        // the same save again (its answer was lost): the binned row's Id is gone now, and the twin was made before it
        // left, so it is not a row made again in its place
        autosave(b.Id, new Map<String, Object>{ 'claimant' => own });
        Test.stopTest();
        System.assertEquals(new Set<Id>{ twin.Id }, ids(rows(b.Id)), 'the binned row goes by its Id, and only that row');
    }

    @IsTest
    static void aRowClearedOfEverythingThatTheTeamAddedGoesByItsId() {
        Basic__c b = claim('A');
        Claimant_Company__c team = teamRow(b.Id, 'NHS', 'York', 1995);
        Claimant_Company__c boots = rowAt(b.Id, 'Boots', 'Hull', 1981, false, 'short');
        Map<String, Object> own = claimant(new List<Object>{ sentAt(null, 'k1', null, '', '', null), sentAt(boots.Id, 'k2', false, 'Boots', 'Hull', 1981) }, new List<Object>());
        own.put('ukCompaniesDropped', new List<Object>{ sentAt(team.Id, null, null, 'NHS', 'York', 1995) });
        Test.startTest();
        autosave(b.Id, new Map<String, Object>{ 'claimant' => own });
        Test.stopTest();
        System.assertEquals(new Set<Id>{ boots.Id }, ids(rows(b.Id)), 'the form loaded it and the person cleared every field: it goes, as a binned one would');
    }


    // ------------------------------------------------------------------------------------------- a form that sends no Ids

    @IsTest
    static void aLongFormThatSendsNoIdsIsSavedAsBefore() {
        Basic__c b = claim('A');
        Claimant_Company__c tesko = row(b.Id, 'Tesko Stores', false, false, 'short');
        Claimant_Company__c own = row(b.Id, 'Old Long Form Row', false, false, 'long');
        Test.startTest();
        // today's portal: no recordId, no "Removed" list. By name, and its own rows replaced, exactly as it was
        autosave(b.Id, new Map<String, Object>{ 'claimant' => claimant(new List<Object>{ sent(null, null, null, 'Tesco Stores Ltd', 'Leeds') }, null) });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(2, after.size(), String.valueOf(after));
        System.assertEquals('Tesco Stores Ltd', after[0].Name);
        System.assert(after[0].isFullForm__c);
        System.assertEquals(tesko.Id, after[1].Id, 'the Short Form row stays beside the renamed copy (the defect, until the portal sends Ids)');
        System.assert(!ids(after).contains(own.Id), 'the long form\'s own older row is replaced');
    }

    @IsTest
    static void aShortFormThatSendsNoIdsIsSavedAsBefore() {
        Basic__c b = claim('A');
        Claimant_Company__c saved = row(b.Id, 'Tesko Stores', false, false, 'short');
        Claimant_Company__c page = row(b.Id, 'British Rail', false, false, 'page');
        Test.startTest();
        shortSave(b.Id, 'A', new Map<String, Object>{ 'hasNino' => 'Forgot',
            'employers' => new List<Object>{ sent(null, null, null, 'Tesco Stores Ltd', 'Leeds') }, 'addresses' => new List<Object>() });
        Test.stopTest();
        List<Claimant_Company__c> after = rows(b.Id);
        System.assertEquals(2, after.size(), String.valueOf(after));
        System.assertEquals(page.Id, after[0].Id, 'the Claim page row stays');
        System.assertEquals('Tesco Stores Ltd', after[1].Name);
        System.assertNotEquals(saved.Id, after[1].Id, 'the Short Form\'s own rows are deleted and created again');
        System.assert(after[1].Saved_By_Short_Form__c);
    }
}