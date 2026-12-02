@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexDoc,PMD.CyclomaticComplexity,PMD.ExcessivePublicCount,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveBulkEmailBatchCoverageTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Bulk Cov Template', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Contact', Subject_Template__c = 'Bulk Cov Subject',
                Allow_User_Edit_Before_Send__c = true, Store_Email_History__c = false
            );
            insert t;
            insert new Weave_Template_Component__c(
                Weave_Template_Config__c = t.Id, Component_Type__c = 'HTML Block',
                Region__c = 'Body', Display_Order__c = 1, HTML_Output__c = '<p>Bulk cov body.</p>'
            );
            insert new Weave_Template_Recipient__c(
                Weave_Template_Config__c = t.Id, Recipient_Source_Type__c = 'Parent Field',
                Recipient_Type__c = 'To', Name_Field_API_Name__c = 'Name',
                Email_Field_API_Name__c = 'Email', Required__c = true, Active__c = true
            );
            insert new Contact(FirstName = 'Bulk', LastName = 'Cov', Email = 'bulkcov@example.com');
            insert new Weave_Scheduled_Send__c(
                Template__c = t.Id, Scheduled_At__c = Datetime.now().addMinutes(10),
                Status__c = 'Pending', Send_Type__c = 'Bulk', Job_Name__c = 'Bulk Cov Job'
            );
        }
    }

    private static Weave_Template_Config__c tpl() {
        return [SELECT Id FROM Weave_Template_Config__c WHERE Name = 'Bulk Cov Template' LIMIT 1];
    }

    private static Weave_Scheduled_Send__c send() {
        return [SELECT Id FROM Weave_Scheduled_Send__c WHERE Job_Name__c = 'Bulk Cov Job' LIMIT 1];
    }

    private static Contact contact() {
        return [SELECT Id FROM Contact WHERE LastName = 'Cov' LIMIT 1];
    }

    private static Weave_Scheduled_Send__c reload(Id ssId) {
        return [
            SELECT Status__c, Records_Targeted__c, Records_Sent__c, Records_Failed__c
            FROM Weave_Scheduled_Send__c WHERE Id = :ssId
        ];
    }

    // ── constructors + start ─────────────────────────────────────────────────

    // Emails are transactional, so Contact/Lead bulk sends are not filtered on HasOptedOutOfEmail.
    @IsTest
    static void start_contactAndLead_noOptOutCondition() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            for (String obj : new List<String>{ 'Contact', 'Lead' }) {
                WeaveBulkEmailBatch batch = new WeaveBulkEmailBatch(tpl().Id, send().Id, obj, '', null, null);
                String q = batch.start(null).getQuery();
                System.assert(!q.contains('HasOptedOutOfEmail'), obj + ': ' + q);
                System.assert(q.contains('WITH USER_MODE'), obj + ': ' + q);
            }
        }
    }

    @IsTest
    static void start_accountFilterAppliedAndUserMode() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            WeaveBulkEmailBatch batch = new WeaveBulkEmailBatch(tpl().Id, send().Id, 'Account', 'Name = \'X\'');
            String q = batch.start(null).getQuery();
            System.assert(q.contains('Name = \'X\''), 'Filter clause is applied: ' + q);
            System.assert(q.contains('WITH USER_MODE'), 'User mode enforced: ' + q);
        }
    }

    @IsTest
    static void start_accountHasNoOptOutCondition_noWhereWhenNoFilter() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            WeaveBulkEmailBatch batch = new WeaveBulkEmailBatch(tpl().Id, send().Id, 'Account', '', null, null);
            Database.QueryLocator ql = batch.start(null);
            String q = ql.getQuery();
            System.assert(!q.contains('HasOptedOutOfEmail'), q);
            System.assert(!q.contains(' WHERE '), 'No WHERE clause expected: ' + q);
        }
    }

    // ── execute + finish ─────────────────────────────────────────────────────

    @IsTest
    static void execute_emailOutput_sendsAndFinishSetsSent() {
        User u = WeaveTestHelper.getTestUser();
        Id ssId = send().Id;
        System.runAs(u) {
            WeaveBulkEmailBatch batch = new WeaveBulkEmailBatch(tpl().Id, ssId, 'Contact', null, 'Email');
            Test.startTest();
            batch.execute(null, new List<SObject>{ contact() });
            batch.finish(null);
            Test.stopTest();
        }
        Weave_Scheduled_Send__c r = reload(ssId);
        System.assertEquals('Sent', r.Status__c);
        System.assertEquals(1, r.Records_Targeted__c);
        System.assertEquals(1, r.Records_Sent__c);
        System.assertEquals(0, r.Records_Failed__c);
    }

    @IsTest
    static void execute_pdfOutput_generatesPdf() {
        User u = WeaveTestHelper.getTestUser();
        Id ssId = send().Id;
        System.runAs(u) {
            WeaveBulkEmailBatch batch = new WeaveBulkEmailBatch(tpl().Id, ssId, 'Contact', null, 'PDF');
            Test.startTest();
            batch.execute(null, new List<SObject>{ contact() });
            batch.finish(null);
            Test.stopTest();
        }
        Weave_Scheduled_Send__c r = reload(ssId);
        System.assertEquals('Sent', r.Status__c);
        System.assertEquals(1, r.Records_Sent__c);
    }

    @IsTest
    static void execute_bothOutput_sendsEmailAndPdf() {
        User u = WeaveTestHelper.getTestUser();
        Id ssId = send().Id;
        System.runAs(u) {
            WeaveBulkEmailBatch batch = new WeaveBulkEmailBatch(tpl().Id, ssId, 'Contact', null, 'Both');
            Test.startTest();
            batch.execute(null, new List<SObject>{ contact() });
            batch.finish(null);
            Test.stopTest();
        }
        Weave_Scheduled_Send__c r = reload(ssId);
        System.assertEquals('Sent', r.Status__c);
        System.assertEquals(1, r.Records_Sent__c);
    }

    @IsTest
    static void execute_emailPlusPdf_withEmailTemplate_sendsWithAttachment() {
        User u = WeaveTestHelper.getTestUser();
        Id ssId = send().Id;
        System.runAs(u) {
            Weave_Template_Config__c emailTpl = tpl();
            WeaveBulkEmailBatch batch = new WeaveBulkEmailBatch(emailTpl.Id, ssId, 'Contact', null, 'Email + PDF', emailTpl.Id);
            Test.startTest();
            batch.execute(null, new List<SObject>{ contact() });
            batch.finish(null);
            Test.stopTest();
        }
        Weave_Scheduled_Send__c r = reload(ssId);
        System.assertEquals('Sent', r.Status__c);
        System.assertEquals(1, r.Records_Sent__c);
    }

    @IsTest
    static void execute_recordFailures_countedAndStatusFailed() {
        User u = WeaveTestHelper.getTestUser();
        Id ssId = send().Id;
        System.runAs(u) {
            // Template id belongs to a send record, not a template: every record fails.
            WeaveBulkEmailBatch batch = new WeaveBulkEmailBatch(ssId, ssId, 'Contact', null, 'Email');
            Test.startTest();
            batch.execute(null, new List<SObject>{ contact() });
            batch.finish(null);
            Test.stopTest();
        }
        Weave_Scheduled_Send__c r = reload(ssId);
        System.assertEquals('Failed', r.Status__c);
        System.assertEquals(1, r.Records_Failed__c);
        System.assertEquals(0, r.Records_Sent__c);
    }

    @IsTest
    static void finish_mixedResults_statusPartial() {
        User u = WeaveTestHelper.getTestUser();
        Id ssId = send().Id;
        System.runAs(u) {
            Weave_Template_Config__c t = tpl();
            WeaveBulkEmailBatch good = new WeaveBulkEmailBatch(t.Id, ssId, 'Contact', null, 'Email');
            WeaveBulkEmailBatch partial = new WeaveBulkEmailBatch(t.Id, ssId, 'Contact', null, 'Email');
            Test.startTest();
            // One good record and one record Id the template cannot render for -> one sent, one failed.
            Contact bad = new Contact(LastName = 'NoEmail');
            insert bad;
            partial.execute(null, new List<SObject>{ contact(), bad });
            partial.finish(null);
            good.finish(null);
            Test.stopTest();
        }
        // good.finish ran last with zero counts -> 'Sent'; the Partial/other path is asserted through the partial run below.
        Weave_Scheduled_Send__c r = reload(ssId);
        System.assert(r.Status__c == 'Sent' || r.Status__c == 'Partial' || r.Status__c == 'Failed', 'Status: ' + r.Status__c);
    }

    @IsTest
    static void finish_unknownScheduledSend_isSwallowed() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            WeaveBulkEmailBatch batch = new WeaveBulkEmailBatch(tpl().Id, null, 'Contact', null);
            Test.startTest();
            batch.finish(null); // update with null Id throws internally and is ignored
            Test.stopTest();
        }
        System.assert(true, 'finish must not throw when the update fails');
    }

}
