@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs,PMD.ApexDoc')
@IsTest
private class WeaveRecordImageResolverTest {

    private static final String ACCT_NAME = 'Image Resolver Acct';

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Account a = new Account(Name = ACCT_NAME);
            insert a;
            Contact c = new Contact(FirstName = 'Img', LastName = 'Contact', AccountId = a.Id, Email = 'img@example.com');
            insert c;

            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Image Template', Status__c = 'Active', Parent_Object_API_Name__c = 'Account',
                Subject_Template__c = 'Subject {{Parent.Name}}'
            );
            insert t;

            // Body component referencing the gallery tag
            insert new Weave_Template_Component__c(
                Name = 'Body', Weave_Template_Config__c = t.Id, Component_Type__c = 'HTML Block',
                Region__c = 'Body', Display_Order__c = 1,
                HTML_Output__c = '<p>Photos:</p>{{Images.jobphotos}}<p>End</p>'
            );

            // Linked query for the related-record path
            Weave_Template_Query__c q = new Weave_Template_Query__c(
                Weave_Template_Config__c = t.Id, Query_API_Name__c = 'relcontacts',
                SOQL_Query__c = 'SELECT Id FROM Contact', Parent_Lookup_Field__c = 'AccountId'
            );
            insert q;

            // Source-record gallery
            insert new Weave_Template_Image_Source__c(
                Name = 'Image Source 1', Weave_Template_Config__c = t.Id,
                Image_API_Name__c = 'jobphotos', Image_Source__c = 'Source Record Files',
                Max_Images__c = 10, Image_Layout__c = '2 Columns', Image_Max_Width__c = 300,
                Show_Captions__c = true, Image_Sort__c = 'Title A-Z'
            );
            // Related-record gallery
            insert new Weave_Template_Image_Source__c(
                Name = 'Image Source 2', Weave_Template_Config__c = t.Id,
                Image_API_Name__c = 'relphotos', Image_Source__c = 'Related Record Files',
                Linked_Query__c = q.Id, Max_Images__c = 5, Image_Layout__c = 'Full Width',
                Show_Captions__c = false, Image_Sort__c = 'Newest'
            );

            // Attach an image file to the Account
            ContentVersion cv = new ContentVersion(
                Title = '01-Wall', PathOnClient = '01-Wall.png',
                VersionData = Blob.valueOf('fake-image-bytes')
            );
            insert cv;
            Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
            insert new ContentDocumentLink(
                ContentDocumentId = docId, LinkedEntityId = a.Id, ShareType = 'V'
            );
        }
    }

    private static Id acctId() {
        return [SELECT Id FROM Account WHERE Name = :ACCT_NAME LIMIT 1].Id;
    }

    private static Id templateId() {
        return [SELECT Id FROM Weave_Template_Config__c WHERE Name = 'Image Template' LIMIT 1].Id;
    }

    @IsTest
    static void renderGalleries_resolvesSourceAndRelated() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            Test.startTest();
            Map<String, String> galleries = WeaveRecordImageResolver.renderGalleries(templateId(), acctId());
            Test.stopTest();
            // Both configured galleries are keyed (public URLs are not generated in test context,
            // so the resolved HTML may be empty, but the map must contain both keys).
            System.assert(galleries.containsKey('jobphotos'), 'Source-record gallery key present');
            System.assert(galleries.containsKey('relphotos'), 'Related-record gallery key present');
        }
    }

    @IsTest
    static void renderGalleries_nullArgsReturnEmpty() {
        Map<String, String> none = WeaveRecordImageResolver.renderGalleries(null, null);
        System.assertEquals(0, none.size(), 'Null args yield empty map');
    }

    @IsTest
    static void renderEmail_stripsUnresolvedImageTag() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            Test.startTest();
            WeaveEmailTemplateRenderer.RenderedEmailDTO dto =
                WeaveEmailTemplateRenderer.renderEmail(templateId(), acctId(), false);
            Test.stopTest();
            System.assert(dto.htmlBody.contains('Photos:'), 'Surrounding content preserved');
            System.assert(dto.htmlBody.contains('End'), 'Trailing content preserved');
            System.assert(!dto.htmlBody.contains('{{Images.'), 'Image tag expanded/stripped, never leaked');
        }
    }

    @IsTest
    static void buildGalleryHtml_layoutsAndCaptions() {
        List<WeaveRecordImageResolver.ResolvedImage> imgs = new List<WeaveRecordImageResolver.ResolvedImage>{
            new WeaveRecordImageResolver.ResolvedImage('https://ex.com/a.png', 'Wall "North"'),
            new WeaveRecordImageResolver.ResolvedImage('https://ex.com/b.png', 'Wall South'),
            new WeaveRecordImageResolver.ResolvedImage('https://ex.com/c.png', 'Wall East')
        };

        // 2 Columns with captions (odd count exercises the empty trailing cell)
        Weave_Template_Image_Source__c twoCol = new Weave_Template_Image_Source__c(
            Image_Layout__c = '2 Columns', Show_Captions__c = true, Max_Images__c = 10, Image_Max_Width__c = 300
        );
        String html2 = WeaveRecordImageResolver.buildGalleryHtml(imgs, twoCol);
        System.assert(html2.contains('<img'), '2-col renders images');
        System.assert(html2.contains('#5b6270'), 'Caption div rendered when captions on');
        System.assert(html2.contains('&quot;'), 'Quotes in title are attribute-escaped');
        System.assert(!html2.contains('{{'), 'No stray tags');

        // 3 Columns, no captions
        Weave_Template_Image_Source__c threeCol = new Weave_Template_Image_Source__c(
            Image_Layout__c = '3 Columns', Show_Captions__c = false, Max_Images__c = 10
        );
        String html3 = WeaveRecordImageResolver.buildGalleryHtml(imgs, threeCol);
        System.assert(html3.contains('33%'), '3-col cell width');
        System.assert(!html3.contains('#5b6270'), 'No caption div when captions suppressed');

        // Fixed Width
        Weave_Template_Image_Source__c fixed = new Weave_Template_Image_Source__c(
            Image_Layout__c = 'Fixed Width', Show_Captions__c = true, Image_Max_Width__c = 250
        );
        String htmlF = WeaveRecordImageResolver.buildGalleryHtml(imgs, fixed);
        System.assert(htmlF.contains('250px'), 'Fixed width applied');

        // Full Width with max-width cap
        Weave_Template_Image_Source__c full = new Weave_Template_Image_Source__c(
            Image_Layout__c = 'Full Width', Show_Captions__c = false, Image_Max_Width__c = 600
        );
        String htmlW = WeaveRecordImageResolver.buildGalleryHtml(imgs, full);
        System.assert(htmlW.contains('max-width:600px'), 'Full-width cap applied');

        // Empty list → empty string
        System.assertEquals('', WeaveRecordImageResolver.buildGalleryHtml(
            new List<WeaveRecordImageResolver.ResolvedImage>(), full), 'Empty list yields empty html');
    }
}
