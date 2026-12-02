/** Performs the license check. Queueable because callouts are not allowed in a Schedulable's execute(). */
@SuppressWarnings('PMD.ApexDoc')
public with sharing class WeaveLicenseCheckJob implements Queueable, Database.AllowsCallouts {

    public void execute(QueueableContext ctx) {
        WeaveLicenseService.checkNow();
    }
}
