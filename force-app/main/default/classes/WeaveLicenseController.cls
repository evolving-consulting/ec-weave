/** Thin @AuraEnabled layer for the license banner. */
@SuppressWarnings('PMD.ApexDoc')
public with sharing class WeaveLicenseController {

    public class LicenseStatusDTO {
        @AuraEnabled public String status;
        @AuraEnabled public Boolean limited;
        @AuraEnabled public Boolean blocked;
        @AuraEnabled public String message;
    }

    /** Not cacheable: the status changes without user action and must never be served stale. */
    @AuraEnabled
    public static LicenseStatusDTO getLicenseStatus() {
        try {
            WeaveLicenseService.refreshIfStale();
            String status = WeaveLicenseGate.effectiveStatus();
            LicenseStatusDTO dto = new LicenseStatusDTO();
            dto.status = status;
            dto.blocked = status == WeaveLicenseGate.STATUS_REVOKED;
            dto.limited = status == WeaveLicenseGate.STATUS_EXPIRED;
            dto.message = status == WeaveLicenseGate.STATUS_TRIAL
                ? 'Weave is in trial mode.'
                : WeaveLicenseGate.messageFor(status);
            return dto;
        } catch (Exception unexpectedException) {
            throw new AuraHandledException('Unable to load license status. Please contact your administrator.');
        }
    }
}
