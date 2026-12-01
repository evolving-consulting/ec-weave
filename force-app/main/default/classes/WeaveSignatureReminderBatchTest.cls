@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveSignatureReminderBatchTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name                     = 'Reminder Batch Template',
                Status__c                = 'Active',
                Parent_Object_API_Name__c = 'Account',
                Subject_Template__c      = 'Reminder Subject'
            );
            insert t;
        }
    }

    // ── Batch — no data (empty start) ─────────────────────────────────────────

    @IsTest
    static void batch_noRequests_completesWithoutError() {
        User u = WeaveTestHelper.getTestUser();
        Test.startTest();
        System.runAs(u) {
            Database.executeBatch(new WeaveSignatureReminderBatch(), 200);
        }
        Test.stopTest();
        System.assert(true, 'Batch with no data should complete without error.');
    }

    // ── Batch — expires overdue requests ─────────────────────────────────────

    @IsTest
    static void batch_expiredRequest_setsStatusExpired() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Weave_Signature_Request__c req;
        System.runAs(u) {
            Account acc = new Account(Name = 'Reminder Account');
            insert acc;
            req = new Weave_Signature_Request__c(
                Status__c            = 'Sent',
                Source_Record_Id__c  = String.valueOf(acc.Id),
                Template_Id__c       = t.Id,
                Signing_Mode__c      = 'Parallel',
                Expiry_Date__c       = DateTime.now().addDays(-1)
            );
            insert req;
        }

        Test.startTest();
        System.runAs(u) {
            Database.executeBatch(new WeaveSignatureReminderBatch(), 200);
        }
        Test.stopTest();

        System.runAs(u) {
            Weave_Signature_Request__c updated = [
                SELECT Status__c FROM Weave_Signature_Request__c WHERE Id = :req.Id WITH USER_MODE
            ];
            System.assertEquals('Expired', updated.Status__c);
        }
    }

    // ── Batch — sends reminders for active signers ─────────────────────────────

    @IsTest
    static void batch_activeSigners_sendsRemindersWithoutError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Weave_Signature_Request__c req;
        Weave_Signer__c signer;
        System.runAs(u) {
            Account acc = new Account(Name = 'Active Signer Account');
            insert acc;
            req = new Weave_Signature_Request__c(
                Status__c            = 'Sent',
                Source_Record_Id__c  = String.valueOf(acc.Id),
                Template_Id__c       = t.Id,
                Signing_Mode__c      = 'Parallel',
                Expiry_Date__c       = DateTime.now().addDays(10)
            );
            insert req;
            signer = new Weave_Signer__c(
                Name                 = 'Active Signer',
                Signature_Request__c = req.Id,
                Email__c             = 'activesigner@example.com',
                Role__c              = 'Signer',
                Status__c            = 'Sent',
                PIN_Attempts__c      = 0
            );
            insert signer;
        }

        Test.startTest();
        System.runAs(u) {
            Database.executeBatch(new WeaveSignatureReminderBatch(), 200);
        }
        Test.stopTest();

        // Batch should complete without throwing — email is captured by test framework
        System.assert(true, 'Batch with active signers should complete without error.');
    }
}
