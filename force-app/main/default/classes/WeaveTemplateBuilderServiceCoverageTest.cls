@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs,PMD.ApexDoc,PMD.CyclomaticComplexity,PMD.NcssMethodCount')
@IsTest
private class WeaveTemplateBuilderServiceCoverageTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    // ── Helpers ───────────────────────────────────────────────────────────────

    private static WeaveBuilderDTOs.WeaveBuilderTemplateDTO baseDto(String name, String parentObj) {
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        dto.name = name;
        dto.parentObjectApiName = parentObj;
        dto.status = 'Draft';
        dto.subjectTemplate = 'Hi {{Parent.Name}}';
        dto.subjectVariantB = 'Hello {{Parent.Name}}';
        dto.defaultFromEmail = 'noreply@example.com';
        dto.description = 'Coverage template';
        dto.allowUserEditBeforeSend = true;
        dto.storeEmailHistory = true;
        dto.templateOutputType = 'Email';
        return dto;
    }

    private static WeaveBuilderDTOs.WeaveBuilderComponentDTO textComponent(String html, Integer order) {
        WeaveBuilderDTOs.WeaveBuilderComponentDTO c = new WeaveBuilderDTOs.WeaveBuilderComponentDTO();
        c.componentType = 'Text';
        c.region = 'Body';
        c.displayOrder = order;
        c.htmlOutput = html;
        return c;
    }

    // Builds a fully populated template (queries w/ parent-child link, components,
    // recipients, actions, attachments) and returns the saved DTO.
    private static WeaveBuilderDTOs.WeaveBuilderTemplateDTO saveRichTemplate(User u, String name) {
        return saveRichTemplate(u, name, true);
    }

    private static WeaveBuilderDTOs.WeaveBuilderTemplateDTO saveRichTemplate(User u, String name, Boolean includeQueries) {
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = baseDto(name, 'Account');
        dto.pdfPageSize = 'Letter';
        dto.canvasOrientation = 'Portrait';
        dto.pdfPageWidthIn = 8.5;
        dto.pdfPageHeightIn = 11;
        dto.signerRoles = 'Customer';

        WeaveBuilderDTOs.WeaveBuilderQueryDTO parentQ = new WeaveBuilderDTOs.WeaveBuilderQueryDTO();
        parentQ.localKey = 'q-parent';
        parentQ.name = 'Contacts Query';
        parentQ.soqlQuery = 'SELECT Id, Name, Email FROM Contact';
        parentQ.parentLookupField = 'AccountId';
        parentQ.relationshipType = 'down';

        WeaveBuilderDTOs.WeaveBuilderQueryDTO childQ = new WeaveBuilderDTOs.WeaveBuilderQueryDTO();
        childQ.localKey = 'q-child';
        childQ.name = 'Cases Query';
        childQ.soqlQuery = 'SELECT Id, Subject, ContactId FROM Case';
        childQ.parentLookupField = 'ContactId';
        childQ.parentQueryLocalKey = 'q-parent';
        if (includeQueries) {
            dto.queries = new List<WeaveBuilderDTOs.WeaveBuilderQueryDTO>{ parentQ, childQ };
        }

        WeaveBuilderDTOs.WeaveBuilderComponentDTO text = textComponent('<p>Hello</p>', 1);
        text.name = 'Intro';
        text.visibilityCondition = '{{Parent.Name}} != null';
        WeaveBuilderDTOs.WeaveBuilderComponentDTO canvas = new WeaveBuilderDTOs.WeaveBuilderComponentDTO();
        canvas.componentType = 'Shape';
        canvas.region = 'Body';
        canvas.displayOrder = 2;
        canvas.canvasMode = true;
        canvas.canvasX = 10;
        canvas.canvasY = 20;
        canvas.canvasW = 100;
        canvas.canvasH = 50;
        canvas.canvasPage = 1;
        dto.components = new List<WeaveBuilderDTOs.WeaveBuilderComponentDTO>{ text, canvas };

        WeaveBuilderDTOs.WeaveBuilderRecipientDTO rec = new WeaveBuilderDTOs.WeaveBuilderRecipientDTO();
        rec.recipientSourceType = 'Parent Field';
        rec.emailFieldApiName = 'Name';
        rec.nameFieldApiName = 'Name';
        rec.parentLookupFieldApiName = 'Owner.Name';
        rec.displayOrder = 1;
        WeaveBuilderDTOs.WeaveBuilderRecipientDTO rel = new WeaveBuilderDTOs.WeaveBuilderRecipientDTO();
        rel.recipientSourceType = 'Related Records';
        rel.sourceObjectApiName = 'Contact';
        rel.emailFieldApiName = 'Email';
        rel.nameFieldApiName = 'Name';
        rel.parentLookupFieldApiName = 'AccountId';
        rel.recipientType = 'CC';
        rel.required = true;
        rel.active = false;
        rel.defaultSelected = false;
        rel.allowMultiple = false;
        rel.displayOrder = 2;
        rel.filterLogic = 'Email != null';
        dto.recipients = new List<WeaveBuilderDTOs.WeaveBuilderRecipientDTO>{ rec, rel };

        WeaveBuilderDTOs.WeaveBuilderActionDTO upd = new WeaveBuilderDTOs.WeaveBuilderActionDTO();
        upd.actionType = 'Update Field';
        upd.runOrder = 1;
        upd.fieldApiName = 'Description';
        upd.valueType = 'Static';
        upd.value = 'Sent';
        WeaveBuilderDTOs.WeaveBuilderActionDTO task = new WeaveBuilderDTOs.WeaveBuilderActionDTO();
        task.actionType = 'Create Task';
        task.runOrder = 2;
        task.taskSubject = 'Follow up';
        task.assignedToType = 'Specific User';
        task.assignedUserId = u.Id;
        task.dueDateStrategy = 'N Days After Send';
        task.daysAfterSend = 3;
        task.taskDescription = 'Call them';
        dto.actions = new List<WeaveBuilderDTOs.WeaveBuilderActionDTO>{ upd, task };

        WeaveBuilderDTOs.WeaveBuilderAttachmentDTO att = new WeaveBuilderDTOs.WeaveBuilderAttachmentDTO();
        att.attachmentSource = 'Related Record Files';
        att.displayOrder = 1;
        att.fileTitleFilter = 'Contract';
        att.maxAttachments = 2;
        WeaveBuilderDTOs.WeaveBuilderAttachmentDTO attDefault = new WeaveBuilderDTOs.WeaveBuilderAttachmentDTO();
        attDefault.displayOrder = 2;
        dto.attachments = new List<WeaveBuilderDTOs.WeaveBuilderAttachmentDTO>{ att, attDefault };

        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(dto);
        }
        return saved;
    }

    // ── Read methods ──────────────────────────────────────────────────────────

    @IsTest
    static void getOrgWideEmailAddresses_returnsList() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        List<WeaveBuilderDTOs.WeaveOrgWideEmailDTO> result;
        Test.startTest();
        System.runAs(u) {
            result = WeaveTemplateBuilderService.getOrgWideEmailAddresses();
        }
        Test.stopTest();
        System.assertNotEquals(null, result, 'A list should always be returned.');
        for (WeaveBuilderDTOs.WeaveOrgWideEmailDTO dto : result) {
            System.assertNotEquals(null, dto.label, 'Every org-wide address should have a label.');
        }
    }

    @IsTest
    static void getAvailableObjects_includesAccountAndExcludesShareObjects() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        List<WeaveBuilderDTOs.WeaveBuilderObjectDTO> result;
        Test.startTest();
        System.runAs(u) {
            result = WeaveTemplateBuilderService.getAvailableObjects();
        }
        Test.stopTest();
        Boolean hasAccount = false;
        for (WeaveBuilderDTOs.WeaveBuilderObjectDTO o : result) {
            if (o.apiName == 'Account') hasAccount = true;
            System.assert(!o.apiName.endsWith('Share'), 'Share objects must be excluded: ' + o.apiName);
            System.assert(!o.apiName.endsWith('History'), 'History objects must be excluded: ' + o.apiName);
            System.assert(!o.apiName.endsWith('Feed'), 'Feed objects must be excluded: ' + o.apiName);
        }
        System.assert(hasAccount, 'Account should be an available object.');
    }

    @IsTest
    static void getUpdateableFieldsForObject_excludesReadOnlyFields() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        List<WeaveBuilderDTOs.WeaveBuilderFieldDTO> result;
        Test.startTest();
        System.runAs(u) {
            result = WeaveTemplateBuilderService.getUpdateableFieldsForObject('Account');
        }
        Test.stopTest();
        Boolean hasName = false;
        for (WeaveBuilderDTOs.WeaveBuilderFieldDTO f : result) {
            if (f.apiName == 'Name') hasName = true;
            System.assertNotEquals('CreatedDate', f.apiName, 'CreatedDate is not updateable.');
            System.assertNotEquals('Id', f.apiName, 'Id is not updateable.');
        }
        System.assert(hasName, 'Name should be updateable on Account.');
    }

    @IsTest
    static void getRelationshipFields_returnsOnlyLookupFields() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        List<WeaveBuilderDTOs.WeaveBuilderFieldDTO> result;
        Test.startTest();
        System.runAs(u) {
            result = WeaveTemplateBuilderService.getRelationshipFields('Contact');
        }
        Test.stopTest();
        Boolean hasAccountId = false;
        for (WeaveBuilderDTOs.WeaveBuilderFieldDTO f : result) {
            System.assert(String.isNotBlank(f.relationshipName), 'Only relationship fields expected: ' + f.apiName);
            if (f.apiName == 'AccountId') hasAccountId = true;
        }
        System.assert(hasAccountId, 'Contact.AccountId should be returned.');
    }

    @IsTest
    static void getRelatedObjectsForQuery_returnsSelfUpAndDown() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        List<WeaveBuilderDTOs.WeaveBuilderObjectDTO> result;
        Test.startTest();
        System.runAs(u) {
            result = WeaveTemplateBuilderService.getRelatedObjectsForQuery('Contact');
        }
        Test.stopTest();
        Map<String, WeaveBuilderDTOs.WeaveBuilderObjectDTO> byApi = new Map<String, WeaveBuilderDTOs.WeaveBuilderObjectDTO>();
        for (WeaveBuilderDTOs.WeaveBuilderObjectDTO o : result) {
            byApi.put(o.apiName, o);
        }
        System.assertEquals('self', byApi.get('Contact').relationshipType, 'Parent object should be marked self.');
        System.assertEquals('up', byApi.get('Account').relationshipType, 'Account is a lookup target of Contact.');
        System.assertEquals('AccountId', byApi.get('Account').connectorField, 'Connector is the lookup field on the parent.');
        System.assertEquals('down', byApi.get('Case').relationshipType, 'Case is a child of Contact.');
        System.assertEquals('ContactId', byApi.get('Case').connectorField, 'Connector is the lookup field on the child.');
    }

    @IsTest
    static void getRelatedObjectsForQuery_invalidObject_throws() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Boolean threw = false;
        try {
            WeaveTemplateBuilderService.getRelatedObjectsForQuery('Not_A_Real_Object__c');
        } catch (AuraHandledException e) {
            threw = true;
        }
        System.assert(threw, 'An unknown object should be rejected.');
    }

    @IsTest
    static void getFieldsForObject_blankObject_throws() {
        WeaveTemplateSecurityService.enableManagementForTest();
        Boolean threw = false;
        try {
            WeaveTemplateBuilderService.getFieldsForObject('');
        } catch (AuraHandledException e) {
            threw = true;
        }
        System.assert(threw, 'A blank object name should be rejected.');
    }

    @IsTest
    static void getLookupFieldsForChildObject_filtersByParent() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        List<WeaveBuilderDTOs.WeaveBuilderFieldDTO> filtered;
        List<WeaveBuilderDTOs.WeaveBuilderFieldDTO> unfiltered;
        Test.startTest();
        System.runAs(u) {
            filtered = WeaveTemplateBuilderService.getLookupFieldsForChildObject('Contact', 'Account');
            unfiltered = WeaveTemplateBuilderService.getLookupFieldsForChildObject('Contact', null);
        }
        Test.stopTest();
        Boolean hasAccountId = false;
        for (WeaveBuilderDTOs.WeaveBuilderFieldDTO f : filtered) {
            System.assert(f.referenceTo.contains('Account'), 'Filtered fields must reference Account: ' + f.apiName);
            if (f.apiName == 'AccountId') hasAccountId = true;
        }
        System.assert(hasAccountId, 'AccountId should be returned for the Account parent.');
        System.assert(unfiltered.size() > filtered.size(), 'A blank parent should return all relationship fields.');
    }

    // ── loadTemplate / saveTemplate / deleteTemplate ──────────────────────────

    @IsTest
    static void loadTemplate_nullId_returnsEmptyDto() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO result;
        System.runAs(u) {
            result = WeaveTemplateBuilderService.loadTemplate(null);
        }
        System.assertEquals(null, result.id, 'Null id should produce an empty DTO.');
    }

    @IsTest
    static void loadTemplate_unknownId_throwsNotFound() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        // Create then delete a template so we have a valid but missing Id
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(baseDto('To Be Deleted', 'Account'));
            WeaveTemplateBuilderService.deleteTemplate(saved.id);
        }
        Boolean threw = false;
        System.runAs(u) {
            try {
                WeaveTemplateBuilderService.loadTemplate(saved.id);
            } catch (AuraHandledException e) {
                threw = true;
            }
        }
        System.assert(threw, 'Loading a deleted template should throw.');
    }

    @IsTest
    static void saveTemplate_validation_throws() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        Integer thrown = 0;
        System.runAs(u) {
            try {
                WeaveTemplateBuilderService.saveTemplate(null);
            } catch (AuraHandledException e) {
                thrown++;
            }
            try {
                WeaveTemplateBuilderService.saveTemplate(baseDto('', 'Account'));
            } catch (AuraHandledException e) {
                thrown++;
            }
            try {
                WeaveTemplateBuilderService.saveTemplate(baseDto('No Parent', ''));
            } catch (AuraHandledException e) {
                thrown++;
            }
            try {
                WeaveTemplateBuilderService.saveTemplate(baseDto('Bad Parent', 'Not_A_Real_Object__c'));
            } catch (AuraHandledException e) {
                thrown++;
            }
        }
        System.assertEquals(4, thrown, 'Null dto, blank name, blank parent and invalid parent should each throw.');
    }

    @IsTest
    static void saveTemplate_fullRoundTrip_persistsEverything() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        Test.startTest();
        saved = saveRichTemplate(u, 'Rich Template');
        Test.stopTest();

        System.assertEquals('Rich Template', saved.name, 'Name should round-trip.');
        System.assertEquals('Account', saved.parentObjectLabel, 'Parent object label should be resolved.');
        System.assertEquals('Hello {{Parent.Name}}', saved.subjectVariantB, 'Variant B subject should round-trip.');
        System.assertEquals('Customer', saved.signerRoles, 'Signer roles should round-trip.');
        System.assertEquals(2, saved.queries.size(), 'Both queries should be saved.');
        System.assertEquals(2, saved.components.size(), 'Both components should be saved.');
        System.assertEquals(2, saved.recipients.size(), 'Both recipients should be saved.');
        System.assertEquals(2, saved.actions.size(), 'Both actions should be saved.');
        System.assertEquals(2, saved.attachments.size(), 'Both attachments should be saved.');

        // Parent/child query link resolved via localKey in pass 2
        WeaveBuilderDTOs.WeaveBuilderQueryDTO childQ;
        WeaveBuilderDTOs.WeaveBuilderQueryDTO parentQ;
        for (WeaveBuilderDTOs.WeaveBuilderQueryDTO q : saved.queries) {
            if (q.name == 'Cases Query') childQ = q;
            if (q.name == 'Contacts Query') parentQ = q;
        }
        System.assertEquals(parentQ.id, childQ.parentQueryId, 'Child query should link to its parent query.');
        System.assertEquals(parentQ.queryApiName, childQ.parentQueryLocalKey, 'Loaded local key is the parent API name.');
        System.assertEquals('down', childQ.relationshipType, 'Blank relationship type defaults to down.');

        // Canvas component
        WeaveBuilderDTOs.WeaveBuilderComponentDTO canvas;
        for (WeaveBuilderDTOs.WeaveBuilderComponentDTO c : saved.components) {
            if (c.componentType == 'Shape') canvas = c;
        }
        System.assertEquals(true, canvas.canvasMode, 'Canvas mode should persist.');
        System.assertEquals(1, canvas.canvasPage, 'Canvas page should persist.');
        System.assertEquals('Shape 2', canvas.name, 'Blank component name defaults to type + index.');

        // Recipients: defaults and explicit values
        WeaveBuilderDTOs.WeaveBuilderRecipientDTO parentRec;
        WeaveBuilderDTOs.WeaveBuilderRecipientDTO relRec;
        for (WeaveBuilderDTOs.WeaveBuilderRecipientDTO r : saved.recipients) {
            if (r.recipientSourceType == 'Parent Field') parentRec = r;
            if (r.recipientSourceType == 'Related Records') relRec = r;
        }
        System.assertEquals('To', parentRec.recipientType, 'Blank recipient type defaults to To.');
        System.assertEquals(true, parentRec.active, 'Recipients default to active.');
        System.assertEquals('Recipient 1', parentRec.name, 'Blank recipient name is auto-numbered.');
        System.assertEquals('Account Name', parentRec.nameFieldLabel, 'Field label should be resolved from describe.');
        System.assertEquals('Contact', relRec.sourceObjectLabel, 'Source object label should be resolved.');
        System.assertEquals('CC', relRec.recipientType, 'Explicit recipient type persists.');
        System.assertEquals(false, relRec.active, 'Explicit inactive persists.');
        System.assertEquals(true, relRec.required, 'Required flag persists.');
        System.assertEquals(false, relRec.allowMultiple, 'Allow multiple false persists.');

        // Actions
        WeaveBuilderDTOs.WeaveBuilderActionDTO updAction;
        WeaveBuilderDTOs.WeaveBuilderActionDTO taskAction;
        for (WeaveBuilderDTOs.WeaveBuilderActionDTO a : saved.actions) {
            if (a.actionType == 'Update Field') updAction = a;
            if (a.actionType == 'Create Task') taskAction = a;
        }
        System.assertEquals('Description', updAction.fieldApiName, 'Update field API name persists.');
        System.assertEquals('Account Description', updAction.fieldLabel, 'Field label is resolved from the parent object.');
        System.assertEquals('Completed', updAction.taskStatus, 'Blank task status defaults to Completed.');
        System.assertEquals('Normal', updAction.taskPriority, 'Blank task priority defaults to Normal.');
        System.assertEquals(u.Id, taskAction.assignedUserId, 'Assigned user id persists.');
        System.assertEquals(3, taskAction.daysAfterSend, 'Days after send persists.');
        System.assertEquals('Follow up', taskAction.taskSubject, 'Task subject persists.');

        // Attachments
        WeaveBuilderDTOs.WeaveBuilderAttachmentDTO explicit;
        WeaveBuilderDTOs.WeaveBuilderAttachmentDTO defaults;
        for (WeaveBuilderDTOs.WeaveBuilderAttachmentDTO a : saved.attachments) {
            if (a.displayOrder == 1) explicit = a;
            if (a.displayOrder == 2) defaults = a;
        }
        System.assertEquals('Related Record Files', explicit.attachmentSource, 'Attachment source persists.');
        System.assertEquals(2, explicit.maxAttachments, 'Max attachments persists.');
        System.assertEquals('Static File', defaults.attachmentSource, 'Blank attachment source defaults to Static File.');
        System.assertEquals(5, defaults.maxAttachments, 'Blank max attachments defaults to 5.');
    }

    @IsTest
    static void saveTemplate_updateExisting_keepsApiNameAndDeletesAllChildTypes() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved = saveRichTemplate(u, 'Update Me');
        String originalApiName = saved.apiName;

        WeaveBuilderDTOs.WeaveBuilderTemplateDTO edit = new WeaveBuilderDTOs.WeaveBuilderTemplateDTO();
        edit.id = saved.id;
        edit.name = 'Update Me Renamed';
        edit.apiName = saved.apiName;
        edit.parentObjectApiName = 'Account';
        edit.status = 'Active';
        for (WeaveBuilderDTOs.WeaveBuilderQueryDTO q : saved.queries) edit.deletedQueryIds.add(q.id);
        for (WeaveBuilderDTOs.WeaveBuilderComponentDTO c : saved.components) edit.deletedComponentIds.add(c.id);
        for (WeaveBuilderDTOs.WeaveBuilderRecipientDTO r : saved.recipients) edit.deletedRecipientIds.add(r.id);
        for (WeaveBuilderDTOs.WeaveBuilderActionDTO a : saved.actions) edit.deletedActionIds.add(a.id);
        for (WeaveBuilderDTOs.WeaveBuilderAttachmentDTO a : saved.attachments) edit.deletedAttachmentIds.add(a.id);

        WeaveBuilderDTOs.WeaveBuilderTemplateDTO result;
        Test.startTest();
        System.runAs(u) {
            result = WeaveTemplateBuilderService.saveTemplate(edit);
        }
        Test.stopTest();

        System.assertEquals(saved.id, result.id, 'Update should keep the same record.');
        System.assertEquals(originalApiName, result.apiName, 'API name must not change on update.');
        System.assertEquals('Update Me Renamed', result.name, 'Name should be updated.');
        System.assertEquals('Active', result.status, 'Status should be updated.');
        System.assertEquals(0, result.queries.size(), 'Queries should be deleted.');
        System.assertEquals(0, result.components.size(), 'Components should be deleted.');
        System.assertEquals(0, result.recipients.size(), 'Recipients should be deleted.');
        System.assertEquals(0, result.actions.size(), 'Actions should be deleted.');
        System.assertEquals(0, result.attachments.size(), 'Attachments should be deleted.');
    }

    @IsTest
    static void saveTemplate_updatesExistingChildren_viaIds() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved = saveRichTemplate(u, 'Edit Children');
        saved.components[0].htmlOutput = '<p>Changed</p>';
        saved.queries[0].soqlQuery = 'SELECT Id FROM Contact';
        saved.recipients[0].recipientType = 'Bcc';
        saved.actions[0].value = 'Updated value';
        saved.attachments[0].maxAttachments = 9;

        WeaveBuilderDTOs.WeaveBuilderTemplateDTO result;
        Test.startTest();
        System.runAs(u) {
            result = WeaveTemplateBuilderService.saveTemplate(saved);
        }
        Test.stopTest();

        System.assertEquals(2, result.components.size(), 'No components should be duplicated.');
        System.assertEquals(2, result.queries.size(), 'No queries should be duplicated.');
        Boolean foundChanged = false;
        for (WeaveBuilderDTOs.WeaveBuilderComponentDTO c : result.components) {
            if (c.htmlOutput == '<p>Changed</p>') foundChanged = true;
        }
        System.assert(foundChanged, 'Component edit should be persisted.');
    }

    @IsTest
    static void saveTemplate_unsafeHtml_rollsBackAndThrows() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = baseDto('Unsafe HTML', 'Account');
        dto.components.add(textComponent('<script>alert(1)</script>', 1));
        Boolean threw = false;
        Test.startTest();
        System.runAs(u) {
            try {
                WeaveTemplateBuilderService.saveTemplate(dto);
            } catch (AuraHandledException e) {
                threw = true;
            }
        }
        Test.stopTest();
        System.assert(threw, 'Script content must be rejected.');
        System.assertEquals(0, [SELECT COUNT() FROM Weave_Template_Config__c WHERE Name = 'Unsafe HTML'],
            'The template insert should be rolled back.');
    }

    @IsTest
    static void saveTemplate_recipientValidation_throwsForEachSourceType() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        List<WeaveBuilderDTOs.WeaveBuilderRecipientDTO> bad = new List<WeaveBuilderDTOs.WeaveBuilderRecipientDTO>();

        WeaveBuilderDTOs.WeaveBuilderRecipientDTO noSource = new WeaveBuilderDTOs.WeaveBuilderRecipientDTO();
        bad.add(noSource);

        WeaveBuilderDTOs.WeaveBuilderRecipientDTO parentNoEmail = new WeaveBuilderDTOs.WeaveBuilderRecipientDTO();
        parentNoEmail.recipientSourceType = 'Parent Field';
        bad.add(parentNoEmail);

        WeaveBuilderDTOs.WeaveBuilderRecipientDTO relNoObject = new WeaveBuilderDTOs.WeaveBuilderRecipientDTO();
        relNoObject.recipientSourceType = 'Related Records';
        relNoObject.emailFieldApiName = 'Email';
        bad.add(relNoObject);

        WeaveBuilderDTOs.WeaveBuilderRecipientDTO relNoEmail = new WeaveBuilderDTOs.WeaveBuilderRecipientDTO();
        relNoEmail.recipientSourceType = 'Related Records';
        relNoEmail.sourceObjectApiName = 'Contact';
        bad.add(relNoEmail);

        Integer thrown = 0;
        System.runAs(u) {
            for (WeaveBuilderDTOs.WeaveBuilderRecipientDTO r : bad) {
                WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = baseDto('Bad Recipient', 'Account');
                dto.recipients = new List<WeaveBuilderDTOs.WeaveBuilderRecipientDTO>{ r };
                try {
                    WeaveTemplateBuilderService.saveTemplate(dto);
                } catch (AuraHandledException e) {
                    thrown++;
                }
            }
        }
        System.assertEquals(4, thrown, 'Each invalid recipient configuration should be rejected.');
    }

    @IsTest
    static void saveTemplate_manualRecipient_isAccepted() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = baseDto('Manual Recipient', 'Account');
        WeaveBuilderDTOs.WeaveBuilderRecipientDTO r = new WeaveBuilderDTOs.WeaveBuilderRecipientDTO();
        r.recipientSourceType = 'Manual';
        r.name = 'Custom Name';
        dto.recipients = new List<WeaveBuilderDTOs.WeaveBuilderRecipientDTO>{ r };
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(dto);
        }
        System.assertEquals(1, saved.recipients.size(), 'Manual recipient should be saved.');
        System.assertEquals('Custom Name', saved.recipients[0].name, 'Explicit recipient name is preserved.');
    }

    @IsTest
    static void deleteTemplate_nullAndMissing_areNoOps() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(baseDto('Delete Twice', 'Account'));
            WeaveTemplateBuilderService.deleteTemplate(null);
            WeaveTemplateBuilderService.deleteTemplate(saved.id);
            WeaveTemplateBuilderService.deleteTemplate(saved.id);
        }
        System.assertEquals(0, [SELECT COUNT() FROM Weave_Template_Config__c WHERE Id = :saved.id],
            'Template should be gone and repeat deletes should not throw.');
    }

    @IsTest
    static void getTemplates_includesBrandNameAndLabels() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        Weave_Brand__c brand;
        System.runAs(u) {
            brand = new Weave_Brand__c(Name = 'Coverage Brand', API_Name__c = 'coverage_brand', Status__c = 'Active');
            insert as user brand;
        }
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO dto = baseDto('Branded Template', 'Account');
        dto.brandId = brand.Id;
        List<WeaveBuilderDTOs.WeaveBuilderTemplateSummaryDTO> result;
        System.runAs(u) {
            WeaveTemplateBuilderService.saveTemplate(dto);
            result = WeaveTemplateBuilderService.getTemplates();
        }
        WeaveBuilderDTOs.WeaveBuilderTemplateSummaryDTO found;
        for (WeaveBuilderDTOs.WeaveBuilderTemplateSummaryDTO s : result) {
            if (s.name == 'Branded Template') found = s;
        }
        System.assertNotEquals(null, found, 'The saved template should be listed.');
        System.assertEquals('Coverage Brand', found.brandName, 'Brand name should be included.');
        System.assertEquals('Account', found.parentObjectLabel, 'Parent object label should be resolved.');
        System.assertEquals('Email', found.templateOutputType, 'Output type should be included.');
    }

    // ── cloneTemplate ─────────────────────────────────────────────────────────

    @IsTest
    static void cloneTemplate_copiesComponentsRecipientsActionsAndAttachments() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved = saveRichTemplate(u, 'Clone Source', false);

        Id cloneId;
        Test.startTest();
        System.runAs(u) {
            cloneId = WeaveTemplateBuilderService.cloneTemplate(saved.id, 'Clone Copy', 'clone_copy', null);
        }
        Test.stopTest();

        Weave_Template_Config__c clone = [
            SELECT Id, Name, API_Name__c, Status__c, Parent_Object_API_Name__c, Subject_Template__c,
                   Template_Output_Type__c, Allow_User_Edit_Before_Send__c
            FROM Weave_Template_Config__c WHERE Id = :cloneId
        ];
        System.assertNotEquals(saved.id, clone.Id, 'Clone must be a new record.');
        System.assertEquals('Clone Copy', clone.Name, 'Clone takes the new name.');
        System.assertEquals('clone_copy', clone.API_Name__c, 'Clone takes the new API name.');
        System.assertEquals('Draft', clone.Status__c, 'Clones always start as Draft.');
        System.assertEquals('Account', clone.Parent_Object_API_Name__c, 'Parent object is copied.');
        System.assertEquals('Email', clone.Template_Output_Type__c, 'Blank new output type keeps the source value.');
        System.assertEquals('Hi {{Parent.Name}}', clone.Subject_Template__c, 'Email clone keeps the subject.');
        System.assertEquals(true, clone.Allow_User_Edit_Before_Send__c, 'Email clone keeps edit-before-send.');

        System.assertEquals(2, [SELECT COUNT() FROM Weave_Template_Component__c WHERE Weave_Template_Config__c = :cloneId],
            'Components should be cloned.');
        System.assertEquals(2, [SELECT COUNT() FROM Weave_Template_Recipient__c WHERE Weave_Template_Config__c = :cloneId],
            'Recipients should be cloned.');
        System.assertEquals(2, [SELECT COUNT() FROM Weave_Template_Action__c WHERE Weave_Template_Config__c = :cloneId],
            'Actions should be cloned.');
        System.assertEquals(2, [SELECT COUNT() FROM Weave_Template_Attachment__c WHERE Weave_Template_Config__c = :cloneId],
            'Attachments should be cloned.');
        System.assertEquals(2, [SELECT COUNT() FROM Weave_Template_Component__c WHERE Weave_Template_Config__c = :saved.id],
            'The source template must be untouched.');

        Weave_Template_Action__c task = [
            SELECT Assigned_User_Id__c, Days_After_Send__c FROM Weave_Template_Action__c
            WHERE Weave_Template_Config__c = :cloneId AND Action_Type__c = 'Create Task'
        ];
        System.assertEquals(String.valueOf(u.Id), task.Assigned_User_Id__c, 'Action fields are copied verbatim.');
        System.assertEquals(3, task.Days_After_Send__c, 'Action fields are copied verbatim.');
    }

    // Query_API_Name__c is unique org-wide, so cloned queries get fresh keys and the
    // Parent_Query__c self-reference is remapped to the cloned parent.
    @IsTest
    static void cloneTemplate_withQueries_generatesUniqueQueryApiNames() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved = saveRichTemplate(u, 'Clone With Queries', true);
        Id cloneId;
        System.runAs(u) {
            cloneId = WeaveTemplateBuilderService.cloneTemplate(saved.id, 'Clone With Queries Copy', 'clone_with_queries_copy', null);
        }
        Map<String, Weave_Template_Query__c> srcByName = new Map<String, Weave_Template_Query__c>();
        for (Weave_Template_Query__c q : [
            SELECT Name, Query_API_Name__c FROM Weave_Template_Query__c WHERE Weave_Template_Config__c = :saved.id
        ]) {
            srcByName.put(q.Name, q);
        }
        List<Weave_Template_Query__c> cloned = [
            SELECT Id, Name, Query_API_Name__c, Parent_Query__c, Parent_Query__r.Weave_Template_Config__c
            FROM Weave_Template_Query__c WHERE Weave_Template_Config__c = :cloneId
        ];
        System.assertEquals(2, cloned.size(), 'Both queries should be cloned.');
        for (Weave_Template_Query__c q : cloned) {
            System.assertNotEquals(srcByName.get(q.Name).Query_API_Name__c, q.Query_API_Name__c,
                'Cloned query needs a new unique API name.');
            if (q.Parent_Query__c != null) {
                System.assertEquals(cloneId, q.Parent_Query__r.Weave_Template_Config__c,
                    'Parent query must point at the cloned parent.');
            }
        }
    }

    @IsTest
    static void cloneHelpers_remapQueryKeysOnlyInsideMergeTags() {
        Map<String, String> keyMap = new Map<String, String>{ 'contacts' => 'contacts_2' };
        String html = '<p>All contacts below</p>{{Section.contacts}}<td>{{contacts.Email}}</td>{{Parent.contacts_count__c}}';
        String remapped = WeaveTemplateBuilderService.remapQueryKeysInTags(html, keyMap);
        System.assertEquals(
            '<p>All contacts below</p>{{Section.contacts_2}}<td>{{contacts_2.Email}}</td>{{Parent.contacts_count__c}}',
            remapped, 'Only whole keys inside merge tags are rewritten.');
        System.assertEquals('{"queryKey":"contacts_2","label":"contacts list"}',
            WeaveTemplateBuilderService.remapQueryKeysInConfig('{"queryKey":"contacts","label":"contacts list"}', keyMap),
            'Config JSON values equal to a key are rewritten; other text is not.');
        System.assertEquals(null, WeaveTemplateBuilderService.remapQueryKeysInTags(null, keyMap), 'Null passes through.');
    }

    @IsTest
    static void cloneTemplate_toDocumentType_clearsEmailOnlyFields() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved = saveRichTemplate(u, 'Doc Clone Source', false);
        Id cloneId;
        System.runAs(u) {
            cloneId = WeaveTemplateBuilderService.cloneTemplate(saved.id, 'Doc Clone', 'doc_clone', 'Document');
        }
        Weave_Template_Config__c clone = [
            SELECT Subject_Template__c, Subject_Variant_B__c, Default_From_Email__c,
                   Allow_User_Edit_Before_Send__c, Store_Email_History__c, Template_Output_Type__c
            FROM Weave_Template_Config__c WHERE Id = :cloneId
        ];
        System.assertEquals('Document', clone.Template_Output_Type__c, 'Output type override should apply.');
        System.assertEquals(null, clone.Subject_Template__c, 'Document clones drop the subject.');
        System.assertEquals(null, clone.Subject_Variant_B__c, 'Document clones drop variant B.');
        System.assertEquals(null, clone.Default_From_Email__c, 'Document clones drop the from address.');
        System.assertEquals(false, clone.Allow_User_Edit_Before_Send__c, 'Document clones disable edit-before-send.');
        System.assertEquals(false, clone.Store_Email_History__c, 'Document clones disable email history.');
    }

    @IsTest
    static void cloneTemplate_validation_throws() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        Integer thrown = 0;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(baseDto('Clone Validation', 'Account'));
            try {
                WeaveTemplateBuilderService.cloneTemplate(null, 'n', 'a', null);
            } catch (AuraHandledException e) {
                thrown++;
            }
            try {
                WeaveTemplateBuilderService.cloneTemplate(saved.id, '', 'a', null);
            } catch (AuraHandledException e) {
                thrown++;
            }
            try {
                WeaveTemplateBuilderService.cloneTemplate(saved.id, 'n', '', null);
            } catch (AuraHandledException e) {
                thrown++;
            }
            WeaveTemplateBuilderService.deleteTemplate(saved.id);
            try {
                WeaveTemplateBuilderService.cloneTemplate(saved.id, 'n', 'a', null);
            } catch (AuraHandledException e) {
                thrown++;
            }
        }
        System.assertEquals(4, thrown, 'Null source, blank name, blank API name and missing source should each throw.');
    }

    @IsTest
    static void cloneTemplate_duplicateApiName_rollsBackAndThrows() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved = saveRichTemplate(u, 'Clone Dup Source', false);
        Boolean threw = false;
        System.runAs(u) {
            try {
                // Re-using the source's own (unique) API name must fail on insert
                WeaveTemplateBuilderService.cloneTemplate(saved.id, 'Dup', saved.apiName, null);
            } catch (AuraHandledException e) {
                threw = true;
            }
        }
        System.assert(threw, 'A duplicate API name should fail the clone.');
        System.assertEquals(0, [SELECT COUNT() FROM Weave_Template_Config__c WHERE Name = 'Dup'],
            'Nothing should be left behind after a failed clone.');
    }

    // ── generateApiName ───────────────────────────────────────────────────────

    @IsTest
    static void generateApiName_handlesBlankSymbolsAndCollisions() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        // generateApiName queries WITH USER_MODE, so run as the permissioned test user.
        System.runAs(u) {
            System.assertEquals('untitled', WeaveTemplateBuilderService.generateApiName(null), 'Null name -> untitled.');
            System.assertEquals('untitled', WeaveTemplateBuilderService.generateApiName('   '), 'Blank name -> untitled.');
            System.assertEquals('untitled', WeaveTemplateBuilderService.generateApiName('!!!'), 'Symbols only -> untitled.');
            System.assertEquals('hello_world', WeaveTemplateBuilderService.generateApiName('  Hello, World!  '),
                'Symbols collapse to single underscores and edges are trimmed.');

            insert new Weave_Template_Config__c(Name = 'Taken', API_Name__c = 'taken', Status__c = 'Draft',
                Parent_Object_API_Name__c = 'Account');
            insert new Weave_Template_Config__c(Name = 'Taken 2', API_Name__c = 'taken_2', Status__c = 'Draft',
                Parent_Object_API_Name__c = 'Account');
            System.assertEquals('taken_3', WeaveTemplateBuilderService.generateApiName('Taken'),
                'Collisions get the next free numeric suffix.');
        }
    }

    // ── File management ───────────────────────────────────────────────────────

    private static Id insertFile(String title, String ext, Id linkedTo) {
        ContentVersion cv = new ContentVersion(
            Title = title, PathOnClient = title + '.' + ext, VersionData = Blob.valueOf('data'));
        insert cv;
        Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
        insert new ContentDocumentLink(ContentDocumentId = docId, LinkedEntityId = linkedTo, ShareType = 'V');
        return cv.Id;
    }

    @IsTest
    static void getTemplateFiles_splitsImagesFromAttachments() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        List<Map<String, String>> images;
        List<Map<String, String>> attachments;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(baseDto('Files Template', 'Account'));
            insertFile('logo', 'png', saved.id);
            insertFile('contract', 'pdf', saved.id);
            images = WeaveTemplateBuilderService.getTemplateFiles(saved.id, 'image');
            attachments = WeaveTemplateBuilderService.getTemplateFiles(saved.id, 'attachment');
        }
        System.assertEquals(1, images.size(), 'One image should be returned.');
        System.assertEquals('logo', images[0].get('title'), 'Image title should match.');
        System.assertEquals(1, attachments.size(), 'One non-image attachment should be returned.');
        System.assertEquals('contract', attachments[0].get('title'), 'Attachment title should match.');
        System.assertNotEquals(null, attachments[0].get('contentDocumentId'), 'Document id should be provided.');
        System.assertEquals(0, WeaveTemplateBuilderService.getTemplateFiles(saved.id, 'other').size(),
            'An unknown file type filter returns nothing.');
    }

    @IsTest
    static void createPublicImageLink_createsThenReusesDistribution() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        String first;
        String second;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(baseDto('Link Template', 'Account'));
            Id versionId = insertFile('banner', 'png', saved.id);
            first = WeaveTemplateBuilderService.createPublicImageLink(versionId);
            second = WeaveTemplateBuilderService.createPublicImageLink(versionId);
            System.assertEquals(1, [SELECT COUNT() FROM ContentDistribution WHERE ContentVersionId = :versionId],
                'The distribution should be reused, not duplicated.');
        }
        System.assertEquals(first, second, 'Repeat calls should return the same URL.');
    }

    @IsTest
    static void deleteTemplateFile_removesDocument() {
        User u = WeaveTestHelper.getTestUser();
        WeaveTemplateSecurityService.enableManagementForTest();
        WeaveBuilderDTOs.WeaveBuilderTemplateDTO saved;
        Id docId;
        System.runAs(u) {
            saved = WeaveTemplateBuilderService.saveTemplate(baseDto('Delete File Template', 'Account'));
            Id versionId = insertFile('old', 'pdf', saved.id);
            docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :versionId].ContentDocumentId;
            WeaveTemplateBuilderService.deleteTemplateFile(docId);
        }
        System.assertEquals(0, [SELECT COUNT() FROM ContentDocument WHERE Id = :docId], 'The file should be deleted.');
    }

    // ── Security gate ─────────────────────────────────────────────────────────

    @IsTest
    static void publicMethods_withoutManagePermission_throw() {
        User u = WeaveTestHelper.getTestUser();
        // Deliberately do NOT call enableManagementForTest()
        Integer thrown = 0;
        System.runAs(u) {
            try { WeaveTemplateBuilderService.getOrgWideEmailAddresses(); } catch (AuraHandledException e) { thrown++; }
            try { WeaveTemplateBuilderService.getTemplates(); } catch (AuraHandledException e) { thrown++; }
            try { WeaveTemplateBuilderService.getAvailableObjects(); } catch (AuraHandledException e) { thrown++; }
            try { WeaveTemplateBuilderService.getUpdateableFieldsForObject('Account'); } catch (AuraHandledException e) { thrown++; }
            try { WeaveTemplateBuilderService.getRelationshipFields('Account'); } catch (AuraHandledException e) { thrown++; }
            try { WeaveTemplateBuilderService.getRelatedObjectsForQuery('Account'); } catch (AuraHandledException e) { thrown++; }
            try { WeaveTemplateBuilderService.getLookupFieldsForChildObject('Contact', 'Account'); } catch (AuraHandledException e) { thrown++; }
            try { WeaveTemplateBuilderService.loadTemplate(null); } catch (AuraHandledException e) { thrown++; }
            try { WeaveTemplateBuilderService.deleteTemplate(null); } catch (AuraHandledException e) { thrown++; }
            try { WeaveTemplateBuilderService.cloneTemplate(null, 'n', 'a', null); } catch (AuraHandledException e) { thrown++; }
        }
        System.assertEquals(10, thrown, 'Every management method should be gated by Weave_Manage_Templates.');
    }
}
