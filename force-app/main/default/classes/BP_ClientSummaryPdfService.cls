public with sharing class BP_ClientSummaryPdfService {

	// ---- Which document of the claim is which (audit of 22/11/2026, D2 / D3 / D17) ----
	// The titles as they have always been built here: 'Client Summary', '<first> <last>_<C number>_D2_Pink' and
	// '..._D1_Yellow'. The document was looked up by a word anywhere in the title ('%Summary%', '%Pink%', '%Yellow%'),
	// and every title of the pack starts with the client's name: for a Mrs Spinks or a Mr Yellowlees the Pink / Yellow
	// page was saved as a new version of another document (which then took its title), the page it replaced was
	// "missing" and the Stage 1 ZIP was not built. A note or an upload called "Summary of the call" got the Client
	// Summary saved over it, and went to DocuSign with it.
	// Now: the Client Summary is the PDF titled exactly 'Client Summary'; the Pink / Yellow page is the document whose
	// title ENDS in '_Pink' / '_Yellow', which is how the Stage 1 ZIP (BP_PortalUtils) has always picked them.
	public static final String SUMMARY_TITLE = 'Client Summary';
	public static final String PINK_END = '_Pink';
	public static final String YELLOW_END = '_Yellow';

	public static Boolean isClientSummary(String title, String fileExtension) {
		return title != null && title.trim().equalsIgnoreCase(SUMMARY_TITLE)
			&& fileExtension != null && fileExtension.equalsIgnoreCase('pdf');
	}

	// The claim's Client Summary (the newest first, as before)
	public static List<ContentDocumentLink> clientSummaries(Id basicId) {
		List<ContentDocumentLink> found = new List<ContentDocumentLink>();
		for (ContentDocumentLink link : [
			SELECT ContentDocumentId, ContentDocument.Title, ContentDocument.FileExtension, ContentDocument.LatestPublishedVersionId
			FROM ContentDocumentLink
			WHERE LinkedEntityId = :basicId AND ContentDocument.Title = :SUMMARY_TITLE
			ORDER BY ContentDocument.CreatedDate DESC
		]) {
			if (isClientSummary(link.ContentDocument.Title, link.ContentDocument.FileExtension)) {
				found.add(link);
			}
		}
		return found;
	}

	// The claim's documents whose title ends in the given text (capitals matter, as in the ZIP builder), newest first
	public static List<ContentDocumentLink> documentsEnding(Id basicId, String ending) {
		List<ContentDocumentLink> found = new List<ContentDocumentLink>();
		for (ContentDocumentLink link : [
			SELECT ContentDocumentId, ContentDocument.Title
			FROM ContentDocumentLink
			WHERE LinkedEntityId = :basicId
			ORDER BY ContentDocument.CreatedDate DESC
		]) {
			if (link.ContentDocument.Title != null && link.ContentDocument.Title.endsWith(ending)) {
				found.add(link);
			}
		}
		return found;
	}

	// "<first> <last>" for a file title. A blank first or last name printed the word "null" in the title.
	private static String clientName(Basic__c base) {
		return ((base.First_Name__c == null ? '' : base.First_Name__c.trim()) + ' '
			+ (base.Last_Name__c == null ? '' : base.Last_Name__c.trim())).trim();
	}

	@AuraEnabled
	public static Id generatePdf(Id basicId) {
		List<ContentDocumentLink> doc = clientSummaries(basicId);

		PageReference pdfPage = Page.BP_Client_Summary;

		pdfPage.getParameters().put(
			'id',
			basicId
		);

		Blob pdfBlob;

		if (Test.isRunningTest()) {

			pdfBlob = Blob.valueOf('TEST PDF');

		} else {

			pdfBlob = pdfPage.getContentAsPDF();

		}
		if (doc.size() != 0) {
			ContentVersion cv = new ContentVersion(
				Title = SUMMARY_TITLE,
				ContentDocumentId = doc[0].ContentDocumentId,
				PathOnClient = 'ClientSummary.pdf',
				VersionData = pdfBlob
			);
			BP_ContentVersionService.insertVersion(cv);

			return cv.ContentDocumentId;
		} else {

			ContentVersion cv = new ContentVersion(
				Title = SUMMARY_TITLE,
				PathOnClient = 'ClientSummary.pdf',
				VersionData = pdfBlob
			);

			insert cv;

			cv = [
				SELECT Id,
					ContentDocumentId
				FROM ContentVersion
				WHERE Id = :cv.Id
			];

			insert new ContentDocumentLink(
				LinkedEntityId = basicId,
				ContentDocumentId = cv.ContentDocumentId,
				ShareType = 'V',
				Visibility = 'AllUsers'
			);
			return cv.ContentDocumentId;
			
		}
	}

	@AuraEnabled
	public static Id generatePink(Id basicId) {

		Basic__c base = [
			SELECT Id, Name, First_Name__c, Last_Name__c, Current_Address_Abroad_Country__c, Current_Address_Abroad_Country_Name__c
			FROM Basic__c
			WHERE Id = :basicId
		];

		List<ContentDocumentLink> doc = documentsEnding(basicId, PINK_END);

		PageReference pdfPage = Page.BP_Pink;
		Boolean isIreland = base.Current_Address_Abroad_Country__c == 'IE'
			|| base.Current_Address_Abroad_Country_Name__c == 'Ireland';
		pdfPage.getParameters().put('country', isIreland ? 'IE' : 'OTHER');

		Blob pdfBlob;

		if (Test.isRunningTest()) {

			pdfBlob = Blob.valueOf('TEST PDF');

		} else {

			pdfBlob = pdfPage.getContentAsPDF();

		}

		if (doc.size() != 0) {
			ContentVersion cv = new ContentVersion(
				Title = clientName(base) + '_' + base.Name + '_D2_Pink',
				ContentDocumentId = doc[0].ContentDocumentId,
				PathOnClient = clientName(base) + '_' + base.Name + '_D2_Pink' + '.pdf',
				VersionData = pdfBlob
			);
			BP_ContentVersionService.insertVersion(cv);

			return cv.ContentDocumentId;
		} else {

			ContentVersion cv = new ContentVersion(
				Title = clientName(base) + '_' + base.Name + '_D2_Pink',
				PathOnClient = clientName(base) + '_' + base.Name + '_D2_Pink' + '.pdf',
				VersionData = pdfBlob
			);

			insert cv;

			cv = [
				SELECT Id,
					ContentDocumentId
				FROM ContentVersion
				WHERE Id = :cv.Id
			];

			insert new ContentDocumentLink(
				LinkedEntityId = basicId,
				ContentDocumentId = cv.ContentDocumentId,
				ShareType = 'V',
				Visibility = 'AllUsers'
			);

			return cv.ContentDocumentId;
		}
	}

	@AuraEnabled
	public static Id generateYellow(Id basicId) {

		Basic__c base = [SELECT Id, Name, First_Name__c, Last_Name__c FROM Basic__c WHERE Id = : basicId];

		List<ContentDocumentLink> doc = documentsEnding(basicId, YELLOW_END);

		PageReference pdfPage = Page.BP_Yellow;

		pdfPage.getParameters().put(
			'id',
			basicId
		);


		Blob pdfBlob;

		if (Test.isRunningTest()) {

			pdfBlob = Blob.valueOf('TEST PDF');

		} else {

			pdfBlob = pdfPage.getContentAsPDF();

		}

		if (doc.size() != 0) {
			ContentVersion cv = new ContentVersion(
				Title = clientName(base) + '_' + base.Name + '_D1_Yellow',
				ContentDocumentId = doc[0].ContentDocumentId,
				PathOnClient = clientName(base) + '_' + base.Name + '_D1_Yellow' + '.pdf',
				VersionData = pdfBlob
			);
			BP_ContentVersionService.insertVersion(cv);

			return cv.ContentDocumentId;
		} else {

			ContentVersion cv = new ContentVersion(
				Title = clientName(base) + '_' + base.Name + '_D1_Yellow',
				PathOnClient = clientName(base) + '_' + base.Name + '_D1_Yellow' + '.pdf',
				VersionData = pdfBlob
			);

			insert cv;

			cv = [
				SELECT Id,
					ContentDocumentId
				FROM ContentVersion
				WHERE Id = :cv.Id
			];

			insert new ContentDocumentLink(
				LinkedEntityId = basicId,
				ContentDocumentId = cv.ContentDocumentId,
				ShareType = 'V',
				Visibility = 'AllUsers'
			);

			return cv.ContentDocumentId;
		}
	}

	@AuraEnabled
	public static Id generateNotes(Id basicId) {

		Basic__c base = [SELECT Id, Name, First_Name__c, Last_Name__c FROM Basic__c WHERE Id = : basicId];

		StaticResource resource = [
		SELECT Id, Name, Body
		FROM StaticResource
		WHERE Name = :'IPC_1394_Notes'
		LIMIT 1
	];

		List<ContentDocumentLink> doc =[
			SELECT
				ContentDocumentId,
				ContentDocument.Title
			FROM ContentDocumentLink
			WHERE LinkedEntityId = :basicId AND
					ContentDocument.Title LIKE '%PC1394_Payment_Notes%'
		];

		Blob pdfBlob;

		if (Test.isRunningTest()) {

			pdfBlob = Blob.valueOf('TEST PDF');

		} else {

			pdfBlob = resource.Body;

		}

		if (doc.size() != 0) {
			ContentVersion cv = new ContentVersion(
				Title = clientName(base) + '_' + base.Name + '_D6_IPC1394_Payment_Notes',
				ContentDocumentId = doc[0].ContentDocumentId,
				PathOnClient = clientName(base) + '_' + base.Name + '_D6_IPC1394_Payment_Notes' + '.pdf',
				VersionData = pdfBlob
			);
			BP_ContentVersionService.insertVersion(cv);

			return cv.ContentDocumentId;
		} else {

			ContentVersion cv = new ContentVersion(
				Title = clientName(base) + '_' + base.Name + '_D6_IPC1394_Payment_Notes',
				PathOnClient = clientName(base) + '_' + base.Name + '_D6_IPC1394_Payment_Notes' + '.pdf',
				VersionData = pdfBlob
			);

			insert cv;

			cv = [
				SELECT Id,
					ContentDocumentId
				FROM ContentVersion
				WHERE Id = :cv.Id
			];

			insert new ContentDocumentLink(
				LinkedEntityId = basicId,
				ContentDocumentId = cv.ContentDocumentId,
				ShareType = 'V',
				Visibility = 'AllUsers'
			);

			return cv.ContentDocumentId;
		}
	}

	@AuraEnabled
	public static Id generateDWP(Id basicId) {

		Basic__c base = [SELECT Id, Name, First_Name__c, Last_Name__c FROM Basic__c WHERE Id = : basicId];

		List<ContentDocumentLink> doc =[
			SELECT
				ContentDocumentId,
				ContentDocument.Title
			FROM ContentDocumentLink
			WHERE LinkedEntityId = :basicId AND
					ContentDocument.Title LIKE '%DWP_Authority%'
		];
		PageReference pdfPage = Page.BP_DWP;

		pdfPage.getParameters().put(
			'id',
			basicId
		);


		Blob pdfBlob;

		if (Test.isRunningTest()) {

			pdfBlob = Blob.valueOf('TEST PDF');

		} else {

			pdfBlob = pdfPage.getContentAsPDF();

		}

		if (doc.size() != 0) {
			ContentVersion cv = new ContentVersion(
				Title = clientName(base) + '_' + base.Name + '_D3_DWP_Authority',
				ContentDocumentId = doc[0].ContentDocumentId,
				PathOnClient = clientName(base) + '_' + base.Name + '_D3_DWP_Authority' + '.pdf',
				VersionData = pdfBlob
			);
			BP_ContentVersionService.insertVersion(cv);

			return cv.ContentDocumentId;
		} else {

			ContentVersion cv = new ContentVersion(
				Title = clientName(base) + '_' + base.Name + '_D3_DWP_Authority',
				PathOnClient = clientName(base) + '_' + base.Name + '_D3_DWP_Authority' + '.pdf',
				VersionData = pdfBlob
			);

			insert cv;

			cv = [
				SELECT Id,
					ContentDocumentId
				FROM ContentVersion
				WHERE Id = :cv.Id
			];

			insert new ContentDocumentLink(
				LinkedEntityId = basicId,
				ContentDocumentId = cv.ContentDocumentId,
				ShareType = 'V',
				Visibility = 'AllUsers'
			);

			return cv.ContentDocumentId;
		}
	}

	@AuraEnabled
	public static List<Id> generatePinkAndYellow(Id basicId) {
		List<Id> result = new List<Id>();
		result.add(generatePink(basicId));
		result.add(generateYellow(basicId));
		result.add(generateNotes(basicId));
		return result;

	}

}