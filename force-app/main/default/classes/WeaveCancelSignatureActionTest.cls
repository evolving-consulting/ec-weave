@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveCancelSignatureActionTest {

    @IsTest
    static void cancelRequest_nullSignatureRequestId_isNoOp() {
        WeaveCancelSignatureAction.ActionRequest req = new WeaveCancelSignatureAction.ActionRequest();
        req.signatureRequestId = null;
        req.cancelReason = 'Test';

        Test.startTest();
        WeaveCancelSignatureAction.cancelRequest(new List<WeaveCancelSignatureAction.ActionRequest>{ req });
        Test.stopTest();

        System.assert(true, 'No exception expected for null signatureRequestId.');
    }

    @IsTest
    static void cancelRequest_emptyList_isNoOp() {
        Test.startTest();
        WeaveCancelSignatureAction.cancelRequest(new List<WeaveCancelSignatureAction.ActionRequest>());
        Test.stopTest();
        System.assert(true, 'No exception for empty list.');
    }
}
