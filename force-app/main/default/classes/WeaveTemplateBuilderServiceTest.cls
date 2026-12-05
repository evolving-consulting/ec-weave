@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveTemplateBuilderServiceTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    private static Weave_Template_Config__c createTemplate(String parentObj) {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'Test Template ' + String.valueOf(Crypto.getRandomInteger());
        dto.parentObjectApiName = parentObj;
        dto.status = 'Draft';
        dto.subjectTemplate = 'Hello {{Parent.Name}}';
        dto.allowUserEditBeforeSend = true;
        dto.storeEmailHistory = true;
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(dto);
        }
        return [SELECT Id, Name, API_Name__c, Status__c, Parent_Object_API_Name__c FROM Weave_Template_Config__c WHERE Id = :saved.id LIMIT 1];
    }

    @IsTest
    static void saveTemplate_roundTripsImageSources() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'Image Source Template';
        dto.parentObjectApiName = 'Account';
        dto.status = 'Draft';

        WeaveBuilderDTOs.WeaveBuilderImageSourceDTO img = new WeaveBuilderDTOs.WeaveBuilderImageSourceDTO();
        img.imageApiName = 'Quote Photos!';   // exercises slugify
        img.imageSource = 'Source Record Files';
        img.displayOrder = 1;
        img.maxImages = 8;
        img.imageLayout = '2 Columns';
        img.imageMaxWidth = 280;
        img.showCaptions = true;
        img.imageSort = 'Newest';
        dto.imageSources = new List<WeaveBuilderDTOs.WeaveBuilderImageSourceDTO>{ img };

        Test.startTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(dto);
        }
        Test.stopTest();

        System.assertEquals(1, saved.imageSources.size(), 'One image source persisted and reloaded.');
        WeaveBuilderDTOs.WeaveBuilderImageSourceDTO back = saved.imageSources[0];
        System.assertEquals('QuotePhotos', back.imageApiName, 'Tag name slugified.');
        System.assertEquals('2 Columns', back.imageLayout, 'Layout round-trips.');
        System.assertEquals(8, back.maxImages, 'Max images round-trips.');
        System.assertEquals('Newest', back.imageSort, 'Sort round-trips.');

        // Delete path: remove it and re-save
        saved.imageSources = new List<WeaveBuilderDTOs.WeaveBuilderImageSourceDTO>();
        saved.deletedImageSourceIds = new List<Id>{ back.id };
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO after;
        System.runAs(u) {
            after = WeaveTemplateBuilderService.saveTemplate(saved);
        }
        System.assertEquals(0, after.imageSources.size(), 'Image source deleted on re-save.');
    }

    @IsTest
    static void saveTemplate_roundTripsShowCurrencySymbol() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'Currency Symbol Template';
        dto.parentObjectApiName = 'Account';
        dto.status = 'Draft';
        dto.showCurrencySymbol = false;

        Test.startTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(dto);
        }
        Test.stopTest();

        System.assertEquals(false, saved.showCurrencySymbol, 'Show Currency Symbol round-trips as false.');

        saved.showCurrencySymbol = true;
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO reSaved;
        System.runAs(u) {
            reSaved = WeaveTemplateBuilderService.saveTemplate(saved);
        }
        System.assertEquals(true, reSaved.showCurrencySymbol, 'Show Currency Symbol round-trips back to true.');
    }

    @IsTest
    static void saveTemplate_createsConfig() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'My Test Template';
        dto.parentObjectApiName = 'Account';
        dto.status = 'Draft';
        dto.allowUserEditBeforeSend = true;
        dto.storeEmailHistory = true;

        Test.startTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO result;
        System.runAs(u) {
            result = WeaveTemplateBuilderService.saveTemplate(dto);
        }
        Test.stopTest();

        System.assertNotEquals(null, result.id, 'Template Id should be set after save.');
        System.assertNotEquals(null, result.apiName, 'API name should be auto-generated.');
        System.assertEquals('Account', result.parentObjectApiName, 'Parent object should be preserved.');
    }

    @IsTest
    static void saveTemplate_generatesUniqueApiName() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto1 = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto1.name = 'Duplicate Name';
        dto1.parentObjectApiName = 'Account';
        dto1.status = 'Draft';

        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto2 = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto2.name = 'Duplicate Name';
        dto2.parentObjectApiName = 'Account';
        dto2.status = 'Draft';

        Test.startTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO result1;
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO result2;
        System.runAs(u) {
            result1 = WeaveTemplateBuilderService.saveTemplate(dto1);
            result2 = WeaveTemplateBuilderService.saveTemplate(dto2);
        }
        Test.stopTest();

        System.assertNotEquals(result1.apiName, result2.apiName, 'API names must be unique across templates.');
    }

    @IsTest
    static void saveTemplate_savesAndLoadsComponents() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'Component Test Template';
        dto.parentObjectApiName = 'Account';
        dto.status = 'Draft';
        WeaveBuilderDTOs.WeaveBuilderComponentDTO comp = new WeaveBuilderDTOs.WeaveBuilderComponentDTO();
        comp.componentType = 'Text';
        comp.region = 'Body';
        comp.displayOrder = 1;
        comp.htmlOutput = '<p>Hello World</p>';
        dto.components.add(comp);

        Test.startTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO loaded;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(dto);
            loaded = WeaveTemplateBuilderService.loadTemplate(saved.id);
        }
        Test.stopTest();

        System.assertEquals(1, loaded.components.size(), 'One component should be saved and loaded.');
        System.assertEquals('Text', loaded.components[0].componentType, 'Component type should be preserved.');
        System.assertEquals('Body', loaded.components[0].region, 'Region should be preserved.');
    }

    @IsTest
    static void saveTemplate_savesQuery() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'Query Test Template';
        dto.parentObjectApiName = 'Account';
        dto.status = 'Draft';
        WeaveBuilderDTOs.WeaveBuilderQueryDTO q = new WeaveBuilderDTOs.WeaveBuilderQueryDTO();
        q.name = 'Related Contacts';
        q.soqlQuery = 'SELECT Id, Name, Email FROM Contact';
        q.parentLookupField = 'AccountId';
        dto.queries.add(q);

        Test.startTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO loaded;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(dto);
            loaded = WeaveTemplateBuilderService.loadTemplate(saved.id);
        }
        Test.stopTest();

        System.assertEquals(1, loaded.queries.size(), 'One query should be saved and loaded.');
        System.assertEquals('Related Contacts', loaded.queries[0].name, 'Query name should be preserved.');
    }

    @IsTest
    static void saveTemplate_deletesChildren() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'Delete Test Template';
        dto.parentObjectApiName = 'Account';
        dto.status = 'Draft';
        WeaveBuilderDTOs.WeaveBuilderComponentDTO comp = new WeaveBuilderDTOs.WeaveBuilderComponentDTO();
        comp.componentType = 'Divider';
        comp.region = 'Body';
        comp.displayOrder = 1;
        dto.components.add(comp);

        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(dto);
        }

        Id compId = saved.components[0].id;
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO updateDto;
        System.runAs(u) {
            updateDto = WeaveTemplateBuilderService.loadTemplate(saved.id);
        }
        updateDto.components.clear();
        updateDto.deletedComponentIds.add(compId);

        Test.startTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO result;
        System.runAs(u) {
            result = WeaveTemplateBuilderService.saveTemplate(updateDto);
        }
        Test.stopTest();

        System.assertEquals(0, result.components.size(), 'Component should have been deleted.');
    }

    @IsTest
    static void deleteTemplate_removesConfig() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        Weave_Template_Config__c template = createTemplate('Account');

        Test.startTest();
        System.runAs(u) {
            WeaveTemplateBuilderService.deleteTemplate(template.Id);
        }
        Test.stopTest();

        List<Weave_Template_Config__c> remaining = [SELECT Id FROM Weave_Template_Config__c WHERE Id = :template.Id];
        System.assertEquals(0, remaining.size(), 'Template should have been deleted.');
    }

    @IsTest
    static void saveTemplate_withoutPermission_throws() {
        // Run as a standard user who does not have the Weave_Manage_Templates custom permission
        Profile stdProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User noPermUser = new User(
            Alias = 'wvnoperm',
            Email = 'weavenoperm@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'WeaveNoPerms',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = stdProfile.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'weavenoperm_' + String.valueOf(Crypto.getRandomInteger()) + '@example.com.invalid'
        );
        insert noPermUser;

        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'Permission Test';
        dto.parentObjectApiName = 'Account';

        Boolean threwException = false;
        Test.startTest();
        System.runAs(noPermUser) {
            try {
                WeaveTemplateBuilderService.saveTemplate(dto);
            } catch (AuraHandledException e) {
                threwException = true;
            }
        }
        Test.stopTest();

        System.assert(threwException, 'saveTemplate should throw for a user without Weave_Manage_Templates.');
    }

    @IsTest
    static void getTemplates_returnsList() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        createTemplate('Account');

        Test.startTest();
        List<WeaveBuilderDTOs.WeaveBuilderTemplateSummaryDTO> templates;
        System.runAs(u) {
            templates = WeaveTemplateBuilderService.getTemplates();
        }
        Test.stopTest();

        System.assert(templates.size() >= 1, 'At least one template should be returned.');
    }

    @IsTest
    static void getFieldsForObject_returnsFields() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Test.startTest();
        List<WeaveBuilderDTOs.WeaveBuilderFieldDTO> fields = WeaveTemplateBuilderService.getFieldsForObject('Account');
        Test.stopTest();

        System.assert(!fields.isEmpty(), 'Account should have accessible fields.');
        Boolean hasName = false;
        for (WeaveBuilderDTOs.WeaveBuilderFieldDTO f : fields) {
            if (f.apiName == 'Name') { hasName = true; break; }
        }
        System.assert(hasName, 'Account fields should include Name.');
    }

    @IsTest
    static void saveTemplate_withDynamicSegmentRecipient_roundTrips() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();

        Weave_Recipient_Segment__c seg = new Weave_Recipient_Segment__c(
            Name = 'Test Segment',
            Object_API_Name__c = 'Contact',
            Email_Field_API_Name__c = 'Email',
            Status__c = 'Active'
        );
        insert seg;

        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'Segment Recipient Template';
        dto.parentObjectApiName = 'Contact';
        dto.status = 'Draft';
        WeaveBuilderDTOs.WeaveBuilderRecipientDTO r = new WeaveBuilderDTOs.WeaveBuilderRecipientDTO();
        r.localKey = 'local-seg-1';
        r.recipientType = 'To';
        r.recipientSourceType = 'Dynamic Segment';
        r.segmentId = seg.Id;
        r.active = true;
        r.defaultSelected = true;
        dto.recipients = new List<WeaveBuilderDTOs.WeaveBuilderRecipientDTO>{ r };

        Test.startTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO loaded;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(dto);
            loaded = WeaveTemplateBuilderService.loadTemplate(saved.id);
        }
        Test.stopTest();

        System.assertEquals(1, loaded.recipients.size(), 'One recipient should be saved.');
        System.assertEquals('Dynamic Segment', loaded.recipients[0].recipientSourceType, 'Source type should be Dynamic Segment.');
        System.assertEquals(String.valueOf(seg.Id), loaded.recipients[0].segmentId, 'Segment Id should round-trip.');
    }

    @IsTest
    static void validateRecipient_dynamicSegmentWithoutSegmentId_throws() {
        WeaveTemplateSecurityService.enableManagementForTest();

        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = 'Invalid Segment Recipient';
        dto.parentObjectApiName = 'Account';
        dto.status = 'Draft';
        WeaveBuilderDTOs.WeaveBuilderRecipientDTO r = new WeaveBuilderDTOs.WeaveBuilderRecipientDTO();
        r.localKey = 'local-bad';
        r.recipientType = 'To';
        r.recipientSourceType = 'Dynamic Segment';
        r.segmentId = null;
        r.active = true;
        dto.recipients = new List<WeaveBuilderDTOs.WeaveBuilderRecipientDTO>{ r };

        Boolean threw = false;
        Test.startTest();
        try {
            WeaveTemplateBuilderService.saveTemplate(dto);
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();

        System.assert(threw, 'Should throw when Dynamic Segment recipient has no segmentId.');
    }

    // ── CTA CRUD ──────────────────────────────────────────────────────────────

    @IsTest
    static void saveCTA_createAndUpdate() {
        Weave_Template_Config__c tmpl = createTemplate('Account');
        User u = WeaveTestHelper.getTestUser();

        WeaveBuilderDTOs.WeaveCtaDTO dto = new WeaveBuilderDTOs.WeaveCtaDTO();
        dto.apiName = 'TestBtn';
        dto.label = 'Click Me';
        dto.url = 'https://example.com';
        dto.backgroundColor = '#1f5f5b';
        dto.textColor = '#ffffff';
        dto.borderRadius = 8;
        dto.alignment = 'Center';
        dto.fontSize = 14;

        Test.startTest();
        WeaveBuilderDTOs.WeaveCtaDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveCTA(tmpl.Id, dto);
        }
        Test.stopTest();

        System.assertNotEquals(null, saved.id, 'CTA should be persisted.');
        System.assertEquals('TestBtn', saved.apiName);
        System.assertEquals('Click Me', saved.label);

        // Update
        saved.label = 'Updated';
        WeaveBuilderDTOs.WeaveCtaDTO updated;
        System.runAs(u) {
            updated = WeaveTemplateBuilderService.saveCTA(tmpl.Id, saved);
        }
        System.assertEquals('Updated', updated.label);
    }

    @IsTest
    static void deleteCTA_removesRecord() {
        Weave_Template_Config__c tmpl = createTemplate('Account');
        User u = WeaveTestHelper.getTestUser();

        WeaveBuilderDTOs.WeaveCtaDTO dto = new WeaveBuilderDTOs.WeaveCtaDTO();
        dto.apiName = 'DelBtn';
        dto.label = 'Delete Me';
        dto.url = '#';

        WeaveBuilderDTOs.WeaveCtaDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveCTA(tmpl.Id, dto);
        }

        Test.startTest();
        System.runAs(u) {
            WeaveTemplateBuilderService.deleteCTA(saved.id);
        }
        Test.stopTest();

        List<Weave_Template_CTA__c> remaining = [SELECT Id FROM Weave_Template_CTA__c WHERE Id = :saved.id];
        System.assertEquals(0, remaining.size(), 'CTA should be deleted.');
    }

    @IsTest
    static void getCTAs_returnsRecords() {
        Weave_Template_Config__c tmpl = createTemplate('Account');
        User u = WeaveTestHelper.getTestUser();

        WeaveBuilderDTOs.WeaveCtaDTO dto = new WeaveBuilderDTOs.WeaveCtaDTO();
        dto.apiName = 'ListBtn';
        dto.label = 'List Me';
        dto.url = '#';
        System.runAs(u) {
            WeaveTemplateBuilderService.saveCTA(tmpl.Id, dto);
        }

        Test.startTest();
        List<WeaveBuilderDTOs.WeaveCtaDTO> results;
        System.runAs(u) {
            results = WeaveTemplateBuilderService.getCTAs(tmpl.Id);
        }
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('ListBtn', results[0].apiName);
    }

    // ── Conditional CRUD ──────────────────────────────────────────────────────

    @IsTest
    static void saveConditional_createAndUpdate() {
        Weave_Template_Config__c tmpl = createTemplate('Account');
        User u = WeaveTestHelper.getTestUser();

        WeaveBuilderDTOs.WeaveConditionalDTO dto = new WeaveBuilderDTOs.WeaveConditionalDTO();
        dto.apiName = 'TestCond';
        dto.conditionType = 'Truthy';
        dto.fieldPath = 'Website';
        dto.trueContent = '<p>Has website</p>';
        dto.falseContent = '<p>No website</p>';

        Test.startTest();
        WeaveBuilderDTOs.WeaveConditionalDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveConditional(tmpl.Id, dto);
        }
        Test.stopTest();

        System.assertNotEquals(null, saved.id, 'Conditional should be persisted.');
        System.assertEquals('TestCond', saved.apiName);
        System.assertEquals('Truthy', saved.conditionType);

        // Update
        saved.conditionType = 'Falsy';
        WeaveBuilderDTOs.WeaveConditionalDTO updated;
        System.runAs(u) {
            updated = WeaveTemplateBuilderService.saveConditional(tmpl.Id, saved);
        }
        System.assertEquals('Falsy', updated.conditionType);
    }

    @IsTest
    static void deleteConditional_removesRecord() {
        Weave_Template_Config__c tmpl = createTemplate('Account');
        User u = WeaveTestHelper.getTestUser();

        WeaveBuilderDTOs.WeaveConditionalDTO dto = new WeaveBuilderDTOs.WeaveConditionalDTO();
        dto.apiName = 'DelCond';
        dto.conditionType = 'Expression';
        dto.fieldPath = 'AnnualRevenue';
        dto.operator = '>';
        dto.compareValue = '1000';
        dto.trueContent = '<p>High revenue</p>';

        WeaveBuilderDTOs.WeaveConditionalDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveConditional(tmpl.Id, dto);
        }

        Test.startTest();
        System.runAs(u) {
            WeaveTemplateBuilderService.deleteConditional(saved.id);
        }
        Test.stopTest();

        List<Weave_Template_Conditional__c> remaining = [SELECT Id FROM Weave_Template_Conditional__c WHERE Id = :saved.id];
        System.assertEquals(0, remaining.size(), 'Conditional should be deleted.');
    }

    @IsTest
    static void getConditionals_returnsRecords() {
        Weave_Template_Config__c tmpl = createTemplate('Account');
        User u = WeaveTestHelper.getTestUser();

        WeaveBuilderDTOs.WeaveConditionalDTO dto = new WeaveBuilderDTOs.WeaveConditionalDTO();
        dto.apiName = 'ListCond';
        dto.conditionType = 'Truthy';
        dto.fieldPath = 'Name';
        dto.trueContent = 'Yes';
        System.runAs(u) {
            WeaveTemplateBuilderService.saveConditional(tmpl.Id, dto);
        }

        Test.startTest();
        List<WeaveBuilderDTOs.WeaveConditionalDTO> results;
        System.runAs(u) {
            results = WeaveTemplateBuilderService.getConditionals(tmpl.Id);
        }
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('ListCond', results[0].apiName);
    }
}
