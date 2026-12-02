// Seeds Opportunity test scenarios in the PACKAGED org (namespace atlazweave__).
// Run: sf apex run --file scripts/apex/seedOpportunityScenarios.apex -o AtlazConsulting_WeaveDev
// Idempotent: removes prior "TEST - Opp" records first.
// NOTE: picklist values in the packaged org contain spaces ('Related Records', 'Email + PDF', ...).

String NS = 'atlazweave__';

// ---------- cleanup ----------
delete [SELECT Id FROM atlazweave__Weave_Template_Config__c WHERE Name LIKE 'TEST - Opp%'];
delete [SELECT Id FROM atlazweave__Weave_Brand__c WHERE Name LIKE 'TEST - Opp%'];
delete [SELECT Id FROM atlazweave__Weave_Recipient_Segment__c WHERE Name LIKE 'TEST - Opp%'];
delete [SELECT Id FROM Opportunity WHERE Name LIKE 'TEST - Opp%'];

// ---------- opportunity data ----------
Id pbId = [SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1].Id;
List<PricebookEntry> pbes = [SELECT Id, UnitPrice FROM PricebookEntry WHERE Pricebook2Id = :pbId AND IsActive = true LIMIT 3];
List<Contact> contacts = [SELECT Id FROM Contact WHERE Email != null ORDER BY CreatedDate LIMIT 2];

List<Opportunity> opps = new List<Opportunity>{
    new Opportunity(Name='TEST - Opp A (3 products, contact)', StageName='Proposal/Price Quote', CloseDate=Date.today().addDays(30), Pricebook2Id=pbId),
    new Opportunity(Name='TEST - Opp B (3 products, contact)', StageName='Proposal/Price Quote', CloseDate=Date.today().addDays(45), Pricebook2Id=pbId),
    new Opportunity(Name='TEST - Opp C (edge: no contact role)', StageName='Proposal/Price Quote', CloseDate=Date.today().addDays(60), Pricebook2Id=pbId),
    new Opportunity(Name='TEST - Opp D (edge: no products)', StageName='Prospecting', CloseDate=Date.today().addDays(90), Pricebook2Id=pbId)
};
insert opps;

List<OpportunityLineItem> lines = new List<OpportunityLineItem>();
for (Integer i = 0; i < 3; i++) { // A, B, C get products
    for (Integer j = 0; j < pbes.size(); j++) {
        lines.add(new OpportunityLineItem(
            OpportunityId = opps[i].Id, PricebookEntryId = pbes[j].Id,
            Quantity = j + 1, UnitPrice = 100 * (j + 1)));
    }
}
insert lines;

List<OpportunityContactRole> roles = new List<OpportunityContactRole>();
roles.add(new OpportunityContactRole(OpportunityId=opps[0].Id, ContactId=contacts[0].Id, IsPrimary=true));
roles.add(new OpportunityContactRole(OpportunityId=opps[1].Id, ContactId=contacts[1].Id, IsPrimary=true));
roles.add(new OpportunityContactRole(OpportunityId=opps[3].Id, ContactId=contacts[0].Id, IsPrimary=true));
insert roles;

// ---------- brand ----------
atlazweave__Weave_Brand__c brand = new atlazweave__Weave_Brand__c(
    Name = 'TEST - Opp Brand',
    atlazweave__Display_Name__c = 'Atlaz Test Co.',
    atlazweave__API_Name__c = 'TEST_Opp_Brand',
    atlazweave__Status__c = 'Active',
    atlazweave__Primary_Color__c = '#2261D5',
    atlazweave__Secondary_Color__c = '#121214',
    atlazweave__Physical_Address__c = '100 Test St, Austin, TX',
    atlazweave__Header_HTML__c = '<div style="background:{{Brand.PrimaryColor}};color:#fff;padding:12px 16px;font-size:18px;">{{Brand.DisplayName}}</div>',
    atlazweave__Footer_HTML__c = '<div style="border-top:2px solid {{Brand.PrimaryColor}};padding:10px;font-size:11px;color:#555;">{{Brand.DisplayName}} &middot; {{Brand.PhysicalAddress}} &middot; {{Brand.UnsubscribeLink}}</div>'
);
insert brand;

// ---------- templates ----------
String lineTable = '<table style="width:100%;border-collapse:collapse"><thead><tr><th>Product</th><th>Qty</th><th>Unit Price</th><th>Total</th></tr></thead>'
    + '<tbody><tr><td>{{Name}}</td><td>{{Quantity}}</td><td>{{UnitPrice}}</td><td>{{TotalPrice}}</td></tr></tbody></table>';
String docBody = '<h2>Proposal: {{Parent.Name}}</h2><p>Close date: {{Parent.CloseDate}} &middot; Total: {{Parent.Amount}}</p>'
    + '<p>Existing description: {{Parent.Description}}</p>'
    + '<p><b>Project notes (written back to Opportunity Description):</b><br/>{{@Client:Field:Project Notes}}</p>'
    + '<p>Signature: {{@Client:Full}}<br/>Initials: {{@Client:Initials}}<br/>Date: {{@Client:Date}}</p>';
String emailBody = '<p>Hello,</p><p>Please find attached the proposal for <b>{{Parent.Name}}</b> (total {{Parent.Amount}}).</p>';

List<atlazweave__Weave_Template_Config__c> cfgs = new List<atlazweave__Weave_Template_Config__c>();
// 0 doc no brand, 1 doc brand, 2 email no brand, 3 email brand
String[] names = new String[]{
    'TEST - Opp Proposal Doc (No Brand)', 'TEST - Opp Proposal Doc (Brand)',
    'TEST - Opp Proposal Email (No Brand)', 'TEST - Opp Proposal Email (Brand)'
};
for (Integer i = 0; i < 4; i++) {
    Boolean isDoc = i < 2;
    cfgs.add(new atlazweave__Weave_Template_Config__c(
        Name = names[i],
        atlazweave__API_Name__c = 'TEST_Opp_' + i,
        atlazweave__Status__c = 'Active',
        atlazweave__Parent_Object_API_Name__c = 'Opportunity',
        atlazweave__Template_Output_Type__c = isDoc ? 'Document' : 'Email',
        atlazweave__Template_Channels__c = isDoc ? 'Salesforce Email and Document' : 'Salesforce Email',
        atlazweave__Document_Format__c = 'PDF',
        atlazweave__Subject_Template__c = isDoc ? 'Proposal document for {{Parent.Name}}' : 'Your proposal: {{Parent.Name}}',
        atlazweave__Store_Email_History__c = true,
        atlazweave__Brand__c = (i == 1 || i == 3) ? brand.Id : null,
        atlazweave__Signer_Roles__c = isDoc ? '[{"role":"Client","order":1}]' : null
    ));
}
insert cfgs;

List<atlazweave__Weave_Template_Query__c> qs = new List<atlazweave__Weave_Template_Query__c>();
for (Integer i = 0; i < 4; i++) {
    qs.add(new atlazweave__Weave_Template_Query__c(
        Name = 'Opp Line Items ' + i, atlazweave__Weave_Template_Config__c = cfgs[i].Id,
        atlazweave__Query_API_Name__c = 'lineitems_' + i,
        atlazweave__Relationship_Type__c = 'down',
        atlazweave__Parent_Lookup_Field__c = 'OpportunityId',
        atlazweave__SOQL_Query__c = 'SELECT Name, Quantity, UnitPrice, TotalPrice FROM OpportunityLineItem ORDER BY SortOrder'));
}
insert qs;

List<atlazweave__Weave_Template_Component__c> comps = new List<atlazweave__Weave_Template_Component__c>();
for (Integer i = 0; i < 4; i++) {
    Boolean isDoc = i < 2;
    comps.add(new atlazweave__Weave_Template_Component__c(Name = 'Intro ' + i, atlazweave__Weave_Template_Config__c = cfgs[i].Id,
        atlazweave__Region__c = 'Body', atlazweave__Component_Type__c = 'Text', atlazweave__Display_Order__c = 1,
        atlazweave__HTML_Output__c = isDoc ? docBody : emailBody));
    comps.add(new atlazweave__Weave_Template_Component__c(Name = 'Products ' + i, atlazweave__Weave_Template_Config__c = cfgs[i].Id,
        atlazweave__Region__c = 'Body', atlazweave__Component_Type__c = 'Related Table', atlazweave__Display_Order__c = 2,
        atlazweave__HTML_Output__c = lineTable, atlazweave__Linked_Query__c = qs[i].Id));
}
insert comps;

// signature write-back: Project Notes -> Opportunity.Description (both doc templates)
List<atlazweave__Weave_Signature_Form_Field__c> ffs = new List<atlazweave__Weave_Signature_Form_Field__c>();
for (Integer i = 0; i < 2; i++) {
    ffs.add(new atlazweave__Weave_Signature_Form_Field__c(
        atlazweave__Weave_Template_Config__c = cfgs[i].Id, atlazweave__Tag_Label__c = 'Project Notes',
        atlazweave__Signer_Role__c = 'Client', atlazweave__Field_Type__c = 'Text', atlazweave__Required__c = true,
        atlazweave__Write_Back__c = true, atlazweave__Target_Field_Api_Name__c = 'Description',
        atlazweave__Display_Order__c = 1));
}
insert ffs;

// email recipients: primary contact role (To) for email templates
List<atlazweave__Weave_Template_Recipient__c> rcps = new List<atlazweave__Weave_Template_Recipient__c>();
for (Integer i = 2; i < 4; i++) {
    rcps.add(new atlazweave__Weave_Template_Recipient__c(
        Name = 'Primary contact', atlazweave__Weave_Template_Config__c = cfgs[i].Id, atlazweave__Active__c = true,
        atlazweave__Display_Order__c = 1, atlazweave__Recipient_Source_Type__c = 'Related Records',
        atlazweave__Recipient_Type__c = 'To', atlazweave__Source_Object_API_Name__c = 'OpportunityContactRole',
        atlazweave__Parent_Lookup_Field_API_Name__c = 'OpportunityId',
        atlazweave__Name_Field_API_Name__c = 'Contact.Name', atlazweave__Email_Field_API_Name__c = 'Contact.Email',
        atlazweave__Filter_Logic__c = 'IsPrimary = true', atlazweave__Default_Selected__c = true,
        atlazweave__Allow_Multiple__c = true, atlazweave__Required__c = true));
}
insert rcps;

// ---------- segment ----------
insert new atlazweave__Weave_Recipient_Segment__c(
    Name = 'TEST - Opp Contacts with Email', atlazweave__Object_API_Name__c = 'Contact',
    atlazweave__Email_Field_API_Name__c = 'Email', atlazweave__Name_Field_API_Name__c = 'Name',
    atlazweave__SOQL_Filter__c = 'Email != null', atlazweave__Status__c = 'Active',
    atlazweave__Description__c = 'Segmentation test: all contacts with an email');

System.debug('Seed complete. Opps=' + opps.size() + ' Templates=' + cfgs.size());
