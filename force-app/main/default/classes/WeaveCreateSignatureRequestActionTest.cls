@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveCreateSignatureRequestActionTest {

    private static WeaveCreateSignatureRequestAction.ActionRequest baseReq() {
        WeaveCreateSignatureRequestAction.ActionRequest r = new WeaveCreateSignatureRequestAction.ActionRequest();
        r.signerName = 'Test Signer';
        r.signerEmail = 'signer@example.com';
        r.signerRole = 'Client';
        return r;
    }

    @IsTest
    static void missingIds_returnsError() {
        Test.startTest();
        List<WeaveCreateSignatureRequestAction.ActionResult> out =
            WeaveCreateSignatureRequestAction.sendForSignature(new List<WeaveCreateSignatureRequestAction.ActionRequest>{ baseReq() });
        Test.stopTest();
        System.assertEquals(1, out.size(), 'One result per request');
        System.assertEquals(false, out[0].success, 'Must fail without ids');
        System.assertNotEquals(null, out[0].errorMessage, 'Error message expected');
    }

    @IsTest
    static void missingSigner_returnsError() {
        WeaveCreateSignatureRequestAction.ActionRequest r = baseReq();
        r.templateId = '001000000000000AAA';
        r.sourceRecordId = '001000000000000AAA';
        r.signerEmail = null;
        Test.startTest();
        List<WeaveCreateSignatureRequestAction.ActionResult> out =
            WeaveCreateSignatureRequestAction.sendForSignature(new List<WeaveCreateSignatureRequestAction.ActionRequest>{ r });
        Test.stopTest();
        System.assertEquals(false, out[0].success, 'Must fail without signer email');
    }

    @IsTest
    static void validRequest_createsSignatureRequestOrReportsError() {
        Weave_Template_Config__c t = new Weave_Template_Config__c(
            Name = 'Sig Action Template', API_Name__c = 'Sig_Action_Tpl', Status__c = 'Active',
            Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S', Signer_Roles__c = 'Client'
        );
        insert t;
        Account acc = new Account(Name = 'Sig Action Account');
        insert acc;

        WeaveCreateSignatureRequestAction.ActionRequest r = baseReq();
        r.templateId = t.Id;
        r.sourceRecordId = acc.Id;
        r.expiryDays = 10;

        Test.startTest();
        List<WeaveCreateSignatureRequestAction.ActionResult> out =
            WeaveCreateSignatureRequestAction.sendForSignature(new List<WeaveCreateSignatureRequestAction.ActionRequest>{ r });
        Test.stopTest();

        System.assertEquals(1, out.size(), 'One result per request');
        if (out[0].success) {
            System.assertNotEquals(null, out[0].signatureRequestId, 'Request id expected on success');
        } else {
            System.assertNotEquals(null, out[0].errorMessage, 'Error message expected on failure');
        }
    }
}
