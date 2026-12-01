@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveUnsubscribeControllerTest {

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Contact c = new Contact(
                FirstName = 'Unsub',
                LastName  = 'Test',
                Email     = 'unsub@example.com',
                HasOptedOutOfEmail = false
            );
            insert c;

            Lead l = new Lead(
                FirstName = 'Unsub',
                LastName  = 'LeadTest',
                Company   = 'Test Co',
                Email     = 'unsubl@example.com',
                HasOptedOutOfEmail = false
            );
            insert l;
        }
    }

    // ── buildToken ────────────────────────────────────────────────────────────

    @IsTest
    static void buildToken_withBrandId_encodesCorrectly() {
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        Id brandId = c.Id; // any ID as placeholder for brand
        String token = WeaveUnsubscribeController.buildToken(c.Id, brandId);
        System.assertNotEquals(null, token);
        String decoded = EncodingUtil.base64Decode(token).toString();
        System.assert(decoded.contains(String.valueOf(c.Id)));
    }

    @IsTest
    static void buildToken_nullBrandId_encodesRecord() {
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        String token = WeaveUnsubscribeController.buildToken(c.Id, null);
        System.assertNotEquals(null, token);
        String decoded = EncodingUtil.base64Decode(token).toString();
        System.assert(decoded.startsWith(String.valueOf(c.Id)));
    }

    // ── init — blank token ────────────────────────────────────────────────────

    @IsTest
    static void init_blankToken_setsStatusInvalid() {
        Test.setCurrentPageReference(new PageReference('/apex/WeaveUnsubscribe'));
        ApexPages.currentPage().getParameters().put('token', '');
        WeaveUnsubscribeController ctrl = new WeaveUnsubscribeController();
        ctrl.init();
        System.assertEquals('invalid', ctrl.status);
    }

    @IsTest
    static void init_nullToken_setsStatusInvalid() {
        Test.setCurrentPageReference(new PageReference('/apex/WeaveUnsubscribe'));
        // No token param set — defaults to null
        WeaveUnsubscribeController ctrl = new WeaveUnsubscribeController();
        ctrl.init();
        System.assertEquals('invalid', ctrl.status);
    }

    // ── init — invalid base64 / token format ──────────────────────────────────

    @IsTest
    static void init_invalidBase64_setsStatusError() {
        Test.setCurrentPageReference(new PageReference('/apex/WeaveUnsubscribe'));
        ApexPages.currentPage().getParameters().put('token', 'not!valid!base64!!!');
        WeaveUnsubscribeController ctrl = new WeaveUnsubscribeController();
        ctrl.init();
        System.assert(ctrl.status == 'invalid' || ctrl.status == 'error',
            'Invalid token should produce invalid or error status.');
    }

    // ── init — valid Contact token → opts out ─────────────────────────────────

    @IsTest
    static void init_validContactToken_setsStatusSuccess() {
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        String token = WeaveUnsubscribeController.buildToken(c.Id, null);
        Test.setCurrentPageReference(new PageReference('/apex/WeaveUnsubscribe'));
        ApexPages.currentPage().getParameters().put('token', token);

        Test.startTest();
        WeaveUnsubscribeController ctrl = new WeaveUnsubscribeController();
        ctrl.init();
        Test.stopTest();

        System.assertEquals('success', ctrl.status, 'Valid contact token should opt out and return success.');
        System.assertEquals(true, ctrl.showResubscribe);
        Contact updated = [SELECT HasOptedOutOfEmail FROM Contact WHERE Id = :c.Id];
        System.assertEquals(true, updated.HasOptedOutOfEmail);
    }

    // ── init — already opted out ──────────────────────────────────────────────

    @IsTest
    static void init_alreadyOptedOut_setsStatusAlready() {
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        c.HasOptedOutOfEmail = true;
        update c;

        String token = WeaveUnsubscribeController.buildToken(c.Id, null);
        Test.setCurrentPageReference(new PageReference('/apex/WeaveUnsubscribe'));
        ApexPages.currentPage().getParameters().put('token', token);

        WeaveUnsubscribeController ctrl = new WeaveUnsubscribeController();
        ctrl.init();
        System.assertEquals('already', ctrl.status);
        System.assertEquals(true, ctrl.showResubscribe);
    }

    // ── init — valid Lead token ───────────────────────────────────────────────

    @IsTest
    static void init_validLeadToken_setsStatusSuccess() {
        Lead l = [SELECT Id FROM Lead LIMIT 1];
        String token = WeaveUnsubscribeController.buildToken(l.Id, null);
        Test.setCurrentPageReference(new PageReference('/apex/WeaveUnsubscribe'));
        ApexPages.currentPage().getParameters().put('token', token);

        Test.startTest();
        WeaveUnsubscribeController ctrl = new WeaveUnsubscribeController();
        ctrl.init();
        Test.stopTest();

        System.assertEquals('success', ctrl.status, 'Valid lead token should opt out.');
    }

    // ── resubscribe ───────────────────────────────────────────────────────────

    @IsTest
    static void resubscribe_afterOptOut_setsStatusResubscribed() {
        Contact c = [SELECT Id FROM Contact LIMIT 1];
        c.HasOptedOutOfEmail = true;
        update c;

        String token = WeaveUnsubscribeController.buildToken(c.Id, null);
        Test.setCurrentPageReference(new PageReference('/apex/WeaveUnsubscribe'));
        ApexPages.currentPage().getParameters().put('token', token);

        WeaveUnsubscribeController ctrl = new WeaveUnsubscribeController();
        ctrl.init(); // sets recordId

        Test.startTest();
        ctrl.resubscribe();
        Test.stopTest();

        System.assertEquals('resubscribed', ctrl.status);
        System.assertEquals(false, ctrl.showResubscribe);
        Contact updated = [SELECT HasOptedOutOfEmail FROM Contact WHERE Id = :c.Id];
        System.assertEquals(false, updated.HasOptedOutOfEmail);
    }

    @IsTest
    static void resubscribe_noRecordId_setsStatusError() {
        Test.setCurrentPageReference(new PageReference('/apex/WeaveUnsubscribe'));
        WeaveUnsubscribeController ctrl = new WeaveUnsubscribeController();
        // Don't call init — recordId stays null
        ctrl.resubscribe();
        System.assertEquals('error', ctrl.status);
    }

    // ── Constructor defaults ──────────────────────────────────────────────────

    @IsTest
    static void constructor_setsDefaultStatus() {
        WeaveUnsubscribeController ctrl = new WeaveUnsubscribeController();
        System.assertEquals('pending', ctrl.status);
        System.assertEquals(false, ctrl.showResubscribe);
    }
}
