@IsTest
@SuppressWarnings('PMD.ApexDoc,PMD.ApexUnitTestClassShouldHaveAsserts,PMD.ApexUnitTestClassShouldHaveRunAs')
private class WeaveLicenseServiceTest {

    private class Mock implements HttpCalloutMock {
        private final Integer code;
        private final String body;
        private final Boolean throwError;
        HttpRequest captured;
        Mock(Integer code, String body, Boolean throwError) {
            this.code = code;
            this.body = body;
            this.throwError = throwError;
        }
        public HttpResponse respond(HttpRequest req) {
            captured = req;
            if (throwError) {
                throw new CalloutException('boom');
            }
            HttpResponse res = new HttpResponse();
            res.setStatusCode(code);
            res.setBody(body);
            return res;
        }
    }

    private static Weave_License_Config__mdt cfg() {
        return new Weave_License_Config__mdt(
            Enforcement_Enabled__c = true,
            Grace_Hours__c = 72,
            Product_Code__c = 'WEAVE',
            Endpoint_URL__c = 'https://license.example.com/license/v1/check',
            Signing_Secret__c = 'test-secret'
        );
    }

    @IsTest
    static void signatureIsDeterministicHmac() {
        String payload = WeaveLicenseService.buildPayload('00D000000000001AAA', 'WEAVE', false, '2026-12-01T12:00:00Z');
        Assert.areEqual('00D000000000001AAA|WEAVE|false|2026-12-01T12:00:00Z', payload);
        String a = WeaveLicenseService.sign(payload, 'k');
        Assert.areEqual(a, WeaveLicenseService.sign(payload, 'k'));
        Assert.areNotEqual(a, WeaveLicenseService.sign(payload, 'other'));
        Assert.areEqual(64, a.length());
    }

    @IsTest
    static void requestCarriesSignedBody() {
        HttpRequest req = WeaveLicenseService.buildRequest(cfg(), Datetime.now());
        Assert.areEqual('POST', req.getMethod());
        Assert.areEqual('https://license.example.com/license/v1/check', req.getEndpoint());
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(req.getBody());
        Assert.areEqual(UserInfo.getOrganizationId(), body.get('orgId'));
        Assert.areEqual('WEAVE', body.get('productCode'));
        Assert.isNotNull(body.get('sig'));
        Assert.isTrue(((String) body.get('ts')).endsWith('Z'));
        Assert.isNotNull(body.get('isSandbox'));
        Assert.isNotNull(body.get('packageVersion'));
        Assert.isFalse(body.containsKey('product'));
    }

    @IsTest
    static void checkNowStoresActiveResult() {
        WeaveLicenseService.configOverride = cfg();
        Mock m = new Mock(200, '{"status":"Active","validUntil":"2027-12-01T00:00:00Z","checkAfterHours":24}', false);
        Test.setMock(HttpCalloutMock.class, m);
        Test.startTest();
        WeaveLicenseService.checkNow();
        Test.stopTest();
        Weave_License_State__c s = Weave_License_State__c.getOrgDefaults();
        Assert.areEqual('Active', s.Status__c);
        Assert.isNotNull(s.Last_Checked__c);
        Assert.isNotNull(s.Valid_Until__c);
        Assert.areEqual(24, s.Recheck_Hours__c);
        Assert.isNull(s.Last_Error__c);
        Assert.isNotNull(s.First_Seen__c);
    }

    // Each status runs as its own test: a second checkNow() in one test transaction would follow the
    // first one's DML and hit "uncommitted work pending" (production runs each check in its own transaction).
    private static void assertStatusStored(String status) {
        WeaveLicenseService.configOverride = cfg();
        Test.setMock(HttpCalloutMock.class, new Mock(200, '{"status":"' + status + '"}', false));
        Test.startTest();
        WeaveLicenseService.checkNow();
        Test.stopTest();
        Assert.areEqual(status, Weave_License_State__c.getOrgDefaults().Status__c);
    }

    @IsTest static void checkNowStoresTrial() { assertStatusStored('Trial'); }
    @IsTest static void checkNowStoresExpired() { assertStatusStored('Expired'); }
    @IsTest static void checkNowStoresRevoked() { assertStatusStored('Revoked'); }
    @IsTest static void checkNowStoresSandbox() { assertStatusStored('Sandbox'); }

    @IsTest
    static void serverErrorKeepsPreviousGoodState() {
        WeaveLicenseService.configOverride = cfg();
        Datetime good = Datetime.now().addHours(-5);
        insert new Weave_License_State__c(Status__c = 'Active', Last_Checked__c = good);
        Test.setMock(HttpCalloutMock.class, new Mock(500, 'err', false));
        Test.startTest();
        WeaveLicenseService.checkNow();
        Test.stopTest();
        Weave_License_State__c s = Weave_License_State__c.getOrgDefaults();
        Assert.areEqual('Active', s.Status__c);
        Assert.areEqual(good, s.Last_Checked__c);
        Assert.isTrue(s.Last_Error__c.contains('500'), s.Last_Error__c);
    }

    @IsTest
    static void calloutExceptionKeepsPreviousGoodState() {
        WeaveLicenseService.configOverride = cfg();
        insert new Weave_License_State__c(Status__c = 'Active', Last_Checked__c = Datetime.now().addHours(-5));
        Test.setMock(HttpCalloutMock.class, new Mock(0, '', true));
        Test.startTest();
        WeaveLicenseService.checkNow();
        Test.stopTest();
        Weave_License_State__c s = Weave_License_State__c.getOrgDefaults();
        Assert.areEqual('Active', s.Status__c);
        Assert.isTrue(s.Last_Error__c.startsWith('Check failed'), s.Last_Error__c);
    }

    @IsTest
    static void unknownStatusIsRejected() {
        WeaveLicenseService.configOverride = cfg();
        Test.setMock(HttpCalloutMock.class, new Mock(200, '{"status":"Platinum"}', false));
        Test.startTest();
        WeaveLicenseService.checkNow();
        Test.stopTest();
        Assert.isNull(Weave_License_State__c.getOrgDefaults().Status__c);
        Assert.isTrue(Weave_License_State__c.getOrgDefaults().Last_Error__c.contains('unrecognised'));
    }

    @IsTest
    static void badJsonIsRejected() {
        WeaveLicenseService.configOverride = cfg();
        Test.setMock(HttpCalloutMock.class, new Mock(200, 'not json', false));
        Test.startTest();
        WeaveLicenseService.checkNow();
        Test.stopTest();
        Assert.isTrue(Weave_License_State__c.getOrgDefaults().Last_Error__c.contains('could not be read'));
    }

    @IsTest
    static void missingConfigRecordsErrorWithoutCallout() {
        Weave_License_Config__mdt c = cfg();
        c.Endpoint_URL__c = null;
        WeaveLicenseService.configOverride = c;
        WeaveLicenseService.checkNow();
        Assert.isTrue(Weave_License_State__c.getOrgDefaults().Last_Error__c.contains('not configured'));
    }

    @IsTest
    static void unenforcedMakesNoCallOrWrite() {
        Weave_License_Config__mdt c = cfg();
        c.Enforcement_Enabled__c = false;
        WeaveLicenseService.configOverride = c;
        WeaveLicenseService.checkNow();
        Assert.isNull(Weave_License_State__c.getOrgDefaults().Id);
        Assert.isFalse(WeaveLicenseService.isEnforced());
    }

    @IsTest
    static void ensureScheduledIsIdempotent() {
        Test.startTest();
        WeaveLicenseService.ensureScheduled();
        WeaveLicenseService.ensureScheduled();
        Test.stopTest();
        Assert.areEqual(1, [
            SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name = :WeaveLicenseService.JOB_NAME
        ]);
    }

    @IsTest
    static void refreshIfStaleThrottlesAttempts() {
        WeaveLicenseService.configOverride = cfg();
        Test.setMock(HttpCalloutMock.class, new Mock(200, '{"status":"Active"}', false));
        Test.startTest();
        WeaveLicenseService.refreshIfStale();
        Datetime firstAttempt = Weave_License_State__c.getOrgDefaults().Last_Attempt__c;
        WeaveLicenseService.refreshIfStale();
        // Assert before stopTest(): the queued check runs at stopTest() and legitimately updates Last_Attempt__c.
        Assert.isNotNull(firstAttempt);
        Assert.areEqual(firstAttempt, Weave_License_State__c.getOrgDefaults().Last_Attempt__c, 'Second call is throttled.');
        Test.stopTest();
    }

    @IsTest
    static void refreshIfStaleSkipsFreshCacheAndUnenforced() {
        WeaveLicenseService.configOverride = cfg();
        insert new Weave_License_State__c(Status__c = 'Active', Last_Checked__c = Datetime.now(), Recheck_Hours__c = 24);
        WeaveLicenseService.refreshIfStale();
        Assert.isNull(Weave_License_State__c.getOrgDefaults().Last_Attempt__c);
    }

    @IsTest
    static void installHandlerSchedulesAndNeverThrows() {
        WeaveLicenseService.configOverride = cfg();
        Test.setMock(HttpCalloutMock.class, new Mock(200, '{"status":"Trial"}', false));
        Test.startTest();
        // Test.testInstall is not supported from an unmanaged namespace; call the handler directly.
        new WeaveLicenseInstallHandler().onInstall(null);
        Test.stopTest();
        Assert.isNotNull(Weave_License_State__c.getOrgDefaults().First_Seen__c);
        Assert.areEqual(1, [
            SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name = :WeaveLicenseService.JOB_NAME
        ]);
    }

    @IsTest
    static void jobsRunTheCheck() {
        WeaveLicenseService.configOverride = cfg();
        Test.setMock(HttpCalloutMock.class, new Mock(200, '{"status":"Active"}', false));
        Test.startTest();
        System.enqueueJob(new WeaveLicenseCheckJob());
        Test.stopTest();
        Assert.areEqual('Active', Weave_License_State__c.getOrgDefaults().Status__c);
    }

    @IsTest
    static void controllerReportsReadOnlyForExpired() {
        WeaveLicenseService.configOverride = cfg();
        insert new Weave_License_State__c(Status__c = 'Expired', Last_Checked__c = Datetime.now(), Recheck_Hours__c = 24);
        WeaveLicenseController.LicenseStatusDTO dto = WeaveLicenseController.getLicenseStatus(false);
        Assert.areEqual('Expired', dto.status);
        Assert.isTrue(dto.readOnly);
        Assert.isTrue(dto.message.contains('read-only'));
    }

    @IsTest
    static void controllerShowsTrialDaysLeft() {
        WeaveLicenseController.LicenseStatusDTO dto = WeaveLicenseController.buildStatus(
            new Weave_License_State__c(Valid_Until__c = Datetime.now().addDays(9)), 'Trial', Datetime.now());
        Assert.isFalse(dto.readOnly);
        Assert.areEqual(9, dto.daysLeft);
        Assert.areEqual('Weave trial: 9 days left.', dto.message);
        dto = WeaveLicenseController.buildStatus(
            new Weave_License_State__c(Valid_Until__c = Datetime.now().addDays(1)), 'Trial', Datetime.now());
        Assert.areEqual('Weave trial: 1 day left.', dto.message);
        dto = WeaveLicenseController.buildStatus(new Weave_License_State__c(), 'Trial', Datetime.now());
        Assert.areEqual('Weave is in trial mode.', dto.message);
    }

    @IsTest
    static void controllerWarnsWhenActiveLicenseIsEnding() {
        Weave_License_State__c s = new Weave_License_State__c(Status__c = 'Active', Valid_Until__c = Datetime.now().addDays(5));
        WeaveLicenseController.LicenseStatusDTO dto = WeaveLicenseController.buildStatus(s, 'Active', Datetime.now());
        Assert.areEqual(5, dto.daysLeft);
        Assert.isTrue(dto.message.contains('5 days'));
        s.Valid_Until__c = Datetime.now().addDays(200);
        dto = WeaveLicenseController.buildStatus(s, 'Active', Datetime.now());
        Assert.isNull(dto.daysLeft);
        Assert.areEqual('', dto.message);
    }

    @IsTest
    static void forcedCheckCallsServerAndThrottlesRepeats() {
        WeaveLicenseService.configOverride = cfg();
        Mock m = new Mock(200, '{"status":"Active","validUntil":"2027-12-01","checkAfterHours":24}', false);
        Test.setMock(HttpCalloutMock.class, m);
        WeaveLicenseController.LicenseStatusDTO first = WeaveLicenseController.getLicenseStatus(true);
        Assert.areEqual('Active', first.status);
        Assert.isNotNull(m.captured, 'First forced check calls the server.');
        m.captured = null;
        WeaveLicenseController.getLicenseStatus(true);
        Assert.isNull(m.captured, 'Second forced check inside 5 minutes is throttled.');
    }

    @IsTest
    static void forcedCheckKeepsCachedStateWhenServerIsDown() {
        WeaveLicenseService.configOverride = cfg();
        insert new Weave_License_State__c(Status__c = 'Active', Last_Checked__c = Datetime.now().addHours(-2));
        Test.setMock(HttpCalloutMock.class, new Mock(503, '', false));
        Test.startTest();
        WeaveLicenseController.LicenseStatusDTO dto = WeaveLicenseController.getLicenseStatus(true);
        Test.stopTest();
        Assert.areEqual('Active', dto.status, 'A failed check never downgrades the cached status.');
    }

    @IsTest
    static void controllerWorksForUserWithoutExtraPermissions() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = 'wlic', Email = 'wlic@example.com', EmailEncodingKey = 'UTF-8', LastName = 'Lic',
            LanguageLocaleKey = 'en_US', LocaleSidKey = 'en_US', ProfileId = p.Id,
            TimeZoneSidKey = 'America/Toronto', Username = 'wlic' + System.currentTimeMillis() + '@example.com'
        );
        insert u;
        WeaveLicenseService.configOverride = cfg();
        System.runAs(u) {
            WeaveLicenseController.LicenseStatusDTO dto = WeaveLicenseController.getLicenseStatus(false);
            Assert.isNotNull(dto.status);
        }
    }
}
