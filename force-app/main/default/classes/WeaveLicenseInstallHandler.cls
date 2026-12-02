/**
 * Post-install script. Starts the license schedule and first check.
 * Register on the package version with: sf package version create --post-install-script WeaveLicenseInstallHandler
 * (global is required by the InstallHandler interface).
 */
@SuppressWarnings('PMD.ApexDoc,PMD.AvoidGlobalModifier')
global with sharing class WeaveLicenseInstallHandler implements InstallHandler {
    global void onInstall(InstallContext context) {
        WeaveLicenseService.onInstall();
    }
}
