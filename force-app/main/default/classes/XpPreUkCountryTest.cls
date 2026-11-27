/**
 * The years before the UK (QC call of 26/11/2026, John: "Birth to UK, UK to current"): XpPreUkCountry, the Lived &
 * Worked card's "Add the years before the UK" (XpLivedWorkedController.addPreUkRow) and the agent-only reminder in
 * BP_MissingInfo. Made-up data only. The card runs as a user with Claim_Permission_Access (it saves in user mode).
 */
@IsTest
private class XpPreUkCountryTest {

    private static final Date DOB = Date.newInstance(1945, 3, 12);
    private static final Date UK_FROM = Date.newInstance(1965, 9, 1);
    private static final String REMINDER = 'Ask: did they live in Ireland from birth until going to the UK? Add it in Lived & Worked (Add the years before the UK)';

    @TestSetup
    static void setup() {
        insert new List<Country__c>{
            new Country__c(Name = 'Ireland', Country_Code__c = 'IE'),
            new Country__c(Name = 'Australia', Country_Code__c = 'AU')
        };
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
            User u = new User(
                LastName = 'Preuk', Alias = 'preuk', Email = 'pre.uk@example.com',
                Username = 'pre.uk.' + System.currentTimeMillis() + '@example.com.test',
                ProfileId = p.Id, LocaleSidKey = 'en_GB', LanguageLocaleKey = 'en_US',
                TimeZoneSidKey = 'Europe/London', EmailEncodingKey = 'UTF-8'
            );
            insert u;
            for (PermissionSet ps : [SELECT Id FROM PermissionSet WHERE Name = 'Claim_Permission_Access']) {
                insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
            }
        }
    }

    private static User agent() {
        return [SELECT Id FROM User WHERE Alias = 'preuk' LIMIT 1];
    }

    // The usual shape (as on most claims of 26/11/2026): Irish, some years in the UK, Ireland "now" from the day she came back
    private static Basic__c person() {
        return new Basic__c(
            Status__c = 'Form In Progress', Track__c = 'A', First_Name__c = 'Test', Last_Name__c = 'Person', Claimant_title__c = 'Mrs',
            Claimant_dob__c = DOB, Claimant_marital_Status__c = 'Widowed', Claimant_nationality__c = 'Irish',
            Claimant_ever_Lived_UK__c = true, Claimant_lived_UK_From__c = UK_FROM, Claimant_lived_UK_to__c = Date.newInstance(1971, 8, 1),
            Claimant_Ever_Worked_UK__c = true, Claimant_worked_UK_From__c = UK_FROM, Claimant_worked_UK_To__c = Date.newInstance(1971, 8, 1),
            Current_Address_Abroad_Country_Name__c = 'Ireland', Current_Address_Abroad_Country__c = 'IE'
        );
    }

    private static Claimant_Country_lived__c irelandNow(Id claimId) {
        return new Claimant_Country_lived__c(Basic__c = claimId, Name = 'Ireland', Country_Type__c = 'IE', From_date__c = Date.newInstance(1971, 8, 1),
            Is_Live_Here_Now__c = true, Social_Security_Number__c = '1234567T');
    }

    private static Basic__c insertClaim(Basic__c b) {
        insert b;
        insert irelandNow(b.Id);
        return b;
    }

    // ---------------------------------------------------------------- the rule

    @IsTest
    static void homeCountryFromBirthToTheUkWithTheNumberOfItsRow() {
        Basic__c b = person();
        List<Claimant_Country_lived__c> rows = new List<Claimant_Country_lived__c>{
            irelandNow(null),
            new Claimant_Country_lived__c(Name = 'Australia', Country_Type__c = 'AU', From_date__c = Date.newInstance(1970, 1, 1),
                To_Date__c = Date.newInstance(1975, 1, 1), Social_Security_Number__c = 'TFN1')
        };
        XpPreUkCountry.Suggestion s = XpPreUkCountry.suggest(b, rows);
        System.assertNotEquals(null, s);
        System.assertEquals('IE', s.countryCode);
        System.assertEquals('Ireland', s.countryName);
        System.assertEquals(DOB, s.fromDate);
        System.assertEquals(UK_FROM, s.toDate);
        System.assertEquals('1234567T', s.socialSecurityNumber);
    }

    @IsTest
    static void nothingWhenARowOfTheirsStartsBeforeTheUk() {
        Basic__c b = person();
        List<Claimant_Country_lived__c> rows = new List<Claimant_Country_lived__c>{
            irelandNow(null),
            new Claimant_Country_lived__c(Name = 'Ireland', Country_Type__c = 'IE', From_date__c = DOB, To_Date__c = UK_FROM)
        };
        System.assertEquals(null, XpPreUkCountry.suggest(b, rows));
        System.assertEquals(false, XpPreUkCountry.isMissing(b, rows));
        // the husband's or wife's row does not count
        rows[1].Is_Partner__c = true;
        System.assertNotEquals(null, XpPreUkCountry.suggest(b, rows));
    }

    @IsTest
    static void nothingWithoutTheUkYearsOrTheDateOfBirthOrWhenBornThere() {
        List<Claimant_Country_lived__c> rows = new List<Claimant_Country_lived__c>{ irelandNow(null) };
        Basic__c never = person();
        never.Claimant_ever_Lived_UK__c = false;
        System.assertEquals(null, XpPreUkCountry.suggest(never, rows), 'never lived in the UK');

        Basic__c noDob = person();
        noDob.Claimant_dob__c = null;
        System.assertEquals(null, XpPreUkCountry.suggest(noDob, rows));

        Basic__c noDates = person();
        noDates.Claimant_lived_UK_From__c = null;
        noDates.Claimant_worked_UK_From__c = null;
        System.assertEquals(null, XpPreUkCountry.suggest(noDates, rows));

        Basic__c baby = person();
        baby.Claimant_lived_UK_From__c = DOB.addDays(XpPreUkCountry.MIN_DAYS);
        System.assertEquals(null, XpPreUkCountry.suggest(baby, rows), 'went to the UK as a baby');
        baby.Claimant_lived_UK_From__c = DOB.addDays(XpPreUkCountry.MIN_DAYS + 1);
        System.assertNotEquals(null, XpPreUkCountry.suggest(baby, rows));
    }

    @IsTest
    static void workedFromWhenTheLivedFromIsNotGiven() {
        Basic__c b = person();
        b.Claimant_lived_UK_From__c = null;
        b.Claimant_worked_UK_From__c = Date.newInstance(1963, 5, 1);
        System.assertEquals(Date.newInstance(1963, 5, 1), XpPreUkCountry.suggest(b, new List<Claimant_Country_lived__c>()).toDate);
    }

    @IsTest
    static void leftTheUkLessTheApproximateYearsWhenNoStartIsGiven() {
        Basic__c b = person();
        b.Claimant_lived_UK_From__c = null;
        b.Claimant_worked_UK_From__c = null;
        b.Claimant_lived_UK_to__c = Date.newInstance(1969, 3, 1);
        b.Approx_Years_in_UK__c = 6.5;
        XpPreUkCountry.Suggestion s = XpPreUkCountry.suggest(b, new List<Claimant_Country_lived__c>{ irelandNow(null) });
        System.assertEquals(Date.newInstance(1962, 9, 1), s.toDate);
        System.assertEquals(true, s.approximate);
        b.Approx_Years_in_UK__c = null;
        System.assertEquals(null, XpPreUkCountry.suggest(b, null), 'nothing to go on');
        System.assertEquals(false, XpPreUkCountry.suggest(person(), null).approximate);
    }

    @IsTest
    static void nationalityThenTheNowCountryThenNoCountry() {
        List<Claimant_Country_lived__c> rows = new List<Claimant_Country_lived__c>{ irelandNow(null) };
        rows[0].Country_Type__c = 'AU';
        rows[0].Name = 'Australia';

        Basic__c b = person();
        b.Current_Address_Abroad_Country__c = null;
        b.Current_Address_Abroad_Country_Name__c = null;
        XpPreUkCountry.Suggestion s = XpPreUkCountry.suggest(b, rows);
        System.assertEquals('IE', s.countryCode, 'Irish');
        System.assertEquals(null, s.socialSecurityNumber, 'no Irish row to copy the number from');

        b.Current_Address_Abroad_Country__c = 'GB';
        b.Claimant_nationality__c = 'IRISH';
        System.assertEquals('IE', XpPreUkCountry.suggest(b, rows).countryCode, 'the UK is never the country before the UK');

        b.Claimant_nationality__c = 'test';
        s = XpPreUkCountry.suggest(b, rows);
        System.assertEquals('AU', s.countryCode, 'the country marked now');
        System.assertEquals('1234567T', s.socialSecurityNumber);

        rows[0].Is_Live_Here_Now__c = false;
        s = XpPreUkCountry.suggest(b, rows);
        System.assertEquals(null, s.countryCode);
        System.assertEquals(DOB, s.fromDate);
        System.assertEquals(UK_FROM, s.toDate);
    }

    @IsTest
    static void homeCountryByNameWhenTheCodeIsMissing() {
        Basic__c b = person();
        b.Current_Address_Abroad_Country__c = null;
        b.Claimant_nationality__c = null;
        System.assertEquals('IE', XpPreUkCountry.suggest(b, null).countryCode);
    }

    // ---------------------------------------------------------------- the card

    @IsTest
    static void oneClickAddsTheRowAndTheOfferGoes() {
        System.runAs(agent()) {
            Basic__c b = insertClaim(person());
            XpLivedWorkedController.CardData d = XpLivedWorkedController.getData(b.Id);
            System.assertNotEquals(null, d.preUk);
            System.assertEquals('Ireland', d.preUk.countryName);

            Test.startTest();
            XpLivedWorkedController.SaveResult r = XpLivedWorkedController.addPreUkRow(b.Id);
            Test.stopTest();
            System.assertEquals(false, r.regenerating, 'Form In Progress has no pack yet');

            Claimant_Country_lived__c row = [
                SELECT Name, Country_Type__c, From_date__c, To_Date__c, Is_Live_Here_Now__c, Is_Partner__c, Social_Security_Number__c, Saved_By_Form__c
                FROM Claimant_Country_lived__c WHERE Id = :r.rowId
            ];
            System.assertEquals('Ireland', row.Name);
            System.assertEquals('IE', row.Country_Type__c);
            System.assertEquals(DOB, row.From_date__c);
            System.assertEquals(UK_FROM, row.To_Date__c);
            System.assertEquals(false, row.Is_Live_Here_Now__c);
            System.assertEquals(false, row.Is_Partner__c);
            System.assertEquals('1234567T', row.Social_Security_Number__c);
            System.assertEquals(false, row.Saved_By_Form__c);

            d = XpLivedWorkedController.getData(b.Id);
            System.assertEquals(null, d.preUk, 'a row starts before the UK now');
            System.assertEquals(2, d.countries.size());
            Boolean refused = false;
            try {
                XpLivedWorkedController.addPreUkRow(b.Id);
            } catch (AuraHandledException e) {
                refused = e.getMessage().startsWith('Nothing to add');
            }
            System.assert(refused, 'added once only');
        }
    }

    @IsTest
    static void lockedClaimIsRefused() {
        System.runAs(agent()) {
            Basic__c p = person();
            p.Status__c = 'Sent for eSignature';
            Basic__c b = insertClaim(p);
            String message;
            try {
                XpLivedWorkedController.addPreUkRow(b.Id);
            } catch (AuraHandledException e) {
                message = e.getMessage();
            }
            System.assertEquals('Out for eSignature: void the DocuSign envelope first.', message);
            System.assertEquals(1, [SELECT COUNT() FROM Claimant_Country_lived__c WHERE Basic__c = :b.Id]);
        }
    }

    @IsTest
    static void unknownCountryIsRefusedOnTheServer() {
        System.runAs(agent()) {
            Basic__c p = person();
            p.Current_Address_Abroad_Country__c = null;
            p.Current_Address_Abroad_Country_Name__c = null;
            p.Claimant_nationality__c = null;
            insert p;
            XpLivedWorkedController.CardData d = XpLivedWorkedController.getData(p.Id);
            System.assertEquals(null, d.preUk.countryCode, 'the card opens the add form with the dates in');
            String message;
            try {
                XpLivedWorkedController.addPreUkRow(p.Id);
            } catch (AuraHandledException e) {
                message = e.getMessage();
            }
            System.assertEquals('The country is not known: add it with + Add.', message);
        }
    }

    // ---------------------------------------------------------------- Missing Info

    private static List<BP_MissingInfo.Item> reminders(Id claimId) {
        List<BP_MissingInfo.Item> out = new List<BP_MissingInfo.Item>();
        for (BP_MissingInfo.Item i : BP_MissingInfo.check(BP_MissingInfo.load(claimId))) {
            if (i.agentText.startsWith('Ask: did they live in')) out.add(i);
        }
        return out;
    }

    @IsTest
    static void missingInfoRemindsTheAgentOnlyAndDoesNotBlock() {
        Basic__c b = insertClaim(person());
        List<BP_MissingInfo.Item> found = reminders(b.Id);
        System.assertEquals(1, found.size());
        System.assertEquals(REMINDER, found[0].agentText);
        System.assertEquals(null, found[0].clientText, 'never sent to the client');
        System.assertEquals(true, found[0].optional, 'does not block');
        List<BP_MissingInfo.Item> items = BP_MissingInfo.check(BP_MissingInfo.load(b.Id));
        System.assert(!BP_MissingInfo.agentTexts(items).contains(REMINDER), 'not in Missing_Info__c, not blocking');
        System.assert(!BP_MissingInfo.fieldValue(items).contains('Ask: did they live in'));
        Boolean inAgentGroup = false;
        for (BP_MissingInfo.GroupView g : BP_MissingInfo.panelGroups(BP_MissingInfo.load(b.Id), items)) {
            for (BP_MissingInfo.Item i : g.items) {
                if (i.agentText == REMINDER) inAgentGroup = g.label == 'For you to check';
            }
        }
        System.assert(inAgentGroup, 'listed under For you to check');

        insert new Claimant_Country_lived__c(Basic__c = b.Id, Name = 'Ireland', Country_Type__c = 'IE', From_date__c = DOB, To_Date__c = UK_FROM,
            Social_Security_Number__c = '1234567T');
        System.assertEquals(0, reminders(b.Id).size(), 'gone once the years before the UK are in');
    }

    @IsTest
    static void missingInfoWithoutACountryKnown() {
        Basic__c p = person();
        p.Current_Address_Abroad_Country__c = null;
        p.Current_Address_Abroad_Country_Name__c = null;
        p.Claimant_nationality__c = null;
        insert p;
        List<BP_MissingInfo.Item> found = reminders(p.Id);
        System.assertEquals(1, found.size());
        System.assert(found[0].agentText.startsWith('Ask: did they live in their home country from birth'), found[0].agentText);
    }
}