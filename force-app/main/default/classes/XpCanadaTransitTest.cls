/**
 * Canada: the bank's transit number on the Short Form (John, 25/11/2026: "ask for just bank account transit no
 * (5 digits) on short form"). DWP's Canada form has the transit box (21) only on the page the client signs by hand, and
 * that page goes out with the Stage 1 pack, right after the Short Form, before the Full Form asks for the bank. The
 * Short Form keeps it in Bank_Transit_Number__c, the signature request carries it as bank.transitNumber and the yellow
 * page asks the client to check it instead of writing it.
 */
@IsTest
private class XpCanadaTransitTest {

    private static Integer people = 0;

    private static Basic__c claim(Map<String, Object> fields) {
        people++;
        // One contact per claim (the org's duplicate rule refuses a second contact with the same email)
        Contact c = new Contact(LastName = 'Testcanada' + people, Email = 'margaret.testcanada' + people + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = 'margaret.testcanada@example.com';
        for (String f : fields.keySet()) b.put(f, fields.get(f));
        insert b;
        return b;
    }

    private static Map<String, Object> portal(String uri, Map<String, Object> body) {
        RestRequest req = new RestRequest();
        req.requestURI = uri;
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(body));
        RestContext.request = req;
        RestContext.response = new RestResponse();
        BP_PortalService.postRouter();
        return (Map<String, Object>) JSON.deserializeUntyped(RestContext.response.responseBody.toString());
    }

    // The Short Form as the portal posts it, with only the client keys this test needs
    private static Map<String, Object> shortForm(Map<String, Object> client) {
        return new Map<String, Object>{
            'track' => 'A',
            'client' => client,
            'trackA' => new Map<String, Object>{ 'isGettingUKStatePensionNow' => false, 'hasNino' => 'Yes', 'nino' => 'WK055184A',
                'employers' => new List<Object>(), 'addresses' => new List<Object>() }
        };
    }

    private static Map<String, Object> canadian(Object transit) {
        Map<String, Object> client = new Map<String, Object>{ 'title' => 'Mrs', 'firstName' => 'Margaret', 'lastName' => 'Testcanada',
            'email' => 'margaret.testcanada@example.com', 'country' => 'CA', 'city' => 'Toronto', 'marriageNotes' => '',
            'everLivedUK' => true, 'dateLeftUK' => '1975-06-01', 'approxYearsInUK' => 8 };
        if (transit != null) client.put('transitNumber', transit);
        return client;
    }

    private static Map<String, Object> autosave(Id claimId, Map<String, Object> client) {
        return portal('/api/v4/application/details-short-update',
            new Map<String, Object>{ 'applicationId' => claimId, 'isAutoSave' => true, 'application' => shortForm(client) });
    }

    private static String transitOf(Id claimId) {
        return [SELECT Bank_Transit_Number__c FROM Basic__c WHERE Id = :claimId].Bank_Transit_Number__c;
    }

    @IsTest
    static void transitIsFiveDigitsOrTheTransitOfAPair() {
        System.assertEquals('00002', XpCanadaBank.transit('00002'));
        System.assertEquals('12345', XpCanadaBank.transit(' 12 345 '));
        System.assertEquals('12345', XpCanadaBank.transit('003-12345'), 'institution + transit, as the Full Form keeps it');
        System.assertEquals('12345', XpCanadaBank.transit('12345-003'), 'the order on a cheque');
        System.assertEquals(null, XpCanadaBank.transit('1234'), 'half typed: nothing printed');
        System.assertEquals(null, XpCanadaBank.transit('123456'));
        System.assertEquals(null, XpCanadaBank.transit(''));
        System.assertEquals(null, XpCanadaBank.transit(null));
    }

    @IsTest
    static void shortFormSavesTheTransitAndLoadsItBack() {
        Basic__c b = claim(new Map<String, Object>{ 'Track__c' => 'A' });
        Map<String, Object> saved = autosave(b.Id, canadian('00002'));
        System.assertEquals('success', saved.get('status'), String.valueOf(saved));
        System.assertEquals('00002', transitOf(b.Id));

        Map<String, Object> back = portal('/api/v4/application/details-short', new Map<String, Object>{ 'applicationId' => b.Id });
        Map<String, Object> client = (Map<String, Object>) ((Map<String, Object>) back.get('application')).get('client');
        System.assertEquals('00002', client.get('transitNumber'), 'a reload shows it');
    }

    @IsTest
    static void aFormThatDoesNotSendItLeavesItAndEmptyClearsIt() {
        Basic__c b = claim(new Map<String, Object>{ 'Track__c' => 'A', 'Bank_Transit_Number__c' => '00002' });
        // the Short Form build before this one has no transit key: nothing changes
        autosave(b.Id, canadian(null));
        System.assertEquals('00002', transitOf(b.Id));
        // sent empty (the client does not live in Canada any more, or the agent cleared it)
        autosave(b.Id, canadian(''));
        System.assertEquals(null, transitOf(b.Id));
        // half typed: not kept
        autosave(b.Id, canadian('123'));
        System.assertEquals(null, transitOf(b.Id));
    }

    @IsTest
    static void shortFormFinishKeepsTheTransit() {
        insert new XtraPension_Data__c(BP_Registration_template__c = 'TestTemplate', BP_Pdf_File_Link__c = 'test', BP_Pdf_File_IPC1394_Link__c = 'test',
            BP_PDF_IPCBR1_Wet__c = 'test', BP_PDF_IPC1394_Wet__c = 'test', BP_Form_Link__c = 'https://claim.xtrapension.com/form/');
        Basic__c b = claim(new Map<String, Object>{ 'Track__c' => 'A' });
        Map<String, Object> done = portal('/api/v4/application/details-short-update',
            new Map<String, Object>{ 'applicationId' => b.Id, 'isAutoSave' => false, 'application' => shortForm(canadian('00002')) });
        System.assertEquals('success', done.get('status'), String.valueOf(done));
        Basic__c after = [SELECT Is_envelope_created__c, Bank_Transit_Number__c FROM Basic__c WHERE Id = :b.Id];
        System.assertEquals(true, after.Is_envelope_created__c);
        System.assertEquals('00002', after.Bank_Transit_Number__c);
    }

    @IsTest
    static void theSignatureRequestCarriesIt() {
        Basic__c b = claim(new Map<String, Object>{ 'Bank_Transit_Number__c' => '00002',
            'Current_Address_Abroad_Country__c' => 'CA', 'Current_Address_Abroad_Country_Name__c' => 'Canada' });
        // what BP_GeneratePdfFileController.generateSignature posts to /pdf/fill-pdf-ipc-signature
        BP_ResponseWrappers.ApplicationDataWrapper wrap = new BP_ResponseWrappers.ApplicationDataWrapper(BP_PortalUtils.getApplication(b.Id));
        Map<String, Object> posted = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(new Map<String, Object>{ 'application' => wrap }));
        Map<String, Object> bank = (Map<String, Object>) ((Map<String, Object>) posted.get('application')).get('bank');
        System.assertEquals('00002', bank.get('transitNumber'));

        // a record read without the field (other callers' queries) gives null, not an error
        Basic__c bare = [SELECT Id, Bank_Account__c, Bank_Account_Owner_Name__c, Bank_Account_Owner_Email__c, Bank_Account_Type__c,
                         Bank_Name__c, Bank_IBAN__c, Bank_Sort_Code__c, Bank_Address__c, Bank_City__c, Bank_Country__c,
                         Bank_Country_Code__c, Bank_Post_Code__c, Bank_BIC__c, Owns_This_Account__c, Paid_Interval__c
                         FROM Basic__c WHERE Id = :b.Id];
        System.assertEquals(null, new BP_ResponseWrappers.BankWrapper(bare).transitNumber);
    }

    @IsTest
    static void theYellowPageReadsIt() {
        Basic__c b = claim(new Map<String, Object>{ 'Bank_Transit_Number__c' => '00002',
            'Current_Address_Abroad_Country__c' => 'CA', 'Current_Address_Abroad_Country_Name__c' => 'Canada' });
        Test.setCurrentPage(Page.BP_Yellow);
        ApexPages.currentPage().getParameters().put('id', b.Id);
        BP_ClientSummaryPdfController page = new BP_ClientSummaryPdfController();
        System.assertEquals('00002', page.shortFormTransit, 'a String: the page shows it whoever makes the pack');
    }
}