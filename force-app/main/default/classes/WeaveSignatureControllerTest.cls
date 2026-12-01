@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveSignatureControllerTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    private static void setPage(String token) {
        PageReference page = new PageReference('/apex/WeaveSignaturePage');
        if (token != null) {
            page.getParameters().put('token', token);
        }
        Test.setCurrentPage(page);
    }

    // ── Blank / null token ────────────────────────────────────────────────────

    @IsTest
    static void constructor_blankToken_setsTerminalError() {
        setPage('');
        WeaveSignatureController ctrl = new WeaveSignatureController();
        System.assertEquals('Invalid signing link.', ctrl.errorMessage);
        System.assertEquals(true, ctrl.isTerminal);
        System.assertEquals(false, ctrl.isPinVerified);
    }

    @IsTest
    static void constructor_missingToken_setsTerminalError() {
        PageReference page = new PageReference('/apex/WeaveSignaturePage');
        Test.setCurrentPage(page);
        WeaveSignatureController ctrl = new WeaveSignatureController();
        System.assertEquals('Invalid signing link.', ctrl.errorMessage);
        System.assertEquals(true, ctrl.isTerminal);
    }

    // ── Malformed token (valid base64, too few parts) ─────────────────────────

    @IsTest
    static void constructor_tokenNoColon_setsTerminalError() {
        String token = EncodingUtil.base64Encode(Blob.valueOf('nocolon'));
        setPage(token);
        WeaveSignatureController ctrl = new WeaveSignatureController();
        System.assertNotEquals('', ctrl.errorMessage);
        System.assertEquals(true, ctrl.isTerminal);
    }

    // ── Invalid Id in token (exception path) ─────────────────────────────────

    @IsTest
    static void constructor_invalidIdInToken_setsGenericError() {
        String token = EncodingUtil.base64Encode(Blob.valueOf('notanid:somepin'));
        setPage(token);
        WeaveSignatureController ctrl = new WeaveSignatureController();
        System.assertEquals('An error occurred loading this signing link.', ctrl.errorMessage);
    }

    // ── Signer not found (deleted Id) ─────────────────────────────────────────

    @IsTest
    static void constructor_signerNotFound_setsTerminalError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c signer;
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Sig Ctrl T1', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
            Account acc = new Account(Name = 'Sig Ctrl A1');
            insert acc;
            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Status__c = 'Sent', Source_Record_Id__c = String.valueOf(acc.Id),
                Template_Id__c = t.Id, Signing_Mode__c = 'Parallel',
                Expiry_Date__c = DateTime.now().addDays(30)
            );
            insert req;
            signer = new Weave_Signer__c(
                Name = 'Ghost Signer', Signature_Request__c = req.Id,
                Email__c = 'ghost@example.com', Role__c = 'Signer',
                Status__c = 'Sent', PIN_Attempts__c = 0
            );
            insert signer;
            delete signer;
        }
        String token = EncodingUtil.base64Encode(Blob.valueOf(signer.Id + ':123456'));
        setPage(token);
        WeaveSignatureController ctrl;
        Test.startTest();
        System.runAs(u) {
            ctrl = new WeaveSignatureController();
        }
        Test.stopTest();
        System.assertEquals('Invalid signing link.', ctrl.errorMessage);
        System.assertEquals(true, ctrl.isTerminal);
    }

    // ── Canceled signature request ────────────────────────────────────────────

    @IsTest
    static void constructor_canceledRequest_setsTerminalError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c signer;
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Sig Ctrl T2', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
            Account acc = new Account(Name = 'Sig Ctrl A2');
            insert acc;
            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Status__c = 'Canceled', Source_Record_Id__c = String.valueOf(acc.Id),
                Template_Id__c = t.Id, Signing_Mode__c = 'Parallel',
                Expiry_Date__c = DateTime.now().addDays(30)
            );
            insert req;
            signer = new Weave_Signer__c(
                Name = 'Canceled Req Signer', Signature_Request__c = req.Id,
                Email__c = 'crs@example.com', Role__c = 'Signer',
                Status__c = 'Sent', PIN_Attempts__c = 0
            );
            insert signer;
        }
        String token = EncodingUtil.base64Encode(Blob.valueOf(signer.Id + ':123456'));
        setPage(token);
        WeaveSignatureController ctrl;
        Test.startTest();
        System.runAs(u) {
            ctrl = new WeaveSignatureController();
        }
        Test.stopTest();
        System.assertEquals(true, ctrl.isTerminal);
        System.assert(ctrl.errorMessage.containsIgnoreCase('canceled'), 'Expected canceled message, got: ' + ctrl.errorMessage);
    }

    // ── Expired signature request ─────────────────────────────────────────────

    @IsTest
    static void constructor_expiredRequest_setsTerminalError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c signer;
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Sig Ctrl T3', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
            Account acc = new Account(Name = 'Sig Ctrl A3');
            insert acc;
            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Status__c = 'Expired', Source_Record_Id__c = String.valueOf(acc.Id),
                Template_Id__c = t.Id, Signing_Mode__c = 'Parallel',
                Expiry_Date__c = DateTime.now().addDays(-1)
            );
            insert req;
            signer = new Weave_Signer__c(
                Name = 'Expired Req Signer', Signature_Request__c = req.Id,
                Email__c = 'ers@example.com', Role__c = 'Signer',
                Status__c = 'Sent', PIN_Attempts__c = 0
            );
            insert signer;
        }
        String token = EncodingUtil.base64Encode(Blob.valueOf(signer.Id + ':123456'));
        setPage(token);
        WeaveSignatureController ctrl;
        Test.startTest();
        System.runAs(u) {
            ctrl = new WeaveSignatureController();
        }
        Test.stopTest();
        System.assertEquals(true, ctrl.isTerminal);
        System.assert(ctrl.errorMessage.containsIgnoreCase('expired'), 'Expected expired message, got: ' + ctrl.errorMessage);
    }

    // ── Signer already signed ─────────────────────────────────────────────────

    @IsTest
    static void constructor_alreadySigned_setsAlreadySigned() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c signer;
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Sig Ctrl T4', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
            Account acc = new Account(Name = 'Sig Ctrl A4');
            insert acc;
            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Status__c = 'Sent', Source_Record_Id__c = String.valueOf(acc.Id),
                Template_Id__c = t.Id, Signing_Mode__c = 'Parallel',
                Expiry_Date__c = DateTime.now().addDays(30)
            );
            insert req;
            signer = new Weave_Signer__c(
                Name = 'Already Signed Person', Signature_Request__c = req.Id,
                Email__c = 'as@example.com', Role__c = 'Signer',
                Status__c = 'Signed', PIN_Attempts__c = 0
            );
            insert signer;
        }
        String token = EncodingUtil.base64Encode(Blob.valueOf(signer.Id + ':123456'));
        setPage(token);
        WeaveSignatureController ctrl;
        Test.startTest();
        System.runAs(u) {
            ctrl = new WeaveSignatureController();
        }
        Test.stopTest();
        System.assertEquals(true, ctrl.isAlreadySigned);
        System.assertEquals(true, ctrl.isPinVerified);
        System.assertEquals(false, ctrl.isTerminal);
    }

    // ── Signer invitation canceled ────────────────────────────────────────────

    @IsTest
    static void constructor_signerCanceled_setsTerminalError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c signer;
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Sig Ctrl T5', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
            Account acc = new Account(Name = 'Sig Ctrl A5');
            insert acc;
            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Status__c = 'Sent', Source_Record_Id__c = String.valueOf(acc.Id),
                Template_Id__c = t.Id, Signing_Mode__c = 'Parallel',
                Expiry_Date__c = DateTime.now().addDays(30)
            );
            insert req;
            signer = new Weave_Signer__c(
                Name = 'Canceled Signer', Signature_Request__c = req.Id,
                Email__c = 'cs@example.com', Role__c = 'Signer',
                Status__c = 'Canceled', PIN_Attempts__c = 0
            );
            insert signer;
        }
        String token = EncodingUtil.base64Encode(Blob.valueOf(signer.Id + ':123456'));
        setPage(token);
        WeaveSignatureController ctrl;
        Test.startTest();
        System.runAs(u) {
            ctrl = new WeaveSignatureController();
        }
        Test.stopTest();
        System.assertEquals(true, ctrl.isTerminal);
        System.assert(ctrl.errorMessage.containsIgnoreCase('canceled'), 'Expected canceled message, got: ' + ctrl.errorMessage);
    }

    // ── @RemoteAction: submitSignatures — signer not found ────────────────────

    @IsTest
    static void submitSignatures_signerNotFound_returnsError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c signer;
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Sig Ctrl T6', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
            Account acc = new Account(Name = 'Sig Ctrl A6');
            insert acc;
            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Status__c = 'Sent', Source_Record_Id__c = String.valueOf(acc.Id),
                Template_Id__c = t.Id, Signing_Mode__c = 'Parallel',
                Expiry_Date__c = DateTime.now().addDays(30)
            );
            insert req;
            signer = new Weave_Signer__c(
                Name = 'Submit Deleted', Signature_Request__c = req.Id,
                Email__c = 'subdeleted@example.com', Role__c = 'Signer',
                Status__c = 'Sent', PIN_Attempts__c = 0
            );
            insert signer;
            delete signer;
        }
        String result;
        Test.startTest();
        System.runAs(u) {
            result = WeaveSignatureController.submitSignatures(signer.Id, '{}', '{}');
        }
        Test.stopTest();
        System.assertEquals('Error: Signer not found.', result);
    }

    // ── @RemoteAction: declineRequest — signer not found ─────────────────────

    @IsTest
    static void declineRequest_signerNotFound_returnsError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c signer;
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Sig Ctrl T7', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
            Account acc = new Account(Name = 'Sig Ctrl A7');
            insert acc;
            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Status__c = 'Sent', Source_Record_Id__c = String.valueOf(acc.Id),
                Template_Id__c = t.Id, Signing_Mode__c = 'Parallel',
                Expiry_Date__c = DateTime.now().addDays(30)
            );
            insert req;
            signer = new Weave_Signer__c(
                Name = 'Decline Deleted', Signature_Request__c = req.Id,
                Email__c = 'ddel@example.com', Role__c = 'Signer',
                Status__c = 'Sent', PIN_Attempts__c = 0
            );
            insert signer;
            delete signer;
        }
        String result;
        Test.startTest();
        System.runAs(u) {
            result = WeaveSignatureController.declineRequest(signer.Id, 'No reason');
        }
        Test.stopTest();
        System.assertEquals('Error: Not found.', result);
    }
}
