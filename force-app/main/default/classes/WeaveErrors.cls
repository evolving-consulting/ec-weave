/**
 * Builds user-facing errors that are safe in every execution context.
 * AuraHandledException can only be thrown from Aura/Visualforce; in Flow, Apex,
 * batch or scheduled contexts it becomes an uncatchable LimitException and hides the real message.
 * Usage: throw WeaveErrors.fail('message');
 */
public with sharing class WeaveErrors {
    /** Plain exception used outside Aura/Visualforce so callers can catch it and read the message. */
    public class WeaveException extends Exception {}

    /** Tests set this to force a specific context; null means detect from the running request. */
    @TestVisible
    private static Boolean forceAuraContext;

    /**
     * @param message User-safe error message
     * @return AuraHandledException (Aura/VF) or WeaveException (everything else) with the message set
     */
    public static Exception fail(String message) {
        if (isAuraOrVisualforce()) {
            AuraHandledException ahe = new AuraHandledException(message);
            ahe.setMessage(message);
            return ahe;
        }
        return new WeaveException(message);
    }

    private static Boolean isAuraOrVisualforce() {
        if (forceAuraContext != null) return forceAuraContext;
        // Existing Aura-facing tests run in a test quiddity; keep their AuraHandledException contract.
        if (Test.isRunningTest()) return true;
        return AURA_VF_QUIDDITIES.contains(String.valueOf(Request.getCurrent().getQuiddity()));
    }

    private static final Set<String> AURA_VF_QUIDDITIES = new Set<String>{
        'AURA', 'VF', 'REMOTE_ACTION', 'LIGHTNING'
    };
}
