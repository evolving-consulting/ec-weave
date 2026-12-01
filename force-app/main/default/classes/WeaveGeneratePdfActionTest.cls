@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveGeneratePdfActionTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    @IsTest
    static void generatePdf_nullTemplateIdAndName_returnsError() {
        WeaveGeneratePdfAction.GeneratePdfRequest req = new WeaveGeneratePdfAction.GeneratePdfRequest();
        req.recordId = UserInfo.getUserId();

        Test.startTest();
        List<WeaveGeneratePdfAction.GeneratePdfResult> results =
            WeaveGeneratePdfAction.generatePdf(new List<WeaveGeneratePdfAction.GeneratePdfRequest>{ req });
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals(false, results[0].success);
        System.assert(results[0].errorMessage.contains('required'), 'Expected required error. Got: ' + results[0].errorMessage);
    }

    @IsTest
    static void generatePdf_templateApiNameNotFound_returnsError() {
        User u = WeaveTestHelper.getTestUser();
        WeaveGeneratePdfAction.GeneratePdfRequest req = new WeaveGeneratePdfAction.GeneratePdfRequest();
        req.templateApiName = 'nonexistent_template_xyz_12345';
        req.recordId = UserInfo.getUserId();

        List<WeaveGeneratePdfAction.GeneratePdfResult> results;
        Test.startTest();
        System.runAs(u) {
            results = WeaveGeneratePdfAction.generatePdf(new List<WeaveGeneratePdfAction.GeneratePdfRequest>{ req });
        }
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals(false, results[0].success);
        System.assert(results[0].errorMessage.contains('not found'), 'Expected not found error. Got: ' + results[0].errorMessage);
    }

    @IsTest
    static void generatePdf_inactiveTemplate_returnsError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t;
        List<WeaveGeneratePdfAction.GeneratePdfResult> results;
        System.runAs(u) {
            t = new Weave_Template_Config__c(
                Name = 'Inactive PDF Template', Status__c = 'Draft',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S',
                Template_Output_Type__c = 'Document'
            );
            insert t;

            WeaveGeneratePdfAction.GeneratePdfRequest req = new WeaveGeneratePdfAction.GeneratePdfRequest();
            req.templateId = t.Id;
            req.recordId = UserInfo.getUserId();

            Test.startTest();
            results = WeaveGeneratePdfAction.generatePdf(new List<WeaveGeneratePdfAction.GeneratePdfRequest>{ req });
            Test.stopTest();
        }

        System.assertEquals(false, results[0].success);
        System.assert(results[0].errorMessage.containsIgnoreCase('inactive'), 'Expected inactive error. Got: ' + results[0].errorMessage);
    }

    @IsTest
    static void generatePdf_emailOutputType_returnsError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t;
        List<WeaveGeneratePdfAction.GeneratePdfResult> results;
        System.runAs(u) {
            t = new Weave_Template_Config__c(
                Name = 'Email Type Template', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S',
                Template_Output_Type__c = 'Email'
            );
            insert t;

            WeaveGeneratePdfAction.GeneratePdfRequest req = new WeaveGeneratePdfAction.GeneratePdfRequest();
            req.templateId = t.Id;
            req.recordId = UserInfo.getUserId();

            Test.startTest();
            results = WeaveGeneratePdfAction.generatePdf(new List<WeaveGeneratePdfAction.GeneratePdfRequest>{ req });
            Test.stopTest();
        }

        System.assertEquals(false, results[0].success);
        System.assert(results[0].errorMessage.containsIgnoreCase('PDF output'), 'Expected PDF output error. Got: ' + results[0].errorMessage);
    }

    @IsTest
    static void generatePdf_templateIdNotFound_returnsError() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t;
        List<WeaveGeneratePdfAction.GeneratePdfResult> results;
        System.runAs(u) {
            t = new Weave_Template_Config__c(
                Name = 'Ghost PDF Template', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S',
                Template_Output_Type__c = 'Document'
            );
            insert t;
            delete t;

            WeaveGeneratePdfAction.GeneratePdfRequest req = new WeaveGeneratePdfAction.GeneratePdfRequest();
            req.templateId = t.Id;
            req.recordId = UserInfo.getUserId();

            Test.startTest();
            results = WeaveGeneratePdfAction.generatePdf(new List<WeaveGeneratePdfAction.GeneratePdfRequest>{ req });
            Test.stopTest();
        }

        System.assertEquals(false, results[0].success);
        System.assert(results[0].errorMessage.contains('not found'), 'Expected not found error. Got: ' + results[0].errorMessage);
    }

    @IsTest
    static void generatePdf_emptyList_returnsEmptyResults() {
        Test.startTest();
        List<WeaveGeneratePdfAction.GeneratePdfResult> results =
            WeaveGeneratePdfAction.generatePdf(new List<WeaveGeneratePdfAction.GeneratePdfRequest>());
        Test.stopTest();

        System.assertEquals(0, results.size());
    }
}
