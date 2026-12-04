@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs,PMD.ApexDoc')
@IsTest
private class WeaveGroupRelatedFieldTest {

    // The real-world shape: an Opportunity with several line items, grouped by a field that
    // lives on the line item's *related* product rather than on the line item itself. The
    // grouping field is a dotted path, so nothing about it is specific to this object pair —
    // any child query may group on any relationship field its SOQL selects.
    private static final String OPP_NAME = 'Grouped Line Items Opp';

    // Product2.ProductCode stands in for Product2.Family: an ordinary field on the related
    // record, shared by several line items. It is used instead of Family only because Family
    // is a picklist whose active values differ from org to org — the code path is identical.
    private static final String GROUP_PATH = 'Product2.ProductCode';

    private static final String TABLE_HTML =
        '<table><tbody>{{Section.lines}}' +
        '<tr data-weave-group="' + GROUP_PATH + '"><td colspan="3">G:{{' + GROUP_PATH + '}}</td></tr>' +
        '<tr><td>R:{{Product2.Name}}</td><td>{{Quantity}}</td><td>{{TotalPrice}}</td></tr>' +
        '<tr data-weave-group-total><td>ST</td><td></td>' +
        '<td>SUB={{GroupAgg.lines.SUM.TotalPrice}} N={{GroupAgg.lines.COUNT}}</td></tr>' +
        '</tbody><tfoot><tr><td>TOTAL={{Agg.lines.SUM.TotalPrice}}</td></tr></tfoot></table>';

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            // Three products share one code, two share another — the many-rows-per-group case.
            List<Product2> products = new List<Product2>{
                new Product2(Name = 'Widget A', ProductCode = 'HARDWARE', IsActive = true),
                new Product2(Name = 'Widget B', ProductCode = 'HARDWARE', IsActive = true),
                new Product2(Name = 'Widget C', ProductCode = 'HARDWARE', IsActive = true),
                new Product2(Name = 'Licence A', ProductCode = 'SOFTWARE', IsActive = true),
                new Product2(Name = 'Licence B', ProductCode = 'SOFTWARE', IsActive = true)
            };
            insert products;

            Id standardPricebookId = Test.getStandardPricebookId();
            List<PricebookEntry> entries = new List<PricebookEntry>();
            for (Product2 p : products) {
                entries.add(new PricebookEntry(
                    Pricebook2Id = standardPricebookId, Product2Id = p.Id,
                    UnitPrice = 100, IsActive = true
                ));
            }
            insert entries;

            Opportunity opp = new Opportunity(
                Name = OPP_NAME, StageName = 'Prospecting',
                CloseDate = Date.newInstance(2026, 6, 30), Pricebook2Id = standardPricebookId
            );
            insert opp;

            // Interleaved on purpose: the query returns HARDWARE, SOFTWARE, HARDWARE,
            // SOFTWARE, HARDWARE, so only real grouping can make the blocks contiguous.
            List<OpportunityLineItem> lines = new List<OpportunityLineItem>();
            List<Integer> quantities = new List<Integer>{ 1, 2, 3, 4, 5 };
            List<Integer> order = new List<Integer>{ 0, 3, 1, 4, 2 };
            for (Integer i = 0; i < order.size(); i++) {
                lines.add(new OpportunityLineItem(
                    OpportunityId = opp.Id,
                    PricebookEntryId = entries[order[i]].Id,
                    Quantity = quantities[i],
                    UnitPrice = 100
                ));
            }
            insert lines;

            Weave_Template_Config__c t = new Weave_Template_Config__c(
                Name = 'Line Item Group Template', Status__c = 'Active',
                Parent_Object_API_Name__c = 'Opportunity',
                Subject_Template__c = 'Lines for {{Parent.Name}}'
            );
            insert t;

            insert new Weave_Template_Query__c(
                Weave_Template_Config__c = t.Id, Query_API_Name__c = 'lines',
                SOQL_Query__c = 'SELECT Id, Quantity, UnitPrice, TotalPrice, ' +
                    'Product2.Name, Product2.ProductCode FROM OpportunityLineItem ORDER BY Id',
                Parent_Lookup_Field__c = 'OpportunityId'
            );

            insert new Weave_Template_Component__c(
                Weave_Template_Config__c = t.Id, Region__c = 'Body', Display_Order__c = 1,
                Component_Type__c = 'HTML Block', HTML_Output__c = TABLE_HTML
            );
        }
    }

    private static Integer occurrences(String html, String needle) {
        return (html.length() - html.replace(needle, '').length()) / needle.length();
    }

    private static String render() {
        Id templateId = [
            SELECT Id FROM Weave_Template_Config__c WHERE Name = 'Line Item Group Template' LIMIT 1
        ].Id;
        Id oppId = [SELECT Id FROM Opportunity WHERE Name = :OPP_NAME LIMIT 1].Id;
        return WeaveEmailTemplateRenderer.renderEmail(templateId, oppId).htmlBody;
    }

    @IsTest
    static void lineItemsGroupByAFieldOnTheRelatedProduct() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            String html = render();
            Test.stopTest();

            // Every line item still renders — grouping reorders, it never filters
            Assert.areEqual(5, occurrences(html, 'R:'), 'All five line items must render: ' + html);

            // One heading per distinct related-product code
            Assert.areEqual(1, occurrences(html, 'G:HARDWARE'), 'One HARDWARE heading: ' + html);
            Assert.areEqual(1, occurrences(html, 'G:SOFTWARE'), 'One SOFTWARE heading: ' + html);

            // HARDWARE appears first in the query, and its three rows sit together
            Assert.isTrue(
                html.indexOf('G:HARDWARE') < html.indexOf('R:Widget A')
                && html.indexOf('R:Widget A') < html.indexOf('R:Widget B')
                && html.indexOf('R:Widget B') < html.indexOf('R:Widget C')
                && html.indexOf('R:Widget C') < html.indexOf('G:SOFTWARE')
                && html.indexOf('G:SOFTWARE') < html.indexOf('R:Licence A')
                && html.indexOf('R:Licence A') < html.indexOf('R:Licence B'),
                'Interleaved rows must be regrouped contiguously under their heading: ' + html
            );

            Assert.isFalse(html.contains('data-weave-group'), 'Markers must be stripped: ' + html);
        }
    }

    @IsTest
    static void subtotalsFollowTheRelatedFieldGrouping() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = render();

            // Quantities by insert order 1..5 at $100: Widget A=100, Licence A=200,
            // Widget B=300, Licence B=400, Widget C=500.
            // HARDWARE = 100+300+500 = 900 over 3 rows; SOFTWARE = 200+400 = 600 over 2.
            // Currency symbol depends on the org's own default currency, not a fixed one.
            Assert.isTrue(html.contains('SUB=') && html.contains('900.00 N=3'),
                'The HARDWARE block subtotals its own three rows: ' + html);
            Assert.isTrue(html.contains('SUB=') && html.contains('600.00 N=2'),
                'The SOFTWARE block subtotals its own two rows: ' + html);
            Assert.areEqual(2, occurrences(html, 'ST'), 'One subtotal row per group: ' + html);
            Assert.isTrue(html.contains('TOTAL=') && html.contains('1,500.00'),
                'The footer total still spans every group: ' + html);
            Assert.isFalse(html.contains('{{GroupAgg.'), 'No GroupAgg tag may leak: ' + html);
        }
    }
}
