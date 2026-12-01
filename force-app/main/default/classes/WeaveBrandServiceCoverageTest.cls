@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexDoc,PMD.CyclomaticComplexity,PMD.ExcessivePublicCount,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveBrandServiceCoverageTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    private static WeaveBuilderDTOs.WeaveBrandDTO dto(String name) {
        WeaveBuilderDTOs.WeaveBrandDTO d = new WeaveBuilderDTOs.WeaveBrandDTO();
        d.name = name;
        return d;
    }

    private static void assertSaveThrows(WeaveBuilderDTOs.WeaveBrandDTO d, String why) {
        try {
            WeaveBrandService.saveBrand(d);
            System.assert(false, 'Expected AuraHandledException: ' + why);
        } catch (AuraHandledException expected) {
            System.assertNotEquals(null, expected, why);
        }
    }

    // ── saveBrand validation ─────────────────────────────────────────────────

    @IsTest
    static void saveBrand_nullDto_throws() {
        WeaveTemplateSecurityService.enableManagementForTest();
        System.runAs(WeaveTestHelper.getTestUser()) {
            assertSaveThrows(null, 'null dto');
        }
    }

    @IsTest
    static void saveBrand_invalidSecondaryColor_throws() {
        WeaveTemplateSecurityService.enableManagementForTest();
        System.runAs(WeaveTestHelper.getTestUser()) {
            WeaveBuilderDTOs.WeaveBrandDTO d = dto('Bad Secondary');
            d.secondaryColor = 'red';
            assertSaveThrows(d, 'secondary color');
        }
    }

    @IsTest
    static void saveBrand_unsafeHeaderOrFooterHtml_throws() {
        WeaveTemplateSecurityService.enableManagementForTest();
        System.runAs(WeaveTestHelper.getTestUser()) {
            WeaveBuilderDTOs.WeaveBrandDTO h = dto('Bad Header');
            h.headerHtml = '<script>alert(1)</script>';
            assertSaveThrows(h, 'header html');
            WeaveBuilderDTOs.WeaveBrandDTO f = dto('Bad Footer');
            f.footerHtml = '<script>alert(1)</script>';
            assertSaveThrows(f, 'footer html');
        }
    }

    @IsTest
    static void saveBrand_withoutPermission_throws() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            assertSaveThrows(dto('No Perm'), 'permission');
            try {
                WeaveBrandService.loadBrand(null);
                System.assert(false, 'loadBrand requires permission');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            }
            try {
                WeaveBrandService.deleteBrand(null);
                System.assert(false, 'deleteBrand requires permission');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            }
        }
    }

    // ── saveBrand defaults / mapping ─────────────────────────────────────────

    @IsTest
    static void saveBrand_defaultsAppliedAndRoundTrips() {
        WeaveTemplateSecurityService.enableManagementForTest();
        System.runAs(WeaveTestHelper.getTestUser()) {
            WeaveBuilderDTOs.WeaveBrandDTO d = dto('Defaults Brand');
            d.orgWideEmailAddress = '';
            d.physicalAddress = '1 Main St';
            d.unsubscribeUrl = 'https://example.com/unsub';
            d.headerHtml = '<p>H</p>';
            d.footerHtml = '<p>F</p>';
            d.description = 'Desc';
            d.contactEmail = 'brand@example.com';
            d.contactPhone = '555-0100';
            WeaveBuilderDTOs.WeaveBrandDTO saved = WeaveBrandService.saveBrand(d);
            System.assertEquals('Active', saved.status, 'Blank status defaults to Active');
            System.assertEquals('Unsubscribe', saved.unsubscribeLabel, 'Blank label defaults');
            System.assertEquals('Visual', saved.headerEditorMode);
            System.assertEquals('Visual', saved.footerEditorMode);
            System.assertEquals('1 Main St', saved.physicalAddress);
            System.assertEquals('brand@example.com', saved.contactEmail);
            System.assertEquals('555-0100', saved.contactPhone);
            System.assertEquals('Desc', saved.description);
            System.assertEquals('defaults_brand', saved.apiName);
        }
    }

    @IsTest
    static void saveBrand_customModesAndLabelPreserved() {
        WeaveTemplateSecurityService.enableManagementForTest();
        System.runAs(WeaveTestHelper.getTestUser()) {
            WeaveBuilderDTOs.WeaveBrandDTO d = dto('Modes Brand');
            d.status = 'Inactive';
            d.unsubscribeLabel = 'Opt out';
            d.headerEditorMode = 'HTML';
            d.footerEditorMode = 'HTML';
            WeaveBuilderDTOs.WeaveBrandDTO saved = WeaveBrandService.saveBrand(d);
            System.assertEquals('Inactive', saved.status);
            System.assertEquals('Opt out', saved.unsubscribeLabel);
            System.assertEquals('HTML', saved.headerEditorMode);
            System.assertEquals('HTML', saved.footerEditorMode);
        }
    }

    // ── read helpers ─────────────────────────────────────────────────────────

    @IsTest
    static void loadBrand_nullIdReturnsEmptyDto_unknownIdThrows() {
        WeaveTemplateSecurityService.enableManagementForTest();
        System.runAs(WeaveTestHelper.getTestUser()) {
            WeaveBuilderDTOs.WeaveBrandDTO empty = WeaveBrandService.loadBrand(null);
            System.assertEquals(null, empty.id);
            Weave_Brand__c temp = new Weave_Brand__c(Name = 'Gone', API_Name__c = 'gone', Status__c = 'Active');
            insert temp;
            Id goneId = temp.Id;
            delete temp;
            try {
                WeaveBrandService.loadBrand(goneId);
                System.assert(false, 'Expected not found');
            } catch (AuraHandledException expected) {
                System.assertNotEquals(null, expected);
            }
        }
    }

    @IsTest
    static void getBrands_mapsSummaryFields() {
        WeaveTemplateSecurityService.enableManagementForTest();
        System.runAs(WeaveTestHelper.getTestUser()) {
            insert new Weave_Brand__c(
                Name = 'Summary Brand', API_Name__c = 'summary_brand', Status__c = 'Active',
                Primary_Color__c = '#112233', Secondary_Color__c = '#445566', Description__c = 'Sum'
            );
            List<WeaveBuilderDTOs.WeaveBrandSummaryDTO> list1 = WeaveBrandService.getBrands();
            System.assertEquals(1, list1.size());
            System.assertEquals('summary_brand', list1[0].apiName);
            System.assertEquals('#112233', list1[0].primaryColor);
            System.assertEquals('Sum', list1[0].description);
        }
    }

    @IsTest
    static void deleteBrand_nullOrMissingIsNoOp() {
        WeaveTemplateSecurityService.enableManagementForTest();
        System.runAs(WeaveTestHelper.getTestUser()) {
            WeaveBrandService.deleteBrand(null);
            Weave_Brand__c temp = new Weave_Brand__c(Name = 'Tmp', API_Name__c = 'tmp', Status__c = 'Active');
            insert temp;
            Id id1 = temp.Id;
            delete temp;
            WeaveBrandService.deleteBrand(id1);
            System.assertEquals(0, [SELECT COUNT() FROM Weave_Brand__c]);
        }
    }

    // ── generateBrandApiName ─────────────────────────────────────────────────

    @IsTest
    static void generateBrandApiName_blankSymbolsAndCollisions() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            System.assertEquals('untitled_brand', WeaveBrandService.generateBrandApiName(''));
            System.assertEquals('untitled_brand', WeaveBrandService.generateBrandApiName('!!!'));
            System.assertEquals('acme_inc', WeaveBrandService.generateBrandApiName('  Acme, Inc.  '));
            insert new Weave_Brand__c(Name = 'Acme', API_Name__c = 'acme', Status__c = 'Active');
            System.assertEquals('acme_2', WeaveBrandService.generateBrandApiName('Acme'));
            insert new Weave_Brand__c(Name = 'Acme 2', API_Name__c = 'acme_2', Status__c = 'Active');
            System.assertEquals('acme_3', WeaveBrandService.generateBrandApiName('Acme'));
        }
    }

    // ── files / images ───────────────────────────────────────────────────────

    private static Id insertFile(Id brandId, String path) {
        ContentVersion cv = new ContentVersion(Title = path, PathOnClient = path, VersionData = Blob.valueOf('x'));
        insert cv;
        Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
        insert new ContentDocumentLink(ContentDocumentId = docId, LinkedEntityId = brandId, ShareType = 'V');
        return cv.Id;
    }

    @IsTest
    static void getBrandFiles_returnsOnlyImages_withPublicUrlWhenDistributed() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Weave_Brand__c brand = new Weave_Brand__c(Name = 'Files', API_Name__c = 'files', Status__c = 'Active');
            insert brand;
            Id imageVersion = insertFile(brand.Id, 'logo.png');
            insertFile(brand.Id, 'notes.txt');
            insert new ContentDistribution(
                Name = 'd', ContentVersionId = imageVersion, PreferencesAllowViewInBrowser = true
            );
            List<Map<String, String>> files = WeaveBrandService.getBrandFiles(brand.Id);
            System.assertEquals(1, files.size(), 'Only image types returned');
            System.assertEquals('logo.png', files[0].get('title'));
            System.assertEquals(imageVersion, files[0].get('contentVersionId'));
        }
    }

    @IsTest
    static void getBrandFiles_noLinks_returnsEmpty() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Weave_Brand__c brand = new Weave_Brand__c(Name = 'Empty', API_Name__c = 'empty', Status__c = 'Active');
            insert brand;
            System.assertEquals(0, WeaveBrandService.getBrandFiles(brand.Id).size());
        }
    }

    @IsTest
    static void createBrandPublicImageLink_createsThenReusesDistribution() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Weave_Brand__c brand = new Weave_Brand__c(Name = 'Link', API_Name__c = 'link', Status__c = 'Active');
            insert brand;
            Id versionId = insertFile(brand.Id, 'logo.png');
            Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :versionId].ContentDocumentId;
            brand.Logo_Content_Document_Id__c = docId;
            update brand;

            String first = WeaveBrandService.createBrandPublicImageLink(brand.Id, versionId);
            System.assertEquals(1, [SELECT COUNT() FROM ContentDistribution WHERE ContentVersionId = :versionId]);
            String second = WeaveBrandService.createBrandPublicImageLink(brand.Id, versionId);
            System.assertEquals(first, second, 'Existing distribution is reused');
            System.assertEquals(1, [SELECT COUNT() FROM ContentDistribution WHERE ContentVersionId = :versionId]);
            if (String.isNotBlank(first)) {
                System.assertEquals(first, [SELECT Logo_URL__c FROM Weave_Brand__c WHERE Id = :brand.Id].Logo_URL__c,
                    'Logo URL synced when the version belongs to the logo document');
            }
        }
    }

    @IsTest
    static void createBrandPublicImageLink_nonLogoFile_doesNotChangeLogoUrl() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Weave_Brand__c brand = new Weave_Brand__c(Name = 'NoLogo', API_Name__c = 'nologo', Status__c = 'Active');
            insert brand;
            Id versionId = insertFile(brand.Id, 'other.png');
            WeaveBrandService.createBrandPublicImageLink(brand.Id, versionId);
            System.assertEquals(null, [SELECT Logo_URL__c FROM Weave_Brand__c WHERE Id = :brand.Id].Logo_URL__c);
            WeaveBrandService.createBrandPublicImageLink(null, versionId);
        }
    }

    @IsTest
    static void deleteBrandFile_removesDocument() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Weave_Brand__c brand = new Weave_Brand__c(Name = 'Del', API_Name__c = 'del', Status__c = 'Active');
            insert brand;
            Id versionId = insertFile(brand.Id, 'logo.png');
            Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :versionId].ContentDocumentId;
            WeaveBrandService.deleteBrandFile(docId);
            System.assertEquals(0, [SELECT COUNT() FROM ContentDocument WHERE Id = :docId]);
        }
    }
}
