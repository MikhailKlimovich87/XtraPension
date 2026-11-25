/**
 * Audit of 22/11/2026, A8: a text ending in a double quote made the save fail. Every request wrapper read "" as null
 * with replaceAll('""', 'null'), and in JSON a text that ends in a quote ends in \"" : the replace broke the JSON.
 * The long form's body was fixed on 11/11/2026 (BP_RequestWrappers.blankToNull), but each section of it is serialised
 * and parsed again on its own, and so is the whole Short Form: a name, an address or a bank name still failed.
 * The tests post what the forms post and read the claim back; they use nothing the fix added, so the class also runs
 * against the code before it. Run there on 24/11/2026 (sandbox holding production's BP_PortalUtils,
 * BP_RequestWrappers and BP_ResponseWrappers; run 707RR00001gBXpN): 9 of the 11 failed, eight with
 * "System.JSONException: Unexpected character" and aBodyLargerThanTheRegularExpressionCouldRead with
 * "System.LimitException: Regex too complicated". The two that passed guard what must not change:
 * emptyAnswersAreStoredAsBefore (an empty answer is stored as it always was) and
 * blankToNullGivesWhatItsRegularExpressionGave (the loop gives what the regular expression gave).
 */
@IsTest
private class XpPortalQuotesTest {

    private static final String BS = '\\';
    // typed -> stored exactly so
    private static final List<String> TEXTS = new List<String>{
        'Liz "Betty"',          // ends in a double quote
        '""',                   // exactly two double quotes
        'C:' + BS + '"',        // a backslash before a quote
        'the ""Old"" mill',     // quotes in the middle
        'Flat 2' + BS           // ends in a backslash
    };

    private static Integer people = 0;

    private static Basic__c claim() {
        people++;
        Contact c = new Contact(LastName = 'Quotes' + people, Email = 'portal.quotes' + people + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = 'portal.quotes' + people + '@example.com';
        insert b;
        return b;
    }

    private static Map<String, Object> defaults() {
        return (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(new BP_RequestWrappers.ApplicationFullWrapper()));
    }

    private static Map<String, Object> section(String name, Map<String, Object> values) {
        Map<String, Object> base = (Map<String, Object>) defaults().get(name);
        base = base == null ? new Map<String, Object>() : base;
        base.putAll(values);
        return base;
    }

    private static Map<String, Object> post(Id claimId, Map<String, Object> application, Boolean autosave, Integer step) {
        Map<String, Object> body = new Map<String, Object>{
            'applicationId' => claimId, 'currentStep' => step, 'isAgentForm' => false,
            'isAutoSave' => autosave, 'isPartial' => autosave, 'application' => application
        };
        // the raw text the portal's server posts, parsed as BP_PortalService does
        return BP_PortalApplicationHelper.updateApplicationDetails(new BP_RequestWrappers.ApplicationDetailsDataWrapper(JSON.serialize(body)));
    }

    private static void assertSaved(Map<String, Object> result, String what) {
        System.assertEquals('success', result.get('status'), what + ': ' + result);
    }

    // ------------------------------------------------------------------------------------------- the long form

    @IsTest
    static void autosaveKeepsATextEndingInAQuoteInEverySection() {
        Basic__c b = claim();
        String t = TEXTS[0];
        Test.startTest();
        assertSaved(post(b.Id, new Map<String, Object>{
            'contactCommunication' => section('contactCommunication', new Map<String, Object>{ 'firstName' => t, 'lastName' => t }),
            'claimant' => section('claimant', new Map<String, Object>{ 'firstName' => 'John', 'surname' => 'Snow', 'otherNames' => t, 'maidenName' => t,
                'address1' => t, 'everLivedUKNotes' => t, 'marriageNotes' => t }),
            'partner' => section('partner', new Map<String, Object>{ 'otherNames' => t, 'address1' => t, 'referenceOnAnyDWPLetters' => t }),
            'claimantBenefits' => section('claimantBenefits', new Map<String, Object>{ 'isWaitingUkBenefitsText' => t }),
            'partnerBenefits' => section('partnerBenefits', new Map<String, Object>{ 'isWaitingUkBenefitsText' => t }),
            'bank' => section('bank', new Map<String, Object>{ 'bankName' => t, 'accountOwnerName' => t, 'address' => t }),
            'otherInformation' => new Map<String, Object>{ 'accountantName' => t, 'isAccountant' => true },
            'benefits' => new Map<String, Object>{ 'isYourPartnerCurrentlyGetPension' => true, 'isYourPartnerCurrentlyGetPensionText' => t }
        }, true, 2), 'autosave');
        Test.stopTest();
        Basic__c after = [SELECT Friend_First_Name__c, Friend_Last_Name__c, Claimant_other_names__c, Claimant_maiden_Name__c, Claimant_address1__c,
                          Claimant_Ever_Lived_UK_Notes__c, Marriage_Notes__c, Partner_Other_Name__c, Partner_Address1__c,
                          Partner_Reference_on_Any_DWP_Letters__c, Claimant_is_Waiting_Uk_Benefits_text__c, Partner_is_Waiting_Uk_Benefits_text__c,
                          Bank_Name__c, Bank_Account_Owner_Name__c, Bank_Address__c, Accountant_Name__c, isYourPartnerCurrentlyGetPensionText__c
                          FROM Basic__c WHERE Id = :b.Id];
        for (String f : new List<String>{ 'Friend_First_Name__c', 'Friend_Last_Name__c', 'Claimant_other_names__c', 'Claimant_maiden_Name__c',
                'Claimant_address1__c', 'Claimant_Ever_Lived_UK_Notes__c', 'Marriage_Notes__c', 'Partner_Other_Name__c', 'Partner_Address1__c',
                'Partner_Reference_on_Any_DWP_Letters__c', 'Claimant_is_Waiting_Uk_Benefits_text__c', 'Partner_is_Waiting_Uk_Benefits_text__c',
                'Bank_Name__c', 'Bank_Account_Owner_Name__c', 'Bank_Address__c', 'Accountant_Name__c', 'isYourPartnerCurrentlyGetPensionText__c' }) {
            System.assertEquals(t, after.get(f), f + ' is stored as typed');
        }
    }

    @IsTest
    static void autosaveStoresEveryKindOfQuotedTextAsTyped() {
        Basic__c b = claim();
        Test.startTest();
        for (String t : TEXTS) {
            assertSaved(post(b.Id, new Map<String, Object>{
                'claimant' => section('claimant', new Map<String, Object>{ 'firstName' => 'John', 'surname' => 'Snow', 'otherNames' => t }) }, true, 2), t);
            System.assertEquals(t, [SELECT Claimant_other_names__c FROM Basic__c WHERE Id = :b.Id].Claimant_other_names__c);
        }
        Test.stopTest();
    }

    @IsTest
    static void theListsKeepATextEndingInAQuote() {
        Basic__c b = claim();
        String t = 'The "Crown"';
        Test.startTest();
        assertSaved(post(b.Id, new Map<String, Object>{
            'claimant' => section('claimant', new Map<String, Object>{ 'firstName' => 'John', 'surname' => 'Snow', 'everWorkedUK' => true, 'mindedKids' => true,
                'ukCompanies' => new List<Object>{ new Map<String, Object>{ 'name' => t, 'country' => 'GBR', 'city' => t, 'address1' => '', 'fromDate' => '1970-01-05' } },
                'countriesLived' => new List<Object>{ new Map<String, Object>{ 'country' => 'IE', 'socialSecurityNumber' => t, 'fromDate' => '1980-01-01', 'toDate' => '' } },
                'children' => new List<Object>{ new Map<String, Object>{ 'name' => t, 'dob' => '1980-02-03', 'nino' => '' } } }),
            'otherInformation' => new Map<String, Object>{ 'isUKproperty' => true,
                'UkProperties' => new List<Object>{ new Map<String, Object>{ 'country' => 'GBR', 'address1' => t, 'address2' => '', 'city' => 'Hull', 'postcode' => 'HU1 1AA' } } }
        }, true, 2), 'autosave with lists');
        Test.stopTest();
        Claimant_Company__c employer = [SELECT Name, City__c, Address1__c FROM Claimant_Company__c WHERE Basic__c = :b.Id];
        System.assertEquals(t, employer.Name);
        System.assertEquals(t, employer.City__c);
        System.assertEquals(null, employer.Address1__c, 'an empty box is still stored empty');
        System.assertEquals(t, [SELECT Social_Security_Number__c FROM Claimant_Country_lived__c WHERE Basic__c = :b.Id].Social_Security_Number__c);
        System.assertEquals(t, [SELECT Name FROM Claimant_Child__c WHERE Basic__c = :b.Id].Name);
        System.assertEquals(t, [SELECT Address__c FROM Claimant_UK_Property__c WHERE Claim__c = :b.Id].Address__c);
    }

    @IsTest
    static void continueOnEachStepKeepsATextEndingInAQuote() {
        Basic__c b = claim();
        String t = TEXTS[0];
        Map<String, Object> application = defaults();
        application.put('contactCommunication', section('contactCommunication', new Map<String, Object>{ 'firstName' => t }));
        application.put('claimant', section('claimant', new Map<String, Object>{ 'firstName' => 'John', 'surname' => 'Snow', 'otherNames' => t }));
        application.put('partner', section('partner', new Map<String, Object>{ 'otherNames' => t }));
        application.put('claimantBenefits', section('claimantBenefits', new Map<String, Object>{ 'isWaitingUkBenefitsText' => t }));
        application.put('partnerBenefits', section('partnerBenefits', new Map<String, Object>{ 'isWaitingUkBenefitsText' => t }));
        Test.startTest();
        for (Integer step = 1; step <= 5; step++) {
            assertSaved(post(b.Id, application, false, step), 'Continue on step ' + step);
        }
        Test.stopTest();
        Basic__c after = [SELECT Friend_First_Name__c, Claimant_other_names__c, Partner_Other_Name__c, Claimant_is_Waiting_Uk_Benefits_text__c,
                          Partner_is_Waiting_Uk_Benefits_text__c FROM Basic__c WHERE Id = :b.Id];
        System.assertEquals(t, after.Friend_First_Name__c);
        System.assertEquals(t, after.Claimant_other_names__c);
        System.assertEquals(t, after.Partner_Other_Name__c);
        System.assertEquals(t, after.Claimant_is_Waiting_Uk_Benefits_text__c);
        System.assertEquals(t, after.Partner_is_Waiting_Uk_Benefits_text__c);
    }

    @IsTest
    static void emptyAnswersAreStoredAsBefore() {
        Basic__c b = claim();
        update new Basic__c(Id = b.Id, Claimant_other_names__c = 'Old', Friend_First_Name__c = 'Old', Bank_Name__c = 'Old', Partner_Other_Name__c = 'Old');
        Test.startTest();
        // an emptied box is posted as "": it empties the field, as it always did
        assertSaved(post(b.Id, new Map<String, Object>{
            'contactCommunication' => section('contactCommunication', new Map<String, Object>{ 'firstName' => '' }),
            'claimant' => section('claimant', new Map<String, Object>{ 'firstName' => 'John', 'surname' => 'Snow', 'otherNames' => '' }),
            'partner' => section('partner', new Map<String, Object>{ 'otherNames' => '' }),
            'bank' => section('bank', new Map<String, Object>{ 'bankName' => '' })
        }, true, 2), 'autosave with empty boxes');
        Test.stopTest();
        Basic__c after = [SELECT Claimant_other_names__c, Friend_First_Name__c, Bank_Name__c, Partner_Other_Name__c FROM Basic__c WHERE Id = :b.Id];
        System.assertEquals(null, after.Claimant_other_names__c);
        System.assertEquals(null, after.Friend_First_Name__c);
        System.assertEquals(null, after.Bank_Name__c);
        System.assertEquals(null, after.Partner_Other_Name__c);
    }

    @IsTest
    static void anEmptiedBoxBesideAQuotedTextIsStillEmptied() {
        Basic__c b = claim();
        update new Basic__c(Id = b.Id, Claimant_maiden_Name__c = 'Old');
        Test.startTest();
        assertSaved(post(b.Id, new Map<String, Object>{
            'claimant' => section('claimant', new Map<String, Object>{ 'firstName' => 'John', 'surname' => 'Snow', 'otherNames' => TEXTS[0], 'maidenName' => '' }) }, true, 2), 'autosave');
        Test.stopTest();
        Basic__c after = [SELECT Claimant_other_names__c, Claimant_maiden_Name__c FROM Basic__c WHERE Id = :b.Id];
        System.assertEquals(TEXTS[0], after.Claimant_other_names__c);
        System.assertEquals(null, after.Claimant_maiden_Name__c, 'the empty box next to it is emptied, not turned into text');
    }

    // ------------------------------------------------------------------------------------------- the Short Form

    private static Map<String, Object> shortSave(Id claimId, String track, Map<String, Object> client, Map<String, Object> trackBody) {
        Map<String, Object> c = new Map<String, Object>{ 'firstName' => 'John', 'lastName' => 'Snow', 'email' => 'portal.quotes@example.com', 'maritalStatus' => 'Married', 'everLivedUK' => true };
        c.putAll(client);
        String body = JSON.serialize(new Map<String, Object>{ 'applicationId' => claimId, 'isAutoSave' => true,
            'application' => new Map<String, Object>{ 'track' => track, 'client' => c, 'track' + track => trackBody } });
        return BP_PortalApplicationHelper.updateApplicationDetailsEnvelope(new BP_RequestWrappers.ShortApplicationDataWrapper(body));
    }

    @IsTest
    static void shortFormSaveStoresEveryKindOfQuotedTextAsTyped() {
        Basic__c b = claim();
        Test.startTest();
        for (String t : TEXTS) {
            assertSaved(shortSave(b.Id, 'B', new Map<String, Object>{ 'middleName' => t, 'address1' => t, 'marriageNotes' => t },
                new Map<String, Object>{ 'husbandFirstName' => t, 'townsLived' => t, 'sameAddress' => true,
                    'employers' => new List<Object>{ new Map<String, Object>{ 'name' => t, 'country' => 'GBR', 'city' => '' } } }), 'Short Form Save of ' + t);
            Basic__c after = [SELECT Claimant_Middle_Name__c, Claimant_Address1__c, Marriage_Notes__c, Partner_First_Name__c, Partner_Towns_Lived__c FROM Basic__c WHERE Id = :b.Id];
            System.assertEquals(t, after.Claimant_Middle_Name__c);
            System.assertEquals(t, after.Claimant_Address1__c);
            System.assertEquals(t, after.Marriage_Notes__c);
            System.assertEquals(t, after.Partner_First_Name__c);
            System.assertEquals(t, after.Partner_Towns_Lived__c);
            Claimant_Company__c employer = [SELECT Name, City__c FROM Claimant_Company__c WHERE Basic__c = :b.Id];
            System.assertEquals(t, employer.Name);
            System.assertEquals(null, employer.City__c);
        }
        Test.stopTest();
    }

    @IsTest
    static void shortFormTracksAAndCKeepATextEndingInAQuote() {
        Basic__c a = claim();
        Basic__c c = claim();
        String t = TEXTS[0];
        Test.startTest();
        assertSaved(shortSave(a.Id, 'A', new Map<String, Object>{ 'maidenName' => t }, new Map<String, Object>{ 'hasNino' => 'Yes', 'nino' => t }), 'track A');
        assertSaved(shortSave(c.Id, 'C', new Map<String, Object>{ 'maidenName' => t }, new Map<String, Object>{ 'wifeHasNino' => 'Yes', 'wifeNino' => t, 'address1' => t }), 'track C');
        Test.stopTest();
        System.assertEquals(t, [SELECT Claimant_nino__c FROM Basic__c WHERE Id = :a.Id].Claimant_nino__c);
        Basic__c afterC = [SELECT Partner_Nino__c, Partner_Address1__c, Claimant_maiden_Name__c FROM Basic__c WHERE Id = :c.Id];
        System.assertEquals(t, afterC.Partner_Nino__c);
        System.assertEquals(t, afterC.Partner_Address1__c);
        System.assertEquals(t, afterC.Claimant_maiden_Name__c);
    }

    // ------------------------------------------------------------------------------------------- the other wrappers

    @IsTest
    static void thePaymentPageAndTheSmallWrappersReadAQuotedText() {
        String t = TEXTS[0];
        BP_RequestWrappers.ApplicationCreateDataWrapper created = new BP_RequestWrappers.ApplicationCreateDataWrapper(
            JSON.serialize(new Map<String, Object>{ 'id' => 'pi_1', 'firstName' => t, 'lastName' => '', 'friendFirstName' => '""' }));
        System.assertEquals(t, created.firstName);
        System.assertEquals(null, created.lastName, 'an empty answer is still null');
        System.assertEquals('""', created.friendFirstName);
        System.assertEquals(t, new BP_RequestWrappers.PensionWrapper(JSON.serialize(new Map<String, Object>{ 'startDate' => t })).startDate);
        System.assertEquals(t, new BP_RequestWrappers.UkPropertiesWrapper(JSON.serialize(new Map<String, Object>{ 'address1' => t, 'city' => '' })).address1);
        System.assertEquals(t, new BP_RequestWrappers.OtherWrapper(JSON.serialize(new Map<String, Object>{ 'accountantName' => t })).accountantName);
        System.assertEquals(t, new BP_RequestWrappers.BenefitsWrapper(JSON.serialize(new Map<String, Object>{ 'isYourPartnerCurrentlyGetPensionText' => t })).isYourPartnerCurrentlyGetPensionText);
        System.assertEquals(t, new BP_RequestWrappers.CountryLivedWrapper(JSON.serialize(new Map<String, Object>{ 'socialSecurityNumber' => t })).socialSecurityNumber);
        System.assertEquals(t, new BP_RequestWrappers.ChildrenWrapper(JSON.serialize(new Map<String, Object>{ 'name' => t })).name);
        System.assertEquals(t, new BP_RequestWrappers.CompaniesWrapper(JSON.serialize(new Map<String, Object>{ 'name' => t, 'city' => '' })).name);
    }

    // ------------------------------------------------------------------------------------------- no regular expression

    // blankToNull was replaceAll('(?<!\\\\)""', 'null') until 24/11/2026. Every text of up to 7 characters made of a
    // quote, a backslash, a letter and a comma (21,844 texts): the same answer as that expression gave.
    @IsTest
    static void blankToNullGivesWhatItsRegularExpressionGave() {
        Pattern before = Pattern.compile('(?<!\\\\)""');
        List<String> alphabet = new List<String>{ '"', BS, 'a', ',' };
        List<String> texts = new List<String>{ '' };
        Integer start = 0;
        Integer checked = 0;
        for (Integer length = 1; length <= 7; length++) {
            Integer upTo = texts.size();
            for (Integer i = start; i < upTo; i++) {
                for (String c : alphabet) {
                    String text = texts[i] + c;
                    if (length < 7) texts.add(text);
                    String expected = before.matcher(text).replaceAll('null');
                    if (BP_RequestWrappers.blankToNull(text) != expected) {
                        System.assert(false, 'for ' + text + ' expected ' + expected + ', got ' + BP_RequestWrappers.blankToNull(text));
                    }
                    checked++;
                }
            }
            start = upTo;
        }
        System.assertEquals(21844, checked);
        System.assertEquals('', BP_RequestWrappers.blankToNull(''));
        System.assertEquals('{"a":null,"b":"x\\"","c":[null,null],"d":"\\"\\""}', BP_RequestWrappers.blankToNull('{"a":"","b":"x\\"","c":["",""],"d":"\\"\\""}'));
    }

    // The regular expression stopped ("Regex too complicated", which cannot be caught) on a body of about 325,000
    // characters; with every notes box full the long form's body can be 410,000. Here: about 360,000.
    @IsTest
    static void aBodyLargerThanTheRegularExpressionCouldRead() {
        String notes = 'The client said "yes" and then:\\n'.repeat(10000);   // 330,000 characters typed, quotes and backslashes in it
        String typed = notes + ' and it ends in a "quote"';
        String body = JSON.serialize(new Map<String, Object>{ 'agent' => '', 'otherInformation' => new Map<String, Object>{ 'notes' => typed, 'accountantName' => '' } });
        System.assert(body.length() > 340000, 'a body past the limit: ' + body.length());
        Test.startTest();
        BP_RequestWrappers.ApplicationFullWrapper parsed = new BP_RequestWrappers.ApplicationFullWrapper(body);
        Test.stopTest();
        System.assertEquals(typed, parsed.otherInformation.notes, 'every character as typed');
        System.assertEquals(null, parsed.otherInformation.accountantName, 'the empty answer beside it is still read as empty');
        System.assertEquals('', parsed.agent);
    }
}