@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeavePostSendActionServiceTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name                     = 'Action Test Template',
                Status__c                = 'Active',
                Parent_Object_API_Name__c = 'Account',
                Subject_Template__c      = 'Test',
                Allow_User_Edit_Before_Send__c = true,
                Store_Email_History__c   = false
            );
            insert t;

            // Use Account so we can set WhatId on Tasks and use writable fields
            Account acct = new Account(Name = 'Action Test Account');
            insert acct;
        }
    }

    // ── Null/guard paths ──────────────────────────────────────────────────────

    @IsTest
    static void executeActions_nullTemplateId_returnsWithoutError() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        Test.startTest();
        WeavePostSendActionService.executeActions(null, a.Id, 'Account');
        Test.stopTest();
        System.assert(true, 'No exception expected for null templateId.');
    }

    @IsTest
    static void executeActions_nullRecordId_returnsWithoutError() {
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Test.startTest();
        WeavePostSendActionService.executeActions(t.Id, null, 'Account');
        Test.stopTest();
        System.assert(true, 'No exception expected for null recordId.');
    }

    @IsTest
    static void executeActions_noActions_returnsWithoutError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account a = [SELECT Id FROM Account LIMIT 1];

        Test.startTest();
        System.runAs(u) {
            WeavePostSendActionService.executeActions(t.Id, a.Id, 'Account');
        }
        Test.stopTest();

        System.assert(true, 'No exception expected when template has no actions.');
    }

    // ── Update Field (Static value) on Account.Description ───────────────────

    @IsTest
    static void executeActions_updateFieldStaticValue_updatesRecord() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account a = [SELECT Id FROM Account LIMIT 1];

        Weave_Template_Action__c action = new Weave_Template_Action__c(
            Weave_Template_Config__c = t.Id,
            Action_Type__c           = 'Update Field',
            Field_API_Name__c        = 'Description',
            Value_Type__c            = 'Static',
            Value__c                 = 'Email was sent',
            Active__c                = true,
            Run_Order__c             = 1
        );
        insert action;

        Test.startTest();
        System.runAs(u) {
            WeavePostSendActionService.executeActions(t.Id, a.Id, 'Account');
        }
        Test.stopTest();

        Account updated = [SELECT Description FROM Account WHERE Id = :a.Id];
        System.assertEquals('Email was sent', updated.Description, 'Description should be updated.');
    }

    // ── Create Task (Account as WhatId) ───────────────────────────────────────

    @IsTest
    static void executeActions_createTask_insertsTask() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account a = [SELECT Id FROM Account LIMIT 1];

        Weave_Template_Action__c action = new Weave_Template_Action__c(
            Weave_Template_Config__c = t.Id,
            Action_Type__c           = 'Create Task',
            Task_Subject__c          = 'Follow up after email',
            Task_Status__c           = 'Completed',
            Task_Priority__c         = 'Normal',
            Assigned_To_Type__c      = 'Current User',
            Due_Date_Strategy__c     = 'Same Day',
            Active__c                = true,
            Run_Order__c             = 1
        );
        insert action;

        Test.startTest();
        System.runAs(u) {
            WeavePostSendActionService.executeActions(t.Id, a.Id, 'Account');
        }
        Test.stopTest();

        List<Task> tasks = [SELECT Id, Subject FROM Task WHERE WhatId = :a.Id WITH USER_MODE];
        System.assertEquals(1, tasks.size(), 'One task should have been created.');
        System.assertEquals('Follow up after email', tasks[0].Subject);
    }

    // ── Create Task with days after send ─────────────────────────────────────

    @IsTest
    static void executeActions_createTask_daysAfterSend_setsActivityDate() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account a = [SELECT Id FROM Account LIMIT 1];

        Weave_Template_Action__c action = new Weave_Template_Action__c(
            Weave_Template_Config__c = t.Id,
            Action_Type__c           = 'Create Task',
            Task_Subject__c          = 'Follow up',
            Due_Date_Strategy__c     = 'N Days After Send',
            Days_After_Send__c       = 7,
            Active__c                = true,
            Run_Order__c             = 1
        );
        insert action;

        Test.startTest();
        System.runAs(u) {
            WeavePostSendActionService.executeActions(t.Id, a.Id, 'Account');
        }
        Test.stopTest();

        List<Task> tasks = [SELECT ActivityDate FROM Task WHERE WhatId = :a.Id WITH USER_MODE];
        System.assertEquals(1, tasks.size());
        System.assertEquals(Date.today().addDays(7), tasks[0].ActivityDate);
    }

    // ── Create Task with specific user assignment ─────────────────────────────

    @IsTest
    static void executeActions_createTask_specificUserAssignment() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account a = [SELECT Id FROM Account LIMIT 1];

        Weave_Template_Action__c action = new Weave_Template_Action__c(
            Weave_Template_Config__c = t.Id,
            Action_Type__c           = 'Create Task',
            Task_Subject__c          = 'Assigned Task',
            Assigned_To_Type__c      = 'Specific User',
            Assigned_User_Id__c      = String.valueOf(u.Id),
            Due_Date_Strategy__c     = 'Same Day',
            Active__c                = true,
            Run_Order__c             = 1
        );
        insert action;

        Test.startTest();
        System.runAs(u) {
            WeavePostSendActionService.executeActions(t.Id, a.Id, 'Account');
        }
        Test.stopTest();

        List<Task> tasks = [SELECT OwnerId FROM Task WHERE WhatId = :a.Id WITH USER_MODE];
        System.assertEquals(1, tasks.size());
        System.assertEquals(u.Id, tasks[0].OwnerId, 'Task should be assigned to the specific user.');
    }

    // ── Inactive actions skipped ──────────────────────────────────────────────

    @IsTest
    static void executeActions_inactiveAction_skipped() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Account a = [SELECT Id FROM Account LIMIT 1];

        Weave_Template_Action__c action = new Weave_Template_Action__c(
            Weave_Template_Config__c = t.Id,
            Action_Type__c           = 'Create Task',
            Task_Subject__c          = 'Should Not Appear',
            Active__c                = false,
            Run_Order__c             = 1
        );
        insert action;

        Test.startTest();
        System.runAs(u) {
            WeavePostSendActionService.executeActions(t.Id, a.Id, 'Account');
        }
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE WhatId = :a.Id WITH USER_MODE];
        System.assertEquals(0, tasks.size(), 'Inactive action should not create a task.');
    }
}
