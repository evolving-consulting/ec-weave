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
}
