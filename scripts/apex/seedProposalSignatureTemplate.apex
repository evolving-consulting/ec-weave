// Seeds the "Opportunity Proposal for Signature" document template (packaged org, namespace atlazweave__).
// Run: sf apex run --file scripts/apex/seedProposalSignatureTemplate.apex -o AtlazConsulting_WeaveDev
// Idempotent.

// ---- supporting test data ----
update new User(Id = UserInfo.getUserId(), Title = 'Senior Account Executive', Phone = '(512) 555-0142');
List<Account> accts = [SELECT Id FROM Account WHERE Name = 'Weave Test Corp' LIMIT 1];
if (!accts.isEmpty()) {
    update new Account(Id = accts[0].Id, BillingStreet = '500 Congress Ave', BillingCity = 'Austin',
        BillingPostalCode = '78701', Phone = '(512) 555-0100');
}

delete [SELECT Id FROM atlazweave__Weave_Template_Config__c WHERE Name = 'TEST - Opp Proposal for Signature'];
delete [SELECT Id FROM atlazweave__Weave_Brand__c WHERE Name = 'TEST - Proposal Brand'];

// ---- brand: fake company, CSS-drawn logo (no external image dependency in PDF), fake website footer ----
atlazweave__Weave_Brand__c brand = new atlazweave__Weave_Brand__c(
    Name = 'TEST - Proposal Brand',
    atlazweave__Display_Name__c = 'Northwind Peak Solutions',
    atlazweave__API_Name__c = 'TEST_Proposal_Brand',
    atlazweave__Status__c = 'Active',
    atlazweave__Primary_Color__c = '#1F5F8B',
    atlazweave__Secondary_Color__c = '#F2A900',
    atlazweave__Physical_Address__c = '100 Market Street, Suite 400, Austin, TX 78701',
    atlazweave__Contact_Email__c = 'hello@northwindpeak-example.com',
    atlazweave__Contact_Phone__c = '(512) 555-0100',
    atlazweave__Logo_URL__c = 'https://placehold.co/160x48/1F5F8B/FFFFFF?text=NORTHWIND+PEAK',
    atlazweave__Header_HTML__c =
        '<table style="width:100%;border-bottom:3px solid {{Brand.PrimaryColor}};margin-bottom:16px;"><tr>'
        + '<td style="width:64px;"><div style="width:48px;height:48px;background:{{Brand.PrimaryColor}};color:#fff;font:bold 26px Arial;text-align:center;line-height:48px;border-bottom:6px solid {{Brand.SecondaryColor}};">N</div></td>'
        + '<td style="font-family:Arial;"><div style="font-size:20px;font-weight:bold;color:{{Brand.PrimaryColor}};">{{Brand.DisplayName}}</div>'
        + '<div style="font-size:11px;color:#555;">100 Market Street, Suite 400, Austin, TX 78701 &middot; (512) 555-0100 &middot; hello@northwindpeak-example.com</div></td>'
        + '</tr></table>',
    atlazweave__Footer_HTML__c =
        '<div style="margin-top:24px;border-top:2px solid {{Brand.PrimaryColor}};padding-top:8px;text-align:center;font:11px Arial;color:#555;">'
        + '{{Brand.DisplayName}} &middot; www.northwindpeak-example.com</div>'
);
insert brand;

// ---- template ----
atlazweave__Weave_Template_Config__c cfg = new atlazweave__Weave_Template_Config__c(
    Name = 'TEST - Opp Proposal for Signature',
    atlazweave__API_Name__c = 'TEST_Opp_Proposal_Signature',
    atlazweave__Status__c = 'Active',
    atlazweave__Parent_Object_API_Name__c = 'Opportunity',
    atlazweave__Template_Output_Type__c = 'Document',
    atlazweave__Template_Channels__c = 'Salesforce Email and Document',
    atlazweave__Document_Format__c = 'PDF',
    atlazweave__Subject_Template__c = 'Proposal for {{Parent.Account.Name}}: {{Parent.Name}}',
    atlazweave__Brand__c = brand.Id,
    atlazweave__Signer_Roles__c = '[{"role":"Client","order":1}]'
);
insert cfg;

List<atlazweave__Weave_Template_Query__c> qs = new List<atlazweave__Weave_Template_Query__c>{
    new atlazweave__Weave_Template_Query__c(Name = 'Primary Contact', atlazweave__Weave_Template_Config__c = cfg.Id,
        atlazweave__Query_API_Name__c = 'primary_contact', atlazweave__Relationship_Type__c = 'down',
        atlazweave__Parent_Lookup_Field__c = 'OpportunityId',
        atlazweave__SOQL_Query__c = 'SELECT Contact.Name, Contact.Title, Contact.Email, Contact.Phone FROM OpportunityContactRole WHERE IsPrimary = true'),
    new atlazweave__Weave_Template_Query__c(Name = 'Line Items', atlazweave__Weave_Template_Config__c = cfg.Id,
        atlazweave__Query_API_Name__c = 'line_items', atlazweave__Relationship_Type__c = 'down',
        atlazweave__Parent_Lookup_Field__c = 'OpportunityId',
        atlazweave__SOQL_Query__c = 'SELECT Product2.Name, Quantity, UnitPrice, TotalPrice FROM OpportunityLineItem ORDER BY SortOrder')
};
insert qs;

String th = 'style="text-align:left;background:#1F5F8B;color:#fff;padding:6px;font:bold 12px Arial;"';
String td = 'style="padding:6px;border-bottom:1px solid #ddd;font:12px Arial;"';

String intro =
    '<h1 style="font:bold 24px Arial;color:#1F5F8B;margin:0 0 4px;">Proposal</h1>'
    + '<div style="font:14px Arial;margin-bottom:12px;">{{Parent.Name}} &middot; Valid through {{Parent.CloseDate}}</div>'
    + '<table style="width:100%;margin-bottom:12px;"><tr>'
    + '<td style="vertical-align:top;width:50%;font:12px Arial;"><b>Customer</b><br/>{{Parent.Account.Name}}<br/>{{Parent.Account.BillingStreet}}<br/>'
    + '{{Parent.Account.BillingCity}} {{Parent.Account.BillingPostalCode}}<br/>{{Parent.Account.Phone}}</td>'
    + '<td style="vertical-align:top;width:50%;font:12px Arial;"><b>Prepared by</b><br/>{{Parent.Owner.Name}}<br/>{{Parent.Owner.Title}}<br/>'
    + '{{Parent.Owner.Email}}<br/>{{Parent.Owner.Phone}}</td></tr></table>';

String preparedFor = '<table style="width:100%;margin-bottom:12px;"><thead><tr><th ' + th + '>Prepared for</th></tr></thead><tbody>{{Section.primary_contact}}<tr><td ' + td + '>'
    + '<b>{{Contact.Name}}</b><br/>{{Contact.Title}}<br/>{{Contact.Email}} &middot; {{Contact.Phone}}</td></tr></tbody></table>';

String items = '<table style="width:100%;border-collapse:collapse;"><thead><tr><th ' + th + '>Product</th><th ' + th + '>Qty</th><th ' + th + '>Unit price</th><th ' + th + '>Total</th></tr></thead>'
    + '<tbody>{{Section.line_items}}<tr><td ' + td + '>{{Product2.Name}}</td><td ' + td + '>{{Quantity}}</td><td ' + td + '>{{UnitPrice}}</td><td ' + td + '>{{TotalPrice}}</td></tr></tbody></table>';

String total = '<div style="text-align:right;font:bold 16px Arial;margin:8px 0 16px;">Total: {{Parent.Amount}}</div>';

String terms = '<h3 style="font:bold 14px Arial;color:#1F5F8B;">Terms &amp; Conditions</h3>'
    + '<ol style="font:11px Arial;color:#333;">'
    + '<li><b>Validity.</b> This proposal is valid until the date shown above.</li>'
    + '<li><b>Payment.</b> Invoices are due net 30 days from the invoice date. Late balances accrue 1.5% interest per month.</li>'
    + '<li><b>Scope.</b> Work is limited to the products and services listed. Changes require a written change order.</li>'
    + '<li><b>Confidentiality.</b> Each party will protect the other\'s confidential information and use it only for this engagement.</li>'
    + '<li><b>Liability.</b> Liability is limited to fees paid in the preceding twelve months. Neither party is liable for indirect damages.</li>'
    + '<li><b>Governing law.</b> Texas law governs this agreement.</li></ol>';

String accept = '<h3 style="font:bold 14px Arial;color:#1F5F8B;">Acceptance</h3>'
    + '<p style="font:12px Arial;">Project notes (saved to the Opportunity Description):<br/>{{@Client:Field:Proposal Notes}}</p>'
    + '<table style="width:100%;font:12px Arial;"><tr><td>Signature:<br/>{{@Client:Full}}</td><td>Initials:<br/>{{@Client:Initials}}</td><td>Date:<br/>{{@Client:Date}}</td></tr></table>';

// Document templates use ONE HTML body (htmlMode); related data is inlined via {{Section.<query>}} row templates.
insert new atlazweave__Weave_Template_Component__c(
    Name = 'HTML Content', atlazweave__Weave_Template_Config__c = cfg.Id, atlazweave__Region__c = 'Body',
    atlazweave__Component_Type__c = 'HTML Block', atlazweave__Display_Order__c = 0,
    atlazweave__Config_JSON__c = '{"htmlMode":true}', atlazweave__Canvas_Mode__c = false,
    atlazweave__HTML_Output__c = intro + preparedFor + items + total + terms + accept);

insert new atlazweave__Weave_Signature_Form_Field__c(
    atlazweave__Weave_Template_Config__c = cfg.Id, atlazweave__Tag_Label__c = 'Proposal Notes',
    atlazweave__Signer_Role__c = 'Client', atlazweave__Field_Type__c = 'Text', atlazweave__Required__c = true,
    atlazweave__Write_Back__c = true, atlazweave__Target_Field_Api_Name__c = 'Description',
    atlazweave__Display_Order__c = 1);

System.debug('TEMPLATE_ID=' + cfg.Id);
