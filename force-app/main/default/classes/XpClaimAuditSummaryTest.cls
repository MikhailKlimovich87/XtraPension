/**
 * Audit of 22-23/11/2026 (docs/claims-audit-2026-11-22/findings-raw.md, section J; salesforce/claims-audit-fixes-summary):
 * the Client Summary, the PDF the client approves, against what the IPCBR1 and the IPC1394 send (F8, F7, D8, D7).
 * What the page prints comes from BP_ClientSummaryPdfController. The controller is read here as JSON, so this class
 * also compiles against the controller as it was: there, every method fails (the values are not there).
 */
@IsTest
private class XpClaimAuditSummaryTest {

    private static Basic__c newClaim(Map<String, Object> fields) {
        Contact c = new Contact(LastName = 'Audit', Email = 'xp.audit.summary.' + Crypto.getRandomInteger() + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = c.Email;
        b.First_Name__c = 'Penny';
        b.Last_Name__c = 'Lane';
        b.Claimant_marital_Status__c = 'Married';
        for (String f : fields.keySet()) b.put(f, fields.get(f));
        insert b;
        return b;
    }

    // What the page gets from the controller
    private static Map<String, Object> summaryOf(Id claimId) {
        Test.setCurrentPage(Page.BP_Client_Summary);
        ApexPages.currentPage().getParameters().put('id', claimId);
        return (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(new BP_ClientSummaryPdfController()));
    }

    private static List<Object> rows(Map<String, Object> summary, String name) {
        System.assert(summary.containsKey(name), 'the summary has no ' + name);
        return (List<Object>) summary.get(name);
    }

    private static Object cell(Object row, String name) {
        return ((Map<String, Object>) row).get(name);
    }

    // Stored with Country 'United Kingdom', printed without it since the QC call of 26/11/2026 (XpUkAddressPrint)
    private static Claimant_Company__c ukRow(Id claimId, String name, Boolean isPartner, Boolean isAddress, Integer fromYear) {
        return new Claimant_Company__c(Basic__c = claimId, Name = name, Is_Partner__c = isPartner, Is_Addresses__c = isAddress,
            Address1__c = name + ' Road', Address2__c = 'Unit 2', City__c = 'Leeds', Postcode__c = 'LS9 7DN', Country__c = 'United Kingdom',
            From_Date__c = fromYear == null ? null : Date.newInstance(fromYear, 1, 1), To_Date__c = fromYear == null ? null : Date.newInstance(fromYear + 1, 1, 1));
    }

    // ---------------------------------------------------------------- F8: the IBAN of an earlier bank

    @IsTest
    static void australianOrCanadianBankPrintsNoIban() {
        Basic__c au = newClaim(new Map<String, Object>{ 'Bank_Country_Code__c' => 'AU', 'Bank_Sort_Code__c' => '062-000', 'Bank_IBAN__c' => 'IE98 AIBK 9343 4864 7000 09' });
        System.assertEquals(false, summaryOf(au.Id).get('showIban'), 'Australia');
        Basic__c ca = newClaim(new Map<String, Object>{ 'Bank_Country_Code__c' => 'ca', 'Bank_IBAN__c' => 'IE98 AIBK 9343 4864 7000 09' });
        System.assertEquals(false, summaryOf(ca.Id).get('showIban'), 'Canada, the code in small letters');
        // the label of the sort code row ("Institution No. + Transit No." for Canada) reads the same value, in capitals
        System.assert('CA'.equals(summaryOf(ca.Id).get('bankCountry')), 'bankCountry: ' + summaryOf(ca.Id).get('bankCountry'));
        System.assert('AU'.equals(summaryOf(au.Id).get('bankCountry')), 'bankCountry: ' + summaryOf(au.Id).get('bankCountry'));
        Basic__c ie = newClaim(new Map<String, Object>{ 'Bank_Country_Code__c' => 'IE', 'Bank_IBAN__c' => 'IE98 AIBK 9343 4864 7000 09' });
        System.assertEquals(true, summaryOf(ie.Id).get('showIban'), 'Ireland');
        Basic__c none = newClaim(new Map<String, Object>{ 'Bank_Country_Code__c' => null });
        System.assertEquals(true, summaryOf(none.Id).get('showIban'), 'no bank country yet');
        System.assertEquals('', summaryOf(none.Id).get('bankCountry'));
    }

    // ---------------------------------------------------------------- F7: address of the husband / wife not known

    @IsTest
    static void spouseAddressNotKnownIsSaidOnTheSummary() {
        Basic__c unknown = newClaim(new Map<String, Object>{ 'Partner_Address_Unknown__c' => true, 'Partner_same_as_claimant__c' => true });
        System.assertEquals(true, summaryOf(unknown.Id).get('partnerAddressUnknown'));
        Basic__c known = newClaim(new Map<String, Object>{ 'Partner_Address_Unknown__c' => false });
        System.assertEquals(false, summaryOf(known.Id).get('partnerAddressUnknown'));
    }

    // ---------------------------------------------------------------- D8: UK employers, whole address, in order

    @IsTest
    static void ukEmployersCarryTheWholeAddressInDateOrder() {
        Basic__c b = newClaim(new Map<String, Object>());
        // saved in this order: the latest job first, one without dates, the earliest last
        insert ukRow(b.Id, 'Later', false, false, 1970);
        insert ukRow(b.Id, 'Undated', false, false, null);
        insert ukRow(b.Id, 'Earlier', false, false, 1961);

        Map<String, Object> summary = summaryOf(b.Id);
        List<Object> jobs = rows(summary, 'ukEmployers');
        System.assertEquals(3, jobs.size());
        System.assertEquals('Earlier', cell(jobs[0], 'name'));
        System.assertEquals('Later', cell(jobs[1], 'name'));
        System.assertEquals('Undated', cell(jobs[2], 'name'));
        System.assertEquals('Earlier Road, Unit 2, Leeds, LS9 7DN', cell(jobs[0], 'address'));
        System.assertEquals('1961-01-01', cell(jobs[0], 'fromDate'));
        System.assertEquals('1962-01-01', cell(jobs[0], 'toDate'));
        System.assertEquals(true, summary.get('hasUkCompanies'));
    }

    @IsTest
    static void anEmployerWithOnlyANameHasAnEmptyAddress() {
        Basic__c b = newClaim(new Map<String, Object>());
        insert new Claimant_Company__c(Basic__c = b.Id, Name = 'Wimpey', Is_Partner__c = false, Is_Addresses__c = false);
        List<Object> jobs = rows(summaryOf(b.Id), 'ukEmployers');
        System.assertEquals(1, jobs.size());
        System.assertEquals('Wimpey', cell(jobs[0], 'name'));
        System.assertEquals('', cell(jobs[0], 'address'));
    }

    // ---------------------------------------------------------------- D7: what the IPCBR1 sends and the summary left out

    @IsTest
    static void ukAddressesAndTheSpousesUkHistoryAreOnTheSummaryEachUnderItsOwner() {
        Basic__c b = newClaim(new Map<String, Object>());
        insert new List<Claimant_Company__c>{
            ukRow(b.Id, 'Own job', false, false, 1961),
            ukRow(b.Id, 'Own home', false, true, 1960),
            ukRow(b.Id, 'His job', true, false, 1958),
            ukRow(b.Id, 'His home', true, true, 1957)
        };
        Map<String, Object> summary = summaryOf(b.Id);
        System.assertEquals(1, rows(summary, 'ukEmployers').size());
        System.assertEquals('Own job', cell(rows(summary, 'ukEmployers')[0], 'name'));
        System.assertEquals(1, rows(summary, 'ukAddresses').size());
        System.assertEquals('Own home Road, Unit 2, Leeds, LS9 7DN', cell(rows(summary, 'ukAddresses')[0], 'address'));
        System.assertEquals(1, rows(summary, 'partnerUkEmployers').size());
        System.assertEquals('His job', cell(rows(summary, 'partnerUkEmployers')[0], 'name'));
        System.assertEquals(1, rows(summary, 'partnerUkAddresses').size());
        System.assertEquals('His home Road, Unit 2, Leeds, LS9 7DN', cell(rows(summary, 'partnerUkAddresses')[0], 'address'));
    }

    @IsTest
    static void aClaimWithNoUkRowsHasEmptyLists() {
        Basic__c b = newClaim(new Map<String, Object>());
        Map<String, Object> summary = summaryOf(b.Id);
        for (String name : new List<String>{ 'ukEmployers', 'ukAddresses', 'partnerUkEmployers', 'partnerUkAddresses' }) {
            System.assertEquals(0, rows(summary, name).size(), name);
        }
        System.assertEquals(false, summary.get('hasUkCompanies'));
    }

    @IsTest
    static void currentSpousesNinoOfARemarriedClientIsRead() {
        Basic__c b = newClaim(new Map<String, Object>{
            'Claimant_marital_Status__c' => 'Remarried', 'Previous_Marriage_Ended__c' => 'Widowed',
            'Current_Spouse_First_Name__c' => 'Tom', 'Current_Spouse_Last_Name__c' => 'Lane', 'Current_Spouse_Nino__c' => 'QQ112233B'
        });
        Map<String, Object> client = (Map<String, Object>) summaryOf(b.Id).get('client');
        System.assertEquals('QQ112233B', client.get('Current_Spouse_Nino__c'), 'the page prints {!client.Current_Spouse_Nino__c}');
    }
}