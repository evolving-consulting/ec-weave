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
    static void freshServerStatusesPassThrough() {
        for (String s : new List<String>{ 'Active', 'Trial', 'Sandbox', 'Expired' }) {
            Assert.areEqual(s, WeaveLicenseGate.evaluate(state(s, 1), cfg(true), NOW_TS));
        }
    }

    @IsTest
    static void staleCacheBecomesUnverified() {
        Assert.areEqual('Unverified', WeaveLicenseGate.evaluate(state('Active', 73), cfg(true), NOW_TS));
        Assert.areEqual('Active', WeaveLicenseGate.evaluate(state('Active', 71), cfg(true), NOW_TS));
        Assert.areEqual('Unverified', WeaveLicenseGate.evaluate(state('Active', null), cfg(true), NOW_TS));
        Assert.areEqual('Unverified', WeaveLicenseGate.evaluate(state('Expired', 100), cfg(true), NOW_TS));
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
        Assert.areEqual('Unverified', WeaveLicenseGate.evaluate(seen, cfg(true), NOW_TS));
    }

    @IsTest
    static void unknownStatusIsUnverified() {
        Assert.areEqual('Unverified', WeaveLicenseGate.evaluate(state('Weird', 1), cfg(true), NOW_TS));
    }

    @IsTest
    static void blockedStatusesAreReadOnly() {
        for (String s : new List<String>{ 'Expired', 'Revoked', 'Unverified' }) {
            Assert.isTrue(WeaveLicenseGate.isBlocked(s));
            Assert.isTrue(WeaveLicenseGate.isAllowedFor(s, 'READ'), 'Reads stay open for ' + s);
            Assert.isTrue(WeaveLicenseGate.isAllowedFor(s, 'read'));
            for (String f : new List<String>{ 'WRITE', 'EMAIL', 'BUILDER', 'PDF', 'SIGNATURE', 'BULK', 'SCHEDULE', null }) {
                Assert.isFalse(WeaveLicenseGate.isAllowedFor(s, f), s + ' must block ' + f);
            }
        }
    }

    @IsTest
    static void licensedStatusesAllowEverything() {
        for (String s : new List<String>{ 'Active', 'Trial', 'Sandbox' }) {
            Assert.isFalse(WeaveLicenseGate.isBlocked(s));
            for (String f : new List<String>{ 'READ', 'WRITE', 'EMAIL', 'PDF', 'BULK', null }) {
                Assert.isTrue(WeaveLicenseGate.isAllowedFor(s, f));
            }
        }
    }

    @IsTest
    static void assertAllowedThrowsUserSafeMessage() {
        WeaveLicenseService.configOverride = cfg(true);
        insert new Weave_License_State__c(Status__c = 'Revoked', Last_Checked__c = Datetime.now());
        try {
            WeaveLicenseGate.assertAllowed('EMAIL');
            Assert.fail('Expected LicenseException');
        } catch (WeaveLicenseGate.LicenseException e) {
            Assert.isTrue(e.getMessage().contains('cancelled'));
        }
        WeaveLicenseGate.assertAllowed('READ');
    }

    @IsTest
    static void assertAllowedForUiSetsTheMessage() {
        WeaveLicenseService.configOverride = cfg(true);
        insert new Weave_License_State__c(Status__c = 'Expired', Last_Checked__c = Datetime.now());
        try {
            WeaveLicenseGate.assertAllowedForUI('WRITE');
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('read-only'), e.getMessage());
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
        Assert.isTrue(WeaveLicenseGate.messageFor('Expired').contains('no longer active'));
        Assert.isTrue(WeaveLicenseGate.messageFor('Revoked').contains('cancelled'));
        Assert.isTrue(WeaveLicenseGate.messageFor('Unverified').contains('cannot verify'));
        for (String s : new List<String>{ 'Expired', 'Revoked', 'Unverified' }) {
            Assert.isTrue(WeaveLicenseGate.messageFor(s).contains('Atlaz Consulting'));
            Assert.isTrue(WeaveLicenseGate.messageFor(s).contains('read-only'));
        }
    }

    @IsTest
    static void daysLeftCountsWholeDaysAndNeverGoesNegative() {
        Weave_License_State__c s = new Weave_License_State__c(Valid_Until__c = NOW_TS.addDays(14));
        Assert.areEqual(14, WeaveLicenseGate.daysLeft(s, NOW_TS));
        s.Valid_Until__c = NOW_TS.addDays(-3);
        Assert.areEqual(0, WeaveLicenseGate.daysLeft(s, NOW_TS));
        Assert.isNull(WeaveLicenseGate.daysLeft(new Weave_License_State__c(), NOW_TS));
        Assert.isNull(WeaveLicenseGate.daysLeft(null, NOW_TS));
    }
}
