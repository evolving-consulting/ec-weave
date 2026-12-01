@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveScheduledEmailServiceTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name                     = 'Scheduled Email Template',
                Status__c                = 'Active',
                Parent_Object_API_Name__c = 'Contact',
                Subject_Template__c      = 'Scheduled Subject',
                Allow_User_Edit_Before_Send__c = true,
                Store_Email_History__c   = false
            );
            insert t;

            Contact c = new Contact(FirstName = 'Scheduled', LastName = 'Test', Email = 'scheduled@example.com');
            insert c;
        }
    }

    // ── Validation failures ───────────────────────────────────────────────────

    @IsTest
    static void scheduleEmail_nullRequest_throws() {
        try {
            WeaveScheduledEmailService.scheduleEmail(null, Datetime.now().addMinutes(10));
            System.assert(false, 'Should throw for null request.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void scheduleEmail_nullRecordId_throws() {
        GenericEmailSendRequest req = new GenericEmailSendRequest();
        req.subject  = 'Test';
        req.htmlBody = '<p>Body</p>';
        try {
            WeaveScheduledEmailService.scheduleEmail(req, Datetime.now().addMinutes(10));
            System.assert(false, 'Should throw for null recordId.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void scheduleEmail_nullScheduledAt_throws() {
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        GenericEmailSendRequest req = new GenericEmailSendRequest();
        req.recordId = c.Id;
        req.subject  = 'Test';
        req.htmlBody = '<p>Body</p>';
        try {
            WeaveScheduledEmailService.scheduleEmail(req, null);
            System.assert(false, 'Should throw for null scheduledAt.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void scheduleEmail_pastScheduledAt_throws() {
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        GenericEmailSendRequest req = new GenericEmailSendRequest();
        req.recordId = c.Id;
        req.subject  = 'Test';
        req.htmlBody = '<p>Body</p>';
        try {
            WeaveScheduledEmailService.scheduleEmail(req, Datetime.now().addMinutes(-1));
            System.assert(false, 'Should throw for past scheduledAt.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void scheduleEmail_tooSoon_throws() {
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        GenericEmailSendRequest req = new GenericEmailSendRequest();
        req.recordId = c.Id;
        req.subject  = 'Test';
        req.htmlBody = '<p>Body</p>';
        try {
            WeaveScheduledEmailService.scheduleEmail(req, Datetime.now().addMinutes(2));
            System.assert(false, 'Should throw for < 5 minutes in the future.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    // ── Happy path ────────────────────────────────────────────────────────────

    @IsTest
    static void scheduleEmail_validRequest_createsScheduledSend() {
        User u = WeaveTestHelper.getTestUser();
        Weave_Template_Config__c t = [SELECT Id FROM Weave_Template_Config__c LIMIT 1];
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        GenericEmailSendRequest req = new GenericEmailSendRequest();
        req.templateId   = t.Id;
        req.recordId     = c.Id;
        req.subject      = 'Scheduled Email';
        req.htmlBody     = '<p>Hi there</p>';
        req.toRecipients = new List<RecipientInputDTO>{ new RecipientInputDTO('Test', 'scheduled@example.com', 'To') };

        Test.startTest();
        Id scheduledSendId;
        System.runAs(u) {
            scheduledSendId = WeaveScheduledEmailService.scheduleEmail(req, Datetime.now().addMinutes(10));
        }
        Test.stopTest();

        System.assertNotEquals(null, scheduledSendId, 'Should return a scheduled send Id.');
        System.runAs(u) {
            Weave_Scheduled_Send__c ss = [SELECT Status__c FROM Weave_Scheduled_Send__c WHERE Id = :scheduledSendId WITH USER_MODE];
            System.assertEquals('Pending', ss.Status__c);
        }
    }

    // ── Invalid email address ─────────────────────────────────────────────────

    @IsTest
    static void scheduleEmail_invalidEmailRecipient_throws() {
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        GenericEmailSendRequest req = new GenericEmailSendRequest();
        req.recordId     = c.Id;
        req.subject      = 'Test';
        req.htmlBody     = '<p>Body</p>';
        req.toRecipients = new List<RecipientInputDTO>{ new RecipientInputDTO('Bad', 'not-an-email', 'To') };

        try {
            WeaveScheduledEmailService.scheduleEmail(req, Datetime.now().addMinutes(10));
            System.assert(false, 'Should throw for invalid email.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    // ── Empty To recipients ───────────────────────────────────────────────────

    @IsTest
    static void scheduleEmail_emptyToRecipients_throws() {
        Contact c = [SELECT Id FROM Contact LIMIT 1];

        GenericEmailSendRequest req = new GenericEmailSendRequest();
        req.recordId     = c.Id;
        req.subject      = 'Test';
        req.htmlBody     = '<p>Body</p>';
        req.toRecipients = new List<RecipientInputDTO>();

        try {
            WeaveScheduledEmailService.scheduleEmail(req, Datetime.now().addMinutes(10));
            System.assert(false, 'Should throw for empty To recipients.');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }
}
