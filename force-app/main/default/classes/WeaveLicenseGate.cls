/**
 * Reads the cached license state and decides what the org may do. Never makes a callout.
 *
 * Effective status:
 *   Active / Trial / Sandbox -> everything allowed
 *   Expired / Revoked        -> READ-ONLY (the server said the license is over or cancelled)
 *   Unverified               -> READ-ONLY (no successful check inside the offline grace window)
 * Read-only means FEATURE_READ stays allowed so customers can still view and export their data;
 * every other feature (send, generate, schedule, save, delete, sign...) is blocked.
 * Enforcement is off (everything allowed) unless Weave_License_Config__mdt.Enforcement_Enabled__c is true.
 */
@SuppressWarnings('PMD.ApexDoc,PMD.CyclomaticComplexity,PMD.CognitiveComplexity')
public with sharing class WeaveLicenseGate {

    public class LicenseException extends Exception {}

    public static final String FEATURE_READ = 'READ';
    public static final String FEATURE_WRITE = 'WRITE';
    public static final String FEATURE_EMAIL = 'EMAIL';
    public static final String FEATURE_BUILDER = 'BUILDER';
    public static final String FEATURE_PDF = 'PDF';
    public static final String FEATURE_SIGNATURE = 'SIGNATURE';
    public static final String FEATURE_BULK = 'BULK';
    public static final String FEATURE_SCHEDULE = 'SCHEDULE';

    public static final String STATUS_ACTIVE = 'Active';
    public static final String STATUS_TRIAL = 'Trial';
    public static final String STATUS_SANDBOX = 'Sandbox';
    public static final String STATUS_EXPIRED = 'Expired';
    public static final String STATUS_REVOKED = 'Revoked';
    public static final String STATUS_UNVERIFIED = 'Unverified';

    private static final Integer DEFAULT_GRACE_HOURS = 72;

    /** Throws a user-safe LicenseException when the feature is not permitted. */
    public static void assertAllowed(String feature) {
        String status = effectiveStatus();
        if (!isAllowedFor(status, feature)) {
            throw new LicenseException(messageFor(status));
        }
    }

    /**
     * Same as assertAllowed but throws AuraHandledException with its message set, so the text
     * survives controllers' rethrow, flow error handling and job status messages.
     */
    public static void assertAllowedForUI(String feature) {
        try {
            assertAllowed(feature);
        } catch (LicenseException e) {
            AuraHandledException ahe = new AuraHandledException(e.getMessage());
            ahe.setMessage(e.getMessage());
            throw ahe;
        }
    }

    public static Boolean isAllowed(String feature) {
        return isAllowedFor(effectiveStatus(), feature);
    }

    public static Boolean isBlocked(String status) {
        return status == STATUS_EXPIRED || status == STATUS_REVOKED || status == STATUS_UNVERIFIED;
    }

    public static Boolean isAllowedFor(String status, String feature) {
        if (!isBlocked(status)) {
            return true;
        }
        return feature != null && feature.equalsIgnoreCase(FEATURE_READ);
    }

    public static String messageFor(String status) {
        if (status == STATUS_REVOKED) {
            return 'Your Weave license has been cancelled. Weave is read-only. Please contact Atlaz Consulting.';
        }
        if (status == STATUS_EXPIRED) {
            return 'Your Weave license is no longer active. Weave is read-only. Please contact Atlaz Consulting.';
        }
        if (status == STATUS_UNVERIFIED) {
            return 'Weave cannot verify your license, so it is read-only until it can. Please contact Atlaz Consulting.';
        }
        return '';
    }

    public static String effectiveStatus() {
        return evaluate(
            Weave_License_State__c.getOrgDefaults(),
            WeaveLicenseService.getConfig(),
            Datetime.now()
        );
    }

    /** Pure function of its inputs so every branch can be unit tested. */
    public static String evaluate(Weave_License_State__c state, Weave_License_Config__mdt cfg, Datetime now) {
        if (cfg == null || cfg.Enforcement_Enabled__c != true) {
            return STATUS_ACTIVE;
        }
        Integer graceHours = cfg.Grace_Hours__c != null ? Integer.valueOf(cfg.Grace_Hours__c) : DEFAULT_GRACE_HOURS;

        if (state == null || String.isBlank(state.Status__c)) {
            // Never successfully checked: trial-like until the grace window from first sighting runs out.
            if (state != null && state.First_Seen__c != null && state.First_Seen__c.addHours(graceHours) < now) {
                return STATUS_UNVERIFIED;
            }
            return STATUS_TRIAL;
        }
        if (state.Status__c == STATUS_REVOKED) {
            return STATUS_REVOKED;
        }
        if (state.Last_Checked__c == null || state.Last_Checked__c.addHours(graceHours) < now) {
            return STATUS_UNVERIFIED;
        }
        if (state.Status__c == STATUS_ACTIVE || state.Status__c == STATUS_TRIAL || state.Status__c == STATUS_SANDBOX
            || state.Status__c == STATUS_EXPIRED) {
            return state.Status__c;
        }
        return STATUS_UNVERIFIED;
    }

    /** Whole days from today until validUntil (never negative), or null when unknown. */
    public static Integer daysLeft(Weave_License_State__c state, Datetime now) {
        if (state == null || state.Valid_Until__c == null) {
            return null;
        }
        Integer days = now.dateGmt().daysBetween(state.Valid_Until__c.dateGmt());
        return days < 0 ? 0 : days;
    }
}
