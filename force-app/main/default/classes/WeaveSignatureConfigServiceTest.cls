@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveSignatureConfigServiceTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    // ── getConfig — no existing record ────────────────────────────────────────

    @IsTest
    static void getConfig_noRecord_returnsDefaultDTO() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveSignatureConfigDTO dto;
        System.runAs(u) {
            dto = WeaveSignatureConfigService.getConfig();
        }
        System.assertNotEquals(null, dto, 'Should return a default DTO when no config exists.');
        System.assertEquals(null, dto.id, 'No ID on default config.');
    }

    // ── saveConfig — create new ───────────────────────────────────────────────

    @IsTest
    static void saveConfig_newRecord_createsAndReturnsId() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveSignatureConfigDTO dto = new WeaveBuilderDTOs.WeaveSignatureConfigDTO();
        dto.signatureSiteUrl        = 'https://weave.force.com/sign';
        dto.defaultFromEmail        = 'noreply@example.com';
        dto.linkExpirationDays      = 3;
        dto.remindersEnabled        = true;
        dto.reminderHours           = '24';
        dto.requireEmailVerification = false;
        dto.prefillSignerEmail      = true;

        WeaveBuilderDTOs.WeaveSignatureConfigDTO result;
        System.runAs(u) {
            result = WeaveSignatureConfigService.saveConfig(JSON.serialize(dto));
        }
        System.assertNotEquals(null, result.id, 'Save should return an ID.');
    }

    // ── saveConfig — update existing ──────────────────────────────────────────

    @IsTest
    static void saveConfig_existingRecord_updatesAndReturnsId() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveSignatureConfigDTO dto = new WeaveBuilderDTOs.WeaveSignatureConfigDTO();
        dto.signatureSiteUrl = 'https://weave.force.com/sign-v1';
        dto.linkExpirationDays = 2;

        WeaveBuilderDTOs.WeaveSignatureConfigDTO first;
        System.runAs(u) {
            first = WeaveSignatureConfigService.saveConfig(JSON.serialize(dto));
        }

        dto.id = first.id;
        dto.signatureSiteUrl = 'https://weave.force.com/sign-v2';
        WeaveBuilderDTOs.WeaveSignatureConfigDTO updated;
        System.runAs(u) {
            updated = WeaveSignatureConfigService.saveConfig(JSON.serialize(dto));
        }
        System.assertEquals(first.id, updated.id, 'ID should be preserved on update.');
        System.assertEquals('https://weave.force.com/sign-v2', updated.signatureSiteUrl);
    }

    // ── saveConfig — invalid JSON → AuraHandledException ─────────────────────

    @IsTest
    static void saveConfig_invalidJson_throwsAuraHandledException() {
        try {
            WeaveSignatureConfigService.saveConfig('not-valid-json');
            System.assert(false, 'Should throw for invalid JSON.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    // ── getOrgWideEmailAddresses ──────────────────────────────────────────────

    @IsTest
    static void getOrgWideEmailAddresses_returnsListWithoutError() {
        User u = WeaveTestHelper.getTestUser();
        List<WeaveBuilderDTOs.WeaveOrgWideEmailDTO> results;
        System.runAs(u) {
            results = WeaveSignatureConfigService.getOrgWideEmailAddresses();
        }
        System.assertNotEquals(null, results, 'Should return a list (may be empty in test org).');
    }

    // ── getSetupStatus ────────────────────────────────────────────────────────

    @IsTest
    static void getSetupStatus_returnsStatusWithFiveChecks() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveSignatureSetupStatusDTO status;
        System.runAs(u) {
            status = WeaveSignatureConfigService.getSetupStatus();
        }
        System.assertNotEquals(null, status);
        System.assertEquals(5, status.checks.size(), 'Should return 5 setup checks.');
    }

    @IsTest
    static void getSetupStatus_allPassedFieldSet() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveSignatureSetupStatusDTO status;
        System.runAs(u) {
            status = WeaveSignatureConfigService.getSetupStatus();
        }
        // allPassed is derived from checks — just verify it's a boolean
        System.assert(status.allPassed == true || status.allPassed == false,
            'allPassed should be a boolean.');
    }

    @IsTest
    static void getSetupStatus_checksHaveLabels() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveSignatureSetupStatusDTO status;
        System.runAs(u) {
            status = WeaveSignatureConfigService.getSetupStatus();
        }
        for (WeaveBuilderDTOs.WeaveSignatureSetupCheckDTO c : status.checks) {
            System.assertNotEquals(null, c.label, 'Each check should have a label.');
            System.assertNotEquals(null, c.detail, 'Each check should have detail text.');
        }
    }

    // ── getConfig — after save ────────────────────────────────────────────────

    @IsTest
    static void getConfig_afterSave_returnsCorrectValues() {
        User u = WeaveTestHelper.getTestUser();
        WeaveBuilderDTOs.WeaveSignatureConfigDTO dto = new WeaveBuilderDTOs.WeaveSignatureConfigDTO();
        dto.signatureSiteUrl  = 'https://my.force.com/sign';
        dto.linkExpirationDays = 7;
        dto.remindersEnabled  = false;

        System.runAs(u) {
            WeaveSignatureConfigService.saveConfig(JSON.serialize(dto));
        }

        WeaveBuilderDTOs.WeaveSignatureConfigDTO loaded;
        System.runAs(u) {
            loaded = WeaveSignatureConfigService.getConfig();
        }
        System.assertNotEquals(null, loaded.id, 'Config should be retrievable after save.');
        System.assertEquals('https://my.force.com/sign', loaded.signatureSiteUrl);
        System.assertEquals(7, loaded.linkExpirationDays);
    }
}
