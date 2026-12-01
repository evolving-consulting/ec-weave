@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveSignatureEmailTemplateServiceTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    // ── Constants ─────────────────────────────────────────────────────────────

    @IsTest
    static void constants_allTypesHasFourEntries() {
        System.assertEquals(4, WeaveSignatureEmailTemplateService.ALL_TYPES.size());
        System.assert(WeaveSignatureEmailTemplateService.ALL_TYPES.contains(WeaveSignatureEmailTemplateService.TYPE_REQUEST));
        System.assert(WeaveSignatureEmailTemplateService.ALL_TYPES.contains(WeaveSignatureEmailTemplateService.TYPE_REMINDER));
        System.assert(WeaveSignatureEmailTemplateService.ALL_TYPES.contains(WeaveSignatureEmailTemplateService.TYPE_VERIFICATION));
        System.assert(WeaveSignatureEmailTemplateService.ALL_TYPES.contains(WeaveSignatureEmailTemplateService.TYPE_COMPLETION));
    }

    // ── getEmailTemplates — no stored records ─────────────────────────────────

    @IsTest
    static void getEmailTemplates_nullBrand_returnsFourDefaults() {
        User u = WeaveTestHelper.getTestUser();
        List<WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO> result;
        System.runAs(u) {
            result = WeaveSignatureEmailTemplateService.getEmailTemplates(null);
        }
        System.assertNotEquals(null, result);
        System.assertEquals(4, result.size(), 'Should return one entry per email type.');
    }

    @IsTest
    static void getEmailTemplates_eachResultHasEmailType() {
        User u = WeaveTestHelper.getTestUser();
        List<WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO> result;
        System.runAs(u) {
            result = WeaveSignatureEmailTemplateService.getEmailTemplates(null);
        }
        for (WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO dto : result) {
            System.assertNotEquals(null, dto.emailType, 'Each template should have an emailType.');
        }
    }

    // ── getEmailTemplate — single type ────────────────────────────────────────

    @IsTest
    static void getEmailTemplate_requestType_returnsDefault() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO result;
        System.runAs(u) {
            result = WeaveSignatureEmailTemplateService.getEmailTemplate(null, WeaveSignatureEmailTemplateService.TYPE_REQUEST);
        }
        System.assertNotEquals(null, result);
        System.assertEquals(WeaveSignatureEmailTemplateService.TYPE_REQUEST, result.emailType);
    }

    @IsTest
    static void getEmailTemplate_reminderType_returnsDefault() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO result;
        System.runAs(u) {
            result = WeaveSignatureEmailTemplateService.getEmailTemplate(null, WeaveSignatureEmailTemplateService.TYPE_REMINDER);
        }
        System.assertNotEquals(null, result);
        System.assertEquals(WeaveSignatureEmailTemplateService.TYPE_REMINDER, result.emailType);
    }

    // ── saveEmailTemplate ─────────────────────────────────────────────────────

    @IsTest
    static void saveEmailTemplate_newRecord_savesAndReturnsId() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO dto = new WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO();
        dto.emailType  = WeaveSignatureEmailTemplateService.TYPE_REQUEST;
        dto.subject    = 'Please sign: {{DocumentTitle}}';
        dto.body       = '<p>Dear {{SignerName}},</p>';
        dto.brandName  = 'Default';
        dto.isActive   = true;

        WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO result;
        System.runAs(u) {
            result = WeaveSignatureEmailTemplateService.saveEmailTemplate(JSON.serialize(dto));
        }
        System.assertNotEquals(null, result.id, 'Save should assign an Id.');
    }

    @IsTest
    static void saveEmailTemplate_updateRecord_preservesId() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO dto = new WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO();
        dto.emailType  = WeaveSignatureEmailTemplateService.TYPE_REMINDER;
        dto.subject    = 'Reminder: sign the doc';
        dto.body       = '<p>Reminder body</p>';
        dto.brandName  = 'Default';
        dto.isActive   = true;

        WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO first;
        System.runAs(u) {
            first = WeaveSignatureEmailTemplateService.saveEmailTemplate(JSON.serialize(dto));
        }

        dto.id = first.id;
        dto.subject = 'Updated reminder subject';
        WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO updated;
        System.runAs(u) {
            updated = WeaveSignatureEmailTemplateService.saveEmailTemplate(JSON.serialize(dto));
        }
        System.assertEquals(first.id, updated.id, 'ID should be preserved on update.');
    }

    @IsTest
    static void saveEmailTemplate_invalidJson_throwsAuraHandledException() {
        try {
            WeaveSignatureEmailTemplateService.saveEmailTemplate('not-json');
            System.assert(false, 'Should throw');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    // ── getEmailTemplate — after save ─────────────────────────────────────────

    @IsTest
    static void getEmailTemplate_afterSave_returnsSavedRecord() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO dto = new WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO();
        dto.emailType  = WeaveSignatureEmailTemplateService.TYPE_COMPLETION;
        dto.subject    = 'Completion: {{DocumentTitle}}';
        dto.body       = '<p>Completed!</p>';
        dto.brandName  = 'Default';
        dto.isActive   = true;

        System.runAs(u) {
            WeaveSignatureEmailTemplateService.saveEmailTemplate(JSON.serialize(dto));
        }

        WeaveBuilderDTOs.WeaveSignatureEmailTemplateDTO loaded;
        System.runAs(u) {
            loaded = WeaveSignatureEmailTemplateService.getEmailTemplate(null, WeaveSignatureEmailTemplateService.TYPE_COMPLETION);
        }
        System.assertNotEquals(null, loaded.id, 'Should load saved record.');
        System.assertEquals(WeaveSignatureEmailTemplateService.TYPE_COMPLETION, loaded.emailType);
    }
}
