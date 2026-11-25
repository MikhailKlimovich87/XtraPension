public class BP_DirectDebitManadatePdfService {
    public static final String DD_MANDATE_PDF_URL = XtraPension_Data__c.getInstance().BP_DD_Mandate_Pdf_File_Link__c;
    public static final String DD_MANDATE_AUSTRALIA_PDF_URL = XtraPension_Data__c.getInstance().BP_DD_Mandate_Australia_Pdf_File_Link__c;


    // The mandate each currency has (the PDF service has one template per currency)
    private static final Map<String, String> MANDATES = new Map<String, String>{
        'EUR' => 'EUR (SEPA) mandate',
        'AUD' => 'Australian (AUD) mandate',
        'CAD' => 'Canadian (CAD) pre-authorized debit agreement'
    };
    private static final String SERVICE_FAILED = 'The PDF service did not build the mandate: ';
    private static final String MANDATE_FRAGMENT = 'ddMandate';

    // Pack generation (BP_GenerateDirectDebitQueueable, BP_RegeneratePackQueueable): as before, nothing comes back and
    // only a failure of the PDF service is logged (a claim whose currency has no mandate is not an error).
    public static void generatePdf(Id basicId) {
        String problem = build(basicId);
        if (problem != null && problem.startsWith(SERVICE_FAILED)) {
            logProblem(basicId, problem);
        }
    }

    /**
     * Builds the mandate and saves it: a new version of the unsigned one, or a new file when there is none. The signed
     * copy DocuSign writes back ("completed" in its title) is never touched.
     * Returns null when it was saved, otherwise why not (24/11/2026: every reason used to end in a silent return).
     */
    public static String build(Id basicId) {
        if (basicId == null) return 'No claim.';
        List<Basic__c> basics = BP_PortalUtils.getDDMandateBasicData(basicId);
        if (basics.size() == 0) return 'Claim not found.';
        Basic__c currBasic = basics[0];

        BP_RequestWrappers.DDMandateDataWrapper wrap =
            new BP_RequestWrappers.DDMandateDataWrapper(currBasic);

        List<ContentDocumentLink> mandateDocs =[
            SELECT
                ContentDocumentId,
                ContentDocument.Title
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :basicId AND
                    ContentDocument.Title LIKE '%ddMandate%' AND
                    (NOT ContentDocument.Title LIKE '%completed%')
            ORDER BY ContentDocument.CreatedDate DESC
        ];

        Map<String, Object> result = new Map<String, Object>();
        result.put('claim', wrap);

        String endpoint;
        if (currBasic.CurrencyIsoCode == 'EUR') {
            endpoint = DD_MANDATE_PDF_URL;
        } else if (currBasic.CurrencyIsoCode == 'AUD') {
            endpoint = DD_MANDATE_AUSTRALIA_PDF_URL;
        } else if (currBasic.CurrencyIsoCode == 'CAD') {
            endpoint = canadaUrl();
        } else return noMandateFor(currBasic.CurrencyIsoCode);
        if (String.isBlank(endpoint)) return 'The PDF service address of the ' + MANDATES.get(currBasic.CurrencyIsoCode) + ' is not set (XtraPension Data).';

        BP_PdfServiceClient.Result response = BP_PdfServiceClient.post('ddMandate', endpoint, result);

        String fileName =
            currBasic.First_Name__c + '_' +
            currBasic.Last_Name__c + '_' +
            currBasic.Name + '_ddMandate';
        if (!response.success) {
            return SERVICE_FAILED + response.error;
        }
        if (String.isBlank(extractBase64(response.body))) {
            return SERVICE_FAILED + 'its answer has no PDF in it.';
        }
        if (!Test.isRunningTest()) {
            if (mandateDocs.size() > 0) {
                updateDocumentVersion(
                    response.body,
                    fileName,
                    'pdf',
                    mandateDocs
                );
            } else {
                generateDocument(
                    response.body,
                    basicId,
                    fileName
                );
            }
        }
        return null;
    }

    // -------------------------------------------------------------------------
    // Redo a Form > DD Mandate (24/11/2026, Fernando: "nao consigo refazer o direct debit mandate")
    // The mandate alone, built again from the claim as it is now. Unlike BP_GenerateDirectDebitQueueable it never
    // builds the Stage 1 ZIP: the mandate is only signed in DocuSign, nothing of it goes to the printing house.
    // -------------------------------------------------------------------------
    public class RedoResult {
        @AuraEnabled public String message;
        @AuraEnabled public String variant;   // toast variant: success, warning, info
        public RedoResult(String message, String variant) {
            this.message = message;
            this.variant = variant;
        }
    }

    @AuraEnabled
    public static RedoResult regenerate(Id basicId) {
        List<Basic__c> claims = basicId == null ? new List<Basic__c>() : BP_PortalUtils.getDDMandateBasicData(basicId);
        if (claims.isEmpty()) {
            throw redoError('Claim not found.');
        }
        Basic__c claim = claims[0];
        String mandate = MANDATES.get(claim.CurrencyIsoCode);
        if (mandate == null) {
            throw redoError(noMandateFor(claim.CurrencyIsoCode));
        }
        // An envelope still waiting for a signature keeps the PDF it was sent with: a new one here would not reach the
        // signer, and the file on the claim would no longer be the one being signed.
        List<BP_DocuSignEnvelopes.EnvelopeInfo> envelopes = BP_DocuSignEnvelopes.load(new Set<Id>{ basicId }).get(basicId);
        for (BP_DocuSignEnvelopes.EnvelopeInfo envelope : envelopes) {
            if (BP_DocuSignEnvelopes.ENVELOPE_IN_FLIGHT.contains(envelope.status) && envelope.hasDocument(MANDATE_FRAGMENT)) {
                throw redoError('The DD Mandate is out for signature in DocuSign. Void that envelope first, then redo it: '
                    + 'the signer would still get the old one.');
            }
        }
        // Said after what was done: the signed copy is kept, and a currency that does not match the bank details
        List<String> notes = new List<String>();
        if (BP_DocuSignEnvelopes.isSigned(envelopes, MANDATE_FRAGMENT)) {
            notes.add('The copy signed in DocuSign stays as it is.');
        }
        String warning = bankWarning(claim, mandate);
        if (warning != null) {
            notes.add(warning);
        }

        // An agent cannot add a version to the claim's files (XpClaimDocs): the job then runs as XtraPension Admin
        if (!XpClaimDocs.canChangeFilesHere()) {
            if (!XpClaimDocs.requestByEvent(basicId, XpClaimDocs.MANDATE)) {
                throw redoError('The DD Mandate could not be queued. Try again in a minute.');
            }
            return new RedoResult(sentence('Rebuilding the ' + mandate + '. It shows here in about a minute.', notes), warning != null ? 'warning' : 'info');
        }

        String problem = build(basicId);
        if (problem != null) {
            throw redoError(problem);
        }
        return new RedoResult(sentence(capitalize(mandate) + ' rebuilt.', notes), warning != null ? 'warning' : 'success');
    }

    private static String sentence(String first, List<String> notes) {
        return notes.isEmpty() ? first : first + ' ' + String.join(notes, ' ');
    }

    // Redo a Form for someone who cannot change the claim's files: XpClaimDocs runs it as XtraPension Admin
    public class RedoJob implements Queueable, Database.AllowsCallouts {
        private Id claimId;
        public RedoJob(Id claimId) {
            this.claimId = claimId;
        }
        public void execute(QueueableContext context) {
            String problem = build(claimId);
            if (problem != null) {
                logProblem(claimId, 'DD Mandate (Redo a Form): ' + problem);
            }
        }
    }

    // QC call of 23/11/2026: the test claim C00000 was in AUD with an Irish IBAN, so its mandate was the Australian one.
    // The template follows the claim's currency, so a mismatch is said, not guessed at.
    @TestVisible
    private static String bankWarning(Basic__c claim, String mandate) {
        Boolean hasIban = String.isNotBlank(claim.Bank_IBAN__c);
        if (claim.CurrencyIsoCode == 'EUR' && !hasIban) {
            return 'The claim has no IBAN, so the mandate has none.';
        }
        if (claim.CurrencyIsoCode != 'EUR' && hasIban) {
            return 'The claim is in ' + claim.CurrencyIsoCode + ', so this is the ' + mandate + ', but its bank details are an IBAN. '
                + 'If the account is European, change the claim currency to EUR and redo it.';
        }
        return null;
    }

    private static String noMandateFor(String currencyCode) {
        return 'There is no Direct Debit Mandate for a claim in ' + (String.isBlank(currencyCode) ? 'no currency' : currencyCode)
            + ': only EUR, AUD and CAD have one. Check the claim currency.';
    }

    private static String capitalize(String text) {
        return String.isBlank(text) ? text : text.substring(0, 1).toUpperCase() + text.substring(1);
    }

    private static AuraHandledException redoError(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }

    private static void logProblem(Id claimId, String problem) {
        try {
            insert new Application_Form_Error__c(
                Error_Body__c = 'PDF generation failed for claim ' + claimId + '\n' + problem,
                Error_Date__c = Date.today()
            );
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'Could not log the mandate failure: ' + ex.getMessage() + ' / ' + problem);
        }
    }

    // Canada's pre-authorized debit (PAD) agreement lives next to the Australian mandate on the portal
    // (.../pdf/fill-dd-mandate-canada). The address is read off the Australian setting, so no new setting is needed.
    @TestVisible
    private static String canadaUrl() {
        String au = DD_MANDATE_AUSTRALIA_PDF_URL;
        if (Test.isRunningTest() && String.isBlank(au)) au = 'https://example.invalid/api/v1/pdf/fill-dd-mandate-australia';
        return String.isBlank(au) || !au.contains('fill-dd-mandate-australia') ? null : au.replace('fill-dd-mandate-australia', 'fill-dd-mandate-canada');
    }

    public static void updateDocumentVersion(
        String resultBody,
        String fileName,
        String fileType,
        List<ContentDocumentLink> reappDocs
    ) {
        if (
            String.isBlank(resultBody) ||
            String.isBlank(fileName) ||
            reappDocs == null ||
            reappDocs.isEmpty()
        ) {
            return;
        }
        
        String base64 = extractBase64(resultBody);
        
        if (String.isBlank(base64)) {
            return;
        }
        
        insert new ContentVersion(
            ContentDocumentId = reappDocs[0].ContentDocumentId,
            VersionData = EncodingUtil.base64Decode(base64),
            PathOnClient = fileName + '.' + fileType
        );
    }

    public static void generateDocument(
        String resultBody,
        String recordId,
        String fileName
    ) {
        if (
            String.isBlank(resultBody) ||
            String.isBlank(recordId) ||
            String.isBlank(fileName)
        ) {
            return;
        }
        
        String base64 = extractBase64(resultBody);
        
        if (String.isBlank(base64)) {
            return;
        }
        
        ContentVersion contentVersion =
            createContentVersion(
                base64,
                fileName,
                'pdf'
            );
        
        createContentLink(
            contentVersion.Id,
            recordId
        );
    }
    
    private static String extractBase64(String jsonString) {
        
        if (String.isBlank(jsonString)) {
            return null;
        }
        
        String key = '"base64"';
        
        Integer keyPosition = jsonString.indexOf(key);
        
        if (keyPosition == -1) {
            return null;
        }
        
        Integer colonPosition = jsonString.indexOf(
            ':',
        keyPosition + key.length()
            );
        
        if (colonPosition == -1) {
            return null;
        }
        
        Integer valueStart = colonPosition + 1;
        
        // Skip whitespace
        while (
            valueStart < jsonString.length() &&
            (
            jsonString.substring(valueStart, valueStart + 1) == ' ' ||
            jsonString.substring(valueStart, valueStart + 1) == '\n' ||
            jsonString.substring(valueStart, valueStart + 1) == '\r' ||
            jsonString.substring(valueStart, valueStart + 1) == '\t'
            )
        ) {
            valueStart++;
        }
        
        // Expect opening quote
        if (
            valueStart >= jsonString.length() ||
            jsonString.substring(valueStart, valueStart + 1) != '"'
        ) {
            return null;
        }
        
        valueStart++;
        
        Integer valueEnd = jsonString.indexOf(
            '"',
        valueStart
            );
        
        if (valueEnd == -1) {
            return null;
        }
        
        return jsonString.substring(
            valueStart,
        valueEnd
            );
    }
    
    public static ContentVersion createContentVersion(
        String base64,
        String fileName,
        String fileType
    ) {
        ContentVersion contentVersion = new ContentVersion();
        
        contentVersion.VersionData =
            EncodingUtil.base64Decode(base64);
        
        contentVersion.Title = fileName;
        contentVersion.PathOnClient = fileName + '.' + fileType;
        
        insert contentVersion;
        
        return contentVersion;
    }
    
    public static ContentDocumentLink createContentLink(
        String contentVersionId,
        String recordId
    ) {
        if (
            String.isBlank(contentVersionId) ||
            String.isBlank(recordId)
        ) {
            return null;
        }
        
        ContentVersion version = [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :contentVersionId
            LIMIT 1
        ];
        
        ContentDocumentLink contentDocumentLink =
            new ContentDocumentLink();
        
        contentDocumentLink.ContentDocumentId =
            version.ContentDocumentId;
        
        contentDocumentLink.LinkedEntityId =
            recordId;
        
        contentDocumentLink.ShareType = 'V';
        
        insert contentDocumentLink;
        
        return contentDocumentLink;
    }
}