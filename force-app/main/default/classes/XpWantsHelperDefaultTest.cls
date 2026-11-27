@isTest
private class XpWantsHelperDefaultTest {
    static Integer people = 0;

    static Basic__c claim(String status, Map<String, Object> fields) {
        people++;
        // One contact per claim (the org's duplicate rule refuses a second one with the same email)
        Contact c = new Contact(LastName = 'Helper' + people, Email = 'helper.test' + people + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Status__c = status;
        b.Wants_Helper__c = null;
        for (String f : new List<String>{ 'Friend_First_Name__c', 'Friend_Last_Name__c', 'Friend_Phone__c', 'Friend_Email__c', 'Relationship__c' }) {
            b.put(f, null);
        }
        if (fields != null) {
            for (String f : fields.keySet()) b.put(f, fields.get(f));
        }
        insert b;
        return b;
    }

    static String answer(Basic__c b) {
        return [SELECT Wants_Helper__c FROM Basic__c WHERE Id = :b.Id].Wants_Helper__c;
    }

    @isTest
    static void blankOnTheSaleBecomesNo() {
        Basic__c b = claim('Form In Progress', null);
        System.assertEquals(null, answer(b), 'before the sale: left blank');

        Test.startTest();
        update new Basic__c(Id = b.Id, Status__c = 'Validation Call');
        Test.stopTest();
        System.assertEquals('No', answer(b));
    }

    @isTest
    static void createdPastTheSale() {
        System.assertEquals('No', answer(claim('Pending Client', null)));
    }

    @isTest
    static void helperDetailsOrAnAnswerAreKept() {
        Basic__c withHelper = claim('Form In Progress', new Map<String, Object>{ 'Friend_First_Name__c' => 'Mary' });
        Basic__c onlyEmail = claim('Form In Progress', new Map<String, Object>{ 'Friend_Email__c' => 'mary@example.com' });
        Basic__c yes = claim('Form In Progress', new Map<String, Object>{ 'Wants_Helper__c' => 'Yes' });
        update new List<Basic__c>{
            new Basic__c(Id = withHelper.Id, Status__c = 'Validation Call'),
            new Basic__c(Id = onlyEmail.Id, Status__c = 'Pending Client'),
            new Basic__c(Id = yes.Id, Status__c = 'Validation Call')
        };
        System.assertEquals(null, answer(withHelper), 'a helper was given: the validation agent answers');
        System.assertEquals(null, answer(onlyEmail));
        System.assertEquals('Yes', answer(yes));
    }

    @isTest
    static void onlyWhenTheStatusMoves() {
        // a claim already past the sale whose answer is cleared by hand keeps the blank until the status moves again
        Basic__c b = claim('Pending Client', null);
        update new Basic__c(Id = b.Id, Wants_Helper__c = null);
        System.assertEquals(null, answer(b));
        update new Basic__c(Id = b.Id, Status__c = 'Form completed');
        System.assertEquals('No', answer(b));
    }

    @isTest
    static void rule() {
        System.assert(!XpWantsHelperDefault.needsDefault(new Basic__c()), 'no status');
        System.assert(!XpWantsHelperDefault.needsDefault(new Basic__c(Status__c = 'Form In Progress')));
        System.assert(XpWantsHelperDefault.needsDefault(new Basic__c(Status__c = 'Agent Check')));
        System.assert(!XpWantsHelperDefault.needsDefault(new Basic__c(Status__c = 'Agent Check', Relationship__c = 'Son')));
        System.assert(!XpWantsHelperDefault.needsDefault(new Basic__c(Status__c = 'Agent Check', Friend_Phone__c = '+353 87 000 0000')));
        System.assert(!XpWantsHelperDefault.needsDefault(new Basic__c(Status__c = 'Agent Check', Wants_Helper__c = 'No')));
    }
}