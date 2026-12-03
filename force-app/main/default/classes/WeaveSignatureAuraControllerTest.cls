@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveSignatureAuraControllerTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name                     = 'Sig Aura Template',
                Status__c                = 'Active',
                Parent_Object_API_Name__c = 'Account',
                Subject_Template__c      = 'Subject',
                Signer_Roles__c          = 'Signer,Approver'
            );
            insert t;
        }
    }

    // ── getSignatureRequests — blank ids ──────────────────────────────────────

    @IsTest
    static void getSignatureRequests_blankIds_returnsEmptyList() {
        User u = WeaveTestHelper.getTestUser();
        List<Weave_Signature_Request__c> result;
        System.runAs(u) {
            result = WeaveSignatureAuraController.getSignatureRequests(null, null);
        }
        System.assertNotEquals(null, result);
        System.assertEquals(0, result.size());
    }

    @IsTest
    static void getSignatureRequests_bySourceRecord_returnsList() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc;
        Weave_Signature_Request__c req;
        System.runAs(u) {
            acc = new Account(Name = 'Sig Account');
            insert acc;
            req = new Weave_Signature_Request__c(
                Status__c            = 'Draft',
                Source_Record_Id__c  = String.valueOf(acc.Id),
                Template_Id__c       = t.Id,
                Signing_Mode__c      = 'Parallel',
                Expiry_Date__c       = DateTime.now().addDays(30)
            );
            insert req;
        }
        List<Weave_Signature_Request__c> result;
        System.runAs(u) {
            result = WeaveSignatureAuraController.getSignatureRequests(String.valueOf(acc.Id), null);
        }
        System.assertEquals(1, result.size());
    }

    @IsTest
    static void getSignatureRequests_byRequestId_returnsList() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Weave_Signature_Request__c req;
        System.runAs(u) {
            Account acc = new Account(Name = 'Sig Account 2');
            insert acc;
            req = new Weave_Signature_Request__c(
                Status__c            = 'Draft',
                Source_Record_Id__c  = String.valueOf(acc.Id),
                Template_Id__c       = t.Id,
                Signing_Mode__c      = 'Parallel',
                Expiry_Date__c       = DateTime.now().addDays(30)
            );
            insert req;
        }
        List<Weave_Signature_Request__c> result;
        System.runAs(u) {
            result = WeaveSignatureAuraController.getSignatureRequests(null, String.valueOf(req.Id));
        }
        System.assertEquals(1, result.size());
    }

    // ── getSignatureRequestRows ───────────────────────────────────────────────

    @IsTest
    static void getSignatureRequestRows_blankId_returnsEmpty() {
        User u = WeaveTestHelper.getTestUser();
        List<Map<String,Object>> rows;
        System.runAs(u) {
            rows = WeaveSignatureAuraController.getSignatureRequestRows(null);
        }
        System.assertEquals(0, rows.size());
    }

    @IsTest
    static void getSignatureRequestRows_returnsTemplateAndCancelFlag() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id, Name FROM Weave_Template_Config__c LIMIT 1];
        Account acc;
        System.runAs(u) {
            acc = new Account(Name = 'Sig Rows Account');
            insert acc;
            insert new List<Weave_Signature_Request__c>{
                new Weave_Signature_Request__c(
                    Status__c = 'Sent', Source_Record_Id__c = String.valueOf(acc.Id),
                    Template_Id__c = t.Id, Signing_Mode__c = 'Parallel',
                    Expiry_Date__c = DateTime.now().addDays(30)
                ),
                new Weave_Signature_Request__c(
                    Status__c = 'Canceled', Source_Record_Id__c = String.valueOf(acc.Id),
                    Template_Id__c = t.Id, Signing_Mode__c = 'Parallel',
                    Canceled_Date__c = DateTime.now(), Cancel_Reason__c = 'Wrong doc'
                )
            };
        }
        List<Map<String,Object>> rows;
        System.runAs(u) {
            rows = WeaveSignatureAuraController.getSignatureRequestRows(String.valueOf(acc.Id));
        }
        System.assertEquals(2, rows.size());
        Integer cancelable = 0;
        for (Map<String,Object> r : rows) {
            System.assertEquals(t.Name, r.get('templateName'));
            if ((Boolean) r.get('canCancel')) cancelable++;
            if (r.get('status') == 'Canceled') System.assertEquals('Wrong doc', r.get('cancelReason'));
        }
        System.assertEquals(1, cancelable);
    }

    // ── getTemplateSignerRoles ────────────────────────────────────────────────

    @IsTest
    static void getTemplateSignerRoles_nullId_returnsNull() {
        User u = WeaveTestHelper.getTestUser();
        String result;
        System.runAs(u) {
            result = WeaveSignatureAuraController.getTemplateSignerRoles(null);
        }
        System.assertEquals(null, result);
    }

    @IsTest
    static void getTemplateSignerRoles_validId_returnsRoles() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        String result;
        System.runAs(u) {
            result = WeaveSignatureAuraController.getTemplateSignerRoles(String.valueOf(t.Id));
        }
        System.assertEquals('Signer,Approver', result);
    }

    // ── getSignerFormFields ───────────────────────────────────────────────────

    @IsTest
    static void getSignerFormFields_noFields_returnsEmptyList() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        List<Map<String,Object>> result;
        System.runAs(u) {
            result = WeaveSignatureAuraController.getSignerFormFields(String.valueOf(t.Id));
        }
        System.assertNotEquals(null, result);
        System.assertEquals(0, result.size());
    }

    @IsTest
    static void getSignerFormFields_withField_returnsMergeTag() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        System.runAs(u) {
            Weave_Signature_Form_Field__c f = new Weave_Signature_Form_Field__c(
                Weave_Template_Config__c = t.Id,
                Tag_Label__c            = 'FullName',
                Signer_Role__c          = 'Signer',
                Field_Type__c           = 'Text',
                Required__c             = true,
                Write_Back__c           = false,
                On_Certificate__c       = false,
                Display_Order__c        = 1
            );
            insert f;
        }
        List<Map<String,Object>> result;
        System.runAs(u) {
            result = WeaveSignatureAuraController.getSignerFormFields(String.valueOf(t.Id));
        }
        System.assertEquals(1, result.size());
        System.assertEquals('{{@Signer:Field:FullName}}', result[0].get('mergeTag'));
    }

    // ── upsertSignerFormField ─────────────────────────────────────────────────

    @IsTest
    static void upsertSignerFormField_newField_createsRecord() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        System.runAs(u) {
            String payload = JSON.serialize(new Map<String, Object>{
                'templateId'       => String.valueOf(t.Id),
                'tagLabel'         => 'Company',
                'signerRole'       => 'Signer',
                'fieldType'        => 'Text',
                'required'         => false,
                'writeBack'        => false,
                'onCertificate'    => false,
                'displayOrder'     => 1
            });
            WeaveSignatureAuraController.upsertSignerFormField(payload);
        }
        System.runAs(u) {
            List<Weave_Signature_Form_Field__c> fields = [
                SELECT Tag_Label__c FROM Weave_Signature_Form_Field__c
                WHERE Weave_Template_Config__c = :t.Id WITH USER_MODE
            ];
            System.assertEquals(1, fields.size());
            System.assertEquals('Company', fields[0].Tag_Label__c);
        }
    }

    @IsTest
    static void upsertSignerFormField_invalidJson_throwsAuraHandledException() {
        try {
            WeaveSignatureAuraController.upsertSignerFormField('not-json');
            System.assert(false, 'Should throw');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    // ── deleteSignerFormField ─────────────────────────────────────────────────

    @IsTest
    static void deleteSignerFormField_validId_deletesRecord() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Weave_Signature_Form_Field__c f;
        System.runAs(u) {
            f = new Weave_Signature_Form_Field__c(
                Weave_Template_Config__c = t.Id,
                Tag_Label__c            = 'DeleteMe',
                Signer_Role__c          = 'Signer',
                Field_Type__c           = 'Text'
            );
            insert f;
        }
        System.runAs(u) {
            WeaveSignatureAuraController.deleteSignerFormField(String.valueOf(f.Id));
        }
        System.runAs(u) {
            List<Weave_Signature_Form_Field__c> remaining = [
                SELECT Id FROM Weave_Signature_Form_Field__c WHERE Id = :f.Id WITH USER_MODE
            ];
            System.assertEquals(0, remaining.size());
        }
    }

    // ── cancelSignatureRequest ────────────────────────────────────────────────

    @IsTest
    static void cancelSignatureRequest_notFound_throwsAuraHandledException() {
        User u = WeaveTestHelper.getTestUser();
        // Create and delete a request to get a stale ID
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Weave_Signature_Request__c req;
        System.runAs(u) {
            Account acc = new Account(Name = 'CancelAccount');
            insert acc;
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
                WeaveSignatureAuraController.cancelSignatureRequest(String.valueOf(req.Id), 'Test reason');
            }
            System.assert(false, 'Should throw');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void cancelSignatureRequest_validRequest_cancels() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Weave_Signature_Request__c req;
        System.runAs(u) {
            Account acc = new Account(Name = 'CancelAccount2');
            insert acc;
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
            WeaveSignatureAuraController.cancelSignatureRequest(String.valueOf(req.Id), 'Test cancel');
        }
        System.runAs(u) {
            Weave_Signature_Request__c updated = [
                SELECT Status__c, Cancel_Reason__c FROM Weave_Signature_Request__c WHERE Id = :req.Id WITH USER_MODE
            ];
            System.assertEquals('Canceled', updated.Status__c);
            System.assertEquals('Test cancel', updated.Cancel_Reason__c);
        }
    }

    // ── createSignatureRequest — exception paths ───────────────────────────────

    @IsTest
    static void createSignatureRequest_nullTemplateId_throwsAuraHandledException() {
        User u = WeaveTestHelper.getTestUser();
        try {
            System.runAs(u) {
                WeaveSignatureAuraController.createSignatureRequest(
                    null, null, null, 'Parallel', 30, '[]'
                );
            }
            System.assert(false, 'Should throw for null templateId');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void createSignatureRequest_emptySigners_throwsAuraHandledException() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc;
        System.runAs(u) {
            acc = new Account(Name = 'CreateSigAccount');
            insert acc;
        }
        try {
            System.runAs(u) {
                WeaveSignatureAuraController.createSignatureRequest(
                    String.valueOf(t.Id),
                    String.valueOf(acc.Id),
                    null,
                    'Parallel',
                    30,
                    '[]'
                );
            }
            System.assert(false, 'Should throw for empty signers');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }
}
