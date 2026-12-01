/**
 * Additional coverage for WeaveTemplateBuilderController: scheduled sends, bulk sends,
 * scheduler management, brand/file helpers and validation/error paths.
 * Complements WeaveTemplateBuilderControllerTest.
 */
@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs,PMD.ApexDoc,PMD.CyclomaticComplexity,PMD.NcssMethodCount,PMD.NcssTypeCount')
@IsTest
private class WeaveTplBuilderCtrlCoverageTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    // ── helpers ──────────────────────────────────────────────────────────────

    private static Weave_Template_Config__c insertTemplate(User u, String name, String outputType) {
        WeaveTemplateSecurityService.enableManagementForTest();
        Weave_Template_Config__c t = new Weave_Template_Config__c(
            Name = name, Status__c = 'Active',
            Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'Subject'
        );
        if (outputType != null) {
            t.Template_Output_Type__c = outputType;
        }
        System.runAs(u) {
            insert t;
        }
        return t;
    }

    private static Weave_Scheduled_Send__c insertSend(User u, Id templateId, String status, String jobName) {
        Weave_Scheduled_Send__c s = new Weave_Scheduled_Send__c(
            Template__c = templateId, Status__c = status,
            Send_Type__c = 'Bulk', Output_Type__c = 'Email',
            Scheduled_At__c = DateTime.now().addDays(2), Job_Name__c = jobName
        );
        System.runAs(u) {
            insert s;
        }
        return s;
    }

    private static String futureIso() {
        return Datetime.now().addDays(3).formatGmt('yyyy-MM-dd\'T\'HH:mm:ss');
    }

    // AuraHandledException.getMessage() returns a generic message inside tests unless setMessage()
    // is called, so we assert that the expected exception type was thrown for the guarded path.
    private static void assertAuraThrown(String actualMessage) {
        System.assertNotEquals(null, actualMessage, 'Expected an AuraHandledException to be thrown.');
    }

    // ── createScheduledSend validation ───────────────────────────────────────

    @IsTest
    static void createScheduledSend_blankSendType_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'CS Blank Type', null);
        String msg;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.createScheduledSend(t.Id, futureIso(), '', null, null, 'Email');
            } catch (AuraHandledException e) {
                msg = e.getMessage();
            }
        }
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void createScheduledSend_individualNoRecord_hasMessage() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'CS Individual', null);
        String msg;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.createScheduledSend(t.Id, futureIso(), 'Individual', null, null, null);
            } catch (AuraHandledException e) {
                msg = e.getMessage();
            }
        }
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void createScheduledSend_pastDate_hasMessage() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'CS Past', null);
        String msg;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.createScheduledSend(t.Id, '2020-01-01T10:00:00', 'Bulk', null, null, 'Email');
            } catch (AuraHandledException e) {
                msg = e.getMessage();
            }
        }
        Test.stopTest();
        assertAuraThrown(msg);
    }

    // ── getScheduledSends mapping ────────────────────────────────────────────

    @IsTest
    static void getScheduledSends_mapsAllFields() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Mapped Sends', null);
        Weave_Scheduled_Send__c s = new Weave_Scheduled_Send__c(
            Template__c = t.Id, Status__c = 'Pending', Send_Type__c = 'Individual',
            Output_Type__c = 'PDF', Scheduled_At__c = DateTime.now().addDays(1),
            Filter_Clause__c = 'Name != null', Record_Id__c = '001000000000001AAA',
            Job_Name__c = 'JobX', Records_Targeted__c = 10, Records_Sent__c = 7,
            Records_Failed__c = 3, Error_Detail__c = 'boom'
        );
        System.runAs(u) {
            insert s;
        }
        List<WeaveBuilderDTOs.WeaveScheduledSendDTO> rows;
        Test.startTest();
        System.runAs(u) {
            rows = WeaveTemplateBuilderController.getScheduledSends(t.Id);
        }
        Test.stopTest();
        System.assertEquals(1, rows.size(), 'One send expected.');
        System.assertEquals('Pending', rows[0].status);
        System.assertEquals('Individual', rows[0].sendType);
        System.assertEquals('PDF', rows[0].outputType);
        System.assertEquals('Name != null', rows[0].filterClause);
        System.assertEquals('JobX', rows[0].jobName);
        System.assertEquals(10, rows[0].recordsTargeted);
        System.assertEquals(7, rows[0].recordsSent);
        System.assertEquals(3, rows[0].recordsFailed);
        System.assertEquals('boom', rows[0].errorDetail);
        System.assertNotEquals(null, rows[0].scheduledAt);
    }

    // ── cancelScheduledSend ──────────────────────────────────────────────────

    @IsTest
    static void cancelScheduledSend_notPending_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Cancel NotPending', null);
        Weave_Scheduled_Send__c s = insertSend(u, t.Id, 'Sent', null);
        String msg;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.cancelScheduledSend(s.Id);
            } catch (AuraHandledException e) {
                msg = e.getMessage();
            }
        }
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void cancelScheduledSend_pendingNoJob_setsCancelled() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Cancel Pending', null);
        Weave_Scheduled_Send__c s = insertSend(u, t.Id, 'Pending', null);
        Test.startTest();
        System.runAs(u) {
            WeaveTemplateBuilderController.cancelScheduledSend(s.Id);
        }
        Test.stopTest();
        System.assertEquals('Cancelled', [SELECT Status__c FROM Weave_Scheduled_Send__c WHERE Id = :s.Id].Status__c);
    }

    @IsTest
    static void cancelScheduledSend_pendingWithScheduledJob_abortsJob() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Cancel Job', null);
        Weave_Scheduled_Send__c s = insertSend(u, t.Id, 'Pending', null);
        String jobName = 'WeaveCancelTest_' + s.Id;
        System.runAs(u) {
            System.schedule(jobName, '0 0 3 1 1 ? 2099', new WeaveScheduledEmailJob(s.Id));
            Weave_Scheduled_Send__c upd = new Weave_Scheduled_Send__c(Id = s.Id, Job_Name__c = jobName);
            update upd;
        }
        Test.startTest();
        System.runAs(u) {
            WeaveTemplateBuilderController.cancelScheduledSend(s.Id);
        }
        Test.stopTest();
        System.assertEquals('Cancelled', [SELECT Status__c FROM Weave_Scheduled_Send__c WHERE Id = :s.Id].Status__c);
        System.assertEquals(0, [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name = :jobName], 'Job should be aborted.');
    }

    // ── sendScheduledSendNow ─────────────────────────────────────────────────

    @IsTest
    static void sendScheduledSendNow_nullId_throws() {
        String msg;
        Test.startTest();
        try {
            WeaveTemplateBuilderController.sendScheduledSendNow(null);
        } catch (AuraHandledException e) {
            msg = e.getMessage();
        }
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void sendScheduledSendNow_notFound_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Now NotFound', null);
        Weave_Scheduled_Send__c s = insertSend(u, t.Id, 'Pending', null);
        System.runAs(u) {
            delete s;
        }
        String msg;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.sendScheduledSendNow(s.Id);
            } catch (AuraHandledException e) {
                msg = e.getMessage();
            }
        }
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void sendScheduledSendNow_notPending_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Now NotPending', null);
        Weave_Scheduled_Send__c s = insertSend(u, t.Id, 'Cancelled', null);
        String msg;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.sendScheduledSendNow(s.Id);
            } catch (AuraHandledException e) {
                msg = e.getMessage();
            }
        }
        Test.stopTest();
        assertAuraThrown(msg);
    }

    // ── getBulkSends mapping ─────────────────────────────────────────────────

    @IsTest
    static void getBulkSends_mapsTemplateNames() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Bulk Mapped', null);
        Weave_Scheduled_Send__c s = new Weave_Scheduled_Send__c(
            Template__c = t.Id, Email_Template__c = t.Id, Status__c = 'Pending',
            Send_Type__c = 'Recurring', Output_Type__c = 'Email',
            Scheduled_At__c = DateTime.now().addDays(1),
            Filter_Conditions__c = '[]', Filter_Clause__c = 'Name != null',
            Records_Targeted__c = 5, Records_Sent__c = 4, Records_Failed__c = 1, Error_Detail__c = 'err'
        );
        System.runAs(u) {
            insert s;
        }
        List<WeaveBuilderDTOs.WeaveScheduledSendDTO> rows;
        Test.startTest();
        System.runAs(u) {
            rows = WeaveTemplateBuilderController.getBulkSends();
        }
        Test.stopTest();
        System.assertEquals(1, rows.size());
        System.assertEquals('Bulk Mapped', rows[0].templateName);
        System.assertEquals('Bulk Mapped', rows[0].emailTemplateName);
        System.assertEquals('Account', rows[0].objectApiName);
        System.assertEquals('Recurring', rows[0].sendType);
        System.assertEquals(5, rows[0].recordsTargeted);
        System.assertEquals(4, rows[0].recordsSent);
        System.assertEquals(1, rows[0].recordsFailed);
        System.assertEquals('[]', rows[0].filterConditions);
    }

    // ── countBulkSendRecords ─────────────────────────────────────────────────

    @IsTest
    static void countBulkSendRecords_unknownObject_throws() {
        String msg;
        Test.startTest();
        try {
            WeaveTemplateBuilderController.countBulkSendRecords('Not_A_Real_Object__c', null);
        } catch (AuraHandledException e) {
            msg = e.getMessage();
        }
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void countBulkSendRecords_badFilterJson_throwsCouldNotCount() {
        User u = WeaveTestHelper.getTestUser();
        String msg;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.countBulkSendRecords('Account', '{not valid json');
            } catch (AuraHandledException e) {
                msg = e.getMessage();
            }
        }
        Test.stopTest();
        System.assertNotEquals(null, msg, 'Invalid filter JSON should surface an AuraHandledException.');
    }

    // ── createBulkSend ───────────────────────────────────────────────────────

    private static String bulkJson(Id templateId, String mode, String scheduledAt, String recurringJson) {
        WeaveBuilderDTOs.WeaveBulkSendDTO dto = new WeaveBuilderDTOs.WeaveBulkSendDTO();
        dto.templateId = templateId;
        dto.scheduleMode = mode;
        dto.scheduledAt = scheduledAt;
        dto.recurringConfigJson = recurringJson;
        return JSON.serialize(dto);
    }

    private static String createBulkSendError(User u, String json) {
        String msg;
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.createBulkSend(json);
            } catch (AuraHandledException e) {
                msg = e.getMessage();
            }
        }
        return msg;
    }

    @IsTest
    static void createBulkSend_invalidJson_throws() {
        User u = WeaveTestHelper.getTestUser();
        Test.startTest();
        String msg = createBulkSendError(u, '[[not json');
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void createBulkSend_noTemplate_throws() {
        User u = WeaveTestHelper.getTestUser();
        Test.startTest();
        String msg = createBulkSendError(u, bulkJson(null, 'once', futureIso(), null));
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void createBulkSend_templateNotFound_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Bulk Gone', null);
        System.runAs(u) {
            delete t;
        }
        Test.startTest();
        String msg = createBulkSendError(u, bulkJson(t.Id, 'once', futureIso(), null));
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void createBulkSend_once_missingTime_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Bulk NoTime', null);
        Test.startTest();
        String msg = createBulkSendError(u, bulkJson(t.Id, 'once', null, null));
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void createBulkSend_once_badFormat_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Bulk BadFmt', null);
        Test.startTest();
        String msg = createBulkSendError(u, bulkJson(t.Id, 'once', 'garbage', null));
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void createBulkSend_once_past_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Bulk Past', null);
        Test.startTest();
        String msg = createBulkSendError(u, bulkJson(t.Id, 'once', '2020-01-01T10:00', null));
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void createBulkSend_recurring_missingConfig_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Bulk RecNoCfg', null);
        Test.startTest();
        String msg = createBulkSendError(u, bulkJson(t.Id, 'recurring', null, null));
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void createBulkSend_recurring_noDays_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Bulk RecNoDays', null);
        WeaveRecurringEmailJob.RecurringConfig cfg = new WeaveRecurringEmailJob.RecurringConfig();
        cfg.daysOfWeek = new List<String>();
        cfg.startDate = String.valueOf(Date.today());
        cfg.timeOfDay = '09:00';
        Test.startTest();
        String msg = createBulkSendError(u, bulkJson(t.Id, 'recurring', null, JSON.serialize(cfg)));
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void createBulkSend_recurring_noStartDate_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Bulk RecNoStart', null);
        WeaveRecurringEmailJob.RecurringConfig cfg = new WeaveRecurringEmailJob.RecurringConfig();
        cfg.daysOfWeek = new List<String>{ 'Mon' };
        cfg.timeOfDay = '09:00';
        Test.startTest();
        String msg = createBulkSendError(u, bulkJson(t.Id, 'recurring', null, JSON.serialize(cfg)));
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void createBulkSend_recurring_valid_createsPendingRecord() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Bulk RecOK', null);
        WeaveRecurringEmailJob.RecurringConfig cfg = new WeaveRecurringEmailJob.RecurringConfig();
        cfg.daysOfWeek = new List<String>{ 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun' };
        cfg.startDate = String.valueOf(Date.today().addDays(1));
        cfg.timeOfDay = '09:00';
        cfg.endType = 'never';
        Id recId;
        Test.startTest();
        System.runAs(u) {
            recId = WeaveTemplateBuilderController.createBulkSend(bulkJson(t.Id, 'recurring', null, JSON.serialize(cfg)));
        }
        // Query before stopTest(): stopTest() would execute the scheduled job and change the status.
        Weave_Scheduled_Send__c rec = [
            SELECT Send_Type__c, Status__c, Output_Type__c, Batch_Size__c, Recurring_Config__c
            FROM Weave_Scheduled_Send__c WHERE Id = :recId
        ];
        Test.stopTest();
        System.assertEquals('Recurring', rec.Send_Type__c);
        System.assertEquals('Pending', rec.Status__c);
        System.assertEquals('Email', rec.Output_Type__c, 'Output type defaults to Email.');
        System.assertEquals(20, rec.Batch_Size__c, 'Batch size defaults to 20.');
        System.assertNotEquals(null, rec.Recurring_Config__c);
    }

    // ── getActiveEmailTemplates ──────────────────────────────────────────────

    @IsTest
    static void getActiveEmailTemplates_returnsOnlyActiveEmail() {
        User u = WeaveTestHelper.getTestUser();
        insertTemplate(u, 'Active Email Tmpl', 'Email');
        insertTemplate(u, 'Active Doc Tmpl', 'Document');
        List<WeaveBuilderDTOs.WeaveBuilderTemplateSummaryDTO> rows;
        Test.startTest();
        System.runAs(u) {
            rows = WeaveTemplateBuilderController.getActiveEmailTemplates();
        }
        Test.stopTest();
        Set<String> names = new Set<String>();
        for (WeaveBuilderDTOs.WeaveBuilderTemplateSummaryDTO r : rows) {
            names.add(r.name);
            System.assertEquals('Email', r.templateOutputType);
        }
        System.assert(names.contains('Active Email Tmpl'), 'Email template expected.');
        System.assert(!names.contains('Active Doc Tmpl'), 'Document template must be excluded.');
    }

    // ── Scheduler management ─────────────────────────────────────────────────

    @IsTest
    static void getSchedulerStatus_inactiveByDefault() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateBuilderController.SchedulerStatusDTO dto;
        Test.startTest();
        System.runAs(u) {
            dto = WeaveTemplateBuilderController.getSchedulerStatus();
        }
        Test.stopTest();
        System.assertEquals(false, dto.isActive);
        System.assertEquals(null, dto.jobId);
        System.assertEquals(null, dto.frequency);
    }

    @IsTest
    static void deactivateScheduler_notActive_throws() {
        User u = WeaveTestHelper.getTestUser();
        String msg;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.deactivateScheduler();
            } catch (AuraHandledException e) {
                msg = e.getMessage();
            }
        }
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void activateScheduler_invalidFrequency_throws() {
        User u = WeaveTestHelper.getTestUser();
        String msg;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.activateScheduler('every_blue_moon');
            } catch (AuraHandledException e) {
                msg = e.getMessage();
            }
        }
        Test.stopTest();
        assertAuraThrown(msg);
    }

    @IsTest
    static void activateScheduler_hourly_thenDeactivate() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateBuilderController.SchedulerStatusDTO dto;
        Test.startTest();
        System.runAs(u) {
            dto = WeaveTemplateBuilderController.activateScheduler('every_hour');
        }
        System.assertEquals(true, dto.isActive, 'Scheduler should be active.');
        System.assertEquals('every_hour', dto.frequency);
        System.assertEquals('0 0 * * * ?', dto.cronExpression);
        System.runAs(u) {
            WeaveTemplateBuilderController.deactivateScheduler();
            dto = WeaveTemplateBuilderController.getSchedulerStatus();
        }
        Test.stopTest();
        System.assertEquals(false, dto.isActive, 'Scheduler should be inactive after deactivation.');
    }

    @IsTest
    static void activateScheduler_singleJobFrequencies_detectLabels() {
        User u = WeaveTestHelper.getTestUser();
        Map<String, String> expected = new Map<String, String>{
            'every_6_hours'  => 'every_6_hours',
            'every_12_hours' => 'every_12_hours',
            'daily'          => 'daily'
        };
        Test.startTest();
        for (String freq : expected.keySet()) {
            WeaveTemplateBuilderController.SchedulerStatusDTO dto;
            System.runAs(u) {
                dto = WeaveTemplateBuilderController.activateScheduler(freq);
            }
            System.assertEquals(expected.get(freq), dto.frequency, 'Frequency label for ' + freq);
        }
        Test.stopTest();
    }

    @IsTest
    static void activateScheduler_multiJobFrequencies_detectLabels() {
        User u = WeaveTestHelper.getTestUser();
        Map<String, String> expected = new Map<String, String>{
            'every_5_min'  => 'every_5_min',
            'every_10_min' => 'every_10_min',
            'every_15_min' => 'every_15_min',
            'every_30_min' => 'every_30_min'
        };
        Test.startTest();
        for (String freq : expected.keySet()) {
            WeaveTemplateBuilderController.SchedulerStatusDTO dto;
            System.runAs(u) {
                dto = WeaveTemplateBuilderController.activateScheduler(freq);
            }
            System.assertEquals(expected.get(freq), dto.frequency, 'Frequency label for ' + freq);
        }
        Test.stopTest();
    }

    // ── Template / preview error paths ───────────────────────────────────────

    @IsTest
    static void cloneTemplate_invalidTemplate_throwsAuraHandled() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Clone Gone', null);
        System.runAs(u) {
            delete t;
        }
        Boolean thrown = false;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.cloneTemplate(t.Id, 'Copy', 'Copy_Api', 'Email');
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        Test.stopTest();
        System.assert(thrown, 'Cloning a missing template must throw AuraHandledException.');
    }

    @IsTest
    static void previewTemplatePdf_missingTemplate_throwsGenericMessage() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'PDF Gone', null);
        System.runAs(u) {
            delete t;
        }
        String msg;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.previewTemplatePdf(t.Id, null);
            } catch (AuraHandledException e) {
                msg = e.getMessage();
            }
        }
        Test.stopTest();
        System.assertNotEquals(null, msg, 'An AuraHandledException is expected.');
    }

    @IsTest
    static void sendTestEmail_missingRecord_throws() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Test Email Tmpl', null);
        String msg;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.sendTestEmail(t.Id, null);
            } catch (AuraHandledException e) {
                msg = e.getMessage();
            }
        }
        Test.stopTest();
        assertAuraThrown(msg);
    }

    // ── Files / brands ───────────────────────────────────────────────────────

    @IsTest
    static void getTemplateFiles_imageAndAttachment_filtersByType() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Files Tmpl', null);
        ContentVersion png = new ContentVersion(Title = 'logo', PathOnClient = 'logo.png', VersionData = Blob.valueOf('png'));
        ContentVersion pdf = new ContentVersion(Title = 'terms', PathOnClient = 'terms.pdf', VersionData = Blob.valueOf('pdf'));
        System.runAs(u) {
            insert new List<ContentVersion>{ png, pdf };
        }
        List<ContentVersion> cvs = [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id IN :new List<Id>{ png.Id, pdf.Id }];
        List<ContentDocumentLink> links = new List<ContentDocumentLink>();
        for (ContentVersion cv : cvs) {
            links.add(new ContentDocumentLink(ContentDocumentId = cv.ContentDocumentId, LinkedEntityId = t.Id, ShareType = 'V'));
        }
        System.runAs(u) {
            insert links;
        }
        List<Map<String, String>> images;
        List<Map<String, String>> attachments;
        Test.startTest();
        System.runAs(u) {
            images = WeaveTemplateBuilderController.getTemplateFiles(t.Id, 'image');
            attachments = WeaveTemplateBuilderController.getTemplateFiles(t.Id, 'attachment');
        }
        Test.stopTest();
        System.assertEquals(1, images.size(), 'One image expected.');
        System.assertEquals('logo', images[0].get('title'));
        System.assertEquals(1, attachments.size(), 'One attachment expected.');
        System.assertEquals('terms', attachments[0].get('title'));
    }

    @IsTest
    static void deleteTemplateFile_removesDocument() {
        User u = WeaveTestHelper.getTestUser();
        ContentVersion cv = new ContentVersion(Title = 'del', PathOnClient = 'del.txt', VersionData = Blob.valueOf('x'));
        System.runAs(u) {
            insert cv;
        }
        Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
        Test.startTest();
        System.runAs(u) {
            WeaveTemplateBuilderController.deleteTemplateFile(docId);
        }
        Test.stopTest();
        System.assertEquals(0, [SELECT COUNT() FROM ContentDocument WHERE Id = :docId]);
    }

    @IsTest
    static void getBrandFiles_noFiles_returnsEmpty() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        Weave_Brand__c b = new Weave_Brand__c(Name = 'Files Brand');
        System.runAs(u) {
            insert b;
        }
        List<Map<String, String>> files;
        Test.startTest();
        System.runAs(u) {
            files = WeaveTemplateBuilderController.getBrandFiles(b.Id);
        }
        Test.stopTest();
        System.assertEquals(0, files.size());
    }

    @IsTest
    static void loadBrand_returnsBrand() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        Weave_Brand__c b = new Weave_Brand__c(Name = 'Load Brand');
        System.runAs(u) {
            insert b;
        }
        WeaveBuilderDTOs.WeaveBrandDTO dto;
        Test.startTest();
        System.runAs(u) {
            dto = WeaveTemplateBuilderController.loadBrand(b.Id);
        }
        Test.stopTest();
        System.assertEquals(b.Id, dto.id);
        System.assertEquals('Load Brand', dto.name);
    }

    // ── Data source / validation passthroughs ────────────────────────────────

    @IsTest
    static void getAvailableFlows_returnsList() {
        User u = WeaveTestHelper.getTestUser();
        List<FlowVariableResolver.FlowSummary> flows;
        Test.startTest();
        System.runAs(u) {
            flows = WeaveTemplateBuilderController.getAvailableFlows();
        }
        Test.stopTest();
        System.assertNotEquals(null, flows);
    }

    @IsTest
    static void getDataCloudConnectors_doesNotThrowUnexpected() {
        User u = WeaveTestHelper.getTestUser();
        Test.startTest();
        System.runAs(u) {
            try {
                List<DataCloudConnectorService.ConnectorObject> res = WeaveTemplateBuilderController.getDataCloudConnectors();
                System.assertNotEquals(null, res);
            } catch (AuraHandledException e) {
                System.assert(e.getMessage().contains('Data Cloud'), 'Error should be the wrapped Data Cloud message.');
            }
        }
        Test.stopTest();
    }

    @IsTest
    static void getDataCloudAttributes_doesNotThrowUnexpected() {
        User u = WeaveTestHelper.getTestUser();
        Test.startTest();
        System.runAs(u) {
            try {
                List<DataCloudConnectorService.ConnectorAttribute> res = WeaveTemplateBuilderController.getDataCloudAttributes('Some_Object__dlm');
                System.assertNotEquals(null, res);
            } catch (AuraHandledException e) {
                System.assert(e.getMessage().contains('Some_Object__dlm'), 'Error should name the object.');
            }
        }
        Test.stopTest();
    }

    @IsTest
    static void validateTemplateMergeFields_returnsResult() {
        User u = WeaveTestHelper.getTestUser();
        MergeFieldValidator.ValidationResult res;
        Test.startTest();
        System.runAs(u) {
            res = WeaveTemplateBuilderController.validateTemplateMergeFields('Hello {{Parent.Name}}', 'Account');
        }
        Test.stopTest();
        System.assertNotEquals(null, res);
    }

    // ── success paths (Template__c is non-updateable: only Job_Name__c is re-sent) ──

    @IsTest
    static void createScheduledSend_bulk_createsRecordAndJobName() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Sched OK', null);
        Id sendId;
        System.runAs(u) {
            sendId = WeaveTemplateBuilderController.createScheduledSend(t.Id, futureIso(), 'Bulk', null, null, 'Email');
        }
        System.runAs(u) {
            Weave_Scheduled_Send__c r = [SELECT Status__c, Send_Type__c, Job_Name__c FROM Weave_Scheduled_Send__c WHERE Id = :sendId];
            System.assertEquals('Pending', r.Status__c);
            System.assertEquals('Bulk', r.Send_Type__c);
            System.assert(r.Job_Name__c.startsWith('WeaveSend_'), r.Job_Name__c);
        }
    }

    @IsTest
    static void createBulkSend_once_createsRecordAndJobName() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = insertTemplate(u, 'Bulk Once OK', null);
        Id sendId;
        System.runAs(u) {
            sendId = WeaveTemplateBuilderController.createBulkSend(bulkJson(t.Id, 'once', futureIso(), null));
        }
        System.runAs(u) {
            Weave_Scheduled_Send__c r = [SELECT Status__c, Job_Name__c FROM Weave_Scheduled_Send__c WHERE Id = :sendId];
            System.assertEquals('Pending', r.Status__c);
            System.assert(r.Job_Name__c.startsWith('WeaveBulk_'), r.Job_Name__c);
        }
    }
}
