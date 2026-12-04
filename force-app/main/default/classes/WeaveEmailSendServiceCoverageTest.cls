@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexDoc,PMD.CyclomaticComplexity,PMD.ExcessivePublicCount,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveEmailSendServiceCoverageTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        // An ordinary sender, for the gates that Weave_Builder_Access would bypass.
        WeaveTestHelper.insertRuntimeUser();
        System.runAs(u) {
            Weave_Brand__c brand = new Weave_Brand__c(
                Name = 'Send Cov Brand', API_Name__c = 'send_cov_brand', Status__c = 'Active',
                Unsubscribe_URL__c = 'https://example.com/unsub', Unsubscribe_Label__c = 'Opt out'
            );
            insert brand;

            List<Weave_Template_Config__c> templates = new List<Weave_Template_Config__c>{
                new Weave_Template_Config__c(
                    Name = 'Send Editable', Status__c = 'Active', Parent_Object_API_Name__c = 'Contact',
                    Subject_Template__c = 'S', Allow_User_Edit_Before_Send__c = true,
                    Store_Email_History__c = true, Brand__c = brand.Id
                ),
                new Weave_Template_Config__c(
                    Name = 'Send Authoritative', Status__c = 'Active', Parent_Object_API_Name__c = 'Contact',
                    Subject_Template__c = 'Authoritative Subject', Allow_User_Edit_Before_Send__c = false,
                    Store_Email_History__c = false
                ),
                new Weave_Template_Config__c(
                    Name = 'Send Draft', Status__c = 'Draft', Parent_Object_API_Name__c = 'Contact',
                    Subject_Template__c = 'S'
                ),
                new Weave_Template_Config__c(
                    Name = 'Send Bad From', Status__c = 'Active', Parent_Object_API_Name__c = 'Contact',
                    Subject_Template__c = 'S', Allow_User_Edit_Before_Send__c = true,
                    Default_From_Email__c = 'nobody-' + Crypto.getRandomInteger() + '@example.com'
                ),
                new Weave_Template_Config__c(
                    Name = 'Send Invalid From', Status__c = 'Active', Parent_Object_API_Name__c = 'Contact',
                    Subject_Template__c = 'S', Allow_User_Edit_Before_Send__c = true,
                    Default_From_Email__c = 'not-an-email'
                )
            };
            insert templates;

            insert new Weave_Template_Component__c(
                Weave_Template_Config__c = templates[1].Id, Component_Type__c = 'HTML Block',
                Region__c = 'Body', Display_Order__c = 1, HTML_Output__c = '<p>Authoritative body</p>'
            );

            insert new Contact(FirstName = 'Send', LastName = 'Cov', Email = 'sendcov@example.com');
        }
    }

    private static Contact contact() {
        return [SELECT Id FROM Contact WHERE LastName = 'Cov' LIMIT 1];
    }

    private static Id tplId(String name) {
        return [SELECT Id FROM Weave_Template_Config__c WHERE Name = :name LIMIT 1].Id;
    }

    private static List<RecipientInputDTO> to(String email) {
        return new List<RecipientInputDTO>{ new RecipientInputDTO('Name', email, 'To') };
    }

    private static GenericEmailSendRequest req() {
        GenericEmailSendRequest r = new GenericEmailSendRequest();
        r.recordId = contact().Id;
        r.subject = 'Hello';
        r.htmlBody = '<p>Hi <b>there</b><br/>line two</p>';
        r.toRecipients = to('to@example.com');
        return r;
    }

    private static void assertThrows(GenericEmailSendRequest r, String why) {
        try {
            WeaveEmailSendService.sendEmail(r);
            System.assert(false, 'Expected AuraHandledException: ' + why);
        } catch (AuraHandledException expected) {
            System.assertNotEquals(null, expected, why);
        }
    }

    // ── validation failures ──────────────────────────────────────────────────

    @IsTest
    static void sendEmail_nullRequest_throws() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            assertThrows(null, 'null request');
        }
    }

    @IsTest
    static void sendEmail_missingRecordId_throws() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericEmailSendRequest r = req();
            r.recordId = null;
            assertThrows(r, 'no record id');
        }
    }

    @IsTest
    static void sendEmail_blankSubjectOrBody_throws() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericEmailSendRequest r = req();
            r.subject = '  ';
            assertThrows(r, 'blank subject');
            GenericEmailSendRequest r2 = req();
            r2.htmlBody = '';
            assertThrows(r2, 'blank body');
        }
    }

    @IsTest
    static void sendEmail_unsafeHtml_throws() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericEmailSendRequest r = req();
            r.htmlBody = '<p>x</p><script>alert(1)</script>';
            assertThrows(r, 'script tag rejected by html policy');
        }
    }

    @IsTest
    static void sendEmail_invalidRecipientEmail_throws() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericEmailSendRequest r = req();
            r.toRecipients = to('not-an-email');
            assertThrows(r, 'invalid email');
        }
    }

    @IsTest
    static void sendEmail_noToRecipients_throws() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericEmailSendRequest r = req();
            r.toRecipients = null;
            r.ccRecipients = to('cc@example.com');
            assertThrows(r, 'no To recipient');
        }
    }

    @IsTest
    static void sendEmail_ccDuplicateOfTo_leavesNoRecipientsInCc_butStillNeedsTo() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericEmailSendRequest r = req();
            r.toRecipients = new List<RecipientInputDTO>{ new RecipientInputDTO('A', ' a@example.com ', 'To'), null, new RecipientInputDTO('Blank', '', 'To') };
            r.ccRecipients = to('A@example.com');
            r.bccRecipients = to('a@EXAMPLE.com');
            Test.startTest();
            DceEmailSendResultDTO res = WeaveEmailSendService.sendEmail(r);
            Test.stopTest();
            System.assertNotEquals(null, res);
            System.assertEquals(1, [SELECT COUNT() FROM Weave_Send_Log__c WHERE Recipient_Count__c = 1],
                'Duplicates across To/CC/BCC collapse to a single recipient');
        }
    }

    @IsTest
    static void sendEmail_moreThan150Recipients_throws() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericEmailSendRequest r = req();
            List<RecipientInputDTO> many = new List<RecipientInputDTO>();
            for (Integer i = 0; i < 151; i++) many.add(new RecipientInputDTO('N' + i, 'n' + i + '@example.com', 'To'));
            r.toRecipients = many;
            assertThrows(r, 'recipient limit');
        }
    }

    @IsTest
    static void sendEmail_moreThan10RecipientsWithoutBulkPermission_throws() {
        // The contact belongs to the admin, so resolve it before switching user — an ordinary
        // sender cannot see it, and the gate under test fires long before the record is loaded.
        Id recordId = contact().Id;
        // Deliberately NOT the admin test user: Weave_Builder_Access grants DCE_Bulk_Send,
        // so running this as that user would sail straight past the gate under test.
        System.runAs(WeaveTestHelper.getRuntimeUser()) {
            GenericEmailSendRequest r = new GenericEmailSendRequest();
            r.recordId = recordId;
            r.subject = 'Hello';
            r.htmlBody = '<p>Hi there</p>';
            List<RecipientInputDTO> many = new List<RecipientInputDTO>();
            for (Integer i = 0; i < 11; i++) many.add(new RecipientInputDTO('N' + i, 'n' + i + '@example.com', 'To'));
            r.toRecipients = many;
            assertThrows(r, 'bulk permission required');
        }
    }

    @IsTest
    static void sendEmail_dailyLimitReached_throws() {
        User u = WeaveTestHelper.getTestUser();
        System.runAs(u) {
            List<Weave_Send_Log__c> logs = new List<Weave_Send_Log__c>();
            for (Integer i = 0; i < 200; i++) {
                logs.add(new Weave_Send_Log__c(Recipient_Count__c = 1, Sent_At__c = System.now(), Running_User__c = u.Id));
            }
            insert logs;
            assertThrows(req(), 'daily limit');
        }
    }

    // ── template validation ──────────────────────────────────────────────────

    @IsTest
    static void sendEmail_draftTemplate_throws() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericEmailSendRequest r = req();
            r.templateId = tplId('Send Draft');
            assertThrows(r, 'template not active');
        }
    }

    @IsTest
    static void sendEmail_missingTemplate_throws() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Weave_Template_Config__c temp = new Weave_Template_Config__c(
                Name = 'Temp Gone', Status__c = 'Active', Parent_Object_API_Name__c = 'Contact', Subject_Template__c = 'S'
            );
            insert temp;
            Id goneId = temp.Id;
            delete temp;
            GenericEmailSendRequest r = req();
            r.templateId = goneId;
            assertThrows(r, 'template not found');
        }
    }

    @IsTest
    static void sendEmail_defaultFromNotAnOrgWideAddress_throws() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericEmailSendRequest r = req();
            r.templateId = tplId('Send Bad From');
            assertThrows(r, 'unknown org-wide address');
            GenericEmailSendRequest r2 = req();
            r2.templateId = tplId('Send Invalid From');
            assertThrows(r2, 'malformed from address');
        }
    }

    // ── success paths ────────────────────────────────────────────────────────

    @IsTest
    static void sendEmail_noTemplate_sendsLogsAndStoresHistory() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Account acct = new Account(Name = 'History Acct');
            insert acct;
            GenericEmailSendRequest r = req();
            r.recordId = acct.Id; // Task.WhatId only accepts Account-like parents, not Contact/Lead
            r.storeHistory = true;
            r.ccRecipients = to('cc@example.com');
            r.bccRecipients = to('bcc@example.com');
            Test.startTest();
            DceEmailSendResultDTO res = WeaveEmailSendService.sendEmail(r);
            Test.stopTest();
            System.assertEquals(0, res.warnings.size(), 'No warnings expected: ' + res.warnings);
            System.assertEquals(1, [SELECT COUNT() FROM Weave_Send_Log__c WHERE Recipient_Count__c = 3]);
            List<Task> tasks = [SELECT Subject, Description FROM Task WHERE WhatId = :acct.Id];
            System.assertEquals(1, tasks.size(), 'History task stored');
            System.assert(tasks[0].Description.contains('CC: cc@example.com'));
            System.assert(tasks[0].Description.contains('BCC: bcc@example.com'));
            System.assert(tasks[0].Description.contains('Hi there'), 'HTML converted to plain text');
        }
    }

    @IsTest
    static void sendEmail_noHistoryWhenNotRequested() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericEmailSendRequest r = req();
            r.storeHistory = false;
            Test.startTest();
            WeaveEmailSendService.sendEmail(r);
            Test.stopTest();
            System.assertEquals(0, [SELECT COUNT() FROM Task WHERE Subject LIKE 'Email:%']);
        }
    }

    @IsTest
    static void sendEmail_editableTemplateWithBrand_appendsUnsubscribeAndSends() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericEmailSendRequest r = req();
            r.templateId = tplId('Send Editable');
            Test.startTest();
            WeaveEmailSendService.sendEmail(r);
            Test.stopTest();
            System.assertEquals(1, [SELECT COUNT() FROM Weave_Send_Log__c WHERE Template__c = :r.templateId]);
        }
    }

    @IsTest
    static void sendEmail_contactParentWithHistory_returnsWarningNotError() {
        // Documents current behaviour: Task.WhatId rejects Contact Ids, so history is skipped with a warning.
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericEmailSendRequest r = req();
            r.storeHistory = true;
            Test.startTest();
            DceEmailSendResultDTO res = WeaveEmailSendService.sendEmail(r);
            Test.stopTest();
            System.assertEquals(1, res.warnings.size());
            System.assert(res.warnings[0].contains('history could not be stored'), res.warnings[0]);
            System.assertEquals(1, [SELECT COUNT() FROM Weave_Send_Log__c], 'Email still sent and logged');
        }
    }

    @IsTest
    static void sendEmail_authoritativeTemplate_rendersServerSideContent() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericEmailSendRequest r = req();
            r.templateId = tplId('Send Authoritative');
            r.subject = 'client supplied subject';
            r.htmlBody = '<p>client supplied body</p>';
            Test.startTest();
            WeaveEmailSendService.sendEmail(r);
            Test.stopTest();
            System.assertEquals(1, [SELECT COUNT() FROM Weave_Send_Log__c WHERE Template__c = :r.templateId]);
            System.assert(r.htmlBody.contains('Authoritative body'), 'Client content replaced by rendered content: ' + r.htmlBody);
            System.assertEquals('Authoritative Subject', r.subject);
        }
    }

    @IsTest
    static void sendEmail_withAttachment_resolvesLatestVersion() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            ContentVersion cv = new ContentVersion(Title = 'Att', PathOnClient = 'att.txt', VersionData = Blob.valueOf('hello'));
            insert cv;
            Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
            GenericEmailSendRequest r = req();
            r.attachmentContentDocumentIds = new List<Id>{ docId, docId, null };
            Test.startTest();
            WeaveEmailSendService.sendEmail(r);
            Test.stopTest();
            System.assertEquals(1, [SELECT COUNT() FROM Weave_Send_Log__c]);
        }
    }
}
