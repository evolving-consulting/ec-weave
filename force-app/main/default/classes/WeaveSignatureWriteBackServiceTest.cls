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
