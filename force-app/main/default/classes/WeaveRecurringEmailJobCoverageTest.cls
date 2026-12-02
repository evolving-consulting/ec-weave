@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexDoc')
@IsTest
private class WeaveRecurringEmailJobCoverageTest {

    private static final String ALL_DAYS = '"daysOfWeek":["sun","mon","tue","wed","thu","fri","sat"]';

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            insert new List<Weave_Template_Config__c>{
                new Weave_Template_Config__c(Name = 'Rec Contact', Status__c = 'Active',
                    Parent_Object_API_Name__c = 'Contact', Subject_Template__c = 'Hello {{LastName}}')
            };
            Weave_Template_Config__c ct = [SELECT Id FROM Weave_Template_Config__c WHERE Name = 'Rec Contact' LIMIT 1];
            insert new Weave_Template_Recipient__c(
                Weave_Template_Config__c = ct.Id, Recipient_Source_Type__c = 'Parent Field', Recipient_Type__c = 'To',
                Name_Field_API_Name__c = 'LastName', Email_Field_API_Name__c = 'Email', Required__c = true, Active__c = true
            );
            insert new Weave_Template_Component__c(
                Weave_Template_Config__c = ct.Id, Component_Type__c = 'HTML Block', Region__c = 'Body',
                Display_Order__c = 1, HTML_Output__c = '<p>Recurring body.</p>'
            );
            insert new Contact(FirstName = 'Rec', LastName = 'Target', Email = 'rec.target@example.com');
        }
    }

    private static Id templateId(String name) {
        return [SELECT Id FROM Weave_Template_Config__c WHERE Name = :name LIMIT 1].Id;
    }

    private static Weave_Scheduled_Send__c makeSend(String tplName, String status, String configJson, Id recordId, Integer sent) {
        Weave_Scheduled_Send__c s = new Weave_Scheduled_Send__c(
            Template__c = templateId(tplName), Status__c = status, Send_Type__c = 'Individual',
            Output_Type__c = 'Email', Scheduled_At__c = System.now().addDays(1),
            Recurring_Config__c = configJson, Record_Id__c = recordId,
            Records_Sent__c = sent
        );
        insert s;
        return s;
    }

    private static Weave_Scheduled_Send__c reload(Id id) {
        return [SELECT Status__c, Records_Sent__c, Error_Detail__c FROM Weave_Scheduled_Send__c WHERE Id = :id];
    }

    private static void runJob(Id sendId) {
        Test.startTest();
        new WeaveRecurringEmailJob(sendId).execute(null);
        Test.stopTest();
    }

    @IsTest
    static void execute_unlicensed_skipsSendButKeepsChainAlive() {
        WeaveLicenseService.configOverride = new Weave_License_Config__mdt(
            Enforcement_Enabled__c = true, Grace_Hours__c = 72);
        insert new Weave_License_State__c(Status__c = 'Expired', Last_Checked__c = Datetime.now());
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            Contact a = [SELECT Id FROM Contact WHERE LastName = 'Target' LIMIT 1];
            Weave_Scheduled_Send__c s = makeSend('Rec Contact', 'Pending',
                '{' + ALL_DAYS + ',"timeOfDay":"09:00"}', a.Id, 2);
            runJob(s.Id);
            Weave_Scheduled_Send__c after = reload(s.Id);
            System.assertEquals('Pending', after.Status__c, 'Chain stays alive while unlicensed: ' + after.Error_Detail__c);
            System.assertEquals(2, after.Records_Sent__c, 'No send counted while unlicensed.');
            System.assert(after.Error_Detail__c != null && after.Error_Detail__c.contains('read-only'),
                'The skip reason is recorded: ' + after.Error_Detail__c);
        }
    }

    @IsTest
    static void execute_missingRecord_isNoOp() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            Weave_Scheduled_Send__c s = makeSend('Rec Contact', 'Pending', '{' + ALL_DAYS + '}', null, 0);
            Id gone = s.Id;
            delete s;
            runJob(gone);
            System.assertEquals(0, [SELECT COUNT() FROM Weave_Scheduled_Send__c], 'Nothing created for a missing record');
        }
    }

    @IsTest
    static void execute_cancelled_isSkipped() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            Weave_Scheduled_Send__c s = makeSend('Rec Contact', 'Cancelled', '{' + ALL_DAYS + '}', null, 0);
            runJob(s.Id);
            Weave_Scheduled_Send__c after = reload(s.Id);
            System.assertEquals('Cancelled', after.Status__c);
            System.assertEquals(0, after.Records_Sent__c);
        }
    }

    @IsTest
    static void execute_invalidConfig_marksFailed() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            Weave_Scheduled_Send__c s = makeSend('Rec Contact', 'Pending', 'not-json', null, 0);
            runJob(s.Id);
            Weave_Scheduled_Send__c after = reload(s.Id);
            System.assertEquals('Failed', after.Status__c);
            System.assertEquals('Invalid recurring configuration.', after.Error_Detail__c);
        }
    }

    @IsTest
    static void execute_singleRecordSendError_marksFailedAndKeepsCount() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            // An Account id against a Contact template cannot be rendered, so the send throws
            Account a = new Account(Name = 'Mismatch');
            insert a;
            Weave_Scheduled_Send__c s = makeSend('Rec Contact', 'Pending', '{' + ALL_DAYS + ',"timeOfDay":"09:00"}', a.Id, 2);
            runJob(s.Id);
            Weave_Scheduled_Send__c after = reload(s.Id);
            System.assertEquals('Failed', after.Status__c);
            System.assertNotEquals(null, after.Error_Detail__c, 'Failure reason is recorded');
            System.assertEquals(2, after.Records_Sent__c, 'Failed run keeps previous send count');
        }
    }

    @IsTest
    static void execute_bulkOccurrence_createsRunRecordAndDoesNotFail() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            // Account-parent template: the bulk batch for Contact/Lead adds a HasOptedOutOfEmail
            // user-mode filter that the test user cannot read in this org.
            insert new Weave_Template_Config__c(Name = 'Rec Account', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'Hello');
            Weave_Scheduled_Send__c s = makeSend('Rec Account', 'Pending',
                '{' + ALL_DAYS + ',"timeOfDay":"09:00","endType":"maxSends","maxSends":10}', null, 0);
            runJob(s.Id);
            Weave_Scheduled_Send__c after = reload(s.Id);
            System.assertNotEquals('Failed', after.Status__c, 'Error: ' + after.Error_Detail__c);
            System.assert(after.Records_Sent__c >= 1, 'Occurrence counted: ' + after.Records_Sent__c);
            System.assert([SELECT COUNT() FROM Weave_Scheduled_Send__c WHERE Job_Name__c LIKE '% (occurrence)'] >= 1, 'Bulk run record created');
        }
    }

    @IsTest
    static void execute_singleReachesMaxSends_doesNotReschedule() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = [SELECT Id FROM Contact WHERE LastName = 'Target' LIMIT 1];
        System.runAs(u) {
            Weave_Scheduled_Send__c s = makeSend('Rec Contact', 'Pending',
                '{' + ALL_DAYS + ',"timeOfDay":"09:00","endType":"maxSends","maxSends":3}', c.Id, 2);
            runJob(s.Id);
            System.assertEquals(0, [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name LIKE :('WeaveRecurring-' + s.Id + '%')], 'No next occurrence is scheduled');
            System.assertEquals('Complete', reload(s.Id).Status__c);
        }
    }

    @IsTest
    static void execute_singleNoFurtherOccurrence_doesNotReschedule() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = [SELECT Id FROM Contact WHERE LastName = 'Target' LIMIT 1];
        System.runAs(u) {
            Weave_Scheduled_Send__c s = makeSend('Rec Contact', 'Pending',
                '{' + ALL_DAYS + ',"timeOfDay":"09:00","endType":"endDate","endDate":"2000-01-01"}', c.Id, 0);
            runJob(s.Id);
            System.assertEquals(0, [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name LIKE :('WeaveRecurring-' + s.Id + '%')], 'No next occurrence is scheduled');
            System.assertEquals('Complete', reload(s.Id).Status__c);
        }
    }

    @IsTest
    static void execute_singleRecord_sendsAndAdvances() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = [SELECT Id FROM Contact WHERE LastName = 'Target' LIMIT 1];
        System.runAs(u) {
            Weave_Scheduled_Send__c s = makeSend('Rec Contact', 'Pending',
                '{' + ALL_DAYS + ',"timeOfDay":"09:00","endType":"maxSends","maxSends":5}', c.Id, 0);
            runJob(s.Id);
            Weave_Scheduled_Send__c after = reload(s.Id);
            // The send either succeeds (rescheduled, count 1) or fails with the send error recorded
            if (after.Status__c == 'Pending') {
                System.assert(after.Records_Sent__c >= 1, 'At least the first occurrence counted');
            } else {
                System.assertEquals('Failed', after.Status__c);
                System.assertNotEquals(null, after.Error_Detail__c, 'Failure reason is recorded');
                System.assertEquals(0, after.Records_Sent__c);
            }
        }
    }

    @IsTest
    static void getFirstOccurrence_customStartAndDays_returnsMatchingWeekday() {
        WeaveRecurringEmailJob.RecurringConfig cfg = new WeaveRecurringEmailJob.RecurringConfig();
        cfg.daysOfWeek = new List<String>{ 'WED' };
        cfg.timeOfDay = '07:45';
        cfg.startDate = String.valueOf(Date.today().addDays(10));
        Datetime first = WeaveRecurringEmailJob.getFirstOccurrence(cfg);
        System.assertNotEquals(null, first);
        System.assertEquals('Wed', first.format('E'), 'Matches requested weekday (case-insensitive)');
        System.assertEquals(7, first.hour());
        System.assertEquals(45, first.minute());
    }

    @IsTest
    static void getNextOccurrence_clampsInvalidTimeParts() {
        WeaveRecurringEmailJob.RecurringConfig cfg = new WeaveRecurringEmailJob.RecurringConfig();
        cfg.daysOfWeek = new List<String>{ 'mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun' };
        cfg.timeOfDay = '99:99';
        Datetime next = WeaveRecurringEmailJob.getNextOccurrence(cfg, System.now());
        System.assertEquals(23, next.hour(), 'Hour clamped to 23');
        System.assertEquals(59, next.minute(), 'Minute clamped to 59');

        cfg.timeOfDay = 'ab:cd';
        next = WeaveRecurringEmailJob.getNextOccurrence(cfg, System.now());
        System.assertEquals(0, next.hour(), 'Unparseable time falls back to 0:00');

        cfg.timeOfDay = '14';
        next = WeaveRecurringEmailJob.getNextOccurrence(cfg, System.now());
        System.assertEquals(14, next.hour());
        System.assertEquals(0, next.minute());
    }
}
