@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs,PMD.ApexDoc,PMD.CyclomaticComplexity,PMD.NcssMethodCount')
@IsTest
private class WeaveSignatureCoverageTest {

    private static final String PIN = '123456';

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name                      = 'Sig Coverage Template',
                Status__c                 = 'Active',
                Parent_Object_API_Name__c = 'Account',
                Subject_Template__c       = 'Subject',
                Signer_Roles__c           = 'Buyer,Seller'
            );
            insert t;
            insert new Weave_Template_Component__c(
                Weave_Template_Config__c = t.Id,
                Component_Type__c        = 'HTML Block',
                Region__c                = 'Body',
                Display_Order__c         = 1,
                HTML_Output__c           = '<p>Sign here: {{@Buyer:Full}} {{@Buyer:Initials}} {{@Buyer:Date}} '
                                         + '{{@Seller:DatePick}} {{@Buyer:Field:Favorite Color}}</p>'
            );
            insert new Account(Name = 'Sig Coverage Account');
        }
    }

    // ── helpers ───────────────────────────────────────────────────────────────

    private static Weave_Template_Config__c template() {
        return [SELECT Id FROM Weave_Template_Config__c WHERE Name = 'Sig Coverage Template' LIMIT 1];
    }

    private static Account acct() {
        return [SELECT Id FROM Account WHERE Name = 'Sig Coverage Account' LIMIT 1];
    }

    private static String hashPin(String pin, Id signerId) {
        return EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(pin + ':' + signerId)));
    }

    private static Weave_Signature_Request__c newRequest(String status, String mode) {
        Weave_Signature_Request__c req = new Weave_Signature_Request__c(
            Status__c           = status,
            Source_Record_Id__c = String.valueOf(acct().Id),
            Template_Id__c      = template().Id,
            Signing_Mode__c     = mode,
            Expiry_Date__c      = DateTime.now().addDays(30)
        );
        insert req;
        return req;
    }

    private static Weave_Signer__c newSigner(Id reqId, String name, String role, String status, Integer order) {
        Weave_Signer__c s = new Weave_Signer__c(
            Name                 = name,
            Signature_Request__c = reqId,
            Email__c             = name.deleteWhitespace().toLowerCase() + '@example.com',
            Role__c              = role,
            Sign_Order__c        = order,
            Status__c            = status,
            PIN_Attempts__c      = 0
        );
        insert s;
        s.PIN_Hash__c   = hashPin(PIN, s.Id);
        s.PIN_Expiry__c = DateTime.now().addMinutes(10);
        update s;
        return s;
    }

    private static Weave_Signature_Placement__c newPlacement(Id reqId, Id signerId, String type, String role, String label) {
        Weave_Signature_Placement__c p = new Weave_Signature_Placement__c(
            Signature_Request__c = reqId,
            Signer__c            = signerId,
            Type__c              = type,
            Role__c              = role,
            Field_Label__c       = label,
            Page__c              = 1, X_In__c = 1, Y_In__c = 1, W_In__c = 2.5, H_In__c = 0.75
        );
        insert p;
        return p;
    }

    private static WeaveSignatureService.SignerInput input(String name, String role, Integer order) {
        WeaveSignatureService.SignerInput si = new WeaveSignatureService.SignerInput();
        si.name      = name;
        si.email     = name.deleteWhitespace().toLowerCase() + '@example.com';
        si.role      = role;
        si.signOrder = order;
        return si;
    }

    private static void setPage(String token) {
        PageReference page = new PageReference('/apex/WeaveSignaturePage');
        page.getParameters().put('token', token);
        Test.setCurrentPage(page);
    }

    private static String token(Id signerId, String pin, String brandId) {
        return EncodingUtil.base64Encode(Blob.valueOf(signerId + ':' + pin + (brandId != null ? ':' + brandId : '')));
    }

    // ── WeaveSignatureService.createRequest ───────────────────────────────────

                    // ── cancelRequest: only outstanding signers are canceled ──────────────────

    @IsTest
    static void cancelRequest_leavesSignedSignerUntouched() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req;
        Weave_Signer__c signed;
        Weave_Signer__c pending;
        System.runAs(u) {
            req     = newRequest('Sent', 'Parallel');
            signed  = newSigner(req.Id, 'Done Signer', 'Buyer', 'Signed', 1);
            pending = newSigner(req.Id, 'Open Signer', 'Seller', 'Opened', 2);
        }
        System.runAs(u) {
            WeaveSignatureService.cancelRequest(req.Id, 'Changed mind');
        }
        System.runAs(u) {
            System.assertEquals('Signed', [SELECT Status__c FROM Weave_Signer__c WHERE Id = :signed.Id].Status__c);
            Weave_Signer__c p = [SELECT Status__c, Canceled_At__c FROM Weave_Signer__c WHERE Id = :pending.Id];
            System.assertEquals('Canceled', p.Status__c);
            System.assertNotEquals(null, p.Canceled_At__c);
            Weave_Signature_Request__c r = [SELECT Status__c, Canceled_Date__c FROM Weave_Signature_Request__c WHERE Id = :req.Id];
            System.assertEquals('Canceled', r.Status__c);
            System.assertNotEquals(null, r.Canceled_Date__c);
        }
    }

    // ── validateAndOpenPin ────────────────────────────────────────────────────

            @IsTest
    static void validateAndOpenPin_expiredPin_returnsExpired() {
        User u = WeaveTestHelper.getTestUser();
        String result;
        System.runAs(u) {
            Weave_Signature_Request__c req = newRequest('Sent', 'Parallel');
            Weave_Signer__c s = newSigner(req.Id, 'Pin Expired', 'Buyer', 'Sent', 1);
            s.PIN_Expiry__c = DateTime.now().addMinutes(-5);
            update s;
            result = WeaveSignatureService.validateAndOpenPin(s.Id, PIN);
        }
        System.assertEquals('Your PIN has expired. Please request a new link.', result);
    }

    @IsTest
    static void validateAndOpenPin_canceledSigner_returnsCanceled() {
        User u = WeaveTestHelper.getTestUser();
        String result;
        System.runAs(u) {
            Weave_Signature_Request__c req = newRequest('Sent', 'Parallel');
            Weave_Signer__c s = newSigner(req.Id, 'Signer Canceled', 'Buyer', 'Canceled', 1);
            result = WeaveSignatureService.validateAndOpenPin(s.Id, PIN);
        }
        System.assertEquals('This signing invitation has been canceled.', result);
    }

    @IsTest
    static void validateAndOpenPin_expiredRequest_returnsExpired() {
        User u = WeaveTestHelper.getTestUser();
        String result;
        System.runAs(u) {
            Weave_Signature_Request__c req = newRequest('Expired', 'Parallel');
            Weave_Signer__c s = newSigner(req.Id, 'Req Expired', 'Buyer', 'Sent', 1);
            result = WeaveSignatureService.validateAndOpenPin(s.Id, PIN);
        }
        System.assertEquals('This signature request has been expired.', result);
    }

    // ── advanceSequentialSigning ──────────────────────────────────────────────

    @IsTest
    static void advanceSequentialSigning_sendsNextPendingSignerInOrder() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c next;
        Weave_Signer__c later;
        Weave_Signature_Request__c req;
        System.runAs(u) {
            req = newRequest('Sent', 'Sequential');
            newSigner(req.Id, 'Already Signed', 'Buyer', 'Signed', 1);
            later = newSigner(req.Id, 'Third In Line', 'Other', 'Pending', 3);
            next  = newSigner(req.Id, 'Second In Line', 'Seller', 'Pending', 2);
        }
        Test.startTest();
        System.runAs(u) {
            WeaveSignatureService.advanceSequentialSigning(req.Id);
        }
        Test.stopTest();
        System.runAs(u) {
            System.assertEquals('Sent', [SELECT Status__c FROM Weave_Signer__c WHERE Id = :next.Id].Status__c);
            System.assertEquals('Pending', [SELECT Status__c FROM Weave_Signer__c WHERE Id = :later.Id].Status__c);
        }
    }

    // ── finalizeDocument ──────────────────────────────────────────────────────

        @IsTest
    static void finalizeDocument_missingRequest_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req;
        System.runAs(u) {
            req = newRequest('Sent', 'Parallel');
            delete req;
        }
        Boolean threw = false;
        System.runAs(u) {
            try {
                WeaveSignatureService.finalizeDocument(req.Id);
            } catch (AuraHandledException e) {
                threw = true;
            }
        }
        System.assert(threw, 'finalizeDocument should throw when the request does not exist');
    }

    // ── WeaveSignatureController constructor ──────────────────────────────────

                @IsTest
    static void constructor_completedRequest_isTerminal() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c s;
        System.runAs(u) {
            s = newSigner(newRequest('Completed', 'Parallel').Id, 'Ctrl Completed', 'Buyer', 'Sent', 1);
        }
        setPage(token(s.Id, PIN, null));
        WeaveSignatureController ctrl;
        Test.startTest();
        System.runAs(u) {
            ctrl = new WeaveSignatureController();
        }
        Test.stopTest();
        System.assertEquals(true, ctrl.isTerminal);
        System.assertEquals('completed', ctrl.terminalKind);
        System.assertEquals(true, ctrl.isCompletedTerminal);
        System.assert(ctrl.errorMessage.containsIgnoreCase('completed'), ctrl.errorMessage);
    }

    @IsTest
    static void constructor_declinedRequest_isTerminalDeclined() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c s;
        System.runAs(u) {
            s = newSigner(newRequest('Declined', 'Parallel').Id, 'Ctrl Declined', 'Buyer', 'Sent', 1);
        }
        setPage(token(s.Id, PIN, null));
        WeaveSignatureController ctrl;
        Test.startTest();
        System.runAs(u) {
            ctrl = new WeaveSignatureController();
        }
        Test.stopTest();
        System.assertEquals(true, ctrl.isTerminal);
        System.assertEquals('declined', ctrl.terminalKind);
        System.assertEquals(false, ctrl.isCompletedTerminal);
    }

    @IsTest
    static void renderInk_vectorMarker_drawsBlocksNotImage() {
        String html = WeaveSignatureService.renderInk('data:image/png;base64,AAAA\n#VEC:10,4|0:0-1,5-6;2:3-9', 2.5, 0.75);
        System.assert(html.contains('position:absolute'), html);
        System.assert(!html.contains('<img'), 'Vector ink must not use an <img>');
    }

    @IsTest
    static void renderInk_noVector_fallsBackToImage() {
        String html = WeaveSignatureService.renderInk('data:image/png;base64,AAAA', 2.5, 0.75);
        System.assert(html.contains('<img'), html);
    }

    // ── submitSignatures ──────────────────────────────────────────────────────

                @IsTest
    static void submitSignatures_alreadySigned_returnsMessage() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c s;
        System.runAs(u) {
            s = newSigner(newRequest('Sent', 'Parallel').Id, 'Submit Twice', 'Buyer', 'Signed', 1);
        }
        String result;
        System.runAs(u) {
            result = WeaveSignatureController.submitSignatures(s.Id, '{}', '{}');
        }
        System.assertEquals('Already signed.', result);
    }

    @IsTest
    static void submitSignatures_canceledRequest_returnsError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c s;
        System.runAs(u) {
            s = newSigner(newRequest('Canceled', 'Parallel').Id, 'Submit Canceled', 'Buyer', 'Sent', 1);
        }
        String result;
        System.runAs(u) {
            result = WeaveSignatureController.submitSignatures(s.Id, '{}', '{}');
        }
        System.assertEquals('Error: Request has been canceled.', result);
    }

    @IsTest
    static void submitSignatures_invalidJson_returnsError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c s;
        System.runAs(u) {
            s = newSigner(newRequest('Sent', 'Parallel').Id, 'Submit Bad Json', 'Buyer', 'Opened', 1);
        }
        String result;
        System.runAs(u) {
            result = WeaveSignatureController.submitSignatures(s.Id, 'not json', '{}');
        }
        System.assert(result.startsWith('Error:'), 'Got: ' + result);
        System.runAs(u) {
            System.assertNotEquals('Signed', [SELECT Status__c FROM Weave_Signer__c WHERE Id = :s.Id].Status__c);
        }
    }

    @IsTest
    static void submitSignatures_invalidSignerId_returnsError() {
        User u = WeaveTestHelper.getTestUser();
        String result;
        System.runAs(u) {
            result = WeaveSignatureController.submitSignatures('not-an-id', '{}', '{}');
        }
        System.assert(result.startsWith('Error:'), 'Got: ' + result);
    }

    // ── declineRequest ────────────────────────────────────────────────────────

    @IsTest
    static void declineRequest_marksSignerAndRequestDeclined() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req;
        Weave_Signer__c s;
        System.runAs(u) {
            req = newRequest('Sent', 'Parallel');
            s   = newSigner(req.Id, 'Decliner', 'Buyer', 'Opened', 1);
        }
        String result;
        System.runAs(u) {
            result = WeaveSignatureController.declineRequest(s.Id, 'Terms unacceptable');
        }
        System.assertEquals('OK', result);
        System.runAs(u) {
            Weave_Signer__c d = [SELECT Status__c, Decline_Reason__c FROM Weave_Signer__c WHERE Id = :s.Id];
            System.assertEquals('Declined', d.Status__c);
            System.assertEquals('Terms unacceptable', d.Decline_Reason__c);
            System.assertEquals('Declined', [SELECT Status__c FROM Weave_Signature_Request__c WHERE Id = :req.Id].Status__c);
        }
    }

    @IsTest
    static void declineRequest_invalidSignerId_returnsError() {
        User u = WeaveTestHelper.getTestUser();
        String result;
        System.runAs(u) {
            result = WeaveSignatureController.declineRequest('not-an-id', 'x');
        }
        System.assert(result.startsWith('Error:'), 'Got: ' + result);
    }

    // ── createRequest (restored after update-as-user fix) ─────────────────────

    @IsTest
    static void createRequest_parallel_sendsAllSignersAndBuildsPlacements() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req;
        System.runAs(u) {
            Test.startTest();
            req = WeaveSignatureService.createRequest(template().Id, acct().Id, null, 'Parallel', 14,
                new List<WeaveSignatureService.SignerInput>{ input('Buyer One', 'Buyer', 1), input('Seller One', 'Seller', 2) });
            Test.stopTest();
        }
        System.runAs(u) {
            System.assertEquals('Sent', [SELECT Status__c FROM Weave_Signature_Request__c WHERE Id = :req.Id].Status__c);
            for (Weave_Signer__c sg : [SELECT Status__c, PIN_Hash__c, PIN_Expiry__c, Sent_At__c FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id]) {
                System.assertEquals('Sent', sg.Status__c);
                System.assertNotEquals(null, sg.PIN_Hash__c);
                System.assertNotEquals(null, sg.PIN_Expiry__c);
                System.assertNotEquals(null, sg.Sent_At__c);
            }
            Set<String> types = new Set<String>();
            for (Weave_Signature_Placement__c p : [SELECT Type__c FROM Weave_Signature_Placement__c WHERE Signature_Request__c = :req.Id]) types.add(p.Type__c);
            System.assert(types.contains('Full'), 'Types: ' + types);
            System.assert(types.contains('DatePick'), 'Types: ' + types);
        }
    }

    @IsTest
    static void createRequest_sequential_sendsOnlyFirstSigner() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req;
        System.runAs(u) {
            Test.startTest();
            req = WeaveSignatureService.createRequest(template().Id, acct().Id, null, 'Sequential', null,
                new List<WeaveSignatureService.SignerInput>{ input('Second Signer', 'Seller', 2), input('First Signer', 'Buyer', 1) });
            Test.stopTest();
        }
        System.runAs(u) {
            System.assertEquals('Sent',    [SELECT Status__c FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id AND Name = 'First Signer'].Status__c);
            System.assertEquals('Pending', [SELECT Status__c FROM Weave_Signer__c WHERE Signature_Request__c = :req.Id AND Name = 'Second Signer'].Status__c);
        }
    }

    @IsTest
    static void createRequest_missingInputs_throw() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            List<WeaveSignatureService.SignerInput> one = new List<WeaveSignatureService.SignerInput>{ input('A B', 'Buyer', 1) };
            Boolean t1 = false, t2 = false, t3 = false;
            try { WeaveSignatureService.createRequest(null, acct().Id, null, null, null, one); } catch (AuraHandledException e) { t1 = true; }
            try { WeaveSignatureService.createRequest(template().Id, null, null, null, null, one); } catch (AuraHandledException e) { t2 = true; }
            try { WeaveSignatureService.createRequest(template().Id, acct().Id, null, null, null, null); } catch (AuraHandledException e) { t3 = true; }
            System.assert(t1 && t2 && t3, 'All three validations should throw');
        }
    }

    // ── validateAndOpenPin success / failure ──────────────────────────────────

    @IsTest
    static void validateAndOpenPin_correctPin_opensSigner() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c s;
        String result;
        System.runAs(u) {
            Weave_Signature_Request__c req = newRequest('Sent', 'Parallel');
            s = newSigner(req.Id, 'Pin Ok', 'Buyer', 'Sent', 1);
            result = WeaveSignatureService.validateAndOpenPin(s.Id, PIN);
        }
        System.assertEquals('OK', result);
        System.runAs(u) {
            Weave_Signer__c r = [SELECT Status__c, Opened_At__c, PIN_Attempts__c FROM Weave_Signer__c WHERE Id = :s.Id];
            System.assertEquals('Opened', r.Status__c);
            System.assertNotEquals(null, r.Opened_At__c);
            System.assertEquals(0, r.PIN_Attempts__c);
        }
    }

    @IsTest
    static void validateAndOpenPin_wrongPin_incrementsAttempts() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c s;
        String result;
        System.runAs(u) {
            Weave_Signature_Request__c req = newRequest('Sent', 'Parallel');
            s = newSigner(req.Id, 'Pin Bad', 'Buyer', 'Sent', 1);
            result = WeaveSignatureService.validateAndOpenPin(s.Id, '000000');
        }
        System.assertEquals('Incorrect PIN. 2 attempt(s) remaining.', result);
        System.runAs(u) {
            System.assertEquals(1, [SELECT PIN_Attempts__c FROM Weave_Signer__c WHERE Id = :s.Id].PIN_Attempts__c);
        }
    }

    @IsTest
    static void validateAndOpenPin_tooManyAttempts_locksOut() {
        User u = WeaveTestHelper.getTestUser();
        String result;
        System.runAs(u) {
            Weave_Signature_Request__c req = newRequest('Sent', 'Parallel');
            Weave_Signer__c s = newSigner(req.Id, 'Pin Locked', 'Buyer', 'Sent', 1);
            s.PIN_Attempts__c = 3;
            update s;
            result = WeaveSignatureService.validateAndOpenPin(s.Id, PIN);
        }
        System.assertEquals('Maximum PIN attempts exceeded. Contact the sender.', result);
    }

    @IsTest
    static void controller_validToken_verifiesPinAndLoadsPlacements() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signer__c s;
        System.runAs(u) {
            Weave_Signature_Request__c req = newRequest('Sent', 'Parallel');
            s = newSigner(req.Id, 'Ctrl Signer', 'Buyer', 'Sent', 1);
            newPlacement(req.Id, s.Id, 'Full', 'Buyer', null);
            newPlacement(req.Id, s.Id, 'Field', 'Buyer', 'Favorite Color');
        }
        WeaveSignatureController ctrl;
        System.runAs(u) {
            setPage(token(s.Id, PIN, null));
            ctrl = new WeaveSignatureController();
            ctrl.onLoad();
        }
        System.assertEquals(true, ctrl.isPinVerified, 'Error: ' + ctrl.errorMessage);
        System.assertEquals('Ctrl Signer', ctrl.signerName);
        System.assertNotEquals('[]', ctrl.placementsJson);
    }

    // ── submitSignatures + finalizeDocument ───────────────────────────────────

    @IsTest
    static void submitSignatures_collectsValuesAndFinalizesWhenLastSigner() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req;
        Weave_Signer__c s;
        System.runAs(u) {
            req = newRequest('Sent', 'Parallel');
            s   = newSigner(req.Id, 'Only Signer', 'Buyer', 'Opened', 1);
            newPlacement(req.Id, s.Id, 'Full',     'Buyer', null);
            newPlacement(req.Id, s.Id, 'Initials', 'Buyer', null);
            newPlacement(req.Id, s.Id, 'Date',     'Buyer', null);
            newPlacement(req.Id, s.Id, 'DatePick', 'Buyer', null);
            newPlacement(req.Id, s.Id, 'Field',    'Buyer', 'Favorite Color');
        }
        String result;
        System.runAs(u) {
            Test.startTest();
            result = WeaveSignatureController.submitSignatures(
                String.valueOf(s.Id),
                '{"buyer:full":"data:image/png;base64,AAA","buyer:initials":"data:image/png;base64,BBB","buyer:datepick":"2026-12-25"}',
                '{"favorite color":"Blue"}');
            Test.stopTest();
        }
        System.assertEquals('OK', result);
        System.runAs(u) {
            System.assertEquals('Signed', [SELECT Status__c FROM Weave_Signer__c WHERE Id = :s.Id].Status__c);
            Map<String, String> vals = new Map<String, String>();
            for (Weave_Signature_Placement__c p : [SELECT Type__c, Collected_Value__c FROM Weave_Signature_Placement__c WHERE Signature_Request__c = :req.Id]) {
                vals.put(p.Type__c, p.Collected_Value__c);
            }
            System.assertEquals('data:image/png;base64,AAA', vals.get('Full'));
            System.assertEquals('2026-12-25', vals.get('DatePick'));
            System.assertEquals('Blue', vals.get('Field'));
            System.assertNotEquals(null, vals.get('Date'));
            Weave_Signature_Request__c r = [SELECT Status__c, Completed_Date__c, Final_Content_Version_Id__c FROM Weave_Signature_Request__c WHERE Id = :req.Id];
            System.assertEquals('Completed', r.Status__c);
            System.assertNotEquals(null, r.Completed_Date__c);
            System.assertNotEquals(null, r.Final_Content_Version_Id__c);
        }
    }

    @IsTest
    static void submitSignatures_sequential_advancesToNextSigner() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req;
        Weave_Signer__c first;
        Weave_Signer__c second;
        System.runAs(u) {
            req    = newRequest('Sent', 'Sequential');
            first  = newSigner(req.Id, 'Seq First', 'Buyer', 'Opened', 1);
            second = newSigner(req.Id, 'Seq Second', 'Seller', 'Pending', 2);
        }
        String result;
        System.runAs(u) {
            Test.startTest();
            result = WeaveSignatureController.submitSignatures(String.valueOf(first.Id), '{}', '{}');
            Test.stopTest();
        }
        System.assertEquals('OK', result);
        System.runAs(u) {
            System.assertEquals('Sent', [SELECT Status__c FROM Weave_Signer__c WHERE Id = :second.Id].Status__c);
            System.assertEquals('Sent', [SELECT Status__c FROM Weave_Signature_Request__c WHERE Id = :req.Id].Status__c);
        }
    }

    @IsTest
    static void finalizeDocument_withCollectedValues_completesRequest() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Signature_Request__c req;
        System.runAs(u) {
            req = newRequest('Sent', 'Parallel');
            Weave_Signer__c s = newSigner(req.Id, 'Final Signer', 'Buyer', 'Signed', 1);
            s.Signed_At__c = DateTime.now();
            update s;
            Weave_Signature_Placement__c p1 = newPlacement(req.Id, s.Id, 'Full', 'Buyer', null);
            p1.Collected_Value__c = 'data:image/png;base64,AAA';
            Weave_Signature_Placement__c p2 = newPlacement(req.Id, s.Id, 'Field', 'Buyer', 'Favorite Color');
            p2.Collected_Value__c = 'Green <b>';
            update new List<Weave_Signature_Placement__c>{ p1, p2 };
        }
        System.runAs(u) {
            Test.startTest();
            WeaveSignatureService.finalizeDocument(req.Id);
            Test.stopTest();
        }
        System.runAs(u) {
            Weave_Signature_Request__c r = [SELECT Status__c, Final_Content_Version_Id__c FROM Weave_Signature_Request__c WHERE Id = :req.Id];
            System.assertEquals('Completed', r.Status__c);
            System.assertNotEquals(null, r.Final_Content_Version_Id__c);
        }
    }
}
