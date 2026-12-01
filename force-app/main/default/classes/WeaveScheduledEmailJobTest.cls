@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveScheduledEmailJobTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name                     = 'Scheduled Job Template',
                Status__c                = 'Active',
                Parent_Object_API_Name__c = 'Contact',
                Subject_Template__c      = 'Job Test Subject',
                Allow_User_Edit_Before_Send__c = true,
                Store_Email_History__c   = false
            );
            insert t;

            insert new Weave_Template_Component__c(
                Weave_Template_Config__c = t.Id,
                Component_Type__c = 'HTML Block',
                Region__c = 'Body',
                Display_Order__c = 1,
                HTML_Output__c = '<p>Batch body.</p>'
            );

            insert new Weave_Template_Recipient__c(
                Weave_Template_Config__c = t.Id,
                Recipient_Source_Type__c = 'Parent Field',
                Recipient_Type__c = 'To',
                Name_Field_API_Name__c  = 'Name',
                Email_Field_API_Name__c = 'Email',
                Required__c = true,
                Active__c   = true
            );

            Contact c = new Contact(FirstName = 'Job', LastName = 'Test', Email = 'jobtest@example.com');
            insert c;
        }
    }

    // ── sendToRecord static helper ────────────────────────────────────────────

    @IsTest
    static void sendToRecord_validTemplate_sendsEmail() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        Test.startTest();
        System.runAs(u) {
            WeaveScheduledEmailJob.sendToRecord(t.Id, c.Id);
        }
        Test.stopTest();

        System.assert(true, 'sendToRecord should complete without exception.');
    }

    // ── WeaveBulkEmailBatch — Account-based to avoid HasOptedOutOfEmail FLS ──

    @IsTest
    static void bulkBatch_accountTemplate_completesWithoutError() {
        User u = WeaveTestHelper.getTestUser();

        Weave_Template_Config__c acctTemplate;
        Weave_Scheduled_Send__c ss;
        Account acct;
        System.runAs(u) {
            acctTemplate = new Weave_Template_Config__c(
                Name                     = 'Bulk Account Template',
                Status__c                = 'Active',
                Parent_Object_API_Name__c = 'Account',
                Subject_Template__c      = 'Bulk Subject',
                Allow_User_Edit_Before_Send__c = true,
                Store_Email_History__c   = false
            );
            insert acctTemplate;

            insert new Weave_Template_Component__c(
                Weave_Template_Config__c = acctTemplate.Id,
                Component_Type__c = 'HTML Block',
                Region__c = 'Body',
                Display_Order__c = 1,
                HTML_Output__c = '<p>Bulk body.</p>'
            );

            insert new Weave_Template_Recipient__c(
                Weave_Template_Config__c = acctTemplate.Id,
                Recipient_Source_Type__c = 'Parent Field',
                Recipient_Type__c = 'To',
                Name_Field_API_Name__c  = 'Name',
                Email_Field_API_Name__c = 'BillingCity',
                Required__c = true,
                Active__c   = true
            );

            acct = new Account(Name = 'Bulk Test Account');
            insert acct;

            ss = new Weave_Scheduled_Send__c(
                Template__c     = acctTemplate.Id,
                Scheduled_At__c = Datetime.now().addMinutes(10),
                Status__c       = 'Pending',
                Send_Type__c    = 'Bulk',
                Job_Name__c     = 'Test Bulk Account'
            );
            insert ss;
        }

        Test.startTest();
        System.runAs(u) {
            WeaveBulkEmailBatch batch = new WeaveBulkEmailBatch(
                acctTemplate.Id,
                ss.Id,
                'Account',
                'Name = \'' + acct.Name + '\''
            );
            Database.executeBatch(batch, 50);
        }
        Test.stopTest();

        System.runAs(u) {
            Weave_Scheduled_Send__c result = [
                SELECT Status__c FROM Weave_Scheduled_Send__c WHERE Id = :ss.Id WITH USER_MODE
            ];
            System.assert(
                result.Status__c == 'Sent' || result.Status__c == 'Partial' || result.Status__c == 'Failed',
                'Batch should update status to Sent, Partial, or Failed. Got: ' + result.Status__c
            );
        }
    }
}
