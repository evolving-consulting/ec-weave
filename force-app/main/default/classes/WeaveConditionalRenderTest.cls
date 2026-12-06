/**
 * Conditional records ({{Conditional.X}} / {{#Conditional.X}}…{{/Conditional.X}}) resolve against
 * the data their Field_Path__c points at: the parent, the current query row, or — outside a row —
 * any row of the query. Mirrors an invoice: a "payments" section with per-row conditionals,
 * wrapped in a block conditional that hides the whole section when there are no payments.
 */
@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs,PMD.ApexDoc')
@IsTest
private class WeaveConditionalRenderTest {

    private static final String ACCT_NAME = 'Conditional Render Acct';
    private static final String TEMPLATE_NAME = 'Conditional Render Template';

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Account a = new Account(Name = ACCT_NAME, Industry = 'Technology');
            insert a;
            insert new List<Contact>{
                new Contact(LastName = 'Alpha', AccountId = a.Id, Title = 'Cheque', Department = 'Note A'),
                new Contact(LastName = 'Bravo', AccountId = a.Id, Title = 'Card')
            };

            buildTemplate(TEMPLATE_NAME, '', false);
            buildTemplate(TEMPLATE_NAME + ' Canvas', 'cv', true);
        }
    }

    /** One template per render path. Query and conditional API names are unique org-wide,
        so each copy suffixes them with sfx. */
    private static void buildTemplate(String name, String sfx, Boolean canvasMode) {
        Weave_Template_Config__c t = new Weave_Template_Config__c(
            Name = name, Status__c = 'Active', Parent_Object_API_Name__c = 'Account',
            Subject_Template__c = 'Invoice {{Parent.Name}}'
        );
        insert t;
        String pay = 'paidpayments_5' + sfx;
        String digit = '3_contacts_2' + sfx;
        String none = 'nocontacts' + sfx;

        insert new List<Weave_Template_Query__c>{
            query(t.Id, pay, 'SELECT Id, LastName, Title, Department FROM Contact ORDER BY LastName'),
            query(t.Id, digit, 'SELECT Id, LastName FROM Contact'),
            query(t.Id, none, 'SELECT Id FROM Contact WHERE LastName = \'Nobody\'')
        };

        insert new List<Weave_Template_Conditional__c>{
            // Quoted compare value, as admins type it
            cond(t.Id, 'IsCheque' + sfx, 'Expression', pay + '.Title', '==', '\'Cheque\'',
                'CHQ-{{' + pay + '.LastName}}', 'CARD-{{' + pay + '.LastName}}'),
            cond(t.Id, 'HasNotes' + sfx, 'Truthy', pay + '.Department', null, null,
                'NOTE[{{' + pay + '.Department}}]', null),
            cond(t.Id, 'HasPayments' + sfx, 'Truthy', pay + '.Id', null, null, null, null),
            cond(t.Id, 'HasNone' + sfx, 'Truthy', none + '.Id', null, null, null, null),
            cond(t.Id, 'AnyCheque' + sfx, 'Expression', pay + '.Title', '==', 'cheque', 'ANY-CHQ', 'NO-CHQ'),
            cond(t.Id, 'NoNotes' + sfx, 'Falsy', pay + '.Department', null, null, 'FALSY-SHOWN', 'FALSY-HIDDEN'),
            cond(t.Id, 'DigitQ' + sfx, 'Truthy', digit + '.LastName', null, null, 'DIGIT-OK', 'DIGIT-FAIL'),
            cond(t.Id, 'IsTech' + sfx, 'Expression', 'Parent.Industry', '==', 'Technology',
                'TECH:{{Conditional.Nested' + sfx + '}}', 'NOT-TECH'),
            cond(t.Id, 'Nested' + sfx, 'Truthy', 'Parent.Name', null, null, 'NESTED-OK', null),
            cond(t.Id, 'RowParent' + sfx, 'Expression', 'Parent.Industry', '==', 'Technology', 'ROWPARENT', null)
        };

        String body =
            '<p>{{Conditional.IsTech' + sfx + '}}</p>'
            + '<p>{{Conditional.AnyCheque' + sfx + '}}|{{Conditional.DigitQ' + sfx + '}}|{{Conditional.NoNotes' + sfx + '}}'
            + '|{{Conditional.Missing' + sfx + '}}|END</p>'
            + '{{#Conditional.HasPayments' + sfx + '}}<table><tbody>{{Section.' + pay + '}}'
            + '<tr><td>{{LastName}} {{Conditional.IsCheque' + sfx + '}} {{Conditional.HasNotes' + sfx + '}}'
            + ' {{Conditional.RowParent' + sfx + '}}</td></tr>'
            + '</tbody></table>{{/Conditional.HasPayments' + sfx + '}}'
            + '{{#Conditional.HasNone' + sfx + '}}<p>NONE-SHOWN</p>{{/Conditional.HasNone' + sfx + '}}';
        Weave_Template_Component__c c = new Weave_Template_Component__c(
            Weave_Template_Config__c = t.Id, Region__c = 'Body', Display_Order__c = 1,
            Component_Type__c = 'HTML Block', HTML_Output__c = body
        );
        if (canvasMode) {
            c.Canvas_Mode__c = true;
            c.Canvas_Page__c = 1;
            c.Canvas_X__c = 1; c.Canvas_Y__c = 1; c.Canvas_W__c = 6; c.Canvas_H__c = 4;
        }
        insert c;
    }

    @IsTest
    static void renderEmail_resolvesConditionalsAtEveryScope() {
        WeaveEmailTemplateRenderer.RenderedEmailDTO dto;
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            dto = WeaveEmailTemplateRenderer.renderEmail(templateId(TEMPLATE_NAME), acctId());
            Test.stopTest();
        }
        assertResolved(dto.htmlBody);
    }

    @IsTest
    static void renderCanvas_resolvesConditionalsAtEveryScope() {
        WeaveEmailTemplateRenderer.RenderedEmailDTO dto;
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            dto = WeaveEmailTemplateRenderer.renderCanvas(templateId(TEMPLATE_NAME + ' Canvas'), acctId(), false);
            Test.stopTest();
        }
        assertResolved(dto.htmlBody);
    }

    @IsTest
    static void blockConditional_hidesSectionWhenQueryHasNoRows() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            delete [SELECT Id FROM Contact WHERE Account.Name = :ACCT_NAME];
            Test.startTest();
            String html = WeaveEmailTemplateRenderer.renderEmail(templateId(TEMPLATE_NAME), acctId()).htmlBody;
            Test.stopTest();
            Assert.isFalse(html.contains('<table><tbody>'), 'Payments block must be hidden with no rows: ' + html);
            Assert.isTrue(html.contains('NO-CHQ'), 'Any-row expression is false with no rows: ' + html);
            Assert.isTrue(html.contains('FALSY-SHOWN'), 'Falsy on an empty query is true: ' + html);
            Assert.isTrue(html.contains('DIGIT-FAIL'), 'Truthy on an empty query is false: ' + html);
        }
    }

    @IsTest
    static void compareValue_handlesQuotesCaseAndNumbers() {
        Assert.isTrue(GenericMergeFieldResolver.compareValue('Cheque', '==', '\'Cheque\''));
        Assert.isTrue(GenericMergeFieldResolver.compareValue('Cheque', '==', '"cheque"'));
        Assert.isTrue(GenericMergeFieldResolver.compareValue('Card', '!=', 'Cheque'));
        Assert.isTrue(GenericMergeFieldResolver.compareValue(10, '>', '9'), 'numeric, not lexical');
        Assert.isTrue(GenericMergeFieldResolver.compareValue(Date.newInstance(2026, 5, 1), '>=', '2026-04-30'));
        Assert.isFalse(GenericMergeFieldResolver.compareValue(null, '>', '0'));
        Assert.areEqual('Cheque', GenericMergeFieldResolver.stripQuotes('  \'Cheque\' '));
        Assert.areEqual('it\'s', GenericMergeFieldResolver.stripQuotes('it\'s'));
    }

    private static void assertResolved(String html) {
        Assert.isTrue(html.contains('CHQ-Alpha'), 'Row expression true on the cheque row: ' + html);
        Assert.isTrue(html.contains('CARD-Bravo'), 'Row expression false on the card row: ' + html);
        Assert.isTrue(html.contains('NOTE[Note A]'), 'Row truthy + query-prefixed tag in content: ' + html);
        Assert.areEqual(1, html.countMatches('NOTE['), 'Only the row with a note shows it: ' + html);
        Assert.areEqual(2, html.countMatches('ROWPARENT'), 'Parent.* inside a row reads the real parent: ' + html);
        Assert.isTrue(html.contains('TECH:NESTED-OK'), 'Parent expression + nested conditional: ' + html);
        Assert.isTrue(html.contains('ANY-CHQ'), 'Query expression outside rows = any row: ' + html);
        Assert.isTrue(html.contains('DIGIT-OK'), 'Digit-leading query name: ' + html);
        Assert.isTrue(html.contains('FALSY-HIDDEN'), 'Falsy outside rows = no row has a value: ' + html);
        Assert.isTrue(html.contains('|END'), 'Unknown conditional renders empty: ' + html);
        Assert.isFalse(html.contains('Conditional.'), 'No raw conditional tags remain: ' + html);
        Assert.isFalse(html.contains('NONE-SHOWN'), 'Block on an empty query is hidden: ' + html);
    }

    private static Weave_Template_Query__c query(Id templateId, String apiName, String soql) {
        return new Weave_Template_Query__c(
            Weave_Template_Config__c = templateId, Query_API_Name__c = apiName,
            SOQL_Query__c = soql, Parent_Lookup_Field__c = 'AccountId'
        );
    }

    private static Weave_Template_Conditional__c cond(
        Id templateId, String apiName, String condType, String fieldPath,
        String op, String compareValue, String trueContent, String falseContent
    ) {
        return new Weave_Template_Conditional__c(
            Name = apiName, Weave_Template_Config__c = templateId, API_Name__c = apiName,
            Condition_Type__c = condType, Field_Path__c = fieldPath, Operator__c = op,
            Compare_Value__c = compareValue, True_Content__c = trueContent, False_Content__c = falseContent
        );
    }

    private static Id templateId(String name) {
        return [SELECT Id FROM Weave_Template_Config__c WHERE Name = :name LIMIT 1].Id;
    }

    private static Id acctId() {
        return [SELECT Id FROM Account WHERE Name = :ACCT_NAME LIMIT 1].Id;
    }
}
