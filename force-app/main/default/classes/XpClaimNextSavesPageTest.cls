/**
 * Long form: Next saves what its page shows (23/11/2026, Mihail testing the portal's PR #43 on C05612).
 * The form marks every section as saved after a Next, so the autosave never sends what that step's save left out:
 * step 7 (the tax questions and UK properties PR #43 moved there), step 2 (NINO answer, previous marriage, current
 * spouse) and step 3 (the spouse's NINO answer, "address not known", the spouse's employers) waited for SEND.
 * UK property answered No: the rows the form saved go (same rule as Minded Kids = No, 18/11/2026).
 * Only public entry points that already existed before the fix, so the class also runs against the old code.
 */
@IsTest
private class XpClaimNextSavesPageTest {

    private static Integer people = 0;

    private static Basic__c claim() {
        people++;
        Contact c = new Contact(LastName = 'Gavin' + people, Email = 'next.saves' + people + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = 'next.saves' + people + '@example.com';
        insert b;
        return b;
    }

    // What the form sends on a Next: every section with its defaults, plus the test's values
    private static Map<String, Object> defaults() {
        return (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(new BP_RequestWrappers.ApplicationFullWrapper()));
    }

    private static Map<String, Object> withSection(Map<String, Object> application, String name, Map<String, Object> values) {
        Map<String, Object> base = (Map<String, Object>) application.get(name);
        base = base == null ? new Map<String, Object>() : base;
        base.putAll(values);
        application.put(name, base);
        return application;
    }

    private static BP_RequestWrappers.ApplicationDetailsDataWrapper payload(Id claimId, Map<String, Object> application, Boolean autosave, Integer step) {
        Map<String, Object> body = new Map<String, Object>{
            'applicationId' => claimId, 'currentStep' => step, 'isAgentForm' => true,
            'isAutoSave' => autosave, 'isPartial' => autosave, 'application' => application
        };
        return new BP_RequestWrappers.ApplicationDetailsDataWrapper(JSON.serialize(body));
    }

    private static Map<String, Object> next(Id claimId, Map<String, Object> application, Integer step) {
        Map<String, Object> result = BP_PortalApplicationHelper.updateApplicationDetails(payload(claimId, application, false, step));
        System.assertEquals('success', result.get('status'), String.valueOf(result));
        return result;
    }

    private static Map<String, Object> property(String address1, String city, String postcode) {
        return new Map<String, Object>{ 'country' => 'GBR', 'address1' => address1, 'address2' => '', 'city' => city, 'postcode' => postcode };
    }

    private static List<Claimant_UK_Property__c> properties(Id claimId) {
        return [SELECT Address__c, City__c, PostCode__c, Saved_By_Form__c FROM Claimant_UK_Property__c WHERE Claim__c = :claimId ORDER BY Address__c];
    }

    // ---------------------------------------------------------------- step 7

    @IsTest
    static void step7NextSavesTheTaxQuestionsAndTheUkProperty() {
        Basic__c b = claim();
        Map<String, Object> application = withSection(defaults(), 'otherInformation', new Map<String, Object>{
            'isUKproperty' => true, 'isAccountant' => true, 'accountantName' => 'Mary Byrne', 'accountantCity' => 'Cork',
            'accountantCountry' => 'IE', 'isSelfAssesedTax' => true, 'isAgePension' => true,
            'UkProperties' => new List<Object>{ property('12 Test', 'London', 'F28 AF25') }
        });
        withSection(application, 'benefits', new Map<String, Object>{ 'isYourPartnerCurrentlyGetPension' => true,
            'isYourPartnerCurrentlyGetPensionText' => 'Claimant: Australian Age Pension (full rate)' });
        Test.startTest();
        next(b.Id, application, 7);
        Test.stopTest();
        Basic__c after = [SELECT Do_you_own_rent_any_UK_property__c, Do_you_have_an_accountant__c, Accountant_Name__c, Accountant_City__c,
                          Accountant_Country_Code__c, Are_you_self_assessed_for_tax__c, Age_Pension_now_or_next_year__c,
                          isYourPartnerCurrentlyGetPensionText__c, Agent_Form_Step__c FROM Basic__c WHERE Id = :b.Id];
        System.assert(after.Do_you_own_rent_any_UK_property__c, 'UK property answer saved by Next');
        System.assert(after.Do_you_have_an_accountant__c);
        System.assertEquals('Mary Byrne', after.Accountant_Name__c);
        System.assertEquals('Cork', after.Accountant_City__c);
        System.assertEquals('IE', after.Accountant_Country_Code__c);
        System.assert(after.Are_you_self_assessed_for_tax__c);
        System.assert(after.Age_Pension_now_or_next_year__c);
        System.assertEquals('Claimant: Australian Age Pension (full rate)', after.isYourPartnerCurrentlyGetPensionText__c, 'the pension answer as before');
        System.assertEquals('Benefits', after.Agent_Form_Step__c, 'the step as before');
        List<Claimant_UK_Property__c> rows = properties(b.Id);
        System.assertEquals(1, rows.size(), 'the address typed on step 7 is on the claim');
        System.assertEquals('12 Test', rows[0].Address__c);
        System.assertEquals('F28 AF25', rows[0].PostCode__c);
        System.assert(rows[0].Saved_By_Form__c);
    }

    @IsTest
    static void step7NextReplacesTheHalfTypedAddressAndKeepsTheClaimPageOne() {
        Basic__c b = claim();
        // what the autosave caught mid-typing (C05612: postcode only) + one added on the Claim page
        insert new Claimant_UK_Property__c(Claim__c = b.Id, Name = 'A28', PostCode__c = 'A28', Saved_By_Form__c = true);
        insert new Claimant_UK_Property__c(Claim__c = b.Id, Name = 'Leeds', Address__c = '1 High St', City__c = 'Leeds', Saved_By_Form__c = false);
        Map<String, Object> application = withSection(defaults(), 'otherInformation', new Map<String, Object>{
            'isUKproperty' => true, 'UkProperties' => new List<Object>{ property('14 Test', 'London', 'NW8 2UP') }
        });
        Test.startTest();
        next(b.Id, application, 7);
        Test.stopTest();
        List<Claimant_UK_Property__c> rows = properties(b.Id);
        System.assertEquals(2, rows.size(), String.valueOf(rows));
        System.assertEquals('1 High St', rows[0].Address__c, 'the Claim page row stays');
        System.assertEquals('14 Test', rows[1].Address__c, 'the half-typed row is replaced');
    }

    @IsTest
    static void step7NextWithNoRemovesTheFormRowsOnly() {
        Basic__c b = claim();
        insert new Claimant_UK_Property__c(Claim__c = b.Id, Name = 'London', Address__c = '58 Guild Street', City__c = 'London', Saved_By_Form__c = true);
        insert new Claimant_UK_Property__c(Claim__c = b.Id, Name = 'Leeds', Address__c = '1 High St', City__c = 'Leeds', Saved_By_Form__c = false);
        Map<String, Object> application = withSection(defaults(), 'otherInformation', new Map<String, Object>{
            'isUKproperty' => false, 'UkProperties' => new List<Object>()
        });
        Test.startTest();
        next(b.Id, application, 7);
        Test.stopTest();
        List<Claimant_UK_Property__c> rows = properties(b.Id);
        System.assertEquals(1, rows.size(), String.valueOf(rows));
        System.assertEquals('1 High St', rows[0].Address__c, 'a row added on the Claim page is never deleted by the form');
        System.assert(![SELECT Do_you_own_rent_any_UK_property__c FROM Basic__c WHERE Id = :b.Id].Do_you_own_rent_any_UK_property__c);
    }

    // ---------------------------------------------------------------- autosave / SEND with No

    @IsTest
    static void autosaveWithNoRemovesTheFormRows() {
        Basic__c b = claim();
        insert new Claimant_UK_Property__c(Claim__c = b.Id, Name = 'London', Address__c = '58 Guild Street', Saved_By_Form__c = true);
        Map<String, Object> other = new Map<String, Object>{ 'isUKproperty' => false, 'UkProperties' => new List<Object>() };
        Test.startTest();
        BP_PortalUtils.autoSave(payload(b.Id, new Map<String, Object>{ 'otherInformation' => other }, true, 9));
        Test.stopTest();
        System.assertEquals(0, properties(b.Id).size());
    }

    @IsTest
    static void autosaveWithoutTheAnswerKeepsTheRows() {
        Basic__c b = claim();
        insert new Claimant_UK_Property__c(Claim__c = b.Id, Name = 'London', Address__c = '58 Guild Street', Saved_By_Form__c = true);
        Map<String, Object> other = new Map<String, Object>{ 'UkProperties' => new List<Object>() };
        BP_PortalUtils.autoSave(payload(b.Id, new Map<String, Object>{ 'otherInformation' => other }, true, 9));
        System.assertEquals(1, properties(b.Id).size(), 'no answer sent = nothing changes');
    }

    @IsTest
    static void sendWithNoRemovesTheFormRows() {
        Basic__c b = claim();
        insert new Claimant_UK_Property__c(Claim__c = b.Id, Name = 'London', Address__c = '58 Guild Street', Saved_By_Form__c = true);
        Map<String, Object> application = withSection(defaults(), 'otherInformation', new Map<String, Object>{
            'isUKproperty' => false, 'UkProperties' => new List<Object>()
        });
        Test.startTest();
        BP_PortalUtils.reviewUpdate(BP_PortalUtils.getApplication(b.Id), payload(b.Id, application, false, 9));
        Test.stopTest();
        System.assertEquals(0, properties(b.Id).size());
    }

    // ---------------------------------------------------------------- step 2

    @IsTest
    static void step2NextSavesTheNinoAnswerAndTheMarriage() {
        Basic__c b = claim();
        Map<String, Object> application = withSection(defaults(), 'claimant', new Map<String, Object>{
            'firstName' => 'Margaret', 'surname' => 'Gavin', 'country' => 'IE', 'maritalStatus' => 'Married',
            'hasNinoValue' => 'Forgot', 'previousMarriageEnded' => 'Divorced', 'dateOfRemarriage' => '1990-06-02T00:00:00.000Z',
            'currentSpouseFirstName' => 'Tom', 'currentSpouseLastName' => 'Gavin', 'marriageNotes' => 'Married in Cork'
        });
        Test.startTest();
        next(b.Id, application, 2);
        Test.stopTest();
        Basic__c after = [SELECT Has_Nino__c, Previous_Marriage_Ended__c, Date_Of_Remarriage__c, Current_Spouse_First_Name__c,
                          Current_Spouse_Last_Name__c, Marriage_Notes__c, First_Name__c FROM Basic__c WHERE Id = :b.Id];
        System.assertEquals('Margaret', after.First_Name__c, 'step 2 as before');
        System.assertEquals('Forgot', after.Has_Nino__c);
        System.assertEquals('Divorced', after.Previous_Marriage_Ended__c);
        System.assertEquals(Date.newInstance(1990, 6, 2), after.Date_Of_Remarriage__c);
        System.assertEquals('Tom', after.Current_Spouse_First_Name__c);
        System.assertEquals('Gavin', after.Current_Spouse_Last_Name__c);
        System.assertEquals('Married in Cork', after.Marriage_Notes__c);
    }

    // ---------------------------------------------------------------- step 3

    @IsTest
    static void step3NextSavesTheSpouseNinoAnswerAddressUnknownAndEmployers() {
        Basic__c b = claim();
        insert new Claimant_Company__c(Basic__c = b.Id, Name = 'Claim page job', Is_Partner__c = true, isFullForm__c = false);
        Map<String, Object> application = withSection(defaults(), 'partner', new Map<String, Object>{
            'firstName' => 'Tom', 'surname' => 'Gavin', 'hasNinoValue' => 'Never Had', 'addressUnknown' => true, 'saveAsClaimant' => false,
            'claimingUKPension' => true,
            'ukCompanies' => new List<Object>{ new Map<String, Object>{ 'name' => 'Ford', 'country' => 'GBR' } }
        });
        Test.startTest();
        next(b.Id, application, 3);
        Test.stopTest();
        Basic__c after = [SELECT Partner_First_Name__c, Partner_Has_Nino_values__c, Partner_Address_Unknown__c, Partner_same_as_claimant__c
                          FROM Basic__c WHERE Id = :b.Id];
        System.assertEquals('Tom', after.Partner_First_Name__c, 'step 3 as before');
        System.assertEquals('Never Had', after.Partner_Has_Nino_values__c);
        System.assert(after.Partner_Address_Unknown__c);
        System.assert(!after.Partner_same_as_claimant__c);
        Set<String> names = new Set<String>();
        for (Claimant_Company__c row : [SELECT Name FROM Claimant_Company__c WHERE Basic__c = :b.Id AND Is_Partner__c = true]) names.add(row.Name);
        System.assertEquals(new Set<String>{ 'Ford', 'Claim page job' }, names, 'the spouse employer typed on step 3 is saved, the Claim page one stays');
    }
}