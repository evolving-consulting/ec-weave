@IsTest
private class WeaveSignatureSystemAccessTest {

    @IsTest
    static void loadBrandForRenderReturnsRenderFields() {
        Weave_Brand__c b = new Weave_Brand__c(
            Name = 'Test Brand', Primary_Color__c = '#112233',
            Secondary_Color__c = '#445566', Logo_URL__c = 'https://example.com/logo.png'
        );
        insert b;

        Test.startTest();
        WeaveBuilderDTOs.WeaveBrandDTO dto = WeaveSignatureSystemAccess.loadBrandForRender(b.Id);
        Test.stopTest();

        System.assertNotEquals(null, dto, 'Brand should load in system mode');
        System.assertEquals('#112233', dto.primaryColor, 'Primary color should map');
        System.assertEquals('https://example.com/logo.png', dto.logoUrl, 'Logo URL should map');
    }

    @IsTest
    static void nullAndMissingInputsReturnNull() {
        System.assertEquals(null, WeaveSignatureSystemAccess.loadBrandForRender(null), 'Null brand Id returns null');
        System.assertEquals(null, WeaveSignatureSystemAccess.getTemplateBrandAndName(null), 'Null template Id returns null');
        System.assertEquals(null, WeaveSignatureSystemAccess.getSigningSiteUrl(), 'No config returns null site URL');
        System.assertEquals(null, WeaveSignatureSystemAccess.getDefaultBrandId(), 'No config returns null default brand');
        System.assertEquals(0, WeaveSignatureSystemAccess.queryEmailTemplates(null).size(), 'No org-default templates');
    }

    @IsTest
    static void resolveBrandIdFollowsDecisionTree() {
        Weave_Brand__c docBrand = new Weave_Brand__c(Name = 'Doc Brand', Status__c = 'Active');
        Weave_Brand__c defBrand = new Weave_Brand__c(Name = 'Default Brand', Status__c = 'Active');
        Weave_Brand__c offBrand = new Weave_Brand__c(Name = 'Off Brand', Status__c = 'Inactive');
        insert new List<Weave_Brand__c>{ docBrand, defBrand, offBrand };

        // No settings default: document brand wins, otherwise null (built-in Weave defaults)
        System.assertEquals(docBrand.Id, WeaveSignatureSystemAccess.resolveBrandId(docBrand.Id), 'Document brand wins');
        System.assertEquals(null, WeaveSignatureSystemAccess.resolveBrandId(null), 'No brand anywhere resolves to null');
        System.assertEquals(null, WeaveSignatureSystemAccess.resolveBrandId(offBrand.Id), 'Inactive document brand is skipped');

        insert new Weave_Signature_Config__c(Default_Brand__c = defBrand.Id);
        System.assertEquals(docBrand.Id, WeaveSignatureSystemAccess.resolveBrandId(docBrand.Id), 'Document brand beats settings default');
        System.assertEquals(defBrand.Id, WeaveSignatureSystemAccess.resolveBrandId(null), 'Settings default used when document has none');
        System.assertEquals(defBrand.Id, WeaveSignatureSystemAccess.resolveBrandId(offBrand.Id), 'Inactive document brand falls through to settings default');
    }

    @IsTest
    static void brandIdForRequestPrefersStoredBrand() {
        Weave_Brand__c b = new Weave_Brand__c(Name = 'Stored', Status__c = 'Active');
        insert b;
        System.assertEquals(b.Id, WeaveSignatureSystemAccess.brandIdForRequest(new Weave_Signature_Request__c(Brand__c = b.Id)), 'Stored brand used');
        System.assertEquals(null, WeaveSignatureSystemAccess.brandIdForRequest(null), 'Null request');
    }

    @IsTest
    static void loadBrandForRenderReturnsReturnUrl() {
        Weave_Brand__c b = new Weave_Brand__c(Name = 'Ret', Return_URL__c = 'https://example.com/thanks');
        insert b;
        System.assertEquals('https://example.com/thanks', WeaveSignatureSystemAccess.loadBrandForRender(b.Id).returnUrl, 'Return URL maps');
    }
}
