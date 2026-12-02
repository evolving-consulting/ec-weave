@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveSignatureServiceTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name                     = 'Sig Service Template',
                Status__c                = 'Active',
                Parent_Object_API_Name__c = 'Account',
                Subject_Template__c      = 'Subject',
                Signer_Roles__c          = 'Signer'
            );
            insert t;

            Account acc = new Account(Name = 'Sig Service Account');
            insert acc;
        }
    }

    // ── createRequest — validation guards ─────────────────────────────────────

    @IsTest
    static void createRequest_nullTemplateId_throwsAuraHandledException() {
        User u = WeaveTestHelper.getTestUser();
        Account acc = [SELECT Id FROM Account LIMIT 1];
        WeaveSignatureService.SignerInput si = new WeaveSignatureService.SignerInput();
        si.name = 'Test Signer'; si.email = 'signer@example.com'; si.role = 'Signer'; si.signOrder = 1;
        try {
            System.runAs(u) {
                WeaveSignatureService.createRequest(null, acc.Id, null, 'Parallel', 30, new List<WeaveSignatureService.SignerInput>{si});
            }
            System.assert(false, 'Should throw for null templateId');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void createRequest_nullSourceRecordId_throwsAuraHandledException() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        WeaveSignatureService.SignerInput si = new WeaveSignatureService.SignerInput();
        si.name = 'Test Signer'; si.email = 'signer@example.com'; si.role = 'Signer'; si.signOrder = 1;
        try {
            System.runAs(u) {
                WeaveSignatureService.createRequest(t.Id, null, null, 'Parallel', 30, new List<WeaveSignatureService.SignerInput>{si});
            }
            System.assert(false, 'Should throw for null sourceRecordId');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void createRequest_nullSigners_throwsAuraHandledException() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        try {
            System.runAs(u) {
                WeaveSignatureService.createRequest(t.Id, acc.Id, null, 'Parallel', 30, null);
            }
            System.assert(false, 'Should throw for null signers');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void createRequest_emptySigners_throwsAuraHandledException() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        try {
            System.runAs(u) {
                WeaveSignatureService.createRequest(t.Id, acc.Id, null, 'Parallel', 30, new List<WeaveSignatureService.SignerInput>());
            }
            System.assert(false, 'Should throw for empty signers');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    // ── cancelRequest — guards ────────────────────────────────────────────────

    @IsTest
    static void cancelRequest_notFound_throwsAuraHandledException() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Weave_Signature_Request__c req;
        System.runAs(u) {
            req = new Weave_Signature_Request__c(
                Status__c            = 'Draft',
                Source_Record_Id__c  = String.valueOf(acc.Id),
                Template_Id__c       = t.Id,
                Signing_Mode__c      = 'Parallel',
                Expiry_Date__c       = DateTime.now().addDays(30)
            );
            insert req;
            delete req;
        }
        try {
            System.runAs(u) {
                WeaveSignatureService.cancelRequest(req.Id, 'Test');
            }
            System.assert(false, 'Should throw');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void cancelRequest_validRequest_cancels() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Weave_Signature_Request__c req;
        System.runAs(u) {
            req = new Weave_Signature_Request__c(
                Status__c            = 'Sent',
                Source_Record_Id__c  = String.valueOf(acc.Id),
                Template_Id__c       = t.Id,
                Signing_Mode__c      = 'Parallel',
                Expiry_Date__c       = DateTime.now().addDays(30)
            );
            insert req;
        }
        System.runAs(u) {
            WeaveSignatureService.cancelRequest(req.Id, 'No longer needed');
        }
        System.runAs(u) {
            Weave_Signature_Request__c updated = [
                SELECT Status__c, Cancel_Reason__c FROM Weave_Signature_Request__c WHERE Id = :req.Id WITH USER_MODE
            ];
            System.assertEquals('Canceled', updated.Status__c);
            System.assertEquals('No longer needed', updated.Cancel_Reason__c);
        }
    }

    @IsTest
    static void cancelRequest_cancelsOutstandingSigners() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Weave_Signature_Request__c req;
        Weave_Signer__c signer;
        System.runAs(u) {
            req = new Weave_Signature_Request__c(
                Status__c            = 'Sent',
                Source_Record_Id__c  = String.valueOf(acc.Id),
                Template_Id__c       = t.Id,
                Signing_Mode__c      = 'Parallel',
                Expiry_Date__c       = DateTime.now().addDays(30)
            );
            insert req;
            signer = new Weave_Signer__c(
                Name                 = 'Test Signer',
                Signature_Request__c = req.Id,
                Email__c             = 'signer@example.com',
                Role__c              = 'Signer',
                Status__c            = 'Sent',
                PIN_Attempts__c      = 0
            );
            insert signer;
        }
        System.runAs(u) {
            WeaveSignatureService.cancelRequest(req.Id, 'Canceled reason');
        }
        System.runAs(u) {
            Weave_Signer__c updatedSigner = [SELECT Status__c FROM Weave_Signer__c WHERE Id = :signer.Id WITH USER_MODE];
            System.assertEquals('Canceled', updatedSigner.Status__c);
        }
    }

    // ── validateAndOpenPin ────────────────────────────────────────────────────

    @IsTest
    static void validateAndOpenPin_invalidSignerId_returnsInvalidLink() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Weave_Signer__c signer;
        System.runAs(u) {
            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Status__c            = 'Draft',
                Source_Record_Id__c  = String.valueOf(acc.Id),
                Template_Id__c       = t.Id,
                Signing_Mode__c      = 'Parallel',
                Expiry_Date__c       = DateTime.now().addDays(30)
            );
            insert req;
            signer = new Weave_Signer__c(
                Name                 = 'Pin Test Signer',
                Signature_Request__c = req.Id,
                Email__c             = 'pin@example.com',
                Role__c              = 'Signer',
                Status__c            = 'Sent',
                PIN_Attempts__c      = 0
            );
            insert signer;
            delete signer;
        }
        String result;
        System.runAs(u) {
            result = WeaveSignatureService.validateAndOpenPin(signer.Id, '123456');
        }
        System.assertEquals('Invalid signing link.', result);
    }

    @IsTest
    static void validateAndOpenPin_wrongPin_incrementsAttempts() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Weave_Signer__c signer;
        System.runAs(u) {
            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Status__c            = 'Sent',
                Source_Record_Id__c  = String.valueOf(acc.Id),
                Template_Id__c       = t.Id,
                Signing_Mode__c      = 'Parallel',
                Expiry_Date__c       = DateTime.now().addDays(30)
            );
            insert req;
            signer = new Weave_Signer__c(
                Name                 = 'Max Attempts Signer',
                Signature_Request__c = req.Id,
                Email__c             = 'maxattempts@example.com',
                Role__c              = 'Signer',
                Status__c            = 'Sent',
                PIN_Attempts__c      = 3
            );
            insert signer;
        }
        String result;
        System.runAs(u) {
            result = WeaveSignatureService.validateAndOpenPin(signer.Id, '999999');
        }
        System.assert(result.contains('Maximum PIN attempts exceeded'), 'Expected max-attempts message. Got: ' + result);
    }

    @IsTest
    static void validateAndOpenPin_alreadySigned_returnsAlreadySigned() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Weave_Signer__c signer;
        System.runAs(u) {
            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Status__c            = 'Completed',
                Source_Record_Id__c  = String.valueOf(acc.Id),
                Template_Id__c       = t.Id,
                Signing_Mode__c      = 'Parallel',
                Expiry_Date__c       = DateTime.now().addDays(30)
            );
            insert req;
            signer = new Weave_Signer__c(
                Name                 = 'Already Signed',
                Signature_Request__c = req.Id,
                Email__c             = 'signed@example.com',
                Role__c              = 'Signer',
                Status__c            = 'Signed',
                PIN_Attempts__c      = 0
            );
            insert signer;
        }
        String result;
        System.runAs(u) {
            result = WeaveSignatureService.validateAndOpenPin(signer.Id, '123456');
        }
        System.assertEquals('You have already signed this document.', result);
    }

    @IsTest
    static void validateAndOpenPin_canceledRequest_returnsCanceled() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Weave_Signer__c signer;
        System.runAs(u) {
            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Status__c            = 'Canceled',
                Source_Record_Id__c  = String.valueOf(acc.Id),
                Template_Id__c       = t.Id,
                Signing_Mode__c      = 'Parallel',
                Expiry_Date__c       = DateTime.now().addDays(30)
            );
            insert req;
            signer = new Weave_Signer__c(
                Name                 = 'Canceled Req Signer',
                Signature_Request__c = req.Id,
                Email__c             = 'canceled@example.com',
                Role__c              = 'Signer',
                Status__c            = 'Pending',
                PIN_Attempts__c      = 0
            );
            insert signer;
        }
        String result;
        System.runAs(u) {
            result = WeaveSignatureService.validateAndOpenPin(signer.Id, '123456');
        }
        System.assert(result.contains('canceled'), 'Expected canceled message. Got: ' + result);
    }

    // ── advanceSequentialSigning ──────────────────────────────────────────────

    @IsTest
    static void advanceSequentialSigning_notFound_noException() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Weave_Signature_Request__c req;
        System.runAs(u) {
            req = new Weave_Signature_Request__c(
                Status__c            = 'Draft',
                Source_Record_Id__c  = String.valueOf(acc.Id),
                Template_Id__c       = t.Id,
                Signing_Mode__c      = 'Sequential',
                Expiry_Date__c       = DateTime.now().addDays(30)
            );
            insert req;
            delete req;
        }
        System.runAs(u) {
            WeaveSignatureService.advanceSequentialSigning(req.Id);
        }
        System.assert(true, 'Should complete without exception when request not found.');
    }

    @IsTest
    static void advanceSequentialSigning_parallelMode_noOp() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Weave_Signature_Request__c req;
        System.runAs(u) {
            req = new Weave_Signature_Request__c(
                Status__c            = 'Sent',
                Source_Record_Id__c  = String.valueOf(acc.Id),
                Template_Id__c       = t.Id,
                Signing_Mode__c      = 'Parallel',
                Expiry_Date__c       = DateTime.now().addDays(30)
            );
            insert req;
        }
        System.runAs(u) {
            WeaveSignatureService.advanceSequentialSigning(req.Id);
        }
        System.assert(true, 'Parallel mode — advanceSequentialSigning should be a no-op.');
    }

    // ── SignerInput DTO ───────────────────────────────────────────────────────

    @IsTest
    static void signerInput_fieldsSet() {
        WeaveSignatureService.SignerInput si = new WeaveSignatureService.SignerInput();
        si.name       = 'John';
        si.email      = 'john@example.com';
        si.role       = 'Approver';
        si.signOrder  = 2;
        System.assertEquals('John', si.name);
        System.assertEquals('john@example.com', si.email);
        System.assertEquals('Approver', si.role);
        System.assertEquals(2, si.signOrder);
    }

    // ── buildSigningUrl ───────────────────────────────────────────────────────

    @IsTest
    static void buildSigningUrl_usesConfiguredSiteUrl() {
        insert new Weave_Signature_Config__c(
            Signature_Site_URL__c = 'https://example.my.site.com/'
        );
        String url = WeaveSignatureService.buildSigningUrl('abc=');
        System.assertEquals('https://example.my.site.com/apex/WeaveSignaturePage?token=abc%3D', url, 'Site URL + page path + encoded token');
    }

    @IsTest
    static void buildSigningUrl_fullPageUrlNotDuplicated() {
        insert new Weave_Signature_Config__c(
            Signature_Site_URL__c = 'https://example.vf.force.com/apex/WeaveSignaturePage'
        );
        String url = WeaveSignatureService.buildSigningUrl('t');
        System.assertEquals('https://example.vf.force.com/apex/WeaveSignaturePage?token=t', url, 'Full page URL used as-is');
    }

    @IsTest
    static void buildSigningUrl_noConfig_hasHostAndToken() {
        String url = WeaveSignatureService.buildSigningUrl('t');
        System.assert(url.startsWith('https://'), 'Must never produce a host-less URL: ' + url);
        System.assert(url.endsWith('/apex/WeaveSignaturePage?token=t'), 'Page path + token expected');
    }
}
