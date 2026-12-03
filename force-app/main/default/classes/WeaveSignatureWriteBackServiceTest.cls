@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveSignatureWriteBackServiceTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name                     = 'WriteBack Template',
                Status__c                = 'Active',
                Parent_Object_API_Name__c = 'Account',
                Subject_Template__c      = 'Subject'
            );
            insert t;
        }
    }

    // ── writeBack — null guards ───────────────────────────────────────────────

    @IsTest
    static void writeBack_nullSourceRecord_returnsEmptyString() {
        String result = WeaveSignatureWriteBackService.writeBack(
            null,
            new List<Weave_Signature_Placement__c>(),
            [SELECT Id FROM Weave_Template_Config__c LIMIT 1].Id
        );
        System.assertEquals('', result);
    }

    @IsTest
    static void writeBack_nullTemplateId_returnsEmptyString() {
        User u = WeaveTestHelper.getTestUser();
        Account acc;
        System.runAs(u) {
            acc = new Account(Name = 'WriteBack Account');
            insert acc;
        }
        String result = WeaveSignatureWriteBackService.writeBack(
            acc.Id,
            new List<Weave_Signature_Placement__c>(),
            null
        );
        System.assertEquals('', result);
    }

    @IsTest
    static void writeBack_noConfigs_returnsEmptyString() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc;
        System.runAs(u) {
            acc = new Account(Name = 'WriteBack Account 2');
            insert acc;
        }
        // No Weave_Signature_Form_Field__c records with Write_Back__c = true
        String result;
        System.runAs(u) {
            result = WeaveSignatureWriteBackService.writeBack(
                acc.Id,
                new List<Weave_Signature_Placement__c>(),
                t.Id
            );
        }
        System.assertEquals('', result);
    }

    @IsTest
    static void writeBack_withWriteBackField_updatesRecord() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc;
        System.runAs(u) {
            acc = new Account(Name = 'WriteBack Account 3');
            insert acc;

            Weave_Signature_Form_Field__c f = new Weave_Signature_Form_Field__c(
                Weave_Template_Config__c    = t.Id,
                Tag_Label__c               = 'Company',
                Target_Field_Api_Name__c   = 'Description',
                Field_Type__c              = 'Text',
                Write_Back__c              = true
            );
            insert f;
        }

        Weave_Signature_Placement__c pl = new Weave_Signature_Placement__c(
            Type__c             = 'Field',
            Field_Label__c      = 'Company',
            Collected_Value__c  = 'Acme Corp',
            Role__c             = 'Signer'
        );

        String result;
        System.runAs(u) {
            result = WeaveSignatureWriteBackService.writeBack(
                acc.Id,
                new List<Weave_Signature_Placement__c>{ pl },
                t.Id
            );
        }
        System.assertEquals('', result, 'No errors expected. Got: ' + result);
        System.runAs(u) {
            Account updated = [SELECT Description FROM Account WHERE Id = :acc.Id WITH USER_MODE];
            System.assertEquals('Acme Corp', updated.Description);
        }
    }

    // The finalizer runs as the Site guest user, who has no edit FLS on the source record.
    // Write-back must still succeed for an admin-configured field.
    @IsTest
    static void writeBack_runningUserWithoutEditAccess_stillUpdatesRecord() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc;
        System.runAs(u) {
            acc = new Account(Name = 'WriteBack NoFls Account');
            insert acc;
            insert new Weave_Signature_Form_Field__c(
                Weave_Template_Config__c  = t.Id,
                Tag_Label__c              = 'Proposal Notes',
                Target_Field_Api_Name__c  = 'Description',
                Field_Type__c             = 'Text',
                Write_Back__c             = true
            );
        }

        Profile ro = [SELECT Id FROM Profile WHERE Name = 'Read Only' LIMIT 1];
        User restricted = new User(
            Alias = 'wbro', Email = 'wbro@weave.test', EmailEncodingKey = 'UTF-8',
            LastName = 'ReadOnly', LanguageLocaleKey = 'en_US', LocaleSidKey = 'en_US',
            ProfileId = ro.Id, TimeZoneSidKey = 'America/Chicago',
            UserName = 'wbro' + System.currentTimeMillis() + '@weave.test'
        );
        insert restricted;

        Weave_Signature_Placement__c pl = new Weave_Signature_Placement__c(
            Type__c = 'Field', Field_Label__c = 'Proposal Notes',
            Collected_Value__c = 'These are some notes', Role__c = 'Client'
        );

        String result;
        System.runAs(restricted) {
            result = WeaveSignatureWriteBackService.writeBack(acc.Id, new List<Weave_Signature_Placement__c>{ pl }, t.Id);
        }
        System.assertEquals('', result, 'No errors expected. Got: ' + result);
        System.assertEquals('These are some notes',
            [SELECT Description FROM Account WHERE Id = :acc.Id].Description);
    }

    // A field that can't be written must surface an error, not fail silently.
    @IsTest
    static void writeBack_unwritableField_returnsError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc;
        System.runAs(u) {
            acc = new Account(Name = 'WriteBack Bad Field Account');
            insert acc;
            insert new Weave_Signature_Form_Field__c(
                Weave_Template_Config__c  = t.Id,
                Tag_Label__c              = 'Bogus',
                Target_Field_Api_Name__c  = 'Not_A_Real_Field__c',
                Field_Type__c             = 'Text',
                Write_Back__c             = true
            );
        }
        Weave_Signature_Placement__c pl = new Weave_Signature_Placement__c(
            Type__c = 'Field', Field_Label__c = 'Bogus', Collected_Value__c = 'x', Role__c = 'Client'
        );
        String result = WeaveSignatureWriteBackService.writeBack(acc.Id, new List<Weave_Signature_Placement__c>{ pl }, t.Id);
        System.assert(result.contains('Not_A_Real_Field__c'), 'Expected an error. Got: ' + result);
    }

    @IsTest
    static void writeBack_nonFieldTypePlacement_skipsRecord() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account acc;
        System.runAs(u) {
            acc = new Account(Name = 'WriteBack Skip Account');
            insert acc;

            Weave_Signature_Form_Field__c f = new Weave_Signature_Form_Field__c(
                Weave_Template_Config__c    = t.Id,
                Tag_Label__c               = 'Sig',
                Target_Field_Api_Name__c   = 'Description',
                Field_Type__c              = 'Text',
                Write_Back__c              = true
            );
            insert f;
        }

        // Type = 'Full' (signature image) — should be skipped by writeBack
        Weave_Signature_Placement__c pl = new Weave_Signature_Placement__c(
            Type__c             = 'Full',
            Field_Label__c      = 'Sig',
            Collected_Value__c  = 'data:image/png;base64,ABC',
            Role__c             = 'Signer'
        );

        String result;
        System.runAs(u) {
            result = WeaveSignatureWriteBackService.writeBack(acc.Id, new List<Weave_Signature_Placement__c>{ pl }, t.Id);
        }
        // hasValues stays false since non-Field type is skipped → returns ''
        System.assertEquals('', result);
    }
}
