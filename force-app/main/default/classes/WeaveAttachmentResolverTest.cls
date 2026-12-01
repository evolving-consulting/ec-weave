@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveAttachmentResolverTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name                     = 'Attachment Test Template',
                Status__c                = 'Active',
                Parent_Object_API_Name__c = 'Contact',
                Subject_Template__c      = 'Test Subject',
                Allow_User_Edit_Before_Send__c = true,
                Store_Email_History__c   = false
            );
            insert t;

            Contact c = new Contact(FirstName = 'Attach', LastName = 'Test', Email = 'attach@example.com');
            insert c;
        }
    }

    // ── No attachments configured ─────────────────────────────────────────────

    @IsTest
    static void resolveDocumentIds_noAttachmentConfigs_returnsEmpty() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        Test.startTest();
        List<Id> docIds;
        System.runAs(u) {
            docIds = WeaveAttachmentResolver.resolveDocumentIds(t.Id, c.Id);
        }
        Test.stopTest();

        System.assertNotEquals(null, docIds, 'Should return a list (not null).');
        System.assertEquals(0, docIds.size(), 'No attachment configs → empty list.');
    }

    // ── Static File attachment (blank documentId) ─────────────────────────────

    @IsTest
    static void resolveDocumentIds_staticFileWithBlankId_returnsEmpty() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        Weave_Template_Attachment__c cfg = new Weave_Template_Attachment__c(
            Weave_Template_Config__c    = t.Id,
            Attachment_Source__c        = 'Static File',
            Static_Content_Document_Id__c = '',
            Active__c                   = true,
            Display_Order__c            = 1,
            Max_Attachments__c          = 5
        );
        insert cfg;

        Test.startTest();
        List<Id> docIds;
        System.runAs(u) {
            docIds = WeaveAttachmentResolver.resolveDocumentIds(t.Id, c.Id);
        }
        Test.stopTest();

        System.assertEquals(0, docIds.size(), 'Blank Static_Content_Document_Id__c should resolve to empty.');
    }

    // ── Source Record Files (no linked files) ─────────────────────────────────

    @IsTest
    static void resolveDocumentIds_sourceRecordFiles_noLinkedFiles_returnsEmpty() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        Weave_Template_Attachment__c cfg = new Weave_Template_Attachment__c(
            Weave_Template_Config__c = t.Id,
            Attachment_Source__c     = 'Source Record Files',
            Active__c                = true,
            Display_Order__c         = 1,
            Max_Attachments__c       = 5
        );
        insert cfg;

        Test.startTest();
        List<Id> docIds;
        System.runAs(u) {
            docIds = WeaveAttachmentResolver.resolveDocumentIds(t.Id, c.Id);
        }
        Test.stopTest();

        System.assertEquals(0, docIds.size(), 'Contact with no files should return empty.');
    }

    // ── Source Record Files with a linked ContentDocument ─────────────────────

    @IsTest
    static void resolveDocumentIds_sourceRecordFiles_withLinkedFile_returnsDocId() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        // Create a ContentVersion → ContentDocument
        ContentVersion cv = new ContentVersion(
            Title       = 'Test File',
            PathOnClient = 'test.txt',
            VersionData  = Blob.valueOf('hello'),
            IsMajorVersion = true
        );
        insert cv;
        cv = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];

        // Link the ContentDocument to the Contact
        insert new ContentDocumentLink(
            ContentDocumentId = cv.ContentDocumentId,
            LinkedEntityId    = c.Id,
            ShareType         = 'V'
        );

        Weave_Template_Attachment__c cfg = new Weave_Template_Attachment__c(
            Weave_Template_Config__c = t.Id,
            Attachment_Source__c     = 'Source Record Files',
            Active__c                = true,
            Display_Order__c         = 1,
            Max_Attachments__c       = 5
        );
        insert cfg;

        Test.startTest();
        List<Id> docIds;
        System.runAs(u) {
            docIds = WeaveAttachmentResolver.resolveDocumentIds(t.Id, c.Id);
        }
        Test.stopTest();

        System.assertEquals(1, docIds.size(), 'Should resolve one linked ContentDocument.');
        System.assertEquals(cv.ContentDocumentId, docIds[0]);
    }

    // ── Source Record Files with title filter ─────────────────────────────────

    @IsTest
    static void resolveDocumentIds_titleFilter_matchesFile() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        ContentVersion cv = new ContentVersion(
            Title        = 'Invoice 001',
            PathOnClient = 'invoice.txt',
            VersionData  = Blob.valueOf('content'),
            IsMajorVersion = true
        );
        insert cv;
        cv = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];
        insert new ContentDocumentLink(ContentDocumentId = cv.ContentDocumentId, LinkedEntityId = c.Id, ShareType = 'V');

        Weave_Template_Attachment__c cfg = new Weave_Template_Attachment__c(
            Weave_Template_Config__c = t.Id,
            Attachment_Source__c     = 'Source Record Files',
            File_Title_Filter__c     = 'Invoice',
            Active__c                = true,
            Display_Order__c         = 1,
            Max_Attachments__c       = 5
        );
        insert cfg;

        Test.startTest();
        List<Id> docIds;
        System.runAs(u) {
            docIds = WeaveAttachmentResolver.resolveDocumentIds(t.Id, c.Id);
        }
        Test.stopTest();

        System.assertEquals(1, docIds.size(), 'Title filter should match the Invoice file.');
    }

    // ── Inactive config skipped ───────────────────────────────────────────────

    @IsTest
    static void resolveDocumentIds_inactiveConfig_skipped() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        Weave_Template_Attachment__c cfg = new Weave_Template_Attachment__c(
            Weave_Template_Config__c = t.Id,
            Attachment_Source__c     = 'Source Record Files',
            Active__c                = false,
            Display_Order__c         = 1,
            Max_Attachments__c       = 5
        );
        insert cfg;

        Test.startTest();
        List<Id> docIds;
        System.runAs(u) {
            docIds = WeaveAttachmentResolver.resolveDocumentIds(t.Id, c.Id);
        }
        Test.stopTest();

        System.assertEquals(0, docIds.size(), 'Inactive attachment config should be skipped.');
    }
}
