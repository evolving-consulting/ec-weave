@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveScheduleBulkDocumentActionTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    @IsTest
    static void scheduleBulkSend_nullTemplateId_returnsError() {
        WeaveScheduleBulkDocumentAction.ActionRequest req = new WeaveScheduleBulkDocumentAction.ActionRequest();
        req.templateId = null;

        Test.startTest();
        List<WeaveScheduleBulkDocumentAction.ActionResult> results =
            WeaveScheduleBulkDocumentAction.scheduleBulkSend(new List<WeaveScheduleBulkDocumentAction.ActionRequest>{ req });
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Template ID is required.', results[0].errorMessage);
        System.assertEquals(null, results[0].scheduledSendId);
    }

    @IsTest
    static void scheduleBulkSend_pastDateTime_returnsError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t;
        System.runAs(u) {
            t = new Weave_Template_Config__c(
                Name = 'Bulk Doc Template', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
        }

        WeaveScheduleBulkDocumentAction.ActionRequest req = new WeaveScheduleBulkDocumentAction.ActionRequest();
        req.templateId = t.Id;
        req.scheduledDateTime = '2020-01-01T09:00:00';

        Test.startTest();
        List<WeaveScheduleBulkDocumentAction.ActionResult> results =
            WeaveScheduleBulkDocumentAction.scheduleBulkSend(new List<WeaveScheduleBulkDocumentAction.ActionRequest>{ req });
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Scheduled time must be in the future.', results[0].errorMessage);
    }

    @IsTest
    static void scheduleBulkSend_blankDateTime_schedulesWithDefaultDelay() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t;
        System.runAs(u) {
            t = new Weave_Template_Config__c(
                Name = 'Bulk Doc Template Default', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
        }

        WeaveScheduleBulkDocumentAction.ActionRequest req = new WeaveScheduleBulkDocumentAction.ActionRequest();
        req.templateId = t.Id;
        req.scheduledDateTime = null;
        req.outputType = 'Email';

        List<WeaveScheduleBulkDocumentAction.ActionResult> results;
        Test.startTest();
        System.runAs(u) {
            results = WeaveScheduleBulkDocumentAction.scheduleBulkSend(new List<WeaveScheduleBulkDocumentAction.ActionRequest>{ req });
        }
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertNotEquals(null, results[0].scheduledSendId, 'Should create a scheduled send. Error: ' + results[0].errorMessage);
        System.assertEquals(null, results[0].errorMessage);
    }

    @IsTest
    static void scheduleBulkSend_emptyList_returnsEmptyResults() {
        Test.startTest();
        List<WeaveScheduleBulkDocumentAction.ActionResult> results =
            WeaveScheduleBulkDocumentAction.scheduleBulkSend(new List<WeaveScheduleBulkDocumentAction.ActionRequest>());
        Test.stopTest();

        System.assertEquals(0, results.size());
    }
}
