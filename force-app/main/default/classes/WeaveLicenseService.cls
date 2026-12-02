/**
 * Talks to the Atlaz license server and maintains the cached state in Weave_License_State__c.
 * Callouts happen ONLY from checkNow(), which must run in a Queueable/Schedulable context.
 * The gate and controllers never call out inline.
 */
@SuppressWarnings('PMD.ApexDoc,PMD.CyclomaticComplexity,PMD.CognitiveComplexity,PMD.ExcessiveParameterList,PMD.EmptyCatchBlock')
public with sharing class WeaveLicenseService {

    public static final String JOB_NAME = 'Weave License Check';
    public static final String CLIENT_VERSION = '1.0.0';
    private static final String DAILY_CRON = '0 17 3 * * ?';
    private static final Integer DEFAULT_RECHECK_HOURS = 24;
    private static final Integer ATTEMPT_THROTTLE_HOURS = 1;
    private static final Integer FORCE_THROTTLE_MINUTES = 5;
    private static final Integer ERROR_MAX = 255;
    private static final Set<String> VALID_STATUSES = new Set<String>{
        WeaveLicenseGate.STATUS_ACTIVE, WeaveLicenseGate.STATUS_TRIAL, WeaveLicenseGate.STATUS_SANDBOX,
        WeaveLicenseGate.STATUS_EXPIRED, WeaveLicenseGate.STATUS_REVOKED
    };

    @TestVisible private static Weave_License_Config__mdt configOverride;

    public static Weave_License_Config__mdt getConfig() {
        if (configOverride != null) {
            return configOverride;
        }
        return Weave_License_Config__mdt.getInstance('Default');
    }

    public static Boolean isEnforced() {
        Weave_License_Config__mdt cfg = getConfig();
        return cfg != null && cfg.Enforcement_Enabled__c == true;
    }

    // ---- signing -------------------------------------------------------------------------

    /** Must match LicenseCheckApi.signatureValid on the server: {orgId18}|{PRODUCT}|{true/false}|{ts}. */
    public static String buildPayload(String orgId, String product, Boolean isSandbox, String ts) {
        return orgId + '|' + product + '|' + String.valueOf(isSandbox).toLowerCase() + '|' + ts;
    }

    public static String sign(String payload, String secret) {
        Blob mac = Crypto.generateMac('hmacSHA256', Blob.valueOf(payload), Blob.valueOf(secret));
        return EncodingUtil.convertToHex(mac);
    }

    public static HttpRequest buildRequest(Weave_License_Config__mdt cfg, Datetime now) {
        String orgId = UserInfo.getOrganizationId();
        String product = (String.isBlank(cfg.Product_Code__c) ? 'WEAVE' : cfg.Product_Code__c).toUpperCase();
        Boolean isSandbox = isSandboxOrg();
        // The server parses ts as an ISO-8601 UTC string and signs that exact text.
        String ts = now.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss\'Z\'');

        Map<String, Object> body = new Map<String, Object>{
            'orgId' => orgId,
            'productCode' => product,
            'isSandbox' => isSandbox,
            'packageVersion' => packageVersion(),
            'ts' => ts,
            'sig' => sign(buildPayload(orgId, product, isSandbox, ts), cfg.Signing_Secret__c)
        };

        HttpRequest req = new HttpRequest();
        req.setEndpoint(cfg.Endpoint_URL__c);
        req.setMethod('POST');
        req.setTimeout(10000);
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(body));
        return req;
    }

    // ---- check ---------------------------------------------------------------------------

    /** Performs the callout and updates the cache. Call only from Queueable/Schedulable context. */
    public static void checkNow() {
        Weave_License_Config__mdt cfg = getConfig();
        if (cfg == null || cfg.Enforcement_Enabled__c != true) {
            return;
        }
        Weave_License_State__c state = Weave_License_State__c.getOrgDefaults();
        Datetime now = Datetime.now();
        if (state.First_Seen__c == null) {
            state.First_Seen__c = now;
        }
        state.Last_Attempt__c = now;

        if (String.isBlank(cfg.Endpoint_URL__c) || String.isBlank(cfg.Signing_Secret__c)) {
            state.Last_Error__c = 'License server is not configured.';
            save(state);
            return;
        }
        try {
            HttpResponse res = new Http().send(buildRequest(cfg, now));
            applyResponse(res, state, now);
        } catch (Exception e) {
            state.Last_Error__c = trim('Check failed: ' + e.getTypeName());
        }
        save(state);
    }

    /** Applies a server response to the state. Leaves the previous good state untouched on any failure. */
    public static void applyResponse(HttpResponse res, Weave_License_State__c state, Datetime now) {
        if (res == null || res.getStatusCode() != 200) {
            state.Last_Error__c = trim('Server returned HTTP ' + (res == null ? 'none' : String.valueOf(res.getStatusCode())));
            return;
        }
        try {
            Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            String status = (String) parsed.get('status');
            if (String.isBlank(status) || !VALID_STATUSES.contains(status)) {
                state.Last_Error__c = 'Server returned an unrecognised status.';
                return;
            }
            state.Status__c = status;
            state.Last_Checked__c = now;
            state.Last_Error__c = null;
            state.Valid_Until__c = parseDatetime(parsed.get('validUntil'));
            Object recheck = parsed.get('checkAfterHours');
            state.Recheck_Hours__c = recheck == null ? DEFAULT_RECHECK_HOURS : Decimal.valueOf(String.valueOf(recheck));
        } catch (Exception e) {
            state.Last_Error__c = 'Server response could not be read.';
        }
    }

    // ---- scheduling / self-heal ----------------------------------------------------------

    /**
     * Forced check for UI entry points: a real callout now, throttled to once per FORCE_THROTTLE_MINUTES.
     * Call it FIRST in the transaction (a callout cannot follow DML). Keeps the cached state when the
     * server is unreachable.
     */
    public static void refreshNow() {
        if (!isEnforced()) {
            return;
        }
        Weave_License_State__c state = Weave_License_State__c.getOrgDefaults();
        if (state.Last_Attempt__c != null && state.Last_Attempt__c.addMinutes(FORCE_THROTTLE_MINUTES) > Datetime.now()) {
            return;
        }
        checkNow();
        try {
            ensureScheduled();
        } catch (Exception e) {
            // Best effort self-heal; the cached result is already saved.
        }
    }

    /** Schedules the daily job if it is not already scheduled. */
    public static void ensureScheduled() {
        List<CronTrigger> existing = [
            SELECT Id FROM CronTrigger
            WHERE CronJobDetail.Name = :JOB_NAME
            WITH SYSTEM_MODE LIMIT 1
        ];
        if (existing.isEmpty()) {
            System.schedule(JOB_NAME, DAILY_CRON, new WeaveLicenseCheckScheduler());
        }
    }

    /**
     * Called from UI entry points. If the cache is older than the recheck interval, re-schedules
     * the job if missing and enqueues one check (throttled to once per hour). Never calls out inline.
     */
    public static void refreshIfStale() {
        if (!isEnforced()) {
            return;
        }
        try {
            Weave_License_State__c state = Weave_License_State__c.getOrgDefaults();
            Datetime now = Datetime.now();
            Integer recheck = state.Recheck_Hours__c != null ? Integer.valueOf(state.Recheck_Hours__c) : DEFAULT_RECHECK_HOURS;
            Boolean stale = state.Last_Checked__c == null || state.Last_Checked__c.addHours(recheck) < now;
            Boolean throttled = state.Last_Attempt__c != null && state.Last_Attempt__c.addHours(ATTEMPT_THROTTLE_HOURS) > now;
            if (!stale || throttled) {
                return;
            }
            state.Last_Attempt__c = now;
            save(state);
            ensureScheduled();
            System.enqueueJob(new WeaveLicenseCheckJob());
        } catch (Exception e) {
            // Self-heal is best effort; the daily job remains the primary path.
        }
    }

    /** Runs from the package install handler. Must never fail the install. */
    public static void onInstall() {
        try {
            Weave_License_State__c state = Weave_License_State__c.getOrgDefaults();
            if (state.First_Seen__c == null) {
                state.First_Seen__c = Datetime.now();
                save(state);
            }
            ensureScheduled();
            if (isEnforced()) {
                System.enqueueJob(new WeaveLicenseCheckJob());
            }
        } catch (Exception e) {
            // Intentionally swallowed: install must succeed; the daily job and self-heal recover.
        }
    }

    // ---- helpers -------------------------------------------------------------------------

    private static void save(Weave_License_State__c state) {
        upsert state;
    }

    private static Boolean isSandboxOrg() {
        List<Organization> orgs = [SELECT IsSandbox FROM Organization WITH USER_MODE LIMIT 1];
        return !orgs.isEmpty() && orgs[0].IsSandbox == true;
    }

    private static String packageVersion() {
        // System.requestVersion() throws outside a released managed package, so the client version is
        // a constant. Informational only: the server logs it, nothing trusts it. Bump on each release.
        return CLIENT_VERSION;
    }

    private static Datetime parseDatetime(Object raw) {
        if (raw == null) {
            return null;
        }
        try {
            String s = String.valueOf(raw).trim();
            if (s.length() == 10) {
                return Datetime.newInstanceGmt(Date.valueOf(s), Time.newInstance(0, 0, 0, 0));
            }
            return Datetime.valueOfGmt(s.replace('T', ' ').replace('Z', '').left(19));
        } catch (Exception e) {
            return null;
        }
    }

    private static String trim(String s) {
        return s != null && s.length() > ERROR_MAX ? s.substring(0, ERROR_MAX) : s;
    }
}
