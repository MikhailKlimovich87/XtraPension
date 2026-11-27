/**
 * Missing Info and postcodes (owner's decision of 25/11/2026, docs/claims-audit-2026-11-22/findings-raw.md, section N).
 * A blank postcode is asked as before; "NA", "NOT KNOWN", "UNKNOWN", "NONE" are accepted as before. On a UK row a whole
 * UK postcode or its first part (the outward code alone or with the sector digit, John's instruction of 20/11/2026) is
 * accepted. New: a slip in "For you to check", for the agent only (never in the client's e-mail, does not block the
 * claim, not in Missing_Info__c), for a value that looks invented on any address and, on a UK employer or UK address
 * row, for any other text that fits none of the accepted shapes.
 * The methods marked "before and after" pass on production's BP_MissingInfo of 24/11/2026 14:24 UTC too: they are
 * what must not change. This class names nothing new, so it compiles on that code.
 */
@IsTest
private class XpPostcodeMissingInfoTest {

    private static final String UK = 'UK postcode looks invented: ';
    private static final String UK_END = '. Correct it, put the first part if that is all that is known, or NA';
    private static final String ABROAD_END = '. Correct it, or put NA if it is not known';

    // A married client on her own record, living in Ireland, Irish bank, husband at the same address
    private static Basic__c claim(Map<String, Object> fields) {
        Contact c = new Contact(LastName = 'Kelly', Email = 'xp.postcode.' + Crypto.getRandomInteger() + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = c.Email;
        b.First_Name__c = 'Mary';
        b.Last_Name__c = 'Kelly';
        b.Claimant_title__c = 'Mrs';
        b.Claimant_marital_Status__c = 'Married';
        b.Claimant_date_Of_Marriage__c = Date.newInstance(1962, 6, 1);
        b.Track__c = 'A';
        b.Partner_Title__c = 'Mr';
        b.Partner_First_Name__c = 'Sean';
        b.Partner_Surname__c = 'Kelly';
        b.Partner_DOB__c = Date.newInstance(1938, 1, 1);
        b.Partner_same_as_claimant__c = true;
        b.Eircode__c = 'D04 HX07';
        b.Current_Address_Abroad_Country_Name__c = 'Ireland';
        b.Bank_Country__c = 'Ireland';
        b.Bank_Country_Code__c = 'IE';
        b.Bank_Post_Code__c = 'D02 KX20';
        for (String f : fields.keySet()) b.put(f, fields.get(f));
        insert b;
        return b;
    }

    // Row n of the claim (the rows come ordered by From date): a UK home address, or an employer called "Employer n"
    private static Claimant_Company__c row(Id basicId, Integer n, Boolean home, Boolean partner, String postcode, String country) {
        return new Claimant_Company__c(Basic__c = basicId, Name = home ? 'United Kingdom' : 'Employer ' + n, Is_Addresses__c = home,
            Is_Partner__c = partner, Address1__c = n + ' High Street', City__c = 'Leeds', Postcode__c = postcode, Country__c = country,
            From_Date__c = Date.newInstance(1950 + n, 1, 1), To_Date__c = Date.newInstance(1950 + n, 12, 31));
    }

    private static List<BP_MissingInfo.Item> items(Id basicId) {
        return BP_MissingInfo.check(BP_MissingInfo.load(basicId));
    }

    private static List<BP_MissingInfo.Item> slipItems(Id basicId) {
        List<BP_MissingInfo.Item> out = new List<BP_MissingInfo.Item>();
        for (BP_MissingInfo.Item i : items(basicId)) {
            if (i.agentText.contains('looks invented')) out.add(i);
        }
        return out;
    }

    private static List<String> slips(Id basicId) {
        List<String> out = new List<String>();
        for (BP_MissingInfo.Item i : slipItems(basicId)) out.add(i.agentText);
        return out;
    }

    private static String clientTexts(Id basicId) {
        List<String> out = new List<String>();
        for (BP_MissingInfo.Item i : BP_MissingInfo.clientItems(items(basicId))) out.add(i.clientText);
        return String.join(out, ' | ');
    }

    @IsTest
    static void ukRowsWithAnInventedOrUnreadablePostcodeGetASlip() {
        Basic__c b = claim(new Map<String, Object>());
        insert new List<Claimant_Company__c>{
            row(b.Id, 1, true, false, 'XXXX', 'United Kingdom'), row(b.Id, 2, true, false, 'FB111111', 'United Kingdom'),
            row(b.Id, 3, false, false, 'F2981111', 'United Kingdom'), row(b.Id, 4, true, false, '0000', 'United Kingdom'),
            row(b.Id, 5, false, false, '-', 'United Kingdom'), row(b.Id, 6, true, false, ' BT1111 ', 'United Kingdom'),
            row(b.Id, 7, false, false, 'TBC', 'United Kingdom'), row(b.Id, 8, true, false, 'London', 'United Kingdom'),
            // accepted, between them: a first part, a whole postcode
            row(b.Id, 9, true, false, 'S35', 'United Kingdom'), row(b.Id, 10, false, false, 'LS9 7DN', 'United Kingdom')
        };
        System.assertEquals(new List<String>{
            UK + 'UK home address 1 "XXXX"' + UK_END, UK + 'UK home address 2 "FB111111"' + UK_END, UK + 'Employer 3 "F2981111"' + UK_END,
            UK + 'UK home address 4 "0000"' + UK_END, UK + 'Employer 5 "-"' + UK_END, UK + 'UK home address 6 "BT1111"' + UK_END,
            UK + 'Employer 7 "TBC"' + UK_END, UK + 'UK home address 8 "London"' + UK_END
        }, slips(b.Id));
        for (BP_MissingInfo.Item i : slipItems(b.Id)) {
            System.assertEquals(null, i.clientText, 'never asked of the client: ' + i.agentText);
            System.assertEquals(true, i.optional, 'does not block the claim: ' + i.agentText);
            System.assertEquals(new List<String>{ 'Postcode__c' }, i.fields);
        }
    }

    @IsTest
    static void aSlipIsForTheAgentOnly() {
        Basic__c b = claim(new Map<String, Object>());
        insert row(b.Id, 1, true, false, 'F2981111', 'United Kingdom');
        String slip = UK + 'UK home address 1 "F2981111"' + UK_END;
        System.assertEquals(new List<String>{ slip }, slips(b.Id));
        List<BP_MissingInfo.Item> all = items(b.Id);
        System.assert(!BP_MissingInfo.agentTexts(all).contains(slip), 'not a blocking line');
        System.assert(!BP_MissingInfo.fieldValue(all).contains('looks invented'), 'not in Missing_Info__c');
        System.assert(!clientTexts(b.Id).contains('F2981111'), 'not asked of the client');
        for (BP_MissingInfo.Item i : XpMissingInfoAuto.startTicked(BP_MissingInfo.clientItems(all))) {
            System.assert(!i.agentText.contains('looks invented'), 'not in the automatic e-mail');
        }
        // the panel: under "For you to check", last; the e-mail it would build does not have it
        Map<String, Object> panel = BP_MissingInfo.refresh(b.Id, false);
        List<BP_MissingInfo.GroupView> groups = (List<BP_MissingInfo.GroupView>) panel.get('groups');
        BP_MissingInfo.GroupView last = groups[groups.size() - 1];
        System.assertEquals('For you to check', last.label);
        Boolean there = false;
        for (BP_MissingInfo.Item i : last.items) there = there || i.agentText == slip;
        System.assert(there, last.items);
        Map<String, Object> mail = BP_MissingInfo.previewAsking(b.Id, null, null, null);
        System.assert(!((String) mail.get('html')).contains('looks invented') && !((String) mail.get('html')).contains('F2981111'), mail.get('html'));
        System.assert(!((String) mail.get('whatsapp')).contains('F2981111'), mail.get('whatsapp'));
        System.assert(![SELECT Missing_Info__c FROM Basic__c WHERE Id = :b.Id].Missing_Info__c.contains('looks invented'));
    }

    // before and after: two claims alike but for the postcodes ("F2981111", "XXXX", "FB111111" against whole UK postcodes)
    // give the same Missing_Info__c, the same blocking lines, the same client lines, the same e-mail and the same
    // automatic e-mail; only the slips differ
    @IsTest
    static void nothingElseChanges() {
        Basic__c a = claim(new Map<String, Object>{ 'Bank_IBAN__c' => null });
        Basic__c b = claim(new Map<String, Object>{ 'Bank_IBAN__c' => null });
        insert new List<Claimant_Company__c>{
            row(a.Id, 1, true, false, 'F2981111', 'United Kingdom'), row(a.Id, 2, false, false, 'XXXX', 'United Kingdom'),
            row(a.Id, 3, false, true, 'FB111111', 'United Kingdom'), row(a.Id, 4, true, false, null, 'United Kingdom'),
            row(b.Id, 1, true, false, 'BT30 6AA', 'United Kingdom'), row(b.Id, 2, false, false, 'LS9 7DN', 'United Kingdom'),
            row(b.Id, 3, false, true, 'SW1A 1AA', 'United Kingdom'), row(b.Id, 4, true, false, null, 'United Kingdom')
        };
        List<BP_MissingInfo.Item> ia = items(a.Id);
        List<BP_MissingInfo.Item> ib = items(b.Id);
        System.assertEquals(BP_MissingInfo.fieldValue(ib), BP_MissingInfo.fieldValue(ia));
        System.assertEquals(BP_MissingInfo.agentTexts(ib), BP_MissingInfo.agentTexts(ia));
        System.assertEquals(clientTexts(b.Id), clientTexts(a.Id));
        System.assertEquals(XpMissingInfoAuto.startTicked(BP_MissingInfo.clientItems(ib)).size(), XpMissingInfoAuto.startTicked(BP_MissingInfo.clientItems(ia)).size());
        System.assertEquals((String) BP_MissingInfo.previewAsking(b.Id, null, null, null).get('html'), (String) BP_MissingInfo.previewAsking(a.Id, null, null, null).get('html'));
        Map<String, Object> pa = BP_MissingInfo.refresh(a.Id, false);
        Map<String, Object> pb = BP_MissingInfo.refresh(b.Id, false);
        for (String k : new List<String>{ 'missing', 'optional', 'blocking', 'clientCount' }) System.assertEquals(pb.get(k), pa.get(k), k);
        System.assertEquals([SELECT Missing_Info__c FROM Basic__c WHERE Id = :b.Id].Missing_Info__c, [SELECT Missing_Info__c FROM Basic__c WHERE Id = :a.Id].Missing_Info__c);
        // the blank one is asked in both, as before
        System.assert(BP_MissingInfo.agentTexts(ia).contains('UK home address 4: address (postcode)'), BP_MissingInfo.agentTexts(ia));
    }

    // before and after
    @IsTest
    static void notKnownWordsAreAccepted() {
        Basic__c b = claim(new Map<String, Object>());
        insert new List<Claimant_Company__c>{
            row(b.Id, 1, true, false, 'NA', 'United Kingdom'), row(b.Id, 2, false, false, 'N/A', 'United Kingdom'),
            row(b.Id, 3, true, false, 'N.A.', 'United Kingdom'), row(b.Id, 4, false, false, 'NOT KNOWN', 'United Kingdom'),
            row(b.Id, 5, true, false, 'Unknown', 'United Kingdom'), row(b.Id, 6, false, false, 'none', 'United Kingdom'),
            row(b.Id, 7, true, true, 'NA', 'United Kingdom')
        };
        update new Basic__c(Id = b.Id, Eircode__c = 'NA', Bank_Post_Code__c = 'N/A', Partner_same_as_claimant__c = false,
            Partner_Address1__c = '1 Main Street', Partner_City__c = 'Cork', Partner_Postcode__c = 'NOT KNOWN', Partner_Country__c = 'Ireland');
        System.assertEquals(new List<String>(), slips(b.Id));
        String lines = String.join(BP_MissingInfo.agentTexts(items(b.Id)), ' | ');
        System.assert(!lines.contains('postcode') && !lines.contains('Eircode'), lines);
    }

    // before and after: John (training call of 20/11/2026) told the agents to type the first part of the postcode when the
    // whole one is not known: the outward code alone or with the sector digit
    @IsTest
    static void firstPartsAreAccepted() {
        Basic__c b = claim(new Map<String, Object>());
        List<String> parts = new List<String>{ 'S35', 'N7', 'BT1', 'SW1A', 'NW5 2', 'CV37 0', 'W4 5', 'B11 1', 'W11 1', 'tw8 9' };
        List<Claimant_Company__c> rows = new List<Claimant_Company__c>();
        for (Integer n = 0; n < parts.size(); n++) rows.add(row(b.Id, n + 1, Math.mod(n, 2) == 0, n == 9, parts[n], 'United Kingdom'));
        insert rows;
        System.assertEquals(new List<String>(), slips(b.Id));
        System.assert(!String.join(BP_MissingInfo.agentTexts(items(b.Id)), ' | ').contains('postcode'));
    }

    // before and after
    @IsTest
    static void aBlankPostcodeIsAskedAsBefore() {
        Basic__c b = claim(new Map<String, Object>());
        insert new List<Claimant_Company__c>{ row(b.Id, 1, true, false, null, 'United Kingdom'), row(b.Id, 2, false, false, '  ', 'United Kingdom') };
        System.assertEquals(new List<String>(), slips(b.Id));
        List<String> lines = BP_MissingInfo.agentTexts(items(b.Id));
        System.assert(lines.contains('UK home address 1: address (postcode)'), lines);
        System.assert(lines.contains('Employer 2: address (postcode)'), lines);
        String client = clientTexts(b.Id);
        System.assert(client.contains('UK home address 1: the postcode where you lived, if you know it'), client);
        System.assert(client.contains('Employer 2: the postcode where you worked, if you know it'), client);
    }

    // before and after
    @IsTest
    static void wholeUkPostcodesAreNotFlagged() {
        Basic__c b = claim(new Map<String, Object>());
        insert new List<Claimant_Company__c>{
            row(b.Id, 1, true, false, 'SW1A 1AA', 'United Kingdom'), row(b.Id, 2, false, false, 'sw1a1aa', 'United Kingdom'),
            row(b.Id, 3, true, false, ' BT30  6AA ', 'United Kingdom'), row(b.Id, 4, false, false, 'W4 5TF', 'United Kingdom'),
            row(b.Id, 5, true, true, 'SE58RS', 'United Kingdom')
        };
        System.assertEquals(new List<String>(), slips(b.Id));
        System.assert(!String.join(BP_MissingInfo.agentTexts(items(b.Id)), ' | ').contains('postcode'));
    }

    @IsTest
    static void theHusbandsUkRows() {
        Basic__c b = claim(new Map<String, Object>());
        insert new List<Claimant_Company__c>{ row(b.Id, 1, true, true, 'XXXX', 'United Kingdom'), row(b.Id, 2, false, true, 'F2981111', 'United Kingdom'),
            row(b.Id, 3, true, true, 'S35', 'United Kingdom') };
        System.assertEquals(new List<String>{ UK + 'Husband, UK home address 1 "XXXX"' + UK_END, UK + 'Husband, Employer 2 "F2981111"' + UK_END }, slips(b.Id));
        update new Basic__c(Id = b.Id, Claimant_marital_Status__c = 'Widowed');
        System.assertEquals(new List<String>{ UK + 'Late husband, UK home address 1 "XXXX"' + UK_END, UK + 'Late husband, Employer 2 "F2981111"' + UK_END }, slips(b.Id));
    }

    // before and after: on a Single claim the husband's or wife's rows are skipped, as the lines above skip them
    @IsTest
    static void aSingleClaimSkipsTheSpousesRows() {
        Basic__c b = claim(new Map<String, Object>{ 'Claimant_marital_Status__c' => 'Single' });
        insert new List<Claimant_Company__c>{ row(b.Id, 1, true, true, 'XXXX', 'United Kingdom'), row(b.Id, 2, false, true, 'F2981111', 'United Kingdom') };
        System.assertEquals(new List<String>(), slips(b.Id));
    }

    @IsTest
    static void addressesAbroadOnlyInventedValues() {
        Basic__c b = claim(new Map<String, Object>{ 'Eircode__c' => 'XXXX', 'Bank_Post_Code__c' => '-', 'Partner_same_as_claimant__c' => false,
            'Partner_Address1__c' => '1 Main Street', 'Partner_City__c' => 'Cork', 'Partner_Postcode__c' => '0000', 'Partner_Country__c' => 'Ireland' });
        System.assertEquals(new List<String>{
            'Eircode looks invented: home address "XXXX"' + ABROAD_END,
            'Eircode looks invented: Husband\'s address "0000"' + ABROAD_END,
            'Eircode looks invented: bank branch "-"' + ABROAD_END
        }, slips(b.Id));
        Map<String, List<String>> fields = new Map<String, List<String>>();
        for (BP_MissingInfo.Item i : slipItems(b.Id)) {
            System.assertEquals(null, i.clientText);
            System.assertEquals(true, i.optional);
            fields.put(i.agentText.substringBetween(': ', ' "'), i.fields);
        }
        System.assertEquals(new List<String>{ 'Eircode__c' }, fields.get('home address'));
        System.assertEquals(new List<String>{ 'Partner_Postcode__c' }, fields.get('Husband\'s address'));
        System.assertEquals(new List<String>{ 'Bank_Post_Code__c' }, fields.get('bank branch'));
        // Australia: "postcode"
        update new Basic__c(Id = b.Id, Current_Address_Abroad_Country_Name__c = 'Australia', Eircode__c = '9999', Bank_Country__c = 'Australia',
            Bank_Country_Code__c = 'AU', Bank_Post_Code__c = 'X', Partner_Country__c = 'Australia', Partner_Postcode__c = '2000');
        System.assertEquals(new List<String>{ 'Postcode looks invented: home address "9999"' + ABROAD_END, 'Postcode looks invented: bank branch "X"' + ABROAD_END }, slips(b.Id));
        // a row whose country is not the UK: only an invented value
        update new Basic__c(Id = b.Id, Eircode__c = '2000', Bank_Post_Code__c = '2000');
        insert new List<Claimant_Company__c>{ row(b.Id, 1, false, false, '91000', 'test'), row(b.Id, 2, false, false, '0000', 'test') };
        System.assertEquals(new List<String>{ 'Postcode looks invented: Employer 2 "0000"' + ABROAD_END }, slips(b.Id));
    }

    // before and after: real codes abroad stay as they are, whatever their shape
    @IsTest
    static void addressesAbroadKeepTheirCodes() {
        Basic__c b = claim(new Map<String, Object>{ 'Partner_same_as_claimant__c' => false, 'Partner_Address1__c' => '1 Main Street',
            'Partner_City__c' => 'Cork', 'Partner_Country__c' => 'Ireland' });
        List<List<String>> shapes = new List<List<String>>{
            // current address, its country, the husband's postcode, the bank's postcode
            new List<String>{ 'D04 HX07', 'Ireland', 'P85', 'D02 KX20' },
            new List<String>{ 'D6WK278', 'Ireland', 'D11', 'CRUMLIN' },
            new List<String>{ 'NA', 'Ireland', 'NONE', 'N/A' },
            new List<String>{ '2000', 'Australia', '3000', '6000' },
            new List<String>{ 'K1A 0B1', 'Canada', 'M5V 3L9', 'TBC' },
            new List<String>{ 'BT30 6AA', 'United Kingdom', 'BT1', 'N7' }
        };
        for (List<String> s : shapes) {
            update new Basic__c(Id = b.Id, Eircode__c = s[0], Current_Address_Abroad_Country_Name__c = s[1], Partner_Postcode__c = s[2], Bank_Post_Code__c = s[3]);
            System.assertEquals(new List<String>(), slips(b.Id), String.join(s, ', '));
        }
    }

    // before and after: the husband's address is not printed when it is not known or is the client's own, so it is not checked
    @IsTest
    static void theHusbandsAddressNotPrintedIsNotChecked() {
        Basic__c b = claim(new Map<String, Object>{ 'Partner_same_as_claimant__c' => true, 'Partner_Postcode__c' => 'XXXX', 'Partner_Country__c' => 'Ireland' });
        System.assertEquals(new List<String>(), slips(b.Id));
        update new Basic__c(Id = b.Id, Partner_same_as_claimant__c = false, Partner_Address_Unknown__c = true);
        System.assertEquals(new List<String>(), slips(b.Id));
        update new Basic__c(Id = b.Id, Partner_Address_Unknown__c = false, Claimant_marital_Status__c = 'Single');
        System.assertEquals(new List<String>(), slips(b.Id));
    }
}