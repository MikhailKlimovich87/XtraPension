/**
 * Audit of 22-23/11/2026 (docs/claims-audit-2026-11-22/findings-raw.md, section J; salesforce/claims-audit-fixes):
 * the findings fixed in Salesforce that needed no business decision. Each fix has a method that fails on the classes
 * as they were in production on 23/11/2026 19:50 UTC and passes on the package's. The methods marked "before and
 * after" pass on both: they hold what the fixes must not change.
 * This class names nothing the package adds, so it also compiles against production's classes as they were.
 */
@IsTest
private class XpClaimAuditFixesTest {

    private static final String NBSP = ' ';

    private static Basic__c newClaim(Map<String, Object> fields) {
        Contact c = new Contact(LastName = 'Audit', Email = 'xp.audit2211.' + Crypto.getRandomInteger() + '@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Email__c = c.Email;
        b.First_Name__c = 'Penny';
        b.Last_Name__c = 'Lane';
        b.Claimant_title__c = 'Mrs';
        b.Claimant_marital_Status__c = 'Married';
        for (String f : fields.keySet()) b.put(f, fields.get(f));
        insert b;
        return b;
    }

    private static BP_BR1_Wrapper.ApplicationDataWrapper br1(Id claimId) {
        return new BP_BR1_Wrapper.ApplicationDataWrapper(BP_PortalUtils.getApplication(claimId)[0]);
    }

    private static BP_IPC1394_Wrapper.ApplicationDataWrapper ipc1394(Id claimId) {
        return new BP_IPC1394_Wrapper.ApplicationDataWrapper(BP_PortalUtils.getApplication(claimId)[0]);
    }

    private static Id addFile(Id claimId, String title) {
        ContentVersion v = new ContentVersion(Title = title, PathOnClient = title + '.pdf', VersionData = Blob.valueOf('a file of the claim'));
        insert v;
        Id documentId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :v.Id].ContentDocumentId;
        insert new ContentDocumentLink(LinkedEntityId = claimId, ContentDocumentId = documentId, ShareType = 'V', Visibility = 'AllUsers');
        return documentId;
    }

    private static String titleOf(Id documentId) {
        return [SELECT Title FROM ContentDocument WHERE Id = :documentId].Title;
    }

    private static Integer versionsOf(Id documentId) {
        return [SELECT COUNT() FROM ContentVersion WHERE ContentDocumentId = :documentId];
    }

    private static String claimNumber(Id claimId) {
        return [SELECT Name FROM Basic__c WHERE Id = :claimId].Name;
    }

    // ---------------------------------------------------------------- 1. B1 / E4: the NINO in the boxes of the forms

    @IsTest
    static void ninoKeptWithSpacesFillsTheBoxesOfTheBr1() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_nino__c' => 'ab 12 34 56 c', 'Partner_Nino__c' => ' cd 65 43 21 a ' });
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assert('AB123456C'.equals(w.q5), 'Q5: ' + w.q5);
        System.assert('CD654321A'.equals(w.q24), 'Q24: ' + w.q24);
        // the IPC1394 has always printed it so: both forms now carry the same number
        System.assert('AB123456C'.equals(ipc1394(b.Id).Q5_NINO), ipc1394(b.Id).Q5_NINO);
        // what is stored stays as it was typed
        System.assertEquals('ab 12 34 56 c', [SELECT Claimant_nino__c FROM Basic__c WHERE Id = :b.Id].Claimant_nino__c);
    }

    // one claim: the claimant's number goes to IPCBR1 Q5 and IPC1394 Q5, the husband's to IPCBR1 Q24
    private static void assertPrinted(String claimantStored, String partnerStored, String claimantPrinted, String partnerPrinted) {
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_nino__c' => claimantStored, 'Partner_Nino__c' => partnerStored });
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assert(claimantPrinted.equals(w.q5), 'IPCBR1 Q5 for "' + claimantStored + '": ' + w.q5);
        System.assert(partnerPrinted.equals(w.q24), 'IPCBR1 Q24 for "' + partnerStored + '": ' + w.q24);
        String q5 = ipc1394(b.Id).Q5_NINO;
        System.assert(claimantPrinted.equals(q5), 'IPC1394 Q5 for "' + claimantStored + '": ' + q5);
    }

    @IsTest
    static void ninoWithDashesOrDotsFillsTheBoxesOfBothForms() {
        assertPrinted('AB-12-34-56-C', 'cd.65.43.21.a', 'AB123456C', 'CD654321A');
        assertPrinted('ab.12.34.56.c', 'CD-65-43-21-A', 'AB123456C', 'CD654321A');
    }

    @IsTest
    static void ninoWithANonBreakingSpaceOrInSmallLettersFillsTheBoxesOfBothForms() {
        assertPrinted('AB' + NBSP + '12 34 56' + NBSP + 'C', 'cd' + NBSP + '654321' + NBSP + 'a', 'AB123456C', 'CD654321A');
        // a temporary number is a number
        assertPrinted('tn070355f', 'TN 07 03 55 F', 'TN070355F', 'TN070355F');
    }

    @IsTest
    static void currentSpousesNinoOfARemarriedClientFillsQ24() {
        Basic__c b = newClaim(new Map<String, Object>{
            'Claimant_marital_Status__c' => 'Remarried', 'Previous_Marriage_Ended__c' => 'Widowed',
            'Current_Spouse_First_Name__c' => 'Tom', 'Current_Spouse_Last_Name__c' => 'Lane', 'Current_Spouse_Nino__c' => 'ef-11-22-33-b'
        });
        System.assert('EF112233B'.equals(br1(b.Id).q24), 'Q24: ' + br1(b.Id).q24);
    }

    @IsTest
    static void aNinoAlreadyRightIsUntouchedAndABlankOneStaysBlank() {
        // before and after
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_nino__c' => 'QQ123456A' });
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assertEquals('QQ123456A', w.q5);
        System.assert(String.isBlank(w.q24), 'Q24: ' + w.q24);
        System.assertEquals('QQ123456A', ipc1394(b.Id).Q5_NINO);
    }

    @IsTest
    static void aTextThatIsNotANinoIsPrintedAsProductionPrintsItToday() {
        // before and after: the IPCBR1 prints the stored text as it is, the IPC1394 takes the spaces out and leaves out
        // what does not fit its 9 boxes
        Map<String, String> onTheIpc1394 = new Map<String, String>{
            'NOT KNOWN' => 'NOTKNOWN', 'NA' => 'NA', 'AB1234567C' => null, 'AB12345 C' => 'AB12345C', 'none' => 'NONE'
        };
        for (String stored : onTheIpc1394.keySet()) {
            Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_nino__c' => stored, 'Partner_Nino__c' => stored });
            BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
            System.assert(stored.equals(w.q5), 'IPCBR1 Q5 for "' + stored + '": ' + w.q5);
            System.assert(stored.equals(w.q24), 'IPCBR1 Q24 for "' + stored + '": ' + w.q24);
            System.assertEquals(onTheIpc1394.get(stored), ipc1394(b.Id).Q5_NINO, 'IPC1394 Q5 for "' + stored + '"');
        }
        Basic__c none = newClaim(new Map<String, Object>{ 'Claimant_nino__c' => null, 'Partner_Nino__c' => null });
        System.assertEquals(null, br1(none.Id).q5);
        System.assertEquals(null, br1(none.Id).q24);
        System.assertEquals(null, ipc1394(none.Id).Q5_NINO);
    }

    // ---------------------------------------------------------------- 4. the rich-text note on the IPCBR1

    private static String otherNotesOf(Map<String, Object> fields) {
        String q64 = br1(newClaim(fields).Id).q64;
        return q64.contains('Other Notes - Additional Info: \n\n') ? q64.substringAfter('Other Notes - Additional Info: \n\n') : 'NO OTHER NOTES IN: ' + q64;
    }

    @IsTest
    static void otherNotesPrintTheCharactersThatWereTyped() {
        // Notes__c is a rich text field: Salesforce keeps this as "Tom &amp; &quot;Jerry&quot; Ltd, it&#39;s 5 &lt; 6"
        Basic__c b = newClaim(new Map<String, Object>{ 'Notes__c' => 'Tom & "Jerry" Ltd, it\'s 5 < 6\nsecond line' });
        String stored = [SELECT Notes__c FROM Basic__c WHERE Id = :b.Id].Notes__c;
        System.assert(stored.contains('&amp;'), 'the test needs the field to escape as it does in the org: ' + stored);
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        System.assert(w.q64.contains('Other Notes - Additional Info: \n\nTom & "Jerry" Ltd, it\'s 5 < 6\nsecond line'), w.q64);
        System.assert(!w.q64.contains('&amp;') && !w.q64.contains('&quot;') && !w.q64.contains('&#39;') && !w.q64.contains('&lt;'), w.q64);
        // the editor's box shows the same text
        System.assertEquals(w.q64, w.q64Automatic);
    }

    @IsTest
    static void otherNotesTypedInTheRichTextBoxLoseTheTagsAndKeepTheLines() {
        System.assertEquals('Worked for Smith & Sons\nfrom 1961\nto 1964',
            otherNotesOf(new Map<String, Object>{ 'Notes__c' => '<p>Worked for <b>Smith &amp; Sons</b></p><p>from 1961<br>to 1964</p>' }));
    }

    @IsTest
    static void aLessThanSignInANoteIsPrintedAndNothingStoredIsLost() {
        // As the org stores them (read on the test claim of the sandbox, 23/11/2026). A "<" that is typed is kept as
        // "&lt;", so every "<...>" in the stored value is a tag of the editor, never the client's words.
        System.assertEquals('a < b, 5 < 6 and 7 > 3', otherNotesOf(new Map<String, Object>{ 'Notes__c' => 'a < b, 5 < 6 and 7 > 3' }));
        // typed as "pension <State and SERPS> due": Salesforce itself drops "<State and SERPS>" when the note is SAVED
        // (the field takes it for a tag it does not allow). What reaches the form is all that is stored.
        Basic__c b = newClaim(new Map<String, Object>{ 'Notes__c' => 'pension <State and SERPS> due, 5 < 6 and 7 > 3' });
        String stored = [SELECT Notes__c FROM Basic__c WHERE Id = :b.Id].Notes__c;
        System.assert(!stored.contains('SERPS') && !stored.contains('<'), 'this org now keeps the text: change the comment above. Stored: ' + stored);
        String printed = br1(b.Id).q64.substringAfter('Other Notes - Additional Info: \n\n');
        System.assertEquals(stored.unescapeHtml4().trim(), printed);
        System.assert(printed.startsWith('pension') && printed.endsWith('due, 5 < 6 and 7 > 3'), printed);
    }

    @IsTest
    static void aHeadingAndATableInANoteKeepTheirWordsApart() {
        System.assertEquals('Work in the UK\nLeeds, 1961 to 1964\nthen Dublin',
            otherNotesOf(new Map<String, Object>{ 'Notes__c' => '<h2>Work in the UK</h2><p>Leeds, 1961 to 1964</p><p>then Dublin</p>' }));
        // the org stores the cells as <td colspan="1" rowspan="1">
        System.assertEquals('Burton 1961\nWimpey 1964\nafter the table',
            otherNotesOf(new Map<String, Object>{ 'Notes__c' => '<table><tr><td>Burton</td><td>1961</td></tr><tr><td>Wimpey</td><td>1964</td></tr></table><p>after the table</p>' }));
        System.assertEquals('one\ntwo\nfirst', otherNotesOf(new Map<String, Object>{ 'Notes__c' => '<ul><li>one</li><li>two</li></ul><ol><li>first</li></ol>' }));
    }

    // ---------------------------------------------------------------- 6. E14: a UK address with no town

    @IsTest
    static void ukAddressWithoutATownPrintsNoLeadingComma() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_ever_Lived_UK__c' => true });
        insert new List<Claimant_Company__c>{
            new Claimant_Company__c(Basic__c = b.Id, Name = 'United Kingdom', Is_Addresses__c = true, Address1__c = '1 High Street',
                Country__c = 'United Kingdom', Postcode__c = 'LS1 1AA', From_Date__c = Date.newInstance(1960, 1, 1), To_Date__c = Date.newInstance(1962, 1, 1)),
            new Claimant_Company__c(Basic__c = b.Id, Name = 'United Kingdom', Is_Addresses__c = true, Address1__c = '2 Low Street', Address2__c = 'Flat 3',
                Country__c = 'United Kingdom', Postcode__c = 'LS2 2BB', From_Date__c = Date.newInstance(1962, 1, 2), To_Date__c = Date.newInstance(1964, 1, 1))
        };
        BP_BR1_Wrapper.ApplicationDataWrapper w = br1(b.Id);
        Set<String> townLines = new Set<String>{ w.q15b, w.q15c, w.q15h, w.q15i };
        // since the QC call of 26/11/2026 a UK address prints no "United Kingdom" at all (XpUkAddressPrint)
        for (String line : townLines) {
            System.assert(line == null || (!line.contains('United Kingdom') && !line.startsWith(',')), 'Q15: ' + townLines);
        }
        System.assert(w.q15b == 'Flat 3' || w.q15h == 'Flat 3', 'Q15: ' + townLines);
    }

    @IsTest
    static void ukAddressWithATownIsPrintedAsBefore() {
        // the town, without "United Kingdom" since the QC call of 26/11/2026
        Basic__c b = newClaim(new Map<String, Object>{ 'Claimant_ever_Lived_UK__c' => true });
        insert new Claimant_Company__c(Basic__c = b.Id, Name = 'United Kingdom', Is_Addresses__c = true, Address1__c = '1 High Street',
            City__c = 'Leeds', Country__c = 'United Kingdom', Postcode__c = 'LS1 1AA');
        System.assertEquals('Leeds', br1(b.Id).q15b);
    }

    // ---------------------------------------------------------------- 6. B7: the bank country code on the IPC1394

    @IsTest
    static void bankCountryCodeInSmallLettersStillPicksTheCountrysForm() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Bank_Country_Code__c' => 'au', 'Bank_Sort_Code__c' => '062-000' });
        BP_IPC1394_Wrapper.ApplicationDataWrapper w = ipc1394(b.Id);
        System.assert('AU'.equals(w.bankCountryCode), 'bankCountryCode: ' + w.bankCountryCode);
        System.assertEquals('062', w.Q17a);
        System.assertEquals('000', w.Q17b);
    }

    // ---------------------------------------------------------------- 2. D2: Pink / Yellow and a name with those words

    @IsTest
    static void pinkAndYellowPagesAreNeverSavedOverAnotherDocument() {
        Basic__c b = newClaim(new Map<String, Object>{ 'First_Name__c' => 'Penny', 'Last_Name__c' => 'Spinks-Yellowlees' });
        String start = 'Penny Spinks-Yellowlees_' + claimNumber(b.Id);
        Id wetBr1 = addFile(b.Id, start + '_D5_IPCBR1_Wet_Signature');
        Id dwp = addFile(b.Id, start + '_D3_DWP_Authority');
        Id zip = addFile(b.Id, 'Penny_Spinks-Yellowlees_' + claimNumber(b.Id) + '_Stage 1');

        Test.startTest();
        Id pink = BP_ClientSummaryPdfService.generatePink(b.Id);
        Id yellow = BP_ClientSummaryPdfService.generateYellow(b.Id);
        // built again: a new version of its own document
        Id pinkAgain = BP_ClientSummaryPdfService.generatePink(b.Id);
        Id yellowAgain = BP_ClientSummaryPdfService.generateYellow(b.Id);
        Test.stopTest();

        Set<Id> others = new Set<Id>{ wetBr1, dwp, zip };
        System.assert(!others.contains(pink), 'the Pink page was saved over ' + titleOf(pink));
        System.assert(!others.contains(yellow), 'the Yellow page was saved over ' + titleOf(yellow));
        System.assertNotEquals(pink, yellow);
        System.assertEquals(pink, pinkAgain);
        System.assertEquals(yellow, yellowAgain);
        System.assertEquals(start + '_D2_Pink', titleOf(pink));
        System.assertEquals(start + '_D1_Yellow', titleOf(yellow));
        System.assertEquals(2, versionsOf(pink));
        System.assertEquals(2, versionsOf(yellow));
        // the other documents are as they were
        System.assertEquals(start + '_D5_IPCBR1_Wet_Signature', titleOf(wetBr1));
        System.assertEquals(start + '_D3_DWP_Authority', titleOf(dwp));
        System.assertEquals(1, versionsOf(wetBr1));
        System.assertEquals(1, versionsOf(dwp));
        System.assertEquals(1, versionsOf(zip));
        System.assertEquals(5, [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :b.Id]);
    }

    @IsTest
    static void pagesStoredWithTodaysTitlesGetTheirNewVersion() {
        // before and after. The titles every claim in production has today: '<first> <last>_<C number>_D2_Pink' and
        // '..._D1_Yellow': the rule must never stop finding them.
        Basic__c b = newClaim(new Map<String, Object>());
        String start = 'Penny Lane_' + claimNumber(b.Id);
        Id pink = addFile(b.Id, start + '_D2_Pink');
        Id yellow = addFile(b.Id, start + '_D1_Yellow');
        Test.startTest();
        System.assertEquals(pink, BP_ClientSummaryPdfService.generatePink(b.Id));
        System.assertEquals(yellow, BP_ClientSummaryPdfService.generateYellow(b.Id));
        Test.stopTest();
        System.assertEquals(2, versionsOf(pink));
        System.assertEquals(2, versionsOf(yellow));
        System.assertEquals(start + '_D2_Pink', titleOf(pink));
    }

    @IsTest
    static void rebuildingThePackOfAMrsSpinksMakesNoPinkPageOutOfAnotherDocument() {
        Basic__c b = newClaim(new Map<String, Object>{ 'Last_Name__c' => 'Spinks' });
        String start = 'Penny Spinks_' + claimNumber(b.Id);
        Id dwp = addFile(b.Id, start + '_D3_DWP_Authority');

        Test.startTest();
        // step 2 of a rebuild after a detail printed on the Stage 1 pack changed
        new BP_RegeneratePackQueueable(b.Id, 2).forStage1(false, true).execute(null);
        Test.stopTest();

        // the claim had no Pink page: none is made, and the DWP authority is still the DWP authority (built again)
        System.assertEquals(start + '_D3_DWP_Authority', titleOf(dwp));
        System.assertEquals(2, versionsOf(dwp));
        System.assertEquals(1, [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :b.Id]);
    }

    @IsTest
    static void theYellowPageOfAMrYellowleesIsNotHisZipOrHisMandate() {
        // "Email corrected pages" (XpCorrectedPagesEmail): the four pages that go to the client
        Basic__c b = newClaim(new Map<String, Object>{
            'First_Name__c' => 'Ian', 'Last_Name__c' => 'Yellowlees', 'Status__c' => 'Form In Progress',
            'FTP_Claim_Created_Send_Date__c' => Date.newInstance(2026, 11, 10), 'Big_Envelop_Posted_Date__c' => Date.newInstance(2026, 11, 13)
        });
        String n = claimNumber(b.Id);
        Id yellow = addFile(b.Id, 'Ian Yellowlees_' + n + '_D1_Yellow');
        addFile(b.Id, 'Ian Yellowlees_' + n + '_D3_DWP_Authority');
        addFile(b.Id, 'Ian Yellowlees_' + n + '_D5_IPCBR1_Wet_Signature');
        addFile(b.Id, 'Ian Yellowlees_' + n + '_D4_IPC1394_Wet_Signature');
        // the ZIP and the mandate carry the name with an underscore in front, and are built after the Yellow page
        Id zip = addFile(b.Id, 'Ian_Yellowlees_' + n + '_Stage 1');
        Id mandate = addFile(b.Id, 'Ian_Yellowlees_' + n + '_ddMandate');
        Test.setCreatedDate([SELECT LatestPublishedVersionId FROM ContentDocument WHERE Id = :yellow].LatestPublishedVersionId, Datetime.now().addDays(-2));

        XpCorrectedPagesEmail.Preview p = XpCorrectedPagesEmail.preview(b.Id);
        System.assertEquals(4, p.files.size(), 'authority, two declarations, yellow page: ' + p.pages);
        Id attachedAsYellow;
        for (XpCorrectedPagesEmail.PageFile f : p.files) {
            if (f.name == 'Yellow requirements page') attachedAsYellow = f.documentId;
        }
        System.assertNotEquals(zip, attachedAsYellow, 'the Stage 1 ZIP would go to the client as the Yellow page');
        System.assertNotEquals(mandate, attachedAsYellow, 'the DD mandate would go to the client as the Yellow page');
        System.assertEquals(yellow, attachedAsYellow);
    }

    // ---------------------------------------------------------------- 3. D3: the Client Summary and "summary" in a title

    @IsTest
    static void clientSummaryIsNotSavedOverAFileWithSummaryInItsTitle() {
        Basic__c b = newClaim(new Map<String, Object>());
        Id callNotes = addFile(b.Id, 'Summary of the sales call');

        Test.startTest();
        Id summary = BP_ClientSummaryPdfService.generatePdf(b.Id);
        Id again = BP_ClientSummaryPdfService.generatePdf(b.Id);
        Test.stopTest();

        System.assertNotEquals(callNotes, summary, 'the Client Summary was saved over "Summary of the sales call"');
        System.assertEquals(summary, again);
        System.assertEquals(1, versionsOf(callNotes));
        System.assertEquals('Summary of the sales call', titleOf(callNotes));
        System.assertEquals(2, versionsOf(summary));
        System.assertEquals('Client Summary', titleOf(summary));
        for (ContentVersion v : [SELECT Title FROM ContentVersion WHERE ContentDocumentId = :summary]) {
            System.assertEquals('Client Summary', v.Title);
        }
    }

    @IsTest
    static void docuSignListsTheClientSummaryAlone() {
        Basic__c b = newClaim(new Map<String, Object>());
        addFile(b.Id, 'Client Summary');
        addFile(b.Id, 'Summary of the sales call');
        addFile(b.Id, 'Penny_Lane_' + claimNumber(b.Id) + '_ddMandate');

        Set<String> listed = new Set<String>();
        for (BP_DocuSignController.DocumentWrapper d : BP_DocuSignController.getForSignatureDocuments(b.Id)) {
            listed.add(d.title);
        }
        System.assertEquals(new Set<String>{ 'Client Summary', 'Penny_Lane_' + claimNumber(b.Id) + '_ddMandate' }, listed);
    }

    @IsTest
    static void docuSignDoesNotSendAnotherFileAsTheSummary() {
        dfsle.TestUtils.setMock(new dfsle.ESignatureAPIMock());
        Basic__c b = newClaim(new Map<String, Object>());
        // no Client Summary yet, only a file that has the word in its title
        addFile(b.Id, 'Summary of the sales call');

        System.runAs(dfsle.UserMock.createDocuSignSender()) {
            Test.startTest();
            BP_DocuSignController.ResponseWrapper result = BP_DocuSignController.sendSummaryEnvelope(b.Id);
            Test.stopTest();
            System.assertEquals(false, result.isSuccess, 'an envelope went out with "Summary of the sales call" as the Summary');
            System.assert(result.errorMessage.containsIgnoreCase('No Summary'), result.errorMessage);
        }
    }

    // ---------------------------------------------------------------- 6. D17: "null" in file titles

    @IsTest
    static void aBlankFirstNamePutsNoNullInTheFileTitles() {
        Basic__c b = newClaim(new Map<String, Object>{ 'First_Name__c' => null, 'Last_Name__c' => 'Lane' });
        Test.startTest();
        Id pink = BP_ClientSummaryPdfService.generatePink(b.Id);
        Id yellow = BP_ClientSummaryPdfService.generateYellow(b.Id);
        Id dwp = BP_ClientSummaryPdfService.generateDWP(b.Id);
        Id notes = BP_ClientSummaryPdfService.generateNotes(b.Id);
        Test.stopTest();
        String start = 'Lane_' + claimNumber(b.Id);
        System.assertEquals(start + '_D2_Pink', titleOf(pink));
        System.assertEquals(start + '_D1_Yellow', titleOf(yellow));
        System.assertEquals(start + '_D3_DWP_Authority', titleOf(dwp));
        System.assertEquals(start + '_D6_IPC1394_Payment_Notes', titleOf(notes));
    }

    // ---------------------------------------------------------------- 5. D4 / D5: a NINO on file

    private static BP_ClientSummaryPdfController summaryOf(Id claimId) {
        Test.setCurrentPage(Page.BP_Client_Summary);
        ApexPages.currentPage().getParameters().put('id', claimId);
        return new BP_ClientSummaryPdfController();
    }

    private static BP_ClientSummaryPdfController summaryOf(String answer, String nino, String partnerAnswer, String partnerNino) {
        return summaryOf(newClaim(new Map<String, Object>{
            'Has_Nino__c' => answer, 'Claimant_hasNino__c' => false, 'Claimant_nino__c' => nino,
            'Partner_Has_Nino_values__c' => partnerAnswer, 'Partner_Has_Nino__c' => false, 'Partner_Nino__c' => partnerNino
        }).Id);
    }

    @IsTest
    static void summaryTicksYesWhenANumberIsOnFile() {
        // the question was never answered (or the old tick box is off) and the number is there, however it was typed
        BP_ClientSummaryPdfController ctrl = summaryOf(null, 'qq 12 34 56 a', null, 'QQ-65-43-21-B');
        System.assertEquals(true, ctrl.claimantHadNino, 'UK NINO? of the claimant');
        System.assertEquals('qq 12 34 56 a', ctrl.claimantNinoText);
        System.assertEquals(true, ctrl.partnerHadNino, 'UK NINO? of the husband or wife');
        System.assertEquals('QQ-65-43-21-B', ctrl.partnerNinoText);
        ctrl = summaryOf('Yes', 'TN070355F', 'Yes', 'QQ654321B');
        System.assertEquals(true, ctrl.claimantHadNino, 'answered Yes, the old tick box off');
        System.assertEquals(true, ctrl.partnerHadNino, 'answered Yes, the old tick box off');
    }

    @IsTest
    static void aTextThatIsNotANumberNeverTicksYes() {
        // before and after
        for (String text : new List<String>{ 'NA', 'N/A', 'none', 'NOT KNOWN', 'AB1234567C' }) {
            BP_ClientSummaryPdfController ctrl = summaryOf(null, text, null, text);
            System.assertEquals(false, ctrl.claimantHadNino, 'claimant, "' + text + '"');
            System.assertEquals(false, ctrl.partnerHadNino, 'husband or wife, "' + text + '"');
            // the DWP letter prints the field as it always did when the question has no answer
            System.assertEquals(text, ctrl.ninoString, 'DWP letter, "' + text + '"');
        }
    }

    @IsTest
    static void neverHadWithANumberInTheFieldIsPrintedAsYes() {
        // Was "neverHadIsLeftAsItWasEvenWithANumberInTheField" (No, No, "None"), waiting for the owner. Decided on
        // 23/11/2026: the number is the fact, printed as "Yes" with that number (salesforce/claims-br1-own-rows;
        // the four documents are in XpClaimNinoAnswerTest).
        BP_ClientSummaryPdfController ctrl = summaryOf('Never Had', 'QQ123456A', 'Never Had', 'QQ654321B');
        System.assertEquals(true, ctrl.claimantHadNino);
        System.assertEquals(true, ctrl.partnerHadNino);
        System.assertEquals('QQ123456A', ctrl.ninoString, 'DWP letter');
        System.assertEquals('QQ123456A', ctrl.claimantNinoText);
    }

    @IsTest
    static void dwpLetterPrintsTheNumberFoundAfterForgot() {
        // "Forgot" on the Short Form, the number found since: the letter said "Not known"
        System.assertEquals('QQ123456A', summaryOf('Forgot', 'qq 12 34 56 a', null, null).ninoString);
        System.assertEquals('TN070355F', summaryOf('Forgot', 'TN-07-03-55-F', null, null).ninoString);
    }

    @IsTest
    static void dwpLetterPrintsEveryOtherCaseAsBefore() {
        // before and after
        System.assertEquals('Not known', summaryOf('Forgot', null, null, null).ninoString);
        System.assertEquals('Not known', summaryOf('Forgot', 'NA', null, null).ninoString);
        System.assertEquals('Not known', summaryOf('Forgot', 'AB1234567C', null, null).ninoString);
        System.assertEquals('None', summaryOf('Never Had', null, null, null).ninoString);
        // answered Yes, or not answered: the field as it is stored, unless it is a real number: then it is printed
        // clean in every case (owner, 24/11/2026; it printed 'qq 12 34 56 a' for "Yes")
        System.assertEquals('QQ123456A', summaryOf('Yes', 'qq 12 34 56 a', null, null).ninoString);
        System.assertEquals('NA', summaryOf('Yes', 'NA', null, null).ninoString);
        System.assertEquals('QQ123456A', summaryOf(null, 'QQ123456A', null, null).ninoString);
        System.assertEquals('N/A', summaryOf(null, null, null, null).ninoString);
    }

    @IsTest
    static void withNoNumberOnFileTheTicksAreAsBefore() {
        // before and after
        BP_ClientSummaryPdfController ctrl = summaryOf('Forgot', null, 'Forgot', null);
        System.assertEquals(true, ctrl.claimantHadNino);
        System.assertEquals('Not known', ctrl.claimantNinoText);
        System.assertEquals(true, ctrl.partnerHadNino);
        ctrl = summaryOf('Never Had', null, 'Never Had', null);
        System.assertEquals(false, ctrl.claimantHadNino);
        System.assertEquals(false, ctrl.partnerHadNino);
        ctrl = summaryOf(null, null, null, null);
        System.assertEquals(false, ctrl.claimantHadNino);
        System.assertEquals(false, ctrl.partnerHadNino);
    }
}