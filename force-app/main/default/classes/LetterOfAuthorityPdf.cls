/**
 * Letter of Authority: the client authorises JGBA Ltd to deal with HMRC on National Insurance. It replaces the form
 * 64-8, which HMRC stopped accepting for limited authorisation (gov.uk "Authorising an agent to deal with your tax
 * affairs", updated 10/11/2026). Text and layout approved by John Ring on 23/11/2026 ("ready for Docusign").
 *
 * The client signs it on DocuSign with the CF83 (ApexToolkit) and it goes to the NICs office (BX9 1AN) in the
 * printing house pack (ApplicationTriggerHandler.generateZipArchive). Files:
 *   <First>_<Second>_<App>_LetterOfAuthority_ForSignature            unsigned draft, rebuilt in place from the record
 *   <First>_<Second>_<App>_LetterOfAuthority_ForSignature_completed  signed copy written back by DocuSign
 * Page LetterOfAuthority uses this class as its controller. \s1\ and \d1\ are DocuSign's default auto-place tags
 * (signature and date signed), printed in white like on the CF83 and the old 64-8.
 */
public without sharing class LetterOfAuthorityPdf {
    public static final String TITLE_KEY = 'LetterOfAuthority_ForSignature';

    // Agent block exactly as John approved it. The Agent__c record holds the same office in capitals and no LARN.
    public static final String AGENT_NAME = 'JGBA Ltd';
    public static final String AGENT_ADDRESS = 'Suite 2/11, Pure Offices, 1 Ainslie Road, Hillington, Glasgow, G52 4RU';
    public static final String AGENT_TEL = '0141 301 1480';
    public static final String AGENT_ARN = 'LARN 000 3159';
    public static final String AGENT_SA_CODE = 'J6547W';

    public String clientName { get; private set; }
    public List<String> addressLines { get; private set; }
    public String maidenName { get; private set; }
    public String dateOfBirth { get; private set; }
    public String nino { get; private set; }
    public String currentAddress { get; private set; }
    public String previousUkAddress { get; private set; }
    public String telephone { get; private set; }
    public String clientReference { get; private set; }
    public String agentName { get { return AGENT_NAME; } }
    public String agentAddress { get { return AGENT_ADDRESS; } }
    public String agentTel { get { return AGENT_TEL; } }
    public String agentArn { get { return AGENT_ARN; } }
    public String agentSaCode { get { return AGENT_SA_CODE; } }

    public LetterOfAuthorityPdf(ApexPages.StandardController controller) {
        load(controller.getId());
    }

    @TestVisible
    private LetterOfAuthorityPdf(Id appId) {
        load(appId);
    }

    private void load(Id appId) {
        Application__c app = [
            SELECT Name, First_Name__c, Second_Name__c, Full_Maiden_Previous_Name__c, Date_Of_Birth__c,
                   National_Insurance_Number__c, Tel__c, Related_Contact_Phone__c,
                   Current_Address_Abroad__Street__s, Current_Address_Abroad__City__s, Current_Address_Abroad_State__c,
                   Current_Address_Abroad__PostalCode__s, Current_Address_Abroad_Country__c,
                   Last_UK_Home_Address__Street__s, Last_UK_Home_Address__City__s, Last_UK_Home_Address__PostalCode__s
            FROM Application__c
            WHERE Id = :appId
        ];
        clientName = joinNonBlank(new List<String>{ app.First_Name__c, app.Second_Name__c }, ' ');
        addressLines = addressParts(new List<String>{
            app.Current_Address_Abroad__Street__s, app.Current_Address_Abroad__City__s, app.Current_Address_Abroad_State__c,
            app.Current_Address_Abroad__PostalCode__s, app.Current_Address_Abroad_Country__c
        });
        currentAddress = String.join(addressLines, ', ');
        previousUkAddress = String.join(addressParts(new List<String>{
            app.Last_UK_Home_Address__Street__s, app.Last_UK_Home_Address__City__s, app.Last_UK_Home_Address__PostalCode__s
        }), ', ');
        maidenName = String.isBlank(app.Full_Maiden_Previous_Name__c) ? null : app.Full_Maiden_Previous_Name__c.trim();
        dateOfBirth = formatDate(app.Date_Of_Birth__c);
        nino = formatNino(app.National_Insurance_Number__c);
        telephone = String.isNotBlank(app.Tel__c) ? app.Tel__c.trim() :
            (String.isNotBlank(app.Related_Contact_Phone__c) ? app.Related_Contact_Phone__c.trim() : null);
        clientReference = app.Name;
    }

    static final List<String> MONTHS = new List<String>{ 'January', 'February', 'March', 'April', 'May', 'June', 'July',
        'August', 'September', 'October', 'November', 'December' };

    /** 14 March 1962, in English whatever the locale of the user who builds the letter. */
    @TestVisible
    public static String formatDate(Date d) {
        return d == null ? null : d.day() + ' ' + MONTHS[d.month() - 1] + ' ' + d.year();
    }

    /** QQ123456C -> QQ 12 34 56 C. Anything that is not a 9-character NINO is printed as typed. */
    @TestVisible
    public static String formatNino(String raw) {
        if (String.isBlank(raw)) return null;
        String s = raw.deleteWhitespace().toUpperCase();
        if (s.length() != 9) return raw.trim();
        return s.substring(0, 2) + ' ' + s.substring(2, 4) + ' ' + s.substring(4, 6) + ' ' + s.substring(6, 8) + ' ' + s.substring(8);
    }

    /** Address lines as typed: street lines split on new lines, stray commas trimmed, blanks dropped. */
    @TestVisible
    private static List<String> addressParts(List<String> fields) {
        List<String> parts = new List<String>();
        for (String f : fields) {
            if (String.isBlank(f)) continue;
            for (String line : f.split('\\r?\\n')) {
                String clean = line.trim().removeEnd(',').trim().removeStart(',').trim();
                if (String.isNotBlank(clean)) parts.add(clean);
            }
        }
        return parts;
    }

    private static String joinNonBlank(List<String> values, String sep) {
        List<String> kept = new List<String>();
        for (String v : values) if (String.isNotBlank(v)) kept.add(v.trim());
        return String.join(kept, sep);
    }

    /**
     * Opening text of the cover letter (CustomLetter) with the two sentences that named the 64-8 as an enclosure
     * naming the Letter of Authority instead. Text an agent wrote in other words is left as it is.
     */
    public static String coverText(String text) {
        if (text == null) return null;
        return text
            .replace('Please find enclosed completed CF83, 64-8 and', 'Please find enclosed completed CF83, signed Letter of Authority and')
            .replace('as the enclosed 64-8 authorises us', 'as the enclosed Letter of Authority authorises us');
    }

    public static String baseTitle(Application__c app) {
        return app.First_Name__c + '_' + app.Second_Name__c + '_' + app.Name;
    }

    /** The letter of the application as a PDF (page LetterOfAuthority). */
    public static Blob render(Id appId) {
        PageReference page = Page.LetterOfAuthority;
        page.getParameters().put('id', appId);
        return Test.isRunningTest() ? Blob.valueOf('Letter of Authority') : page.getContent();
    }

    /**
     * Saves the PDF as the next version of the unsigned draft (the file is created if the application has none).
     * The signed copy (..._completed) never gets a version on top: a letter signed before this version is kept
     * under ..._LetterOfAuthority_OLD-signed-<date>_completed, so the printing house pack cannot take a signed
     * letter older than the current text. Returns the ContentDocumentId of the draft.
     */
    public static Id saveDraft(Application__c app, Blob pdf) {
        String title = baseTitle(app) + '_' + TITLE_KEY;
        String pattern = '%' + TITLE_KEY + '%';
        archiveSignedCopies(app.Id);
        List<ContentDocumentLink> drafts = [
            SELECT ContentDocumentId
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :app.Id AND
                  ContentDocument.Title LIKE :pattern AND
                  (NOT ContentDocument.Title LIKE '%completed%')
            ORDER BY ContentDocument.CreatedDate DESC
            LIMIT 1
        ];
        ContentVersion cv = new ContentVersion(VersionData = pdf, PathOnClient = title + '.pdf', Title = title);
        if (!drafts.isEmpty()) {
            cv.ContentDocumentId = drafts[0].ContentDocumentId;
            insert cv;
            return drafts[0].ContentDocumentId;
        }
        cv.ContentLocation = 'S';
        insert cv;
        Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
        insert new ContentDocumentLink(LinkedEntityId = app.Id, ContentDocumentId = docId, ShareType = 'V', Visibility = 'AllUsers');
        return docId;
    }

    /** Same name Redo a Form gives a signed copy it keeps (GeneratePdfFileController.archivedTitle). */
    @TestVisible
    private static String archivedTitle(String title, Date signedOn) {
        return title.removeEndIgnoreCase('.pdf').replace(TITLE_KEY, 'LetterOfAuthority').replaceAll('(?i)_?completed', '') +
            '_OLD-signed-' + String.valueOf(signedOn) + '_completed';
    }

    private static void archiveSignedCopies(Id appId) {
        String signedPattern = '%' + TITLE_KEY + '_completed%';
        List<ContentVersion> renamed = new List<ContentVersion>();
        for (ContentDocumentLink link : [
            SELECT ContentDocument.Title, ContentDocument.CreatedDate, ContentDocument.LatestPublishedVersionId
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :appId AND ContentDocument.Title LIKE :signedPattern
        ]) {
            renamed.add(new ContentVersion(
                Id = link.ContentDocument.LatestPublishedVersionId,
                Title = archivedTitle(link.ContentDocument.Title, link.ContentDocument.CreatedDate.date())
            ));
        }
        if (!renamed.isEmpty()) {
            update renamed;
        }
    }

    /**
     * Rebuild asked for on the Letter of Authority tab. Not while the documents are out for signature: the client
     * could sign the envelope already sent, and that older text would count as the signed letter. Send for
     * signature rebuilds the letter by itself.
     */
    @AuraEnabled
    public static Draft rebuildFromTab(Id applicationId) {
        Application__c app = [SELECT Status__c FROM Application__c WHERE Id = :applicationId];
        if (app.Status__c == 'Sent for eSignature') {
            throw new AuraHandledException('The documents are out for signature. Use Send for signature again: it rebuilds the letter from the record and sends the new version.');
        }
        return rebuild(applicationId);
    }

    /** Rebuilds the letter from the record. The CF83 is not touched. */
    public static Draft rebuild(Id applicationId) {
        Application__c app = [SELECT Id, Name, First_Name__c, Second_Name__c FROM Application__c WHERE Id = :applicationId];
        Blob pdf = render(app.Id);
        saveDraft(app, pdf);
        return getDraft(applicationId);
    }

    /** The current draft and signed copy of the letter, for the Letter of Authority tab. */
    @AuraEnabled
    public static Draft getDraft(Id applicationId) {
        Draft d = new Draft();
        String pattern = '%' + TITLE_KEY + '%';
        for (ContentDocumentLink link : [
            SELECT ContentDocumentId, ContentDocument.Title, ContentDocument.LatestPublishedVersionId,
                   ContentDocument.LatestPublishedVersion.CreatedDate
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :applicationId AND ContentDocument.Title LIKE :pattern
            ORDER BY ContentDocument.CreatedDate DESC
        ]) {
            Boolean signed = link.ContentDocument.Title.containsIgnoreCase('completed');
            Datetime at = link.ContentDocument.LatestPublishedVersion.CreatedDate;
            if (signed && d.signedDocumentId == null) {
                d.signedDocumentId = link.ContentDocumentId;
                d.signedOn = at;
            } else if (!signed && d.draftDocumentId == null) {
                d.draftDocumentId = link.ContentDocumentId;
                d.draftVersionId = link.ContentDocument.LatestPublishedVersionId;
                d.draftBuiltOn = at;
            }
        }
        d.needsSignature = d.draftDocumentId != null && (d.signedOn == null || d.signedOn < d.draftBuiltOn);
        return d;
    }

    public class Draft {
        @AuraEnabled public Id draftDocumentId;
        @AuraEnabled public Id draftVersionId;
        @AuraEnabled public Datetime draftBuiltOn;
        @AuraEnabled public Id signedDocumentId;
        @AuraEnabled public Datetime signedOn;
        @AuraEnabled public Boolean needsSignature;
    }
}