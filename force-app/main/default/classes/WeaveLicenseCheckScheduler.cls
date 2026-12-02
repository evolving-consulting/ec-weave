/** Daily trigger for the license check. Hands off to WeaveLicenseCheckJob (a class cannot be both Queueable and Schedulable). */
@SuppressWarnings('PMD.ApexDoc')
public with sharing class WeaveLicenseCheckScheduler implements Schedulable {

    public void execute(SchedulableContext ctx) {
        System.enqueueJob(new WeaveLicenseCheckJob());
    }
}
