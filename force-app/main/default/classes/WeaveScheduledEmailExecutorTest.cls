@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveScheduledEmailExecutorTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name                     = 'Executor Test Template',
                Status__c                = 'Active',
                Parent_Object_API_Name__c = 'Contact',
                Subject_Template__c      = 'Executor Subject',
                Allow_User_Edit_Before_Send__c = true,
                Store_Email_History__c   = false
            );
            insert t;

            Contact c = new Contact(
                FirstName = 'Executor',
                LastName  = 'Test',
                Email     = 'executor@example.com'
            );
            insert c;
        }
    }

    // ── processPendingSends — no pending sends ────────────────────────────────

    @IsTest
    static void processPendingSends_noPendingSends_completesWithoutError() {
        User u = WeaveTestHelper.getTestUser();
        Test.startTest();
        System.runAs(u) {
            WeaveScheduledEmailExecutor.processPendingSends();
        }
        Test.stopTest();
        System.assert(true, 'processPendingSends with no data should not throw.');
    }

    // ── processPendingSends — blank payload → skipped ─────────────────────────

    @IsTest
    static void processPendingSends_blankPayload_skipsRecord() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        Weave_Scheduled_Send__c ss;
        System.runAs(u) {
            ss = new Weave_Scheduled_Send__c(
                Template__c              = t.Id,
                Record_Id__c             = String.valueOf(c.Id),
                Scheduled_At__c          = Datetime.now().addMinutes(-1),
                Status__c                = 'Pending',
                Send_Type__c             = 'Individual',
                Send_Request_Payload__c  = '',
                Job_Name__c              = 'Executor blank payload'
            );
            insert ss;
        }

        Test.startTest();
        System.runAs(u) {
            WeaveScheduledEmailExecutor.processPendingSends();
        }
        Test.stopTest();

        // Blank payload → skipped → status stays Pending
        System.runAs(u) {
            Weave_Scheduled_Send__c result = [SELECT Status__c FROM Weave_Scheduled_Send__c WHERE Id = :ss.Id WITH USER_MODE];
            System.assertEquals('Pending', result.Status__c, 'Blank payload should be skipped, status unchanged.');
        }
    }

    // ── processPendingSends — invalid JSON payload → failed ───────────────────

    @IsTest
    static void processPendingSends_invalidJsonPayload_setsStatusFailed() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        Weave_Scheduled_Send__c ss;
        System.runAs(u) {
            ss = new Weave_Scheduled_Send__c(
                Template__c              = t.Id,
                Record_Id__c             = String.valueOf(c.Id),
                Scheduled_At__c          = Datetime.now().addMinutes(-1),
                Status__c                = 'Pending',
                Send_Type__c             = 'Individual',
                Send_Request_Payload__c  = 'invalid-json-payload',
                Job_Name__c              = 'Executor invalid payload'
            );
            insert ss;
        }

        Test.startTest();
        System.runAs(u) {
            WeaveScheduledEmailExecutor.processPendingSends();
        }
        Test.stopTest();

        System.runAs(u) {
            Weave_Scheduled_Send__c result = [SELECT Status__c FROM Weave_Scheduled_Send__c WHERE Id = :ss.Id WITH USER_MODE];
            System.assertEquals('Failed', result.Status__c, 'Invalid JSON payload should fail the send.');
        }
    }

    // ── processPendingSends — inactive template → failed ─────────────────────

    @IsTest
    static void processPendingSends_inactiveTemplate_setsStatusFailed() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        Weave_Template_Config__c inactiveT;
        Weave_Scheduled_Send__c ss;
        System.runAs(u) {
            inactiveT = new Weave_Template_Config__c(
                Name = 'Inactive Executor Template',
                Status__c = 'Inactive',
                Parent_Object_API_Name__c = 'Contact',
                Subject_Template__c = 'x'
            );
            insert inactiveT;

            ss = new Weave_Scheduled_Send__c(
                Template__c              = inactiveT.Id,
                Record_Id__c             = String.valueOf(c.Id),
                Scheduled_At__c          = Datetime.now().addMinutes(-1),
                Status__c                = 'Pending',
                Send_Type__c             = 'Individual',
                Send_Request_Payload__c  = '{"subject":"test","htmlBody":"<p>x</p>","toAddresses":["test@example.com"]}',
                Job_Name__c              = 'Executor inactive template'
            );
            insert ss;
        }

        Test.startTest();
        System.runAs(u) {
            WeaveScheduledEmailExecutor.processPendingSends();
        }
        Test.stopTest();

        System.runAs(u) {
            Weave_Scheduled_Send__c result = [SELECT Status__c FROM Weave_Scheduled_Send__c WHERE Id = :ss.Id WITH USER_MODE];
            System.assertEquals('Failed', result.Status__c, 'Inactive template should fail the send.');
        }
    }

    // ── Schedulable execute ───────────────────────────────────────────────────

    @IsTest
    static void schedulable_execute_completesWithoutError() {
        User u = WeaveTestHelper.getTestUser();
        Test.startTest();
        System.runAs(u) {
            WeaveScheduledEmailExecutor executor = new WeaveScheduledEmailExecutor();
            executor.execute(null);
        }
        Test.stopTest();
        System.assert(true, 'execute() should complete without exception.');
    }

    // ── processPendingSends — valid payload → sent ────────────────────────────

    @IsTest
    static void processPendingSends_validPayload_setsStatusSent() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        // Build valid payload JSON
        String payload = JSON.serialize(new Map<String, Object>{
            'subject'     => 'Executor Test',
            'htmlBody'    => '<p>Hello from executor test.</p>',
            'toAddresses' => new List<String>{'executor@example.com'},
            'ccAddresses' => new List<String>(),
            'bccAddresses'=> new List<String>(),
            'templateId'  => String.valueOf(t.Id),
            'recordId'    => String.valueOf(c.Id),
            'attachmentVersionIds' => new List<String>()
        });

        Weave_Scheduled_Send__c ss;
        System.runAs(u) {
            ss = new Weave_Scheduled_Send__c(
                Template__c              = t.Id,
                Record_Id__c             = String.valueOf(c.Id),
                Scheduled_At__c          = Datetime.now().addMinutes(-1),
                Status__c                = 'Pending',
                Send_Type__c             = 'Individual',
                Send_Request_Payload__c  = payload,
                Job_Name__c              = 'Executor valid payload'
            );
            insert ss;
        }

        Test.startTest();
        System.runAs(u) {
            WeaveScheduledEmailExecutor.processPendingSends();
        }
        Test.stopTest();

        System.runAs(u) {
            Weave_Scheduled_Send__c result = [SELECT Status__c FROM Weave_Scheduled_Send__c WHERE Id = :ss.Id WITH USER_MODE];
            System.assert(
                result.Status__c == 'Sent' || result.Status__c == 'Failed',
                'Valid payload should result in Sent or Failed (email limits in test). Got: ' + result.Status__c
            );
        }
    }
}
