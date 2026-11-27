public without sharing class ApexToolkit {
    
    @AuraEnabled(cacheable=false)
    public static ResponseWrapper sendEnvelopeMethod(String applicationId) {
        
        ResponseWrapper wrapper = new ResponseWrapper();
        
        // 1. Get the application
        List<Application__c> applications = [
            SELECT Id,
                   First_Name__c,
                   Second_Name__c,
                   Email__c,
                   Contact__c
            FROM Application__c
            WHERE Id = :applicationId
            LIMIT 1
        ];
        
        if (applications.isEmpty()) {
            wrapper.errorMessage = 'Didn\'t find current application';
            wrapper.isSuccess = false;
            return wrapper;
        }
        
        Application__c currentApplication = applications[0];
        
        // 2. Validate required recipient information
        if (currentApplication.Contact__c == null ||
        String.isBlank(currentApplication.Email__c)) {
            
            wrapper.errorMessage =
                'Application is missing Contact or Email information.';
            wrapper.isSuccess = false;
            return wrapper;
        }
        
        // 2b. (25/11/2026) DocuSign still has an envelope of this application with the client: cancel it first
        // (Void DocuSign on the application), else two would be out for signature
        if (hasEnvelopeWithClient(currentApplication.Id)) {
            wrapper.errorMessage = ENVELOPE_WITH_CLIENT;
            wrapper.isSuccess = false;
            return wrapper;
        }
        
        // 3. Check that required documents exist before queuing
        Forms forms = formsToSign(currentApplication.Id);
        
        if (!forms.hasCf83) {
            wrapper.errorMessage =
                'Application doesn\'t have necessary files';
            wrapper.isSuccess = false;
            return wrapper;
        }
        // The Letter of Authority is rebuilt from the record (name, address, NINO as they are now) unless the
        // client already signed the current one. An application that only had the old 64-8 gets its letter here.
        if (!forms.letterSigned) {
            LetterOfAuthorityPdf.rebuild(currentApplication.Id);
            forms = formsToSign(currentApplication.Id);
        }
        if (forms.links.isEmpty()) {
            wrapper.errorMessage = NOTHING_TO_SIGN;
            wrapper.isSuccess = false;
            return wrapper;
        }
        
        // 4. Queue envelope sending in a separate transaction
        sendEnvelopeAsync(currentApplication.Id);
        
        wrapper.isSuccess = true;
        wrapper.errorMessage =
            'Envelope sending has been queued successfully.';
        
        return wrapper;
    }
    
    
    /**
     * Sends the DocuSign envelope in a separate transaction.
     * This avoids callout restrictions when the calling transaction
     * has already performed DML.
     */
    @future(callout=true)
    public static void sendEnvelopeAsync(String applicationId) {
        
        try {
            
            // 1. Get application
            Application__c currentApplication = [
                SELECT Id,
                       First_Name__c,
                       Second_Name__c,
                       Email__c,
                       Contact__c
                FROM Application__c
                WHERE Id = :applicationId
                LIMIT 1
            ];
            
            // 2. Create an empty envelope
            dfsle.Envelope myEnvelope =
                dfsle.EnvelopeService.getEmptyEnvelope(
                new dfsle.Entity(currentApplication.Id)
                );
            
            // 3. Create recipient
            dfsle.Recipient myRecipient = dfsle.Recipient.fromSource(
                currentApplication.First_Name__c + ' ' +
                currentApplication.Second_Name__c,
            currentApplication.Email__c,
            null,
            'Signer 1',
            new dfsle.Entity(currentApplication.Contact__c)
                );
            
            myEnvelope = myEnvelope.withRecipients(
            new List<dfsle.Recipient>{ myRecipient }
            );
            
            // 4. Get ContentDocument IDs: the forms not signed yet, never the old 64-8, never without the letter
            Forms forms = formsToSign(currentApplication.Id);
            if (!forms.hasLetterOfAuthority && !forms.letterSigned) {
                throw new AuraHandledException(NO_LETTER_OF_AUTHORITY);
            }
            List<ContentDocumentLink> contentDocumentLinks = forms.links;
            
            Set<Id> contentDocumentIds = new Set<Id>();
            
            for (ContentDocumentLink link : contentDocumentLinks) {
                contentDocumentIds.add(link.ContentDocumentId);
            }
            
            if (contentDocumentIds.isEmpty()) {
                throw new AuraHandledException(
                    'Application doesn\'t have necessary files.'
                    );
            }
            
            // 5. Get latest ContentVersion IDs
            Set<Id> contVersionIds = new Set<Id>();
            
            for (ContentVersion cv : [
                SELECT Id
                FROM ContentVersion
                WHERE ContentDocumentId IN :contentDocumentIds
                AND IsLatest = true
            ]) {
                contVersionIds.add(cv.Id);
            }
            
            if (contVersionIds.isEmpty()) {
                throw new AuraHandledException(
                    'No latest document versions were found.'
                    );
            }
            
            // 6. Get DocuSign documents
            List<dfsle.Document> documents =
                dfsle.DocumentService.getDocuments(
                ContentVersion.getSObjectType(),
            contVersionIds
                );
            
            if (documents.isEmpty()) {
                throw new AuraHandledException(
                    'DocuSign could not retrieve the documents.'
                    );
            }
            
            // 7. Add documents to envelope
            myEnvelope = myEnvelope.withDocuments(documents);
            
            // 8. Set envelope options
            myEnvelope = myEnvelope.withOptions(
                new dfsle.Envelope.Options(
                true,
            new dfsle.Document.WriteBack(
                currentApplication.Id,
            dfsle.Document.WRITE_BACK_NAME_ENVELOPE_STATUS_PDF,
            false,
            false
                ),
            new Map<String, Map<String, Object>> {
                
                dfsle.Envelope.STATUS_COMPLETED =>
                new Map<String, Object> {
                    'Application__c.Status__c' => 'Signed'
                },
                
                dfsle.Envelope.STATUS_SENT =>
                new Map<String, Object> {
                    'Application__c.Status__c' =>
                        'Sent for eSignature'
                }
            },
            new Map<String, Map<String, Object>>()
                )
                );
            
            // 9. Set email subject and body
            // The letter alone (CF83 already signed) goes with its own subject and text.
            if (forms.includesCf83) {
                myEnvelope = myEnvelope.withEmail(
                    'UK State Pension - Application',
                'We got all your information, checked it and it is now ready for you to review and sign.\n\n' +
                    'Then we will send it to HMRC immediately.\n\n' +
                    '*** Please review and electronically sign by following the link above.'
                    );
            } else {
                myEnvelope = myEnvelope.withEmail(
                    LETTER_ONLY_SUBJECT,
                forms.signed648 ? LETTER_ONLY_BODY_AFTER_648 : LETTER_ONLY_BODY
                    );
            }
            
            // 10. Set notifications
            dfsle.Notifications notifySigner = new dfsle.Notifications(
                true,
            1,
            7,
            true,
            60,
            10,
            false
                );
            
            myEnvelope = myEnvelope.withNotifications(notifySigner);
            
            // 11. Send envelope
            myEnvelope = dfsle.EnvelopeService.sendEnvelope(
                myEnvelope,
            true
                );
            
            System.debug(
                LoggingLevel.INFO,
            'DocuSign envelope sent successfully: ' + myEnvelope
                );
            
        } catch (Exception e) {
            
            System.debug(
                LoggingLevel.ERROR,
            'DocuSign envelope sending failed. Application: ' +
                applicationId +
                '. Error: ' + e.getMessage() +
                '. Stack trace: ' + e.getStackTraceString()
                );
            
            throw e;
        }
    }
    
    
    @AuraEnabled(cacheable=false)
    public static List<DocumentWrapper> getForSignatureDocuments(
        String applicationId
    ) {
        
        List<DocumentWrapper> documents = new List<DocumentWrapper>();
        
        Forms forms = formsToSign(applicationId);
        List<ContentDocumentLink> contentDocumentLinks = forms.links;
        
        for (ContentDocumentLink link : contentDocumentLinks) {
            
            DocumentWrapper document = new DocumentWrapper();
            
            document.Id = link.ContentDocumentId;
            document.Title = link.ContentDocument.Title;
            
            documents.add(document);
        }
        // No letter yet (application from before 23/11/2026): the send builds it, so the window lists it already.
        if (forms.hasCf83 && !forms.hasLetterOfAuthority) {
            DocumentWrapper letter = new DocumentWrapper();
            letter.Id = null;
            letter.Title = 'Letter of Authority (created when you send)';
            documents.add(letter);
        }
        
        return documents;
    }
    
    
    @future(callout=true)
    public static void voidEnvelope(List<String> envelopsIds) {
        
        if (envelopsIds == null || envelopsIds.isEmpty()) {
            return;
        }
        
        String reason = 'Deposit Refund';
        
        for (Integer i = 0;
        i < envelopsIds.size() && i < 100;
        i++) {
            
            try {
                
                dfsle.UUID docusignId =
                    dfsle.UUID.parse(envelopsIds[i]);
                
                dfsle.StatusService.voidEnvelope(
                    docusignId,
                reason
                    );
                
            } catch (Exception e) {
                
                System.debug(
                    LoggingLevel.ERROR,
                'Failed to void envelope ' +
                    envelopsIds[i] +
                    ': ' + e.getMessage()
                    );
            }
        }
    }
    
    
    public static final String NO_LETTER_OF_AUTHORITY =
        'This application has no Letter of Authority yet. Use Redo a Form, then send again.';
    public static final String NOTHING_TO_SIGN =
        'Nothing to sign: the CF83 and the Letter of Authority are already signed.';
    public static final String LETTER_ONLY_SUBJECT = 'UK State Pension - Letter of Authority';
    public static final String LETTER_ONLY_BODY_AFTER_648 =
        'HMRC no longer accepts the form 64-8 you signed. To let JGBA deal with HMRC for you, they now need this short Letter of Authority instead.\n\n' +
        'It takes a minute. Please review and sign by following the link above, and we will send it to HMRC with your application.';
    public static final String LETTER_ONLY_BODY =
        'HMRC needs this short Letter of Authority so that JGBA can deal with HMRC for you.\n\n' +
        'It takes a minute. Please review and sign by following the link above, and we will send it to HMRC with your application.';

    /**
     * Forms the client still has to sign: the newest unsigned CF83 and Letter of Authority drafts with no signed copy
     * (DocuSign's "..._completed") created after their last version. The 64-8 is never sent: HMRC no longer accepts
     * it for limited authorisation and the Letter of Authority replaces it (23/11/2026). So a client who already
     * signed the CF83 (and the old 64-8) gets the letter alone, and nothing goes out without a letter.
     */
    @TestVisible
    static Forms formsToSign(Id applicationId) {
        Forms forms = new Forms();
        Map<String, ContentDocumentLink> draftByForm = new Map<String, ContentDocumentLink>();
        Map<String, Datetime> signedAtByForm = new Map<String, Datetime>();
        for (ContentDocumentLink link : [
            SELECT ContentDocumentId,
                   ContentDocument.Title,
                   ContentDocument.CreatedDate,
                   ContentDocument.LatestPublishedVersion.CreatedDate
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :applicationId
            AND (
                ContentDocument.Title LIKE '%CF083_ForSignature%'
                OR ContentDocument.Title LIKE '%LetterOfAuthority_ForSignature%'
                OR ContentDocument.Title LIKE '%64-8_ForSignature_completed%'
                OR ContentDocument.Title LIKE '%64_8_OLD-signed%'
            )
            ORDER BY ContentDocument.CreatedDate DESC
        ]) {
            String title = link.ContentDocument.Title;
            if (title.contains('64-8') || title.contains('64_8')) {
                forms.signed648 = true;
                continue;
            }
            String form = title.contains('CF083') ? 'CF083' : 'LOA';
            if (form == 'CF083') {
                forms.hasCf83 = true;
            }
            if (title.containsIgnoreCase('completed')) {
                Datetime at = link.ContentDocument.CreatedDate;
                if (!signedAtByForm.containsKey(form) || signedAtByForm.get(form) < at) {
                    signedAtByForm.put(form, at);
                }
            } else if (!draftByForm.containsKey(form)) {
                draftByForm.put(form, link);
            }
        }
        forms.hasLetterOfAuthority = draftByForm.containsKey('LOA');
        for (String form : new List<String>{ 'CF083', 'LOA' }) {
            ContentDocumentLink draft = draftByForm.get(form);
            Datetime signedAt = signedAtByForm.get(form);
            // Signed and nothing newer to sign. A draft that went to the S3 archive (none here) changes nothing.
            Boolean signed = signedAt != null &&
                (draft == null || signedAt >= draft.ContentDocument.LatestPublishedVersion.CreatedDate);
            if (signed) {
                if (form == 'LOA') {
                    forms.letterSigned = true;
                }
            } else if (draft != null) {
                forms.links.add(draft);
                if (form == 'CF083') {
                    forms.includesCf83 = true;
                }
            }
        }
        return forms;
    }

    public class Forms {
        public List<ContentDocumentLink> links = new List<ContentDocumentLink>();
        public Boolean hasCf83 = false;
        public Boolean hasLetterOfAuthority = false;
        public Boolean letterSigned = false;
        public Boolean includesCf83 = false;
        public Boolean signed648 = false;
    }

    public class DocumentWrapper {
        
        @AuraEnabled
        public String Id;
        
        @AuraEnabled
        public String Title;
    }
    
    
    public static final String ENVELOPE_WITH_CLIENT =
        'An envelope for this application is already awaiting signature. Cancel it with "Void DocuSign" on the application, then send a new one.';
    
    @TestVisible
    private static Boolean envelopeWithClientForTest;
    
    // Asked live, not from the rows here: an envelope sent by a user whose DocuSign write-back is broken stays "sent" in
    // Salesforce even once signed. A draft is not with the client. When DocuSign cannot be asked, the send goes on.
    private static Boolean hasEnvelopeWithClient(Id applicationId) {
        if (Test.isRunningTest()) {
            return envelopeWithClientForTest == true;
        }
        try {
            for (dfsle.Envelope.Status s : dfsle.StatusService.getStatus(new Set<Id>{ applicationId }, 20)) {
                String st = s.status == null ? '' : s.status.toLowerCase();
                if (st == 'sent' || st == 'delivered') {
                    return true;
                }
            }
        } catch (Exception ex) {
            System.debug(LoggingLevel.WARN, 'DocuSign could not be asked about ' + applicationId + ': ' + ex.getMessage());
        }
        return false;
    }
    
        public class ResponseWrapper {
        
        @AuraEnabled
        public String errorMessage;
        
        @AuraEnabled
        public dfsle.Envelope envelop;
        
        @AuraEnabled
        public Boolean isSuccess;
    }
}