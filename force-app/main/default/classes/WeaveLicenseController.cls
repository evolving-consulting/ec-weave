/** Thin @AuraEnabled layer for the license banner. */
@SuppressWarnings('PMD.ApexDoc')
public with sharing class WeaveLicenseController {

    private static final Integer ACTIVE_WARNING_DAYS = 14;

    public class LicenseStatusDTO {
        @AuraEnabled public String status;
        @AuraEnabled public Boolean readOnly;
        @AuraEnabled public String message;
        @AuraEnabled public Integer daysLeft;
    }

    /**
     * Not cacheable: the status changes without user action and must never be served stale.
     * forceCheck makes a throttled live check (first in the transaction, before any DML).
     */
    @AuraEnabled
    public static LicenseStatusDTO getLicenseStatus(Boolean forceCheck) {
        try {
            if (forceCheck == true) {
                WeaveLicenseService.refreshNow();
            } else {
                WeaveLicenseService.refreshIfStale();
            }
            return buildStatus(Weave_License_State__c.getOrgDefaults(), WeaveLicenseGate.effectiveStatus(), Datetime.now());
        } catch (Exception unexpectedException) {
            throw new AuraHandledException('Unable to load license status. Please contact your administrator.');
        }
    }

    @TestVisible
    private static LicenseStatusDTO buildStatus(Weave_License_State__c state, String status, Datetime now) {
        LicenseStatusDTO dto = new LicenseStatusDTO();
        dto.status = status;
        dto.readOnly = WeaveLicenseGate.isBlocked(status);
        Integer days = WeaveLicenseGate.daysLeft(state, now);
        if (status == WeaveLicenseGate.STATUS_TRIAL) {
            dto.daysLeft = days;
            dto.message = days == null ? 'Weave is in trial mode.'
                : 'Weave trial: ' + days + (days == 1 ? ' day' : ' days') + ' left.';
        } else if (status == WeaveLicenseGate.STATUS_ACTIVE && days != null && days <= ACTIVE_WARNING_DAYS
            && state != null && state.Status__c == WeaveLicenseGate.STATUS_ACTIVE) {
            dto.daysLeft = days;
            dto.message = 'Weave license renews or ends in ' + days + (days == 1 ? ' day.' : ' days.');
        } else {
            dto.message = WeaveLicenseGate.messageFor(status);
        }
        return dto;
    }
}
