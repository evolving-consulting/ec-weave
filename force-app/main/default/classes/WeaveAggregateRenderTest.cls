@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs,PMD.ApexDoc')
@IsTest
private class WeaveAggregateRenderTest {

    private static final String ACCT_NAME = 'Agg Render Acct';
    private static final String EMPTY_ACCT_NAME = 'Agg Render Empty Acct';

    // {{Section.opps}} repeats the <tr> that follows it; the <tfoot> tags are totals
    // computed over exactly those rows.
    private static final String TABLE_HTML = tableHtml('opps');

    // Query_API_Name__c is globally unique, so a second template under test needs its own
    // query name — this rebuilds the same markup against whatever name is passed in.
    private static String tableHtml(String queryApiName) {
        return '<table><tbody>{{Section.' + queryApiName + '}}<tr><td>{{Name}}</td><td>{{Amount}}</td></tr></tbody>' +
            '<tfoot><tr><td>SUM={{Agg.' + queryApiName + '.SUM.Amount}}</td>' +
            '<td>AVG={{Agg.' + queryApiName + '.AVG.Amount}}</td>' +
            '<td>MIN={{Agg.' + queryApiName + '.MIN.Amount}}</td>' +
            '<td>MAX={{Agg.' + queryApiName + '.MAX.Amount}}</td>' +
            '<td>CNTF={{Agg.' + queryApiName + '.COUNT.Amount}}</td>' +
            '<td>CNT={{Agg.' + queryApiName + '.COUNT}}</td>' +
            '<td>DMIN={{Agg.' + queryApiName + '.MIN.CloseDate}}</td>' +
            '<td>BAD={{Agg.' + queryApiName + '.BOGUS.Amount}}</td>' +
            '<td>NOQ={{Agg.nope.SUM.Amount}}</td>' +
            '<td>NOF={{Agg.' + queryApiName + '.SUM.Not_A_Field__c}}</td></tr></tfoot></table>';
    }

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Account a = new Account(Name = ACCT_NAME);
            Account empty = new Account(Name = EMPTY_ACCT_NAME);
            insert new List<Account>{ a, empty };

            // Amounts 100 and 250.50 plus one null, so COUNT(field) != COUNT(rows)
            insert new List<Opportunity>{
                new Opportunity(Name = 'Opp A', AccountId = a.Id, StageName = 'Prospecting',
                    CloseDate = Date.newInstance(2026, 1, 15), Amount = 100),
                new Opportunity(Name = 'Opp B', AccountId = a.Id, StageName = 'Prospecting',
                    CloseDate = Date.newInstance(2026, 3, 20), Amount = 250.50),
                new Opportunity(Name = 'Opp C', AccountId = a.Id, StageName = 'Prospecting',
                    CloseDate = Date.newInstance(2026, 6, 1), Amount = null)
            };

            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Agg Template', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'Totals for {{Parent.Name}}'
            );
            Weave_Template_Config__c noSymbolTemplate = new Weave_Template_Config__c(
                Name = 'Agg Template No Symbol', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'Totals for {{Parent.Name}}',
                Show_Currency_Symbol__c = false
            );
            insert new List<Weave_Template_Config__c>{ t, noSymbolTemplate };

            Map<Id, String> queryApiNameByTemplateId = new Map<Id, String>{
                t.Id => 'opps', noSymbolTemplate.Id => 'opps2'
            };
            for (Id templateId : queryApiNameByTemplateId.keySet()) {
                String queryApiName = queryApiNameByTemplateId.get(templateId);
                insert new Weave_Template_Query__c(
                    Weave_Template_Config__c = templateId, Query_API_Name__c = queryApiName,
                    SOQL_Query__c = 'SELECT Id, Name, Amount, CloseDate FROM Opportunity ORDER BY Name',
                    Parent_Lookup_Field__c = 'AccountId'
                );

                insert new Weave_Template_Component__c(
                    Weave_Template_Config__c = templateId, Region__c = 'Body', Display_Order__c = 1,
                    Component_Type__c = 'HTML Block', HTML_Output__c = tableHtml(queryApiName)
                );
            }
        }
    }

    private static Id templateId() {
        return [SELECT Id FROM Weave_Template_Config__c WHERE Name = 'Agg Template' LIMIT 1].Id;
    }

    private static Id noSymbolTemplateId() {
        return [SELECT Id FROM Weave_Template_Config__c WHERE Name = 'Agg Template No Symbol' LIMIT 1].Id;
    }

    private static Id accountId(String name) {
        return [SELECT Id FROM Account WHERE Name = :name LIMIT 1].Id;
    }

    @IsTest
    static void aggregatesAreComputedOverTheRenderedRows() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            WeaveEmailTemplateRenderer.RenderedEmailDTO rendered =
                WeaveEmailTemplateRenderer.renderEmail(templateId(), accountId(ACCT_NAME));
            Test.stopTest();

            String html = rendered.htmlBody;
            // Currency symbol depends on the org's own default currency, not a fixed one.
            Assert.isTrue(html.contains('SUM=') && html.contains('350.50'), 'SUM should total the two non-null amounts: ' + html);
            Assert.isTrue(html.contains('AVG=') && html.contains('175.25'), 'AVG should divide by the non-null count: ' + html);
            Assert.isTrue(html.contains('MIN=') && html.contains('100.00'), 'MIN should be the smallest amount: ' + html);
            Assert.isTrue(html.contains('MAX=') && html.contains('250.50'), 'MAX should be the largest amount: ' + html);
            Assert.isTrue(html.contains('CNTF=2'), 'COUNT of a field counts non-null values: ' + html);
            Assert.isTrue(html.contains('CNT=3'), 'COUNT with no field counts rows: ' + html);
            Assert.isTrue(html.contains('DMIN=' + Date.newInstance(2026, 1, 15).format()),
                'MIN on a Date field should return the earliest date: ' + html);
            // All three rows still rendered
            Assert.isTrue(html.contains('Opp A') && html.contains('Opp B') && html.contains('Opp C'),
                'All child rows should still render: ' + html);
        }
    }

    @IsTest
    static void showCurrencySymbolFalseOmitsSymbolFromAggregatesAndRows() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            WeaveEmailTemplateRenderer.RenderedEmailDTO rendered =
                WeaveEmailTemplateRenderer.renderEmail(noSymbolTemplateId(), accountId(ACCT_NAME));
            Test.stopTest();

            String html = rendered.htmlBody;
            // The number immediately follows "=" with no symbol/ISO prefix in between.
            Assert.isTrue(html.contains('SUM=350.50'), 'SUM should have no currency symbol: ' + html);
            Assert.isTrue(html.contains('AVG=175.25'), 'AVG should have no currency symbol: ' + html);
            Assert.isTrue(html.contains('MIN=100.00'), 'MIN should have no currency symbol: ' + html);
            Assert.isTrue(html.contains('MAX=250.50'), 'MAX should have no currency symbol: ' + html);
            // Row-level Amount field also loses its symbol.
            Assert.isTrue(html.contains('<td>100.00</td>'), 'Row amount should have no currency symbol: ' + html);
        }
    }

    @IsTest
    static void unresolvableAggregateTagsAreStripped() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            WeaveEmailTemplateRenderer.RenderedEmailDTO rendered =
                WeaveEmailTemplateRenderer.renderEmail(templateId(), accountId(ACCT_NAME));
            String html = rendered.htmlBody;
            Assert.isFalse(html.contains('{{Agg.'), 'No Agg tag may leak into the output: ' + html);
            Assert.isTrue(html.contains('BAD=</td>'), 'An unknown function renders empty: ' + html);
            Assert.isTrue(html.contains('NOQ=</td>'), 'An unknown query renders empty: ' + html);
            Assert.isTrue(html.contains('NOF=</td>'), 'An unknown field renders empty: ' + html);
        }
    }

    @IsTest
    static void noChildRowsRendersZeroSumAndNoTags() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            WeaveEmailTemplateRenderer.RenderedEmailDTO rendered =
                WeaveEmailTemplateRenderer.renderEmail(templateId(), accountId(EMPTY_ACCT_NAME));
            String html = rendered.htmlBody;
            Assert.isFalse(html.contains('{{Agg.'), 'No Agg tag may leak when there are no rows: ' + html);
            Assert.isTrue(html.contains('SUM=') && html.contains('0.00'), 'SUM of no rows is zero: ' + html);
            Assert.isTrue(html.contains('CNT=0'), 'COUNT of no rows is zero: ' + html);
            Assert.isTrue(html.contains('AVG=</td>'), 'AVG of no rows renders empty: ' + html);
        }
    }

    @IsTest
    static void validatorAcceptsWellFormedAggregateTags() {
        MergeFieldValidator.ValidationResult ok = MergeFieldValidator.validateTemplate(
            '{{Agg.opps.SUM.Amount}} {{Agg.opps.AVG.Amount}} {{Agg.opps.MIN.CloseDate}} ' +
            '{{Agg.opps.MAX.Amount}} {{Agg.opps.COUNT}}', 'Account'
        );
        Assert.isTrue(ok.isValid, 'Well-formed Agg tags should validate: ' + ok.errors);
    }

    @IsTest
    static void validatorRejectsMalformedAggregateTags() {
        MergeFieldValidator.ValidationResult badFn =
            MergeFieldValidator.validateMergeField('{{Agg.opps.MEDIAN.Amount}}', 'Account');
        Assert.isFalse(badFn.isValid, 'An unsupported function should be an error.');
        Assert.areEqual('Agg', badFn.errors[0].sourceType);

        MergeFieldValidator.ValidationResult noField =
            MergeFieldValidator.validateMergeField('{{Agg.opps.SUM}}', 'Account');
        Assert.isFalse(noField.isValid, 'SUM without a field should be an error.');

        MergeFieldValidator.ValidationResult countWithField =
            MergeFieldValidator.validateMergeField('{{Agg.opps.COUNT.Amount}}', 'Account');
        Assert.isTrue(countWithField.isValid, 'COUNT with a field is allowed.');
    }
}
