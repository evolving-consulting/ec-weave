/**
 * Proves the Weave_User permission set covers runtime work (send signature requests,
 * cancel them) without Builder access.
 */
@SuppressWarnings('PMD.MethodNamingConventions')
@IsTest
private class WeaveUserAccessTest {

    private static User weaveUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = 'wvuser', Email = 'weaveuser@example.com', EmailEncodingKey = 'UTF-8',
            FirstName = 'Weave', LastName = 'Sender', LanguageLocaleKey = 'en_US', LocaleSidKey = 'en_US',
            ProfileId = p.Id, TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'weaveuser' + Crypto.getRandomInteger() + '@example.com.invalid'
        );
        insert u;
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'Weave_User' LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        return u;
    }

    @IsTest
    static void weaveUser_canSendAndCancelSignatureRequest() {
        User u = weaveUser();
        Weave_Template_Config__c t = new Weave_Template_Config__c(
            Name = 'User Access Tpl', Status__c = 'Active', Parent_Object_API_Name__c = 'Account',
            Subject_Template__c = 'Subject', Signer_Roles__c = 'Signer'
        );
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert t;
        }

        System.runAs(u) {
            Account a = new Account(Name = 'User Access Acc');
            insert a;
            WeaveSignatureService.SignerInput si = new WeaveSignatureService.SignerInput();
            si.name = 'Signer'; si.email = 'signer@example.com'; si.role = 'Signer'; si.signOrder = 1;

            Test.startTest();
            Weave_Signature_Request__c req = WeaveSignatureService.createRequest(
                t.Id, a.Id, null, 'Parallel', 30, new List<WeaveSignatureService.SignerInput>{ si }, null);
            WeaveSignatureService.cancelRequest(req.Id, 'Changed my mind');
            Test.stopTest();

            Weave_Signature_Request__c after = [
                SELECT Status__c, Send_As__c FROM Weave_Signature_Request__c WHERE Id = :req.Id
            ];
            System.assertEquals('Canceled', after.Status__c, 'Weave_User can cancel their request');
            System.assertEquals('Running User', after.Send_As__c, 'A person sending defaults to Running User');
        }
    }

    @IsTest
    static void weaveUser_canListAndCancelOwnScheduledEmail() {
        User u = weaveUser();
        Weave_Template_Config__c t = new Weave_Template_Config__c(
            Name = 'Sched Tpl', Status__c = 'Active', Parent_Object_API_Name__c = 'Account');
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert t;
        }
        System.runAs(u) {
            Account a = new Account(Name = 'Sched Acc');
            insert a;
            WeaveScheduledSendPayload p = new WeaveScheduledSendPayload();
            p.subject = 'Renewal reminder';
            p.toAddresses = new List<String>{ 'client@example.com' };
            Weave_Scheduled_Send__c pending = new Weave_Scheduled_Send__c(
                Template__c = t.Id, Record_Id__c = a.Id, Status__c = 'Pending', Send_Type__c = 'Individual',
                Scheduled_At__c = Datetime.now().addDays(1), Job_Name__c = 'Scheduled: Renewal reminder',
                Send_Request_Payload__c = JSON.serialize(p));
            Weave_Scheduled_Send__c sent = new Weave_Scheduled_Send__c(
                Template__c = t.Id, Record_Id__c = a.Id, Status__c = 'Sent', Send_Type__c = 'Individual',
                Scheduled_At__c = Datetime.now().addDays(-1));
            insert new List<Weave_Scheduled_Send__c>{ pending, sent };

            Test.startTest();
            List<Map<String, Object>> rows = WeaveEmailTemplateController.getScheduledSendRows(a.Id);
            WeaveEmailTemplateController.cancelScheduledSend(pending.Id);
            Boolean sentBlocked = false;
            try {
                WeaveEmailTemplateController.cancelScheduledSend(sent.Id);
            } catch (AuraHandledException e) {
                sentBlocked = true;
            }
            Test.stopTest();

            System.assertEquals(2, rows.size(), 'Both sends listed for the record');
            Map<String, Object> first = rows[0].get('id') == pending.Id ? rows[0] : rows[1];
            System.assertEquals('Renewal reminder', first.get('subject'), 'Subject read from payload');
            System.assertEquals('client@example.com', first.get('recipients'), 'Recipients read from payload');
            System.assertEquals(true, first.get('canCancel'), 'Pending send is cancellable');
            System.assertEquals('Cancelled',
                [SELECT Status__c FROM Weave_Scheduled_Send__c WHERE Id = :pending.Id].Status__c,
                'Weave_User cancelled their scheduled email');
            System.assert(sentBlocked, 'An already-sent email cannot be cancelled');
        }
    }

    @IsTest
    static void canCancel_rules() {
        System.assert(WeaveScheduledEmailService.canCancel('Pending', 'Individual'), 'Pending one-off');
        System.assert(!WeaveScheduledEmailService.canCancel('Sent', 'Individual'), 'Sent one-off');
        System.assert(WeaveScheduledEmailService.canCancel('Running', 'Recurring'), 'Active recurring');
        System.assert(!WeaveScheduledEmailService.canCancel('Cancelled', 'Recurring'), 'Already cancelled');
    }

    @IsTest
    static void weaveUser_cannotSaveTemplates() {
        User u = weaveUser();
        System.runAs(u) {
            Boolean blocked = false;
            try {
                insert as user new Weave_Template_Config__c(
                    Name = 'Nope', Status__c = 'Draft', Parent_Object_API_Name__c = 'Account');
            } catch (Exception e) {
                blocked = true;
            }
            System.assert(blocked, 'Weave_User must not create template configuration');
        }
    }

    @IsTest
    static void weaveUser_cannotCreateCTA() {
        User u = weaveUser();
        Weave_Template_Config__c tmpl = new Weave_Template_Config__c(
            Name = 'CTA Test', Status__c = 'Draft', Parent_Object_API_Name__c = 'Account');
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert tmpl;
        }

        System.runAs(u) {
            Boolean blocked = false;
            try {
                insert as user new Weave_Template_CTA__c(
                    Weave_Template_Config__c = tmpl.Id, API_Name__c = 'Nope',
                    Label__c = 'No', URL__c = '#');
            } catch (Exception e) {
                blocked = true;
            }
            System.assert(blocked, 'Weave_User must not create CTA records');
        }
    }

    @IsTest
    static void weaveUser_cannotCreateConditional() {
        User u = weaveUser();
        Weave_Template_Config__c tmpl = new Weave_Template_Config__c(
            Name = 'Cond Test', Status__c = 'Draft', Parent_Object_API_Name__c = 'Account');
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert tmpl;
        }

        System.runAs(u) {
            Boolean blocked = false;
            try {
                insert as user new Weave_Template_Conditional__c(
                    Weave_Template_Config__c = tmpl.Id, API_Name__c = 'Nope',
                    Condition_Type__c = 'Truthy', Field_Path__c = 'Name',
                    True_Content__c = 'Yes');
            } catch (Exception e) {
                blocked = true;
            }
            System.assert(blocked, 'Weave_User must not create Conditional records');
        }
    }

    @IsTest
    static void weaveUser_canReadCTAAndConditional() {
        User u = weaveUser();
        Weave_Template_Config__c tmpl = new Weave_Template_Config__c(
            Name = 'Read Test', Status__c = 'Draft', Parent_Object_API_Name__c = 'Account');
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert tmpl;
            insert new Weave_Template_CTA__c(
                Weave_Template_Config__c = tmpl.Id, API_Name__c = 'ReadBtn',
                Label__c = 'Read', URL__c = '#');
            insert new Weave_Template_Conditional__c(
                Weave_Template_Config__c = tmpl.Id, API_Name__c = 'ReadCond',
                Condition_Type__c = 'Truthy', Field_Path__c = 'Name',
                True_Content__c = 'Yes');
        }

        System.runAs(u) {
            Test.startTest();
            List<Weave_Template_CTA__c> ctas = [SELECT Id FROM Weave_Template_CTA__c WITH USER_MODE];
            List<Weave_Template_Conditional__c> conds = [SELECT Id FROM Weave_Template_Conditional__c WITH USER_MODE];
            Test.stopTest();

            System.assertEquals(1, ctas.size(), 'Weave_User can read CTA records');
            System.assertEquals(1, conds.size(), 'Weave_User can read Conditional records');
        }
    }
}
