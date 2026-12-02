@IsTest
@SuppressWarnings('PMD.ApexDoc,PMD.ApexUnitTestClassShouldHaveAsserts,PMD.ApexUnitTestClassShouldHaveRunAs')
private class WeaveLicenseGateTest {

    private static final Datetime NOW_TS = Datetime.newInstanceGmt(2026, 12, 1, 12, 0, 0);

    private static Weave_License_Config__mdt cfg(Boolean enforced) {
        return new Weave_License_Config__mdt(Enforcement_Enabled__c = enforced, Grace_Hours__c = 72);
    }

    private static Weave_License_State__c state(String status, Integer hoursSinceCheck) {
        return new Weave_License_State__c(
            Status__c = status,
            Last_Checked__c = hoursSinceCheck == null ? null : NOW_TS.addHours(-hoursSinceCheck)
        );
    }

    @IsTest
    static void unenforcedAllowsEverything() {
        Assert.areEqual('Active', WeaveLicenseGate.evaluate(state('Revoked', 1), cfg(false), NOW_TS));
        Assert.areEqual('Active', WeaveLicenseGate.evaluate(null, null, NOW_TS));
    }

    @IsTest
    static void freshGoodStatusesPassThrough() {
        for (String s : new List<String>{ 'Active', 'Trial', 'Sandbox' }) {
            Assert.areEqual(s, WeaveLicenseGate.evaluate(state(s, 1), cfg(true), NOW_TS));
        }
    }

    @IsTest
    static void staleCacheBecomesExpired() {
        Assert.areEqual('Expired', WeaveLicenseGate.evaluate(state('Active', 73), cfg(true), NOW_TS));
        Assert.areEqual('Active', WeaveLicenseGate.evaluate(state('Active', 71), cfg(true), NOW_TS));
        Assert.areEqual('Expired', WeaveLicenseGate.evaluate(state('Active', null), cfg(true), NOW_TS));
    }

    @IsTest
    static void revokedStaysRevokedEvenWhenStale() {
        Assert.areEqual('Revoked', WeaveLicenseGate.evaluate(state('Revoked', 500), cfg(true), NOW_TS));
    }

    @IsTest
    static void neverCheckedIsTrialUntilGraceRunsOut() {
        Assert.areEqual('Trial', WeaveLicenseGate.evaluate(new Weave_License_State__c(), cfg(true), NOW_TS));
        Weave_License_State__c seen = new Weave_License_State__c(First_Seen__c = NOW_TS.addHours(-10));
        Assert.areEqual('Trial', WeaveLicenseGate.evaluate(seen, cfg(true), NOW_TS));
        seen.First_Seen__c = NOW_TS.addHours(-100);
        Assert.areEqual('Expired', WeaveLicenseGate.evaluate(seen, cfg(true), NOW_TS));
    }

    @IsTest
    static void unknownStatusIsExpired() {
        Assert.areEqual('Expired', WeaveLicenseGate.evaluate(state('Weird', 1), cfg(true), NOW_TS));
    }

    @IsTest
    static void featureMatrix() {
        Assert.isTrue(WeaveLicenseGate.isAllowedFor('Active', 'PDF'));
        Assert.isTrue(WeaveLicenseGate.isAllowedFor('Trial', 'BULK'));
        Assert.isTrue(WeaveLicenseGate.isAllowedFor('Expired', 'EMAIL'));
        Assert.isTrue(WeaveLicenseGate.isAllowedFor('Expired', null));
        for (String f : WeaveLicenseGate.PREMIUM_FEATURES) {
            Assert.isFalse(WeaveLicenseGate.isAllowedFor('Expired', f));
            Assert.isFalse(WeaveLicenseGate.isAllowedFor('Revoked', f));
        }
        Assert.isFalse(WeaveLicenseGate.isAllowedFor('Revoked', 'EMAIL'));
        Assert.isFalse(WeaveLicenseGate.isAllowedFor('Expired', 'pdf'));
    }

    @IsTest
    static void assertAllowedThrowsUserSafeMessage() {
        WeaveLicenseService.configOverride = cfg(true);
        insert new Weave_License_State__c(Status__c = 'Revoked', Last_Checked__c = Datetime.now());
        try {
            WeaveLicenseGate.assertAllowed('EMAIL');
            Assert.fail('Expected LicenseException');
        } catch (WeaveLicenseGate.LicenseException e) {
            Assert.isTrue(e.getMessage().contains('disabled'));
        }
    }

    @IsTest
    static void assertAllowedPassesWhenActive() {
        WeaveLicenseService.configOverride = cfg(true);
        insert new Weave_License_State__c(Status__c = 'Active', Last_Checked__c = Datetime.now());
        WeaveLicenseGate.assertAllowed('PDF');
        Assert.isTrue(WeaveLicenseGate.isAllowed('PDF'));
    }

    @IsTest
    static void messagesPerStatus() {
        Assert.areEqual('', WeaveLicenseGate.messageFor('Active'));
        Assert.isTrue(WeaveLicenseGate.messageFor('Expired').contains('expired'));
        Assert.isTrue(WeaveLicenseGate.messageFor('Revoked').contains('disabled'));
    }
}
