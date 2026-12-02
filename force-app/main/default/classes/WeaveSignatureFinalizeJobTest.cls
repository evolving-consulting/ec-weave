@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs,PMD.ApexDoc')
@IsTest
private class WeaveSignatureFinalizeJobTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name                      = 'Finalize Job Template',
                Status__c                 = 'Active',
                Parent_Object_API_Name__c = 'Account',
                Subject_Template__c       = 'Subject',
                Signer_Roles__c           = 'Buyer'
            );
            insert t;
            insert new Weave_Template_Component__c(
                Weave_Template_Config__c = t.Id,
                Component_Type__c        = 'HTML Block',
                Region__c                = 'Body',
                Display_Order__c         = 1,
                HTML_Output__c           = '<p>Sign here: {{@Buyer:Full}}</p>'
            );
            Account a = new Account(Name = 'Finalize Job Account');
            insert a;
            Weave_Signature_Request__c req = new Weave_Signature_Request__c(
                Status__c           = 'Sent',
                Source_Record_Id__c = String.valueOf(a.Id),
                Template_Id__c      = t.Id,
                Signing_Mode__c     = 'Parallel',
                Expiry_Date__c      = DateTime.now().addDays(30)
            );
            insert req;
            Weave_Signer__c s = new Weave_Signer__c(
                Name                 = 'Job Signer',
                Signature_Request__c = req.Id,
                Email__c             = 'jobsigner@example.com',
                Role__c              = 'Buyer',
                Sign_Order__c        = 1,
                Status__c            = 'Signed',
                Signed_At__c         = DateTime.now()
            );
            insert s;
            insert new Weave_Signature_Placement__c(
                Signature_Request__c = req.Id,
                Signer__c            = s.Id,
                Type__c              = 'Full',
                Role__c              = 'Buyer',
                Collected_Value__c   = 'data:image/png;base64,AAA',
                Page__c              = 1, X_In__c = 1, Y_In__c = 1, W_In__c = 2.5, H_In__c = 0.75
            );
        }
    }

    private static Weave_Signature_Request__c request() {
        return [
            SELECT Id, Status__c, Completed_Date__c, Final_Content_Version_Id__c, WriteBack_Errors__c
            FROM Weave_Signature_Request__c LIMIT 1
        ];
    }

    @IsTest
    static void execute_success_completesRequest() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            Id reqId = request().Id;
            Test.startTest();
            System.enqueueJob(new WeaveSignatureFinalizeJob(reqId));
            Test.stopTest();

            Weave_Signature_Request__c r = request();
            System.assertEquals('Completed', r.Status__c, 'Request should be completed. Errors: ' + r.WriteBack_Errors__c);
            System.assertNotEquals(null, r.Completed_Date__c, 'Completed date should be stamped');
            System.assertNotEquals(null, r.Final_Content_Version_Id__c, 'Signed PDF should be linked');
        }
    }

    @IsTest
    static void execute_failure_writesErrorToRequest() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            Id reqId = request().Id;
            WeaveSignatureFinalizeJob.forceFailure = true;
            Test.startTest();
            System.enqueueJob(new WeaveSignatureFinalizeJob(reqId));
            Test.stopTest();

            Weave_Signature_Request__c r = request();
            System.assertEquals('Forced finalize failure', r.WriteBack_Errors__c, 'Error should be written to the request');
            System.assertNotEquals('Completed', r.Status__c, 'Request should not be completed on failure');
        }
    }
}
