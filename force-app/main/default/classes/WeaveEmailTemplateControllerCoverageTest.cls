@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CyclomaticComplexity,PMD.CognitiveComplexity,PMD.ApexDoc,PMD.NcssMethodCount')
@IsTest
private class WeaveEmailTemplateControllerCoverageTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            insert new Weave_Template_Config__c(
                Name = 'Cov Email Template', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Contact', Subject_Template__c = 'Subj',
                Template_Output_Type__c = 'Email'
            );
            insert new Weave_Template_Config__c(
                Name = 'Cov Doc Template', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Contact', Subject_Template__c = 'Doc',
                Template_Output_Type__c = 'Document'
            );
            insert new Contact(FirstName = 'Cov', LastName = 'Person', Email = 'cov@example.com');
            insert new Account(Name = 'Cov Account');
        }
    }

    private static GenericEmailSendRequest buildRequest(Id recordId) {
        GenericEmailSendRequest req = new GenericEmailSendRequest();
        req.templateId = [SELECT Id FROM Weave_Template_Config__c WHERE Name = 'Cov Email Template'].Id;
        req.recordId = recordId;
        req.subject = 'Recurring subject';
        req.htmlBody = '<p>Body</p>';
        req.toRecipients = new List<RecipientInputDTO>{ new RecipientInputDTO('Cov', 'cov@example.com', 'To') };
        return req;
    }

    private static String allDaysConfig(String startDate) {
        WeaveRecurringEmailJob.RecurringConfig cfg = new WeaveRecurringEmailJob.RecurringConfig();
        cfg.daysOfWeek = new List<String>{ 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' };
        cfg.timeOfDay = '09:00';
        cfg.startDate = startDate;
        cfg.endType = 'Never';
        return JSON.serialize(cfg);
    }

    // ── getAvailableTemplates / getTemplateDetails ────────────────────────────

    @IsTest
    static void getAvailableTemplates_excludesDocumentTemplates() {
        List<GenericEmailTemplateDTO> results;
        System.runAs(WeaveTestHelper.getTestUser()) {
            results = WeaveEmailTemplateController.getAvailableTemplates('Contact');
        }
        System.assertEquals(1, results.size(), 'Document templates must be excluded');
        System.assertEquals('Cov Email Template', results[0].name);
        System.assertEquals('Email', results[0].templateOutputType);
    }

    @IsTest
    static void getTemplateDetails_unknownId_throws() {
        Id fakeId = Weave_Template_Config__c.SObjectType.getDescribe().getKeyPrefix() + '000000000000AAA';
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try {
                WeaveEmailTemplateController.getTemplateDetails(fakeId);
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown, 'Unknown template Id should throw');
    }

    // ── getRelatedAttachments ─────────────────────────────────────────────────

    @IsTest
    static void getRelatedAttachments_withLinkedFile_mapsDto() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        System.runAs(u) {
            ContentVersion cv = new ContentVersion(
                Title = 'Cov File', PathOnClient = 'cov.txt', VersionData = Blob.valueOf('hello')
            );
            insert cv;
            Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
            insert new ContentDocumentLink(ContentDocumentId = docId, LinkedEntityId = c.Id, ShareType = 'V');

            List<DceEmailAttachmentDTO> attachments = WeaveEmailTemplateController.getRelatedAttachments(c.Id);
            System.assertEquals(1, attachments.size());
            System.assertEquals('Cov File', attachments[0].title);
            System.assertEquals(docId, attachments[0].contentDocumentId);
            System.assertEquals(cv.Id, attachments[0].contentVersionId);
            System.assertEquals('Related', attachments[0].source);
            System.assertEquals(true, attachments[0].selected);
        }
    }

    // ── scheduleEmail ─────────────────────────────────────────────────────────

    @IsTest
    static void scheduleEmail_futureTime_createsScheduledSend() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        Long futureMs = System.now().addDays(2).getTime();
        GenericEmailSendRequest req = buildRequest(c.Id);
        req.templateId = [SELECT Id FROM Weave_Template_Config__c WHERE Name = 'Cov Email Template'].Id;
        Id sendId;
        Test.startTest();
        System.runAs(u) {
            sendId = WeaveEmailTemplateController.scheduleEmail(req, futureMs);
        }
        Test.stopTest();
        System.assertNotEquals(null, sendId, 'Should return the scheduled send Id');
        System.assertEquals(1, [SELECT COUNT() FROM Weave_Scheduled_Send__c WHERE Id = :sendId]);
    }

    @IsTest
    static void scheduleEmail_pastTime_throws() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        Long pastMs = System.now().addDays(-1).getTime();
        Boolean thrown = false;
        System.runAs(u) {
            try {
                WeaveEmailTemplateController.scheduleEmail(buildRequest(c.Id), pastMs);
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown, 'Past scheduled time should throw');
    }

    @IsTest
    static void scheduleEmail_nullRequest_wrapsUnexpectedException() {
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try {
                WeaveEmailTemplateController.scheduleEmail(null, System.now().addDays(1).getTime());
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown, 'Null request should surface as AuraHandledException');
    }

    // ── scheduleRecurringEmail validation ─────────────────────────────────────

    @IsTest
    static void scheduleRecurringEmail_nullRequest_throws() {
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try {
                WeaveEmailTemplateController.scheduleRecurringEmail(null, allDaysConfig(String.valueOf(Date.today())));
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown);
    }

    @IsTest
    static void scheduleRecurringEmail_blankConfig_throws() {
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try {
                WeaveEmailTemplateController.scheduleRecurringEmail(buildRequest(null), '');
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown);
    }

    @IsTest
    static void scheduleRecurringEmail_invalidJson_throws() {
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try {
                WeaveEmailTemplateController.scheduleRecurringEmail(buildRequest(null), '{not json');
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown);
    }

    @IsTest
    static void scheduleRecurringEmail_noDays_throws() {
        WeaveRecurringEmailJob.RecurringConfig cfg = new WeaveRecurringEmailJob.RecurringConfig();
        cfg.daysOfWeek = new List<String>();
        cfg.startDate = String.valueOf(Date.today());
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try {
                WeaveEmailTemplateController.scheduleRecurringEmail(buildRequest(null), JSON.serialize(cfg));
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown);
    }

    @IsTest
    static void scheduleRecurringEmail_noStartDate_throws() {
        WeaveRecurringEmailJob.RecurringConfig cfg = new WeaveRecurringEmailJob.RecurringConfig();
        cfg.daysOfWeek = new List<String>{ 'Monday' };
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try {
                WeaveEmailTemplateController.scheduleRecurringEmail(buildRequest(null), JSON.serialize(cfg));
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown);
    }

    @IsTest
    static void scheduleRecurringEmail_unrecognisedDays_throwsNoOccurrence() {
        WeaveRecurringEmailJob.RecurringConfig cfg = new WeaveRecurringEmailJob.RecurringConfig();
        cfg.daysOfWeek = new List<String>{ 'Notaday' };
        cfg.startDate = String.valueOf(Date.today());
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try {
                WeaveEmailTemplateController.scheduleRecurringEmail(buildRequest(null), JSON.serialize(cfg));
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown, 'No upcoming occurrence for unknown day names');
    }

    // ── scheduleRecurringEmail success ────────────────────────────────────────

    @IsTest
    static void scheduleRecurringEmail_singleRecord_createsSendAndJob() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        Id sendId;
        System.runAs(u) {
            sendId = WeaveEmailTemplateController.scheduleRecurringEmail(
                buildRequest(c.Id), allDaysConfig(String.valueOf(Date.today())));
        }
        Weave_Scheduled_Send__c s = [
            SELECT Send_Type__c, Status__c, Record_Id__c, Job_Name__c, Filter_Clause__c
            FROM Weave_Scheduled_Send__c WHERE Id = :sendId
        ];
        System.assertEquals('Recurring', s.Send_Type__c);
        System.assertEquals('Pending', s.Status__c);
        System.assertEquals(1, [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name = :('WeaveRecurring-' + sendId)], 'Recurring job scheduled');
        System.assertEquals(String.valueOf(c.Id), s.Record_Id__c);
        System.assertEquals('Recurring: Recurring subject', s.Job_Name__c);
        System.assertEquals(null, s.Filter_Clause__c);
    }

    @IsTest
    static void scheduleRecurringEmail_bulk_keepsFilterAndBulkLabel() {
        User u = WeaveTestHelper.getTestUser();
        GenericEmailSendRequest req = buildRequest(null);
        req.subject = 'Bulk subject';
        WeaveRecurringEmailJob.RecurringConfig cfg = (WeaveRecurringEmailJob.RecurringConfig)
            JSON.deserialize(allDaysConfig(String.valueOf(Date.today())), WeaveRecurringEmailJob.RecurringConfig.class);
        cfg.filterClause = 'LastName = \'Person\'';
        Id sendId;
        System.runAs(u) {
            sendId = WeaveEmailTemplateController.scheduleRecurringEmail(req, JSON.serialize(cfg));
        }
        Weave_Scheduled_Send__c s = [
            SELECT Record_Id__c, Job_Name__c, Filter_Clause__c FROM Weave_Scheduled_Send__c WHERE Id = :sendId
        ];
        System.assertEquals(null, s.Record_Id__c);
        System.assertEquals('LastName = \'Person\'', s.Filter_Clause__c);
        System.assert(s.Job_Name__c.startsWith('Recurring (Bulk): '));
        System.assertEquals('Recurring (Bulk): Bulk subject', s.Job_Name__c);
    }

    @IsTest
    static void scheduleRecurringEmail_nullSubject_usesDefaultLabel() {
        User u = WeaveTestHelper.getTestUser();
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        GenericEmailSendRequest req = buildRequest(c.Id);
        req.subject = null;
        Id sendId;
        System.runAs(u) {
            sendId = WeaveEmailTemplateController.scheduleRecurringEmail(req, allDaysConfig(String.valueOf(Date.today())));
        }
        System.assertEquals('Recurring: Email', [SELECT Job_Name__c FROM Weave_Scheduled_Send__c WHERE Id = :sendId].Job_Name__c);
    }

    // ── getRecordSummary / getObjectApiNameFromRecordId ───────────────────────

    @IsTest
    static void getRecordSummary_account_returnsNameLabelAndObject() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        Map<String, String> summary;
        System.runAs(WeaveTestHelper.getTestUser()) {
            summary = WeaveEmailTemplateController.getRecordSummary(a.Id);
        }
        System.assertEquals('Account', summary.get('objectApiName'));
        System.assertEquals('Account', summary.get('objectLabel'));
        System.assertEquals('Cov Account', summary.get('recordName'));
    }

    @IsTest
    static void getObjectApiNameFromRecordId_account_returnsAccount() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        System.assertEquals('Account', WeaveEmailTemplateController.getObjectApiNameFromRecordId(a.Id));
    }

    // ── Segment delegation ────────────────────────────────────────────────────

    @IsTest
    static void segmentDelegation_previewAndResolve_returnData() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Recipient_Segment__c seg;
        Integer count;
        List<RecipientOptionDTO> opts;
        System.runAs(u) {
            seg = new Weave_Recipient_Segment__c(
                Name = 'Cov Seg', Object_API_Name__c = 'Contact', Email_Field_API_Name__c = 'Email',
                Name_Field_API_Name__c = 'Name', Status__c = 'Active'
            );
            insert seg;
            count = WeaveEmailTemplateController.previewSegmentCount(seg.Id);
            opts = WeaveEmailTemplateController.resolveSegmentRecipients(seg.Id);
        }
        System.assertEquals(1, count);
        System.assertEquals(1, opts.size());
        System.assertEquals('cov@example.com', opts[0].email);
        System.assertEquals('Cov Person', opts[0].name);
    }
}
