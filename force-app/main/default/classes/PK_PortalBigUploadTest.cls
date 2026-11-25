/**
 * Pension Keeper portal: a document of about 366 KB or more could not be uploaded (salesforce/pk-upload-size, 24/11/2026).
 * The base64 of such a file makes a request of 500,000 characters or more, and the two places that read it used
 * replaceAll (a regular expression), which throws "Regex too complicated" there. That exception cannot be caught, so
 * before the fix each of these tests died with it.
 */
@IsTest
private class PK_PortalBigUploadTest {
    private static final Integer FILE_BYTES = 380 * 1024;

    private static String bigBase64() {
        return EncodingUtil.base64Encode(Blob.valueOf('x'.repeat(FILE_BYTES)));
    }

    private static Id aRecord() {
        TestDataFactory.createTestCountry(true);
        return TestDataFactory.createAccount(true).Id;
    }

    private static RestResponse post(String uri, String body) {
        RestRequest request = new RestRequest();
        request.requestURI = uri;
        request.httpMethod = 'POST';
        request.requestBody = Blob.valueOf(body);
        RestContext.request = request;
        RestContext.response = new RestResponse();
        PK_PortalService.postRouter();
        return RestContext.response;
    }

    @IsTest
    static void aRequestOfMoreThan500000CharactersIsRead() {
        String base64 = bigBase64();
        String body = '{"recordId":"001000000000001","base64":"' + base64 + '","fileType":"","fileName":"letter"}';
        System.assert(body.length() > 500000, 'the request must be past the limit of the regular expression');

        PK_RequestWrappers.UploadDocumentDataWrapper wrapper = new PK_RequestWrappers.UploadDocumentDataWrapper(body);

        System.assertEquals(base64.length(), wrapper.base64.length(), 'the file arrives whole');
        System.assertEquals('letter', wrapper.fileName);
        System.assertEquals(null, wrapper.fileType, 'an empty text is still read as null');
    }

    @IsTest
    static void theUploadServiceSavesAFileOf380Kb() {
        Id recordId = aRecord();
        String body = '{"recordId":"' + recordId + '","base64":"' + bigBase64() + '","fileType":"txt","fileName":"big letter"}';

        Test.startTest();
        RestResponse response = post('/api/v3/documents/upload-document', body);
        Test.stopTest();

        System.assertEquals(200, response.statusCode, response.responseBody == null ? '' : response.responseBody.toString().left(300));
        ContentVersion saved = [SELECT ContentSize, ContentDocumentId FROM ContentVersion WHERE Title = 'big letter' LIMIT 1];
        System.assertEquals(FILE_BYTES, saved.ContentSize, 'the file is saved whole');
        System.assertEquals(1, [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :recordId AND ContentDocumentId = :saved.ContentDocumentId]);
    }

    @IsTest
    static void saveApplicationWithAFileOf380KbIsRead() {
        // No application with this id: the service answers "error", which is an answer. Before the fix it did not
        // get that far: the whole request was read with replaceAll first.
        String body = '{"application":{"id":"","firstName":"Big","lastName":"Upload"},'
            + '"document":{"recordId":"","base64":"' + bigBase64() + '","fileType":"pdf","fileName":"letter"}}';

        Test.startTest();
        RestResponse response = post('/api/v3/application/save-pk-application', body);
        Test.stopTest();

        System.assertEquals(400, response.statusCode);
        System.assert(response.responseBody.toString().contains('Application Id is null'), response.responseBody.toString().left(300));
    }
}