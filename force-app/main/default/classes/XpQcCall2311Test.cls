/**
 * QC training call of 23/11/2026 (salesforce/claims-qc-call-2311/README.md): what changed on the IPCBR1, the IPC1394,
 * the Client Summary, the DD mandate, Missing Info and the IPCBR1 Editor.
 */
@IsTest
private class XpQcCall2311Test {

    private static Basic__c newClaim(Map<String, Object> fields) {
        Contact c = new Contact(LastName = 'Sultan', Email = 'xp.qc2311.' + Crypto.getRandomInteger() + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = c.Email;
        b.First_Name__c = 'Megan';
        b.Claimant_Middle_Name__c = 'Ellen';
        b.Last_Name__c = 'Sultan';
        b.Claimant_title__c = 'Mrs';
        b.Claimant_dob__c = Date.newInstance(1946, 3, 9);
        b.Claimant_address1__c = '50 Ashcroft';
        b.Claimant_address2__c = null;
        b.Claimant_City__c = 'Dublin';
        b.Current_Address_Abroad_State_Name__c = 'Dublin';
        b.Current_Address_Abroad_Country_Name__c = 'Ireland';
        b.Eircode__c = 'D05 XY12';
        b.Claimant_marital_Status__c = 'Married';
        for (String f : fields.keySet()) b.put(f, fields.get(f));
        insert b;
        return b;
    }

    private static BP_BR1_Wrapper.ApplicationDataWrapper br1(Id claimId) {
        return new BP_BR1_Wrapper.ApplicationDataWrapper(BP_PortalUtils.getApplication(claimId)[0]);
    }

    // ---------------------------------------------------------------- IPCBR1

    @IsTest
    static void maidenSurnameAlonePrintsAsTheWholeFormerName() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_maiden_Name__c' => 'Croash', 'Claimant_other_names__c' => 'Megan Ellen Murphy' });
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('Megan Ellen Croash, Megan Ellen Murphy', w.q7);
        // typed in full already: printed as it is
        System.assertEquals('Megan Ellen Croash', w.fullFormerName('Megan', 'Ellen', 'Megan Ellen Croash'));
        System.assertEquals('Megan Croash', w.fullFormerName('Megan', null, 'Croash'));
        System.assertEquals('', w.fullFormerName('Megan', 'Ellen', null));
        // the IPC1394 follows the same rule
        BP_IPC1394_Wrapper.ApplicationDataWrapper ipc = new BP_IPC1394_Wrapper.ApplicationDataWrapper(BP_PortalUtils.getApplication(b.Id)[0]);
        System.assertEquals('Megan Ellen Croash, Megan Ellen Murphy', ipc.Q6);
        System.assert(ipc.Q10.contains('Dublin, Co. Dublin'), ipc.Q10);
    }

    @IsTest
    static void irishCountyIsPrintedAsCo() {
        Basic__c b = newClaim(new Map<String, Object>());
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        // no Address 2: the town line goes up to Q6b
        System.assertEquals('Dublin, Co. Dublin, D05 XY12', w.q6b);
        System.assertEquals('Co. Kerry', w.countyForPrint('Kerry', 'Ireland'));
        System.assertEquals('Co. Kerry', w.countyForPrint('Co. Kerry', 'Ireland'));
        System.assertEquals('County Kerry', w.countyForPrint('County Kerry', 'IRELAND'));
        System.assertEquals('New South Wales', w.countyForPrint('New South Wales', 'Australia'));
        System.assertEquals(null, w.countyForPrint(null, 'Ireland'));
    }

    @IsTest
    static void certificateQuestionsAreNoAndTheCopiesAreNoteOne() {
        Basic__c married = newClaim(new Map<String, Object>());
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(married.Id);
        System.assertEquals(true, w.q11_no);
        System.assertEquals(true, w.q31_no);
        System.assertEquals(false, w.q31_yes);
        System.assertNotEquals(true, w.q32_no, 'Q32 does not apply to a married client');
        System.assertNotEquals(true, w.q32_yes);
        System.assertNotEquals(true, w.q33_no);
        System.assert(w.q64.startsWith('Please note:\n\n 1 - Certified copies of ID and of marriage, divorce and death certificates, as applicable, are enclosed.'), w.q64);
        System.assert(w.q64.contains(' 2 - This is a first-time claim'), w.q64);
        System.assert(w.q64.contains('10 - Claimant confirms no Adult Dependency Increase'), w.q64);
        System.assert(!w.q64.contains(' 9 - Claimant confirms'), w.q64);

        Basic__c widow = newClaim(new Map<String, Object>{ 'Claimant_marital_Status__c' => 'Widowed' });
        w = br1(widow.Id);
        System.assertEquals(true, w.q31_no);
        System.assertEquals(true, w.q33_no);
        System.assertNotEquals(true, w.q33_yes);

        Basic__c divorced = newClaim(new Map<String, Object>{ 'Claimant_marital_Status__c' => 'Divorced' });
        w = br1(divorced.Id);
        System.assertEquals(true, w.q32_no);
        System.assertNotEquals(true, w.q32_yes);
    }

    @IsTest
    static void localPensionFillsTheBoxesOfQ54() {
        Basic__c b = newClaim(new Map<String, Object>{
            'Is_Your_Partner_Currently_Get_Pension__c' => true,
            'isYourPartnerCurrentlyGetPensionText__c' => 'Claimant: Irish State Pension (Contributory)\nHusband: Irish State Pension (Contributory)'
        });
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals(true, w.q54_yes);
        System.assertEquals('Irish State Pension (Contributory)', w.q54a);
        System.assertEquals(true, w.q54b_you);
        System.assertEquals(true, w.q54b_partner);
        System.assertEquals('Dept of Social Protection', w.q54d);
        System.assertEquals('Sligo, F91 T384', w.q54f);
        System.assert(w.q64.contains('Q54 - Additional Info'), 'the line per person stays in Other information');

        // different pensions: what they have in common, the detail in Other information
        System.assertEquals('Irish State Pension (see Q64)',
            w.localPensionName('Irish State Pension (Contributory)', 'Irish State Pension (Non-Contributory)'));
        // a name longer than the one-line box is shortened, never cut
        System.assertEquals('Irish State Pension (Non-Contrib.)', w.localPensionName('Irish State Pension (Non-Contributory)', ''));
        System.assertEquals('Australian Age Pension (full rate)', w.forOneLineBox('Australian Age Pension (full rate)'));
        System.assertEquals('See Other information (Q54)', w.forOneLineBox('A works pension from the council and a small one from the bank'));
        System.assert(w.localOffice('Canada')[0].length() <= 34, w.localOffice('Canada')[0]);
        System.assertEquals('See Other information (Q54)', w.localPensionName('Disability Allowance', 'Irish State Pension (Contributory)'));
        System.assertEquals('Australian Age Pension (full rate)', w.localPensionName('', 'Australian Age Pension (full rate)'));
        System.assertEquals(new List<String>{ 'A', 'B' }, w.localPensions('Claimant: A\r\nWife: B'));
        System.assertEquals(null, w.localPensions('They both get an Irish pension'));
        System.assertEquals('Canberra BC ACT 2610', w.localOffice('Australia')[2]);
        System.assertEquals('Canada', w.localOffice('Canada')[3]);
        System.assertEquals('', w.localOffice('France')[0]);
    }

    @IsTest
    static void freeTextOfQ54TicksNobodyForACouple() {
        Basic__c b = newClaim(new Map<String, Object>{
            'Is_Your_Partner_Currently_Get_Pension__c' => true,
            'isYourPartnerCurrentlyGetPensionText__c' => 'Irish Contrib pension him and wife'
        });
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('Irish Contrib pension him and wife', w.q54a);
        System.assertNotEquals(true, w.q54b_you);
        System.assertNotEquals(true, w.q54b_partner);
        System.assertEquals('Ireland', w.q54g);

        Basic__c single = newClaim(new Map<String, Object>{
            'Claimant_marital_Status__c' => 'Single',
            'Is_Your_Partner_Currently_Get_Pension__c' => true,
            'isYourPartnerCurrentlyGetPensionText__c' => 'Leo gets a private work pension from AIB (formerly Munster & Leinster Bank). No state pension'
        });
        w = br1(single.Id);
        System.assertEquals('See Other information (Q54)', w.q54a);
        System.assertEquals(true, w.q54b_you);
    }

    @IsTest
    static void spouseOnStatePensionHasTheGrbAndTheDwpReference() {
        Basic__c b = newClaim(new Map<String, Object>{
            'Partner_State_Pension__c' => true,
            'Partner_Reference_on_Any_DWP_Letters__c' => 'SP/123456/A',
            'Notes__c' => 'The account is her new AIB account.'
        });
        // the trigger: State Pension claimed = Graduated Retirement Benefit claimed
        System.assertEquals(true, [SELECT Partner_Graduated_Retirement_Benefit__c FROM Basic__c WHERE Id = :b.Id].Partner_Graduated_Retirement_Benefit__c);
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals(true, w.q51_yes);
        System.assertEquals('State Pension', w.q51a);
        System.assertEquals(true, w.q51b_partner);
        System.assertEquals('SP/123456/A', w.q51c);
        System.assertEquals('Graduated Retirement Benefit', w.q51d);
        System.assertEquals('SP/123456/A', w.q51f);
        System.assert(w.q64.contains('===================\nOther Notes - Additional Info: \n\nThe account is her new AIB account.'), w.q64);

        // a claim past the signature is left as it is
        Basic__c posted = newClaim(new Map<String, Object>{ 'Status__c' => 'Posted to DWP', 'Partner_State_Pension__c' => true });
        update new Basic__c(Id = posted.Id, Missing_Info__c = 'x');
        System.assertEquals(false, [SELECT Partner_Graduated_Retirement_Benefit__c FROM Basic__c WHERE Id = :posted.Id].Partner_Graduated_Retirement_Benefit__c);
    }

    // ---------------------------------------------------------------- IPCBR1 Editor: one box for Other information

    @IsTest
    static void otherInformationTypedInTheEditorIsWhatPrints() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Notes__c' => 'First note.' });
        XpBr1OtherInfoEditor.Request read = new XpBr1OtherInfoEditor.Request();
        read.recordId = b.Id;
        read.mode = 'read';
        XpBr1OtherInfoEditor.Result opened = XpBr1OtherInfoEditor.run(new List<XpBr1OtherInfoEditor.Request>{ read })[0];
        System.assertEquals(false, opened.typed);
        System.assert(opened.text.contains('First note.'), opened.text);

        // saved untouched (even with Windows line ends): nothing is stored, the automatic text keeps following the claim
        XpBr1OtherInfoEditor.Request save = new XpBr1OtherInfoEditor.Request();
        save.recordId = b.Id;
        save.mode = 'save';
        save.shown = opened.text;
        save.text = opened.text.replace('\n', '\r\n');
        XpBr1OtherInfoEditor.run(new List<XpBr1OtherInfoEditor.Request>{ save });
        System.assertEquals(null, [SELECT BR1_Other_Information__c FROM Basic__c WHERE Id = :b.Id].BR1_Other_Information__c);
        update new Basic__c(Id = b.Id, Notes__c = 'Second note.');
        System.assert(br1(b.Id).q64.contains('Second note.'));

        // changed: printed as typed
        save.shown = XpBr1OtherInfoEditor.read(b.Id).text;
        save.text = 'Please note:\n\n 1 - Only this.';
        XpBr1OtherInfoEditor.Result typed = XpBr1OtherInfoEditor.run(new List<XpBr1OtherInfoEditor.Request>{ save })[0];
        System.assertEquals(true, typed.typed);
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('Please note:\n\n 1 - Only this.', w.q64);
        System.assert(w.q64Automatic.contains('Second note.'), 'the automatic text is still known');

        // emptied: back to the automatic text
        save.shown = typed.text;
        save.text = '   ';
        XpBr1OtherInfoEditor.Result back = XpBr1OtherInfoEditor.run(new List<XpBr1OtherInfoEditor.Request>{ save })[0];
        System.assertEquals(false, back.typed);
        System.assert(br1(b.Id).q64.contains('Second note.'));
    }

    // ---------------------------------------------------------------- Client Summary and DD mandate

    @IsTest
    static void summaryShowsTheClaimantsAddressForASpouseAtTheSameAddress() {
        Basic__c b = newClaim(new Map<String, Object>{
            'Partner_Title__c' => 'Mr', 'Partner_same_as_claimant__c' => true,
            'Partner_Address1__c' => 'OLD ADDRESS 1', 'Partner_City__c' => 'Old Town', 'Partner_Postcode__c' => 'OLD 123'
        });
        Test.setCurrentPage(Page.BP_Client_Summary);
        ApexPages.currentPage().getParameters().put('id', b.Id);
        BP_ClientSummaryPdfController ctrl = new BP_ClientSummaryPdfController();
        System.assertEquals('50 Ashcroft', ctrl.partnerAddress1);
        System.assertEquals('Dublin', ctrl.partnerCity);
        System.assertEquals('D05 XY12', ctrl.partnerPostcode);
        System.assertEquals('Ireland', ctrl.partnerCountry);
        System.assertEquals('Previous / Maiden Name', ctrl.partnerFormerNameLabel);
        System.assertEquals(false, ctrl.hasUkCompanies);

        update new Basic__c(Id = b.Id, Partner_same_as_claimant__c = false, Partner_Title__c = 'Mrs');
        insert new Claimant_Company__c(Basic__c = b.Id, Name = 'Wimpey', Is_Partner__c = false, Is_Addresses__c = false);
        ctrl = new BP_ClientSummaryPdfController();
        System.assertEquals('OLD ADDRESS 1', ctrl.partnerAddress1);
        System.assertEquals('Maiden Name', ctrl.partnerFormerNameLabel);
        System.assertEquals(true, ctrl.hasUkCompanies);
    }

    @IsTest
    static void mandateAddressNeverRepeatsAPart() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_address2__c' => 'Dublin 5' });
        BP_RequestWrappers.DDMandateDataWrapper w = new BP_RequestWrappers.DDMandateDataWrapper(BP_PortalUtils.getDDMandateBasicData(b.Id)[0]);
        System.assertEquals('50 Ashcroft, Dublin 5, Dublin, D05 XY12, Ireland', w.customerAddress);
    }

    // ---------------------------------------------------------------- Missing Info: for the agent to check

    private static String checks(Id claimId) {
        List<String> out = new List<String>();
        for (BP_MissingInfo.Item i : BP_MissingInfo.check(BP_MissingInfo.load(claimId))) {
            if (i.clientText == null && i.optional == true) out.add(i.agentText);
        }
        return String.join(out, ' | ');
    }

    @IsTest
    static void accountHolderWhoIsNotTheClientIsFlagged() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Owns_This_Account__c' => 'Claimant', 'Bank_Account_Owner_Name__c' => 'Fernando Rampon' });
        System.assert(checks(b.Id).contains('Bank: the account holder "Fernando Rampon" is not the client\'s name (Megan Sultan)'), checks(b.Id));
        // never sent to the client, never blocking
        Boolean blocking = false;
        for (String line : BP_MissingInfo.agentTexts(BP_MissingInfo.check(BP_MissingInfo.load(b.Id)))) {
            if (line.contains('account holder "')) blocking = true;
        }
        System.assertEquals(false, blocking);

        update new Basic__c(Id = b.Id, Bank_Account_Owner_Name__c = 'M E Sultan');
        System.assert(!checks(b.Id).contains('account holder "'), checks(b.Id));
        update new Basic__c(Id = b.Id, Bank_Account_Owner_Name__c = 'Bob Sultan', Owns_This_Account__c = 'Spouse');
        System.assert(!checks(b.Id).contains('account holder "'), 'only when the account is marked as the claimant\'s own');

        System.assertEquals(true, BP_MissingInfo.holderIsClient('Thomas J Hayes', 'Thomas', 'Hayes'));
        System.assertEquals(true, BP_MissingInfo.holderIsClient('Leo and Helen O Brien', 'Leo', 'O\'Brien'));
        System.assertEquals(true, BP_MissingInfo.holderIsClient('R A DONALDSON', 'Rita Ann', 'Donaldson'));
        System.assertEquals(false, BP_MissingInfo.holderIsClient('Rita', 'Rita Ann', 'Donaldson'));
        System.assertEquals(false, BP_MissingInfo.holderIsClient('Stella Joyce', 'William', 'Joyce'));
    }

    @IsTest
    static void oneCountrySinceLaterThanBirthIsFlagged() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_ever_Lived_UK__c' => false, 'Claimant_Ever_Worked_UK__c' => false });
        Claimant_Country_lived__c row = new Claimant_Country_lived__c(Basic__c = b.Id, Name = 'Ireland', From_date__c = Date.newInstance(1972, 1, 1), Is_Live_Here_Now__c = true);
        insert row;
        System.assert(checks(b.Id).contains('Countries lived: Ireland from 01/01/1972'), checks(b.Id));
        System.assert(checks(b.Id).contains('09/03/1946 (the date of birth)'), checks(b.Id));

        row.From_date__c = Date.newInstance(1946, 3, 9);
        update row;
        System.assert(!checks(b.Id).contains('Countries lived: Ireland from'), checks(b.Id));

        // someone who was in the UK moved to Ireland later: nothing to flag
        row.From_date__c = Date.newInstance(1972, 1, 1);
        update row;
        update new Basic__c(Id = b.Id, Claimant_ever_Lived_UK__c = true);
        System.assert(!checks(b.Id).contains('Countries lived: Ireland from'), checks(b.Id));
    }

    // ---------------------------------------------------------------- found in testing, 23/11/2026

    @IsTest
    static void widowOrDivorceeWithFreeTextIsTheOneGettingIt() {
        for (String status : new List<String>{ 'Widowed', 'Divorced' }) {
            Basic__c b = newClaim(new Map<String, Object>{
                'Claimant_marital_Status__c' => status,
                'Is_Your_Partner_Currently_Get_Pension__c' => true,
                'isYourPartnerCurrentlyGetPensionText__c' => 'Irish contributory pension'
            });
            BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
            System.assertEquals(true, w.q54b_you, status);
            System.assertNotEquals(true, w.q54b_partner, status);
        }
        // a line about a late husband left on the claim is not a pension he gets now
        Basic__c widow = newClaim(new Map<String, Object>{
            'Claimant_marital_Status__c' => 'Widowed',
            'Is_Your_Partner_Currently_Get_Pension__c' => true,
            'isYourPartnerCurrentlyGetPensionText__c' => 'Claimant: Irish State Pension (Contributory)\nHusband: Irish State Pension (Contributory)'
        });
        BP_BR1_Wrapper.ApplicationDataWrapper late = br1(widow.Id);
        System.assertEquals(true, late.q54b_you);
        System.assertNotEquals(true, late.q54b_partner);
    }

    @IsTest
    static void coGoesOnlyWhileTheLineFits() {
        Basic__c b = newClaim(new Map<String, Object>());
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('Dublin, Co. Dublin, D05 XY12', w.townLine('Dublin', 'Dublin', 'Ireland', 'D05 XY12'));
        // with "Co." the Eircode was cut at the edge of the box
        System.assertEquals('Carrick-on-Shannon, Leitrim, N41 XY12', w.townLine('Carrick-on-Shannon', 'Leitrim', 'Ireland', 'N41 XY12'));
        System.assertEquals('Sydney, New South Wales, 2000', w.townLine('Sydney', 'New South Wales', 'Australia', '2000'));
        System.assertEquals('Co. Kerry', w.townLine(null, 'Kerry', 'Ireland', null));
    }

    @IsTest
    static void formerNameOnAwkwardInputs() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_maiden_Name__c' => 'N/A', 'Claimant_other_names__c' => 'Murphy' });
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('Murphy', w.q7, '"N/A" is not a former name');
        System.assertEquals('Megan Ellen Croash', w.fullFormerName('Megan', 'Ellen', 'Ellen Croash'));
        System.assertEquals('Rita Ann Croash', w.fullFormerName('Rita Ann', null, 'Ann Croash'));
        System.assertEquals('Mary Jane Croash', w.fullFormerName('Mary-Jane', null, 'Mary Jane Croash'));
        System.assertEquals('Croash, Smith', w.fullFormerName('Megan', 'Ellen', 'Croash, Smith'));
        System.assertEquals('', w.fullFormerName('Megan', 'Ellen', '-'));
        System.assertEquals('', w.fullFormerName('Megan', 'Ellen', 'None'));
        // the present surname typed as the maiden name is not a former name
        update new Basic__c(Id = b.Id, Claimant_maiden_Name__c = 'sultan', Claimant_other_names__c = null);
        System.assert(String.isBlank(br1(b.Id).q7), br1(b.Id).q7);
        System.assert(String.isBlank(new BP_IPC1394_Wrapper.ApplicationDataWrapper(BP_PortalUtils.getApplication(b.Id)[0]).Q6));
    }

    @IsTest
    static void dwpReferenceMustLookLikeOne() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Partner_State_Pension__c' => true, 'Partner_Reference_on_Any_DWP_Letters__c' => 'no/ Worked on london transport' });
        System.assertEquals(null, br1(b.Id).q51c);
        update new Basic__c(Id = b.Id, Partner_Reference_on_Any_DWP_Letters__c = 'N/A');
        System.assertEquals(null, br1(b.Id).q51c);
    }

    @IsTest
    static void holderCheckOnOrdinaryNames() {
        // the same person, written the way banks and people write names
        System.assertEquals(true, BP_MissingInfo.holderIsClient('Seán Murphy', 'Sean', 'Murphy'));
        System.assertEquals(true, BP_MissingInfo.holderIsClient('SIOBHÁN NÍ BHRIAIN', 'Siobhán', 'Ní Bhriain'));
        System.assertEquals(true, BP_MissingInfo.holderIsClient('Mary-Jane Smith', 'Mary-Jane', 'Smith'));
        System.assertEquals(true, BP_MissingInfo.holderIsClient('Mrs M Sultan', 'Megan', 'Sultan'));
        System.assertEquals(true, BP_MissingInfo.holderIsClient('Megan Sultan', 'M.', 'Sultan'));
        System.assertEquals(true, BP_MissingInfo.holderIsClient('Megan Sultan', 'Mrs Megan', 'Sultan'));
        System.assertEquals(true, BP_MissingInfo.holderIsClient('Mr & Mrs Sultan', 'Megan', 'Sultan'));
        System.assertEquals(true, BP_MissingInfo.holderIsClient('Megan Smith-Jones', 'Megan', 'Smith Jones'));
        // somebody else with the same surname or initial
        System.assertEquals(false, BP_MissingInfo.holderIsClient('Patrick M Sultan', 'Megan', 'Sultan'));
        System.assertEquals(false, BP_MissingInfo.holderIsClient('John A Hayes', 'Anne', 'Hayes'));
        System.assertEquals(false, BP_MissingInfo.holderIsClient('Megan Sultana', 'Megan', 'Sultan'));
        System.assertEquals(false, BP_MissingInfo.holderIsClient('Ashlee Mary Smith', 'Mary', 'Lee'));
    }

    @IsTest
    static void singleClaimantKeepsWhatWasLeftAboutASpouse() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_marital_Status__c' => 'Single', 'Partner_State_Pension__c' => true });
        System.assertEquals(false, [SELECT Partner_Graduated_Retirement_Benefit__c FROM Basic__c WHERE Id = :b.Id].Partner_Graduated_Retirement_Benefit__c);
    }

    // An IPCBR1 of 375 KB or more is an answer of 500,000 characters: it has to be read like any other
    @IsTest
    static void aLargeDocumentAnswerIsRead() {
        String body = '{"recordId":"","base64":"' + 'A'.repeat(520000) + '","fileType":"pdf","fileName":"x"}';
        BP_RequestWrappers.UploadDocumentDataWrapper w = new BP_RequestWrappers.UploadDocumentDataWrapper(body);
        System.assertEquals(520000, w.base64.length());
        System.assertEquals(null, w.recordId, 'an empty value still reads as null');
        System.assertEquals('pdf', w.fileType);
    }
}