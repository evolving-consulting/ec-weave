@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CyclomaticComplexity,PMD.CognitiveComplexity,PMD.ApexDoc,PMD.NcssMethodCount')
@IsTest
private class WeaveRecipSegCtrlCoverageTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            insert new List<Contact>{
                new Contact(FirstName = 'Ann', LastName = 'Alpha', Email = 'ann@example.com', Title = 'ann@example.com'),
                new Contact(FirstName = 'Bob', LastName = 'Beta', Email = 'bob@example.com', Title = 'not-an-email'),
                new Contact(FirstName = 'Cy', LastName = 'Gamma', Email = 'cy@example.com')
            };
            insert new Weave_Recipient_Segment__c(
                Name = 'Active Contacts', Object_API_Name__c = 'Contact', Email_Field_API_Name__c = 'Email',
                Name_Field_API_Name__c = 'Name', Status__c = 'Active'
            );
            insert new Weave_Recipient_Segment__c(
                Name = 'Inactive Accounts', Object_API_Name__c = 'Account', Email_Field_API_Name__c = 'Name',
                Status__c = 'Inactive'
            );
        }
    }

    private static Id fakeSegmentId() {
        return Weave_Recipient_Segment__c.SObjectType.getDescribe().getKeyPrefix() + '000000000000AAA';
    }

    private static Weave_Recipient_Segment__c newSegment(String name, String email, String nameField, String filter) {
        return new Weave_Recipient_Segment__c(
            Name = name, Object_API_Name__c = 'Contact', Email_Field_API_Name__c = email,
            Name_Field_API_Name__c = nameField, SOQL_Filter__c = filter, Status__c = 'Active'
        );
    }

    // ── getSegments / getActiveSegments ───────────────────────────────────────

    @IsTest
    static void getSegments_returnsAllStatusesSortedByName() {
        List<Weave_Recipient_Segment__c> segs;
        System.runAs(WeaveTestHelper.getTestUser()) {
            segs = WeaveRecipientSegmentController.getSegments();
        }
        System.assertEquals(2, segs.size());
        System.assertEquals('Active Contacts', segs[0].Name);
        System.assertEquals('Inactive Accounts', segs[1].Name);
    }

    @IsTest
    static void getActiveSegments_excludesInactive() {
        List<Weave_Recipient_Segment__c> segs;
        System.runAs(WeaveTestHelper.getTestUser()) {
            segs = WeaveRecipientSegmentController.getActiveSegments('');
        }
        System.assertEquals(1, segs.size());
        System.assertEquals('Active Contacts', segs[0].Name);
    }

    // ── previewSegmentCount ───────────────────────────────────────────────────

    @IsTest
    static void previewSegmentCount_nullId_throws() {
        Boolean thrown = false;
        try {
            WeaveRecipientSegmentController.previewSegmentCount(null);
        } catch (AuraHandledException e) {
            thrown = true;
        }
        System.assert(thrown);
    }

    @IsTest
    static void previewSegmentCount_unknownSegment_throws() {
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try {
                WeaveRecipientSegmentController.previewSegmentCount(fakeSegmentId());
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown);
    }

    @IsTest
    static void previewSegmentCount_withFilter_countsMatchingOnly() {
        Integer count;
        System.runAs(WeaveTestHelper.getTestUser()) {
            Weave_Recipient_Segment__c seg = newSegment('Filtered', 'Email', null, 'LastName = \'Alpha\'');
            insert seg;
            count = WeaveRecipientSegmentController.previewSegmentCount(seg.Id);
        }
        System.assertEquals(1, count);
    }

    @IsTest
    static void previewSegmentCount_noFilter_countsAll() {
        Integer count;
        System.runAs(WeaveTestHelper.getTestUser()) {
            Id segId = [SELECT Id FROM Weave_Recipient_Segment__c WHERE Name = 'Active Contacts'].Id;
            count = WeaveRecipientSegmentController.previewSegmentCount(segId);
        }
        System.assertEquals(3, count);
    }

    @IsTest
    static void previewSegmentCount_badFilter_wrapsException() {
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            Weave_Recipient_Segment__c seg = newSegment('Bad', 'Email', null, 'NoSuchField__x = 1');
            insert seg;
            try {
                WeaveRecipientSegmentController.previewSegmentCount(seg.Id);
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown, 'Invalid filter should surface as AuraHandledException');
    }

    // ── previewSegmentByData ──────────────────────────────────────────────────

    @IsTest
    static void previewSegmentByData_noFilter_returnsCountAndSortedSample() {
        WeaveRecipientSegmentController.SegmentPreviewResult result;
        System.runAs(WeaveTestHelper.getTestUser()) {
            result = WeaveRecipientSegmentController.previewSegmentByData('Contact', 'Email', 'Name', null);
        }
        System.assertEquals(3, result.totalCount);
        System.assertEquals(3, result.sampleRecords.size());
        System.assertEquals('ann@example.com', result.sampleRecords[0].email);
        System.assertEquals('Ann Alpha', result.sampleRecords[0].name);
    }

    @IsTest
    static void previewSegmentByData_withFilterNoNameField_nameFallsBackToEmail() {
        WeaveRecipientSegmentController.SegmentPreviewResult result;
        System.runAs(WeaveTestHelper.getTestUser()) {
            result = WeaveRecipientSegmentController.previewSegmentByData('Contact', 'Email', '', 'LastName = \'Beta\'');
        }
        System.assertEquals(1, result.totalCount);
        System.assertEquals('bob@example.com', result.sampleRecords[0].email);
        System.assertEquals('bob@example.com', result.sampleRecords[0].name);
    }

    @IsTest
    static void previewSegmentByData_nullEmailValue_rowEmailBlank() {
        WeaveRecipientSegmentController.SegmentPreviewResult result;
        System.runAs(WeaveTestHelper.getTestUser()) {
            result = WeaveRecipientSegmentController.previewSegmentByData('Contact', 'Title', null, 'LastName = \'Gamma\'');
        }
        System.assertEquals(1, result.sampleRecords.size());
        System.assertEquals('', result.sampleRecords[0].email);
        System.assertEquals('', result.sampleRecords[0].name);
    }

    @IsTest
    static void previewSegmentByData_missingInputs_throw() {
        Integer thrown = 0;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try { WeaveRecipientSegmentController.previewSegmentByData('', 'Email', null, null); } catch (AuraHandledException e) { thrown++; }
            try { WeaveRecipientSegmentController.previewSegmentByData('Contact', '', null, null); } catch (AuraHandledException e) { thrown++; }
            try { WeaveRecipientSegmentController.previewSegmentByData('NotAnObject__x', 'Email', null, null); } catch (AuraHandledException e) { thrown++; }
            try { WeaveRecipientSegmentController.previewSegmentByData('Contact', 'NoSuchField__x', null, null); } catch (AuraHandledException e) { thrown++; }
            try { WeaveRecipientSegmentController.previewSegmentByData('Contact', 'Email', 'NoSuchField__x', null); } catch (AuraHandledException e) { thrown++; }
        }
        System.assertEquals(5, thrown, 'Each invalid input should throw');
    }

    @IsTest
    static void previewSegmentByData_badFilter_wrapsException() {
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try {
                WeaveRecipientSegmentController.previewSegmentByData('Contact', 'Email', null, 'NoSuchField__x = 1');
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown);
    }

    // ── resolveSegmentRecipients ──────────────────────────────────────────────

    @IsTest
    static void resolveSegmentRecipients_unknownSegment_throws() {
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try {
                WeaveRecipientSegmentController.resolveSegmentRecipients(fakeSegmentId());
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown);
    }

    @IsTest
    static void resolveSegmentRecipients_skipsNullAndInvalidEmails() {
        List<RecipientOptionDTO> opts;
        Weave_Recipient_Segment__c seg;
        System.runAs(WeaveTestHelper.getTestUser()) {
            seg = newSegment('Title Emails', 'Title', 'Name', null);
            insert seg;
            opts = WeaveRecipientSegmentController.resolveSegmentRecipients(seg.Id);
        }
        System.assertEquals(1, opts.size(), 'Null and malformed values are skipped');
        System.assertEquals('ann@example.com', opts[0].email);
        System.assertEquals('Ann Alpha', opts[0].name);
        System.assertEquals('To', opts[0].recipientType);
        System.assertEquals('Segment', opts[0].source);
        System.assertEquals(true, opts[0].selected);
        System.assertEquals(false, opts[0].required);
        System.assertEquals(true, opts[0].allowMultiple);
        System.assert(opts[0].id.startsWith('segment-' + seg.Id + '-'));
    }

    @IsTest
    static void resolveSegmentRecipients_noNameFieldWithFilter_nameIsEmail() {
        List<RecipientOptionDTO> opts;
        System.runAs(WeaveTestHelper.getTestUser()) {
            Weave_Recipient_Segment__c seg = newSegment('No Name', 'Email', null, 'LastName = \'Beta\'');
            insert seg;
            opts = WeaveRecipientSegmentController.resolveSegmentRecipients(seg.Id);
        }
        System.assertEquals(1, opts.size());
        System.assertEquals('bob@example.com', opts[0].name);
    }

    @IsTest
    static void resolveSegmentRecipients_badEmailField_throws() {
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            Weave_Recipient_Segment__c seg = newSegment('Bad Field', 'NoSuchField__x', null, null);
            insert seg;
            try {
                WeaveRecipientSegmentController.resolveSegmentRecipients(seg.Id);
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown);
    }

    // ── saveSegment / deleteSegment ───────────────────────────────────────────

    @IsTest
    static void saveSegment_validationFailures_throw() {
        Integer thrown = 0;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try { WeaveRecipientSegmentController.saveSegment(null); } catch (AuraHandledException e) { thrown++; }
            try { WeaveRecipientSegmentController.saveSegment(newSegment('', 'Email', null, null)); } catch (AuraHandledException e) { thrown++; }
            Weave_Recipient_Segment__c noObject = newSegment('NoObj', 'Email', null, null);
            noObject.Object_API_Name__c = '';
            try { WeaveRecipientSegmentController.saveSegment(noObject); } catch (AuraHandledException e) { thrown++; }
            try { WeaveRecipientSegmentController.saveSegment(newSegment('NoEmail', '', null, null)); } catch (AuraHandledException e) { thrown++; }
            Weave_Recipient_Segment__c badObject = newSegment('BadObj', 'Email', null, null);
            badObject.Object_API_Name__c = 'NotAnObject__x';
            try { WeaveRecipientSegmentController.saveSegment(badObject); } catch (AuraHandledException e) { thrown++; }
            try { WeaveRecipientSegmentController.saveSegment(newSegment('BadEmail', 'NoSuchField__x', null, null)); } catch (AuraHandledException e) { thrown++; }
            try { WeaveRecipientSegmentController.saveSegment(newSegment('BadName', 'Email', 'NoSuchField__x', null)); } catch (AuraHandledException e) { thrown++; }
        }
        System.assertEquals(7, thrown);
        System.assertEquals(2, [SELECT COUNT() FROM Weave_Recipient_Segment__c], 'Nothing was inserted');
    }

    @IsTest
    static void saveSegment_insertWithNameField_persists() {
        Weave_Recipient_Segment__c saved;
        System.runAs(WeaveTestHelper.getTestUser()) {
            saved = WeaveRecipientSegmentController.saveSegment(newSegment('With Name Field', 'Email', 'Name', 'LastName != null'));
        }
        System.assertNotEquals(null, saved.Id);
        System.assertEquals('Name', [SELECT Name_Field_API_Name__c FROM Weave_Recipient_Segment__c WHERE Id = :saved.Id].Name_Field_API_Name__c);
    }

    @IsTest
    static void saveSegment_update_changesRecord() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Weave_Recipient_Segment__c seg = [
                SELECT Id, Name, Object_API_Name__c, Email_Field_API_Name__c, Name_Field_API_Name__c FROM Weave_Recipient_Segment__c
                WHERE Name = 'Active Contacts'
            ];
            seg.Description__c = 'Edited description';
            WeaveRecipientSegmentController.saveSegment(seg);
            System.assertEquals('Edited description', [SELECT Description__c FROM Weave_Recipient_Segment__c WHERE Id = :seg.Id].Description__c);
        }
    }

    @IsTest
    static void deleteSegment_asUser_removesRecord() {
        Id segId = [SELECT Id FROM Weave_Recipient_Segment__c WHERE Name = 'Inactive Accounts'].Id;
        System.runAs(WeaveTestHelper.getTestUser()) {
            WeaveRecipientSegmentController.deleteSegment(segId);
        }
        System.assertEquals(0, [SELECT COUNT() FROM Weave_Recipient_Segment__c WHERE Id = :segId]);
    }

    @IsTest
    static void deleteSegment_unknownId_wrapsException() {
        Boolean thrown = false;
        System.runAs(WeaveTestHelper.getTestUser()) {
            try {
                WeaveRecipientSegmentController.deleteSegment(fakeSegmentId());
            } catch (AuraHandledException e) {
                thrown = true;
            }
        }
        System.assert(thrown);
    }
}
