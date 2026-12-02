// Creates Pending bulk Weave_Scheduled_Send__c records for the TEST - Opp templates.
// Records only: no Schedulable job is created (start via UI or the "Schedule Weave Bulk Send" Flow action).
// Run after seedOpportunityScenarios.apex.
delete [SELECT Id FROM atlazweave__Weave_Scheduled_Send__c WHERE atlazweave__Template__r.Name LIKE 'TEST - Opp%' AND atlazweave__Status__c = 'Pending' AND atlazweave__Job_Name__c = null];

Map<String, Id> t = new Map<String, Id>();
for (atlazweave__Weave_Template_Config__c c : [SELECT Id, Name FROM atlazweave__Weave_Template_Config__c WHERE Name LIKE 'TEST - Opp Proposal%']) {
    t.put(c.Name, c.Id);
}
String f = 'Name LIKE \'TEST - Opp%\'';
Datetime at = System.now().addDays(1);
insert new List<atlazweave__Weave_Scheduled_Send__c>{
    new atlazweave__Weave_Scheduled_Send__c(atlazweave__Template__c = t.get('TEST - Opp Proposal Email (No Brand)'), atlazweave__Send_Type__c = 'Bulk', atlazweave__Output_Type__c = 'Email', atlazweave__Status__c = 'Pending', atlazweave__Scheduled_At__c = at, atlazweave__Filter_Clause__c = f),
    new atlazweave__Weave_Scheduled_Send__c(atlazweave__Template__c = t.get('TEST - Opp Proposal Email (Brand)'), atlazweave__Send_Type__c = 'Bulk', atlazweave__Output_Type__c = 'Email', atlazweave__Status__c = 'Pending', atlazweave__Scheduled_At__c = at, atlazweave__Filter_Clause__c = f),
    new atlazweave__Weave_Scheduled_Send__c(atlazweave__Template__c = t.get('TEST - Opp Proposal Doc (No Brand)'), atlazweave__Send_Type__c = 'Bulk', atlazweave__Output_Type__c = 'PDF', atlazweave__Status__c = 'Pending', atlazweave__Scheduled_At__c = at, atlazweave__Filter_Clause__c = f),
    new atlazweave__Weave_Scheduled_Send__c(atlazweave__Template__c = t.get('TEST - Opp Proposal Doc (Brand)'), atlazweave__Send_Type__c = 'Bulk', atlazweave__Output_Type__c = 'PDF', atlazweave__Status__c = 'Pending', atlazweave__Scheduled_At__c = at, atlazweave__Filter_Clause__c = f),
    new atlazweave__Weave_Scheduled_Send__c(atlazweave__Template__c = t.get('TEST - Opp Proposal Doc (Brand)'), atlazweave__Send_Type__c = 'Bulk', atlazweave__Output_Type__c = 'Email + PDF', atlazweave__Status__c = 'Pending', atlazweave__Scheduled_At__c = at, atlazweave__Filter_Clause__c = f)
};
