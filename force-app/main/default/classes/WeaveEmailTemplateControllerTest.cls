@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveEmailTemplateControllerTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name                     = 'Composer Test Template',
                Status__c                = 'Active',
                Parent_Object_API_Name__c = 'Contact',
                Subject_Template__c      = 'Test Subject',
                Allow_User_Edit_Before_Send__c = true,
                Store_Email_History__c   = false,
                Template_Output_Type__c  = 'Email'
            );
            insert t;

            insert new Weave_Template_Component__c(
                Weave_Template_Config__c = t.Id,
                Component_Type__c = 'HTML Block',
                Region__c = 'Body',
                Display_Order__c = 1,
                HTML_Output__c = '<p>Hello.</p>'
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

            Contact c = new Contact(FirstName = 'Test', LastName = 'Composer', Email = 'composer@example.com');
            insert c;
        }
    }

    // ── getAvailableTemplates ─────────────────────────────────────────────────

    @IsTest
    static void getAvailableTemplates_validObject_returnsList() {
        User u = WeaveTestHelper.getTestUser();
        List<GenericEmailTemplateDTO> results;
        System.runAs(u) {
            results = WeaveEmailTemplateController.getAvailableTemplates('Contact');
        }
        System.assertEquals(1, results.size(), 'Should return one active Contact template.');
        System.assertEquals('Composer Test Template', results[0].name);
    }

    @IsTest
    static void getAvailableTemplates_blankObject_throws() {
        try {
            WeaveEmailTemplateController.getAvailableTemplates('');
            System.assert(false, 'Should throw AuraHandledException for blank parentObject.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void getAvailableTemplates_invalidObject_throws() {
        try {
            WeaveEmailTemplateController.getAvailableTemplates('NonExistentObject__xyz');
            System.assert(false, 'Should throw AuraHandledException for invalid object.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    // ── getTemplateDetails ────────────────────────────────────────────────────

    @IsTest
    static void getTemplateDetails_validId_returnsDTO() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        GenericEmailTemplateDTO dto;
        System.runAs(u) {
            dto = WeaveEmailTemplateController.getTemplateDetails(t.Id);
        }
        System.assertEquals(t.Id, dto.id);
        System.assertEquals('Contact', dto.parentObjectApiName);
    }

    @IsTest
    static void getTemplateDetails_nullId_throws() {
        try {
            WeaveEmailTemplateController.getTemplateDetails(null);
            System.assert(false, 'Should throw for null templateId.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    // ── getRelatedAttachments ─────────────────────────────────────────────────

    @IsTest
    static void getRelatedAttachments_validRecord_returnsEmpty() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        List<DceEmailAttachmentDTO> attachments;
        System.runAs(u) {
            attachments = WeaveEmailTemplateController.getRelatedAttachments(c.Id);
        }
        System.assertNotEquals(null, attachments, 'Should return an empty list, not null.');
    }

    @IsTest
    static void getRelatedAttachments_nullId_throws() {
        try {
            WeaveEmailTemplateController.getRelatedAttachments(null);
            System.assert(false, 'Should throw for null recordId.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    // ── sendEmail (thin delegation) ───────────────────────────────────────────

    @IsTest
    static void sendEmail_validRequest_sendsSuccessfully() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];

        GenericEmailSendRequest req = new GenericEmailSendRequest();
        req.templateId   = t.Id;
        req.recordId     = c.Id;
        req.subject      = 'Test';
        req.htmlBody     = '<p>Hi</p>';
        req.toRecipients = new List<RecipientInputDTO>{ new RecipientInputDTO('Test', 'composer@example.com', 'To') };

        Test.startTest();
        DceEmailSendResultDTO result;
        System.runAs(u) {
            result = WeaveEmailTemplateController.sendEmail(req);
        }
        Test.stopTest();

        System.assertEquals(true, result.success, 'Send should succeed.');
    }

    // ── scheduleEmail ─────────────────────────────────────────────────────────

    @IsTest
    static void scheduleEmail_nullScheduledAt_throws() {
        GenericEmailSendRequest req = new GenericEmailSendRequest();
        req.subject  = 'Test';
        req.htmlBody = '<p>Body</p>';
        try {
            WeaveEmailTemplateController.scheduleEmail(req, null);
            System.assert(false, 'Should throw for null scheduledAtMs.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    // ── getRecordSummary ──────────────────────────────────────────────────────

    @IsTest
    static void getRecordSummary_validContact_returnsSummary() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        Map<String, String> summary;
        System.runAs(u) {
            summary = WeaveEmailTemplateController.getRecordSummary(c.Id);
        }
        System.assertEquals('Contact', summary.get('objectApiName'));
    }

    @IsTest
    static void getRecordSummary_nullId_throws() {
        try {
            WeaveEmailTemplateController.getRecordSummary(null);
            System.assert(false, 'Should throw for null recordId.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    // ── getObjectApiNameFromRecordId ──────────────────────────────────────────

    @IsTest
    static void getObjectApiNameFromRecordId_contactId_returnsContact() {
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        String apiName = WeaveEmailTemplateController.getObjectApiNameFromRecordId(c.Id);
        System.assertEquals('Contact', apiName);
    }

    @IsTest
    static void getObjectApiNameFromRecordId_nullId_throws() {
        try {
            WeaveEmailTemplateController.getObjectApiNameFromRecordId(null);
            System.assert(false, 'Should throw for null recordId.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    // ── Delegation pass-throughs ──────────────────────────────────────────────

    @IsTest
    static void getActiveSegments_delegatesToController() {
        User u = WeaveTestHelper.getTestUser();
        List<Weave_Recipient_Segment__c> segs;
        System.runAs(u) {
            segs = WeaveEmailTemplateController.getActiveSegments('Contact');
        }
        System.assertNotEquals(null, segs);
    }

    @IsTest
    static void getRecipientOptions_delegatesToResolver() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        List<RecipientOptionDTO> opts;
        System.runAs(u) {
            opts = WeaveEmailTemplateController.getRecipientOptions(t.Id, c.Id);
        }
        System.assertNotEquals(null, opts);
    }

    @IsTest
    static void renderEmail_delegatesToRenderer() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        WeaveEmailTemplateRenderer.RenderedEmailDTO rendered;
        System.runAs(u) {
            rendered = WeaveEmailTemplateController.renderEmail(t.Id, c.Id);
        }
        System.assertNotEquals(null, rendered);
    }

    @IsTest
    static void generatePdf_delegatesToPdfController() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        String docId;
        System.runAs(u) {
            docId = WeaveEmailTemplateController.generatePdf(t.Id, c.Id);
        }
        System.assertNotEquals(null, docId);
    }

    @IsTest
    static void generateCombinedPdf_delegatesToPdfController() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        String docId;
        System.runAs(u) {
            docId = WeaveEmailTemplateController.generateCombinedPdf(
                new List<Id>{ t.Id }, new List<Id>{ c.Id }, 'Test PDF'
            );
        }
        System.assertNotEquals(null, docId);
    }
}
