// One-time data migration: backfills Page_Orientation__c from the legacy Canvas_Orientation__c
// for existing templates. Run once, post-deploy, after Page_Orientation__c has been deployed.
// Canvas_Orientation__c stays in place (deprecated, not removed) and is no longer written to by the app.
List<Weave_Template_Config__c> toUpdate = new List<Weave_Template_Config__c>();
for (Weave_Template_Config__c cfg : [
    SELECT Id, Canvas_Orientation__c, Page_Orientation__c
    FROM Weave_Template_Config__c
    WHERE Page_Orientation__c = null
]) {
    toUpdate.add(new Weave_Template_Config__c(
        Id = cfg.Id,
        Page_Orientation__c = cfg.Canvas_Orientation__c == 'Landscape' ? 'Landscape' : 'Portrait'
    ));
}
if (!toUpdate.isEmpty()) {
    update toUpdate;
}
System.debug('Backfilled Page_Orientation__c on ' + toUpdate.size() + ' Weave_Template_Config__c record(s).');
