@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveTemplateBuilderControllerTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    @IsTest
    static void saveTemplate_delegatesToService() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'Controller Test Template';
        dto.parentObjectApiName = 'Account';
        dto.status = 'Draft';
        String templateJson = JSON.serialize(dto);

        Test.startTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO result;
        System.runAs(u) {
            result = WeaveTemplateBuilderController.saveTemplate(templateJson);
        }
        Test.stopTest();

        System.assertNotEquals(null, result.id, 'Template should be created via controller.');
        System.assertNotEquals(null, result.apiName, 'API name should be generated.');
    }

    @IsTest
    static void loadTemplate_returnsFullDTO() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'Load Controller Test';
        dto.parentObjectApiName = 'Account';
        dto.status = 'Draft';
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderController.saveTemplate(JSON.serialize(dto));
        }

        Test.startTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO loaded;
        System.runAs(u) {
            loaded = WeaveTemplateBuilderController.loadTemplate(saved.id);
        }
        Test.stopTest();

        System.assertEquals(saved.id, loaded.id, 'Loaded template Id should match.');
        System.assertEquals('Account', loaded.parentObjectApiName, 'Parent object should be preserved.');
    }

    @IsTest
    static void deleteTemplate_removesRecord() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'Delete Controller Test';
        dto.parentObjectApiName = 'Account';
        dto.status = 'Draft';
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderController.saveTemplate(JSON.serialize(dto));
        }

        Test.startTest();
        System.runAs(u) {
            WeaveTemplateBuilderController.deleteTemplate(saved.id);
        }
        Test.stopTest();

        List<Weave_Template_Config__c> remaining = [SELECT Id FROM Weave_Template_Config__c WHERE Id = :saved.id];
        System.assertEquals(0, remaining.size(), 'Template should be deleted.');
    }

    @IsTest
    static void getTemplates_returnsList() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'List Controller Test';
        dto.parentObjectApiName = 'Account';
        System.runAs(u) {
            WeaveTemplateBuilderController.saveTemplate(JSON.serialize(dto));
        }

        Test.startTest();
        List<WeaveBuilderDTOs.WeaveBuilderTemplateSummaryDTO> templates;
        System.runAs(u) {
            templates = WeaveTemplateBuilderController.getTemplates();
        }
        Test.stopTest();

        System.assert(templates.size() >= 1, 'At least one template should be returned.');
    }

    @IsTest
    static void getAvailableObjects_returnsObjects() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        List<WeaveBuilderDTOs.WeaveBuilderObjectDTO> objects = WeaveTemplateBuilderController.getAvailableObjects();
        Test.stopTest();

        System.assert(!objects.isEmpty(), 'Available objects list should not be empty.');
    }

    @IsTest
    static void getFieldsForObject_returnsFields() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        List<WeaveBuilderDTOs.WeaveBuilderFieldDTO> fields = WeaveTemplateBuilderController.getFieldsForObject('Account');
        Test.stopTest();

        System.assert(!fields.isEmpty(), 'Account fields should be returned.');
    }

    @IsTest
    static void getUpdateableFieldsForObject_returnsFields() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        List<WeaveBuilderDTOs.WeaveBuilderFieldDTO> fields = WeaveTemplateBuilderController.getUpdateableFieldsForObject('Account');
        Test.stopTest();

        System.assert(!fields.isEmpty(), 'Updateable fields should be returned.');
    }

    @IsTest
    static void getRelationshipFields_returnsFields() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        List<WeaveBuilderDTOs.WeaveBuilderFieldDTO> fields = WeaveTemplateBuilderController.getRelationshipFields('Contact');
        Test.stopTest();

        System.assert(!fields.isEmpty(), 'Contact relationship fields should be returned.');
    }

    @IsTest
    static void saveTemplate_invalidJson_throws() {
        Test.startTest();
        try {
            WeaveTemplateBuilderController.saveTemplate('{ invalid json }');
            System.assert(false, 'Expected an exception for invalid JSON.');
        } catch (Exception e) {
            System.assert(true, 'Exception expected for malformed input.');
        }
        Test.stopTest();
    }

    @IsTest
    static void getOrgWideEmailAddresses_returnsAddresses() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        List<WeaveBuilderDTOs.WeaveOrgWideEmailDTO> addresses = WeaveTemplateBuilderController.getOrgWideEmailAddresses();
        Test.stopTest();
        System.assertNotEquals(null, addresses);
    }

    @IsTest
    static void getRelatedObjectsForQuery_returnsObjects() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        List<WeaveBuilderDTOs.WeaveBuilderObjectDTO> objects = WeaveTemplateBuilderController.getRelatedObjectsForQuery('Account');
        Test.stopTest();
        System.assertNotEquals(null, objects);
    }

    @IsTest
    static void getLookupFieldsForChildObject_returnsFields() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        List<WeaveBuilderDTOs.WeaveBuilderFieldDTO> fields = WeaveTemplateBuilderController.getLookupFieldsForChildObject('Contact', 'Account');
        Test.stopTest();
        System.assertNotEquals(null, fields);
    }

    @IsTest
    static void cloneTemplate_validTemplate_returnsNewId() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'Clone Source Template';
        dto.parentObjectApiName = 'Account';
        dto.status = 'Draft';
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderController.saveTemplate(JSON.serialize(dto));
        }

        Test.startTest();
        Id clonedId;
        System.runAs(u) {
            clonedId = WeaveTemplateBuilderController.cloneTemplate(saved.id, 'Cloned Template', 'Cloned_API', 'Email');
        }
        Test.stopTest();

        System.assertNotEquals(null, clonedId, 'Cloned template Id should not be null.');
        System.assertNotEquals(saved.id, clonedId, 'Clone should be a different record.');
    }

    @IsTest
    static void getBrands_returnsList() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        List<WeaveBuilderDTOs.WeaveBrandSummaryDTO> brands;
        Test.startTest();
        System.runAs(u) {
            brands = WeaveTemplateBuilderController.getBrands();
        }
        Test.stopTest();
        System.assertNotEquals(null, brands);
    }

    @IsTest
    static void saveBrand_validJson_returnsBrand() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBrandDTO dto = new WeaveBuilderDTOs.WeaveBrandDTO();
        dto.name = 'Controller Test Brand';
        dto.primaryColor = '#000000';

        Test.startTest();
        WeaveBuilderDTOs.WeaveBrandDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderController.saveBrand(JSON.serialize(dto));
        }
        Test.stopTest();

        System.assertNotEquals(null, saved.id, 'Brand should be created.');
    }

    @IsTest
    static void deleteBrand_removesRecord() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBrandDTO dto = new WeaveBuilderDTOs.WeaveBrandDTO();
        dto.name = 'Delete Brand Test';
        WeaveBuilderDTOs.WeaveBrandDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderController.saveBrand(JSON.serialize(dto));
        }

        Test.startTest();
        System.runAs(u) {
            WeaveTemplateBuilderController.deleteBrand(saved.id);
        }
        Test.stopTest();

        List<Weave_Brand__c> remaining = [SELECT Id FROM Weave_Brand__c WHERE Id = :saved.id];
        System.assertEquals(0, remaining.size(), 'Brand should be deleted.');
    }

    @IsTest
    static void createScheduledSend_nullTemplate_throws() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        try {
            WeaveTemplateBuilderController.createScheduledSend(null, '2099-01-01T10:00:00', 'Individual', UserInfo.getUserId(), null, 'Email');
            System.assert(false, 'Expected AuraHandledException.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
        Test.stopTest();
    }

    @IsTest
    static void createScheduledSend_individualNoRecord_throws() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        Weave_Template_Config__c t;
        System.runAs(u) {
            t = new Weave_Template_Config__c(
                Name = 'Sched Send Template', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
        }
        Test.startTest();
        try {
            WeaveTemplateBuilderController.createScheduledSend(t.Id, '2099-01-01T10:00:00', 'Individual', null, null, 'Email');
            System.assert(false, 'Expected AuraHandledException.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
        Test.stopTest();
    }

    @IsTest
    static void createScheduledSend_pastDateTime_throws() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        Weave_Template_Config__c t;
        System.runAs(u) {
            t = new Weave_Template_Config__c(
                Name = 'Sched Send Template Past', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
        }
        Test.startTest();
        try {
            WeaveTemplateBuilderController.createScheduledSend(t.Id, '2020-01-01T10:00:00', 'Bulk', null, null, 'Email');
            System.assert(false, 'Expected AuraHandledException.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
        Test.stopTest();
    }

    @IsTest
    static void getScheduledSends_nullTemplateId_returnsEmpty() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        List<WeaveBuilderDTOs.WeaveScheduledSendDTO> sends = WeaveTemplateBuilderController.getScheduledSends(null);
        Test.stopTest();
        System.assertEquals(0, sends.size());
    }

    @IsTest
    static void getScheduledSends_withTemplate_returnsList() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        Weave_Template_Config__c t;
        System.runAs(u) {
            t = new Weave_Template_Config__c(
                Name = 'Sched Sends List Template', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
            insert new Weave_Scheduled_Send__c(
                Template__c = t.Id, Status__c = 'Pending',
                Send_Type__c = 'Bulk', Output_Type__c = 'Email',
                Scheduled_At__c = DateTime.now().addDays(1)
            );
        }
        Test.startTest();
        List<WeaveBuilderDTOs.WeaveScheduledSendDTO> sends;
        System.runAs(u) {
            sends = WeaveTemplateBuilderController.getScheduledSends(t.Id);
        }
        Test.stopTest();
        System.assertEquals(1, sends.size());
        System.assertEquals('Pending', sends[0].status);
    }

    @IsTest
    static void cancelScheduledSend_nullId_throws() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        try {
            WeaveTemplateBuilderController.cancelScheduledSend(null);
            System.assert(false, 'Expected AuraHandledException.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
        Test.stopTest();
    }

    @IsTest
    static void cancelScheduledSend_notFound_throws() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        Weave_Template_Config__c t;
        Weave_Scheduled_Send__c send;
        System.runAs(u) {
            t = new Weave_Template_Config__c(
                Name = 'Cancel Sched Template', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
            send = new Weave_Scheduled_Send__c(
                Template__c = t.Id, Status__c = 'Pending',
                Send_Type__c = 'Bulk', Output_Type__c = 'Email',
                Scheduled_At__c = DateTime.now().addDays(1)
            );
            insert send;
            delete send;
        }
        Test.startTest();
        // Run as the permissioned test user: the controller queries WITH USER_MODE, so the bare
        // running user (no Weave field access) would fail with a query error instead.
        System.runAs(u) {
            try {
                WeaveTemplateBuilderController.cancelScheduledSend(send.Id);
                System.assert(false, 'Expected AuraHandledException for deleted send.');
            } catch (AuraHandledException e) {
                System.assert(true);
            }
        }
        Test.stopTest();
    }

    @IsTest
    static void getBulkSends_returnsList() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Bulk Sends List Template', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'S'
            );
            insert t;
            insert new Weave_Scheduled_Send__c(
                Template__c = t.Id, Status__c = 'Pending',
                Send_Type__c = 'Bulk', Output_Type__c = 'Email',
                Scheduled_At__c = DateTime.now().addDays(1)
            );
        }
        Test.startTest();
        List<WeaveBuilderDTOs.WeaveScheduledSendDTO> sends;
        System.runAs(u) {
            sends = WeaveTemplateBuilderController.getBulkSends();
        }
        Test.stopTest();
        System.assert(sends.size() >= 1, 'At least one bulk send expected.');
    }

    @IsTest
    static void countBulkSendRecords_validObject_returnsCount() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        Integer count = WeaveTemplateBuilderController.countBulkSendRecords('Account', null);
        Test.stopTest();
        System.assert(count >= 0, 'Count should be non-negative.');
    }

    @IsTest
    static void countBulkSendRecords_nullObject_throws() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        try {
            WeaveTemplateBuilderController.countBulkSendRecords(null, null);
            System.assert(false, 'Expected AuraHandledException.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
        Test.stopTest();
    }

    @IsTest
    static void sendTestEmail_nullParams_throws() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        try {
            WeaveTemplateBuilderController.sendTestEmail(null, null);
            System.assert(false, 'Expected AuraHandledException.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
        Test.stopTest();
    }

    @IsTest
    static void getActiveSegments_returnsSegments() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        List<Weave_Recipient_Segment__c> segments;
        Test.startTest();
        System.runAs(u) {
            segments = WeaveTemplateBuilderController.getActiveSegments('Account');
        }
        Test.stopTest();
        System.assertNotEquals(null, segments);
    }
}
