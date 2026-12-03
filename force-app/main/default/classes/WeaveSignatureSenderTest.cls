@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveSignatureSenderTest {

    private static Weave_Signature_Request__c makeRequest(Id brandId, String templateReplyTo, Id recordId) {
        return makeRequest(brandId, templateReplyTo, recordId, null);
    }

    private static Weave_Signature_Request__c makeRequest(Id brandId, String templateReplyTo, Id recordId, String sendAs) {
        Weave_Template_Config__c t = new Weave_Template_Config__c(
            Name = 'Sender Tpl', Status__c = 'Active', Parent_Object_API_Name__c = 'Account',
            Signer_Roles__c = 'Signer', Brand__c = brandId, Reply_To__c = templateReplyTo
        );
        insert t;
        Weave_Signature_Request__c req = new Weave_Signature_Request__c(
            Status__c = 'Sent', Source_Record_Id__c = String.valueOf(recordId), Template_Id__c = t.Id,
            Brand__c = brandId, Signing_Mode__c = 'Parallel', Expiry_Date__c = DateTime.now().addDays(30),
            Send_As__c = sendAs
        );
        insert req;
        return req;
    }

    private static OrgWideEmailAddress anyOwe() {
        List<OrgWideEmailAddress> owes = [SELECT Id, Address FROM OrgWideEmailAddress LIMIT 1];
        return owes.isEmpty() ? null : owes[0];
    }

    @IsTest
    static void brandOrgWide_winsOverSignatureConfig() {
        OrgWideEmailAddress owe = anyOwe();
        Weave_Brand__c b = new Weave_Brand__c(Name = 'Sender Brand',
            Org_Wide_Email_Address__c = owe != null ? owe.Address : 'nobody@example.com');
        insert b;
        insert new Weave_Signature_Config__c(Name = 'Default', Default_From_Email__c = 'other@example.com');
        Account a = new Account(Name = 'Sender Acc');
        insert a;
        Weave_Signature_Request__c req = makeRequest(b.Id, null, a.Id);

        WeaveSignatureSystemAccess.SenderInfo s = WeaveSignatureSystemAccess.senderForRequest(req);
        System.assertEquals(owe != null ? owe.Id : null, s.orgWideId, 'Brand address resolves to its OWE');
        System.assertEquals(null, s.replyTo, 'No reply-to configured');
    }

    @IsTest
    static void blankBrand_fallsBackToSignatureConfig() {
        OrgWideEmailAddress owe = anyOwe();
        Weave_Brand__c b = new Weave_Brand__c(Name = 'No OWE Brand');
        insert b;
        insert new Weave_Signature_Config__c(Name = 'Default',
            Default_From_Email__c = owe != null ? owe.Address : 'nobody@example.com',
            Default_Reply_To_Email__c = 'config-reply@example.com');
        Account a = new Account(Name = 'Sender Acc');
        insert a;
        Weave_Signature_Request__c req = makeRequest(b.Id, null, a.Id);

        WeaveSignatureSystemAccess.SenderInfo s = WeaveSignatureSystemAccess.senderForRequest(req);
        System.assertEquals(owe != null ? owe.Id : null, s.orgWideId, 'Config address used when brand has none');
        System.assertEquals('config-reply@example.com', s.replyTo, 'Config reply-to used when template has none');
    }

    @IsTest
    static void templateReplyTo_ownerTag_winsOverConfig() {
        insert new Weave_Signature_Config__c(Name = 'Default', Default_Reply_To_Email__c = 'config-reply@example.com');
        Account a = new Account(Name = 'Sender Acc');
        insert a;
        Weave_Signature_Request__c req = makeRequest(null, '{{Parent.Owner.Email}}', a.Id);

        Test.startTest();
        Map<Id, WeaveSignatureSystemAccess.SenderInfo> m =
            WeaveSignatureSystemAccess.sendersForRequests(new List<Weave_Signature_Request__c>{ req });
        Test.stopTest();
        System.assertEquals(UserInfo.getUserEmail().toLowerCase(), m.get(req.Id).replyTo.toLowerCase(), 'Owner email from source record');
    }

    @IsTest
    static void applySender_setsReplyToOnMessage() {
        WeaveSignatureSystemAccess.SenderInfo s = new WeaveSignatureSystemAccess.SenderInfo();
        s.replyTo = 'reply@example.com';
        Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
        WeaveSignatureSystemAccess.applySender(msg, s);
        System.assertEquals('reply@example.com', msg.getReplyTo(), 'Reply-To applied');
        WeaveSignatureSystemAccess.applySender(msg, null); // no-op
        System.assertNotEquals(null, WeaveSignatureSystemAccess.senderForRequest(null), 'Null request gives empty sender');
    }

    @IsTest
    static void runningUserRequest_repliesToSenderOverConfig() {
        insert new Weave_Signature_Config__c(Name = 'Default', Default_Reply_To_Email__c = 'config-reply@example.com');
        Account a = new Account(Name = 'Sender Acc');
        insert a;
        Weave_Signature_Request__c req = makeRequest(null, null, a.Id, WeaveSignatureSystemAccess.SEND_AS_RUNNING_USER);

        WeaveSignatureSystemAccess.SenderInfo s = WeaveSignatureSystemAccess.senderForRequest(req);
        System.assertEquals(UserInfo.getUserEmail().toLowerCase(), s.replyTo.toLowerCase(),
            'Follow-ups on a Running User request reply to the person who sent it');
    }

    @IsTest
    static void brandDefaultRequest_repliesToConfig() {
        insert new Weave_Signature_Config__c(Name = 'Default', Default_Reply_To_Email__c = 'config-reply@example.com');
        Account a = new Account(Name = 'Sender Acc');
        insert a;
        Weave_Signature_Request__c req = makeRequest(null, null, a.Id, WeaveSignatureSystemAccess.SEND_AS_BRAND_DEFAULT);
        System.assertEquals('config-reply@example.com', WeaveSignatureSystemAccess.senderForRequest(req).replyTo,
            'Brand Default requests fall back to Signature Settings Reply-To');
    }

    @IsTest
    static void applySender_withoutOrgWide_leavesFromAsRunningUser() {
        WeaveSignatureSystemAccess.SenderInfo s = new WeaveSignatureSystemAccess.SenderInfo();
        s.orgWideId = '0D2000000000001AAA';
        s.replyTo = 'reply@example.com';
        Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
        WeaveSignatureSystemAccess.applySender(msg, s, false);
        System.assertEquals(null, msg.getOrgWideEmailAddressId(), 'Running-user send keeps the user as From');
        System.assertEquals('reply@example.com', msg.getReplyTo(), 'Reply-To still applied');
    }

    @IsTest
    static void resolveSendAs_defaultsAndValidation() {
        System.assertEquals('Brand Default', WeaveSignatureService.resolveSendAs('Brand Default'), 'Explicit value kept');
        System.assertEquals('Running User', WeaveSignatureService.resolveSendAs('Running User'), 'Explicit value kept');
        System.assertEquals('Running User', WeaveSignatureService.resolveSendAs(null), 'Real user defaults to Running User');
        try {
            WeaveSignatureService.resolveSendAs('Somebody Else');
            System.assert(false, 'Invalid value should throw');
        } catch (AuraHandledException e) {
            System.assert(true, 'Invalid value rejected');
        }
    }
}
