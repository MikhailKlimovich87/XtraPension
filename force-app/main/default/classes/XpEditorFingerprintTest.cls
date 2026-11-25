/**
 * The fingerprint the IPCBR1 / IPC1394 editors take when they open and again on Save (XpEditorFingerprint, 23 Nov 2026).
 */
@IsTest
private class XpEditorFingerprintTest {

    private static final String FIELDS = 'Claimant_title__c, Last_Name__c,Claimant_dob__c,Claimant_City__c,Claimant_State_Pension__c';

    private static Basic__c claim() {
        Contact c = new Contact(LastName = 'Snow', Email = 'john.snow@example.com');
        insert c;
        Basic__c b = BP_TestDataFactory.createBasic(c.Id, false);
        b.Claimant_City__c = 'Galway';
        insert b;
        return b;
    }

    private static String taken(Id claimId, Boolean withRows) {
        XpEditorFingerprint.Request request = new XpEditorFingerprint.Request();
        request.claimId = claimId;
        request.fields = FIELDS;
        request.withRows = withRows;
        return XpEditorFingerprint.take(new List<XpEditorFingerprint.Request>{ request })[0].fingerprint;
    }

    @IsTest
    static void onlyWhatTheEditorWritesMovesIt() {
        Basic__c b = claim();
        String opened = taken(b.Id, false);
        System.assertEquals(64, opened.length());
        System.assertEquals(opened, taken(b.Id, false), 'untouched: the same');

        // What a job writes after an editor Save (codes, missing info) is not the editor's: the next Save goes through
        update new Basic__c(Id = b.Id, Missing_Info__c = 'Something', Partner_Country_Code__c = 'IE');
        System.assertEquals(opened, taken(b.Id, false), 'a field the editor does not write');

        // A field the editor writes, changed elsewhere: the Save must be refused
        update new Basic__c(Id = b.Id, Claimant_City__c = 'Cork');
        System.assertNotEquals(opened, taken(b.Id, false), 'the town changed under the editor');
        update new Basic__c(Id = b.Id, Claimant_City__c = 'Galway');
        System.assertEquals(opened, taken(b.Id, false), 'put back: the same again');

        // A date and a tick the editor writes count like any text
        update new Basic__c(Id = b.Id, Claimant_dob__c = Date.newInstance(1948, 4, 29));
        String born = taken(b.Id, false);
        System.assertNotEquals(opened, born, 'the date of birth changed');
        update new Basic__c(Id = b.Id, Claimant_State_Pension__c = true);
        System.assertNotEquals(born, taken(b.Id, false), 'a tick changed');
    }

    @IsTest
    static void theRowsOfTheBr1EditorCount() {
        Basic__c b = claim();
        Claimant_Company__c employer = new Claimant_Company__c(Basic__c = b.Id, Name = 'Balfour Beatty', City__c = 'London',
            From_Date__c = Date.newInstance(1965, 1, 1), To_Date__c = Date.newInstance(1967, 1, 1));
        insert employer;
        String opened = taken(b.Id, true);
        String withoutRows = taken(b.Id, false);
        System.assertNotEquals(opened, withoutRows, 'the rows are part of it');

        // A row corrected in Lived & Worked while the editor is open: the claim's own date does not move
        update new Claimant_Company__c(Id = employer.Id, Name = 'Balfour Beatty Ltd');
        System.assertNotEquals(opened, taken(b.Id, true), 'an employer renamed');
        System.assertEquals(withoutRows, taken(b.Id, false), 'the IPC1394 editor does not look at rows');
        update new Claimant_Company__c(Id = employer.Id, Name = 'Balfour Beatty');
        System.assertEquals(opened, taken(b.Id, true));

        // The code a job derives from the country name is not the editor's
        update new Claimant_Company__c(Id = employer.Id, Country_Type__c = 'GBR');
        System.assertEquals(opened, taken(b.Id, true), 'a derived code');

        // A row added or removed elsewhere
        Claimant_Country_lived__c country = new Claimant_Country_lived__c(Basic__c = b.Id, Name = 'Ireland');
        insert country;
        System.assertNotEquals(opened, taken(b.Id, true), 'a country added');
        delete country;
        System.assertEquals(opened, taken(b.Id, true));
    }

    // The IPCBR1 Editor writes "64 Other information" (BR1_Other_Information__c) through XpBr1OtherInfoEditor, after
    // the claim's own update: the flow names it in the fingerprint, so a text typed there by someone else while the
    // editor was open is not replaced. It is a long text of several lines.
    @IsTest
    static void theOneBoxOfOtherInformationCounts() {
        Basic__c b = claim();
        XpEditorFingerprint.Request request = new XpEditorFingerprint.Request();
        request.claimId = b.Id;
        request.fields = 'Last_Name__c,BR1_Other_Information__c';
        String opened = XpEditorFingerprint.take(new List<XpEditorFingerprint.Request>{ request })[0].fingerprint;

        update new Basic__c(Id = b.Id, BR1_Other_Information__c = 'Please note:\n\n 1 - Typed by a colleague.\n\n' + 'x'.repeat(5000));
        String typed = XpEditorFingerprint.take(new List<XpEditorFingerprint.Request>{ request })[0].fingerprint;
        System.assertNotEquals(opened, typed, 'a text typed in the one box elsewhere');
        update new Basic__c(Id = b.Id, BR1_Other_Information__c = 'Please note:\n\n 1 - Typed by a colleague, then changed.\n\n' + 'x'.repeat(5000));
        System.assertNotEquals(typed, XpEditorFingerprint.take(new List<XpEditorFingerprint.Request>{ request })[0].fingerprint, 'the typed text changed');
        update new Basic__c(Id = b.Id, BR1_Other_Information__c = null);
        System.assertEquals(opened, XpEditorFingerprint.take(new List<XpEditorFingerprint.Request>{ request })[0].fingerprint, 'emptied: the automatic text again');
    }

    @IsTest
    static void aNameThatIsNotAFieldStopsTheEditor() {
        Basic__c b = claim();
        XpEditorFingerprint.Request request = new XpEditorFingerprint.Request();
        request.claimId = b.Id;
        request.fields = 'Last_Name__c,Nope__c';
        try {
            XpEditorFingerprint.take(new List<XpEditorFingerprint.Request>{ request });
            System.assert(false, 'a field list out of step must not pass quietly');
        } catch (XpEditorFingerprint.FingerprintException e) {
            System.assert(e.getMessage().contains('Nope__c'), e.getMessage());
        }
        // An empty list is only the claim itself
        request.fields = '';
        System.assertEquals(64, XpEditorFingerprint.take(new List<XpEditorFingerprint.Request>{ request })[0].fingerprint.length());
    }
}