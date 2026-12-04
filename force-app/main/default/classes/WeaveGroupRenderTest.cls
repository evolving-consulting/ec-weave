@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs,PMD.ApexDoc')
@IsTest
private class WeaveGroupRenderTest {

    private static final String ACCT_NAME = 'Group Render Acct';

    // Shown: the <tr data-weave-group="Type"> is the heading repeated once per distinct
    // Type; the <tr> after it is the data row. The <tfoot> total still spans every group.
    private static final String SHOW_HTML =
        '<table><tbody>{{Section.opps}}' +
        '<tr data-weave-group="Type"><td colspan="2">G:{{Type}}</td></tr>' +
        '<tr><td>R:{{Name}}</td><td>{{Amount}}</td></tr>' +
        '</tbody><tfoot><tr><td>SUM={{Agg.opps.SUM.Amount}}</td></tr></tfoot></table>';

    // Hidden: the marker rides on the only <tr>, so rows group but no heading prints.
    private static final String HIDE_HTML =
        '<table><tbody>{{Section.opps}}' +
        '<tr data-weave-group="Type"><td>R:{{Name}}</td></tr>' +
        '</tbody></table>';

    // Subtotals: a third <tr data-weave-group-total> totals each group's own rows, while
    // the <tfoot> {{Agg.*}} still totals every row in the section.
    private static final String SUBTOTAL_HTML =
        '<table><tbody>{{Section.opps}}' +
        '<tr data-weave-group="Type"><td colspan="2">G:{{Type}}</td></tr>' +
        '<tr><td>R:{{Name}}</td><td>{{Amount}}</td></tr>' +
        '<tr data-weave-group-total><td>ST:{{Type}}</td>' +
        '<td>SUB={{GroupAgg.opps.SUM.Amount}} N={{GroupAgg.opps.COUNT}}</td></tr>' +
        '</tbody><tfoot><tr><td>SUM={{Agg.opps.SUM.Amount}}</td></tr></tfoot></table>';

    // A subtotal row with no grouping has nothing to total — it must be dropped whole.
    private static final String SUBTOTAL_NO_GROUP_HTML =
        '<table><tbody>{{Section.opps}}' +
        '<tr><td>R:{{Name}}</td></tr>' +
        '<tr data-weave-group-total><td>SUB={{GroupAgg.opps.SUM.Amount}}</td></tr>' +
        '</tbody></table>';

    // Unusable group field — must fall back to an ungrouped render, attribute stripped.
    private static final String BAD_HTML =
        '<table><tbody>{{Section.opps}}' +
        '<tr data-weave-group="Not_A_Real_Field__c"><td colspan="2">G:{{Type}}</td></tr>' +
        '<tr><td>R:{{Name}}</td></tr>' +
        '</tbody></table>';

    @TestSetup
    static void makeData() {
        User u = WeaveTestHelper.insertTestUser();
        System.runAs(u) {
            Account a = new Account(Name = ACCT_NAME);
            insert a;

            // SOQL order is by Name: A(New), B(Existing), C(New), D(null) — so a correct
            // grouping must reorder C next to A and push the null-Type row to the end.
            insert new List<Opportunity>{
                new Opportunity(Name = 'Opp A', AccountId = a.Id, StageName = 'Prospecting',
                    CloseDate = Date.newInstance(2026, 1, 15), Amount = 100, Type = 'New Customer'),
                new Opportunity(Name = 'Opp B', AccountId = a.Id, StageName = 'Prospecting',
                    CloseDate = Date.newInstance(2026, 2, 15), Amount = 200, Type = 'Existing Customer'),
                new Opportunity(Name = 'Opp C', AccountId = a.Id, StageName = 'Prospecting',
                    CloseDate = Date.newInstance(2026, 3, 15), Amount = 300, Type = 'New Customer'),
                new Opportunity(Name = 'Opp D', AccountId = a.Id, StageName = 'Prospecting',
                    CloseDate = Date.newInstance(2026, 4, 15), Amount = 400, Type = null)
            };

            // Query_API_Name__c is unique org-wide, so each template needs its own key.
            insertTemplate('Group Show Template', SHOW_HTML, 'grpShow');
            insertTemplate('Group Hide Template', HIDE_HTML, 'grpHide');
            insertTemplate('Group Bad Template', BAD_HTML, 'grpBad');
            insertTemplate('Group Subtotal Template', SUBTOTAL_HTML, 'grpSub');
            insertTemplate('Group Subtotal No Group Template', SUBTOTAL_NO_GROUP_HTML, 'grpSubNo');
        }
    }

    private static void insertTemplate(String name, String html, String queryKey) {
        Weave_Template_Config__c t = new Weave_Template_Config__c(
            Name = name, Status__c = 'Active',
            Parent_Object_API_Name__c = 'Account', Subject_Template__c = 'Lines for {{Parent.Name}}'
        );
        insert t;

        insert new Weave_Template_Query__c(
            Weave_Template_Config__c = t.Id, Query_API_Name__c = queryKey,
            SOQL_Query__c = 'SELECT Id, Name, Amount, Type FROM Opportunity ORDER BY Name',
            Parent_Lookup_Field__c = 'AccountId'
        );

        insert new Weave_Template_Component__c(
            Weave_Template_Config__c = t.Id, Region__c = 'Body', Display_Order__c = 1,
            Component_Type__c = 'HTML Block', HTML_Output__c = html.replace('opps', queryKey)
        );
    }

    private static Id templateId(String name) {
        return [SELECT Id FROM Weave_Template_Config__c WHERE Name = :name LIMIT 1].Id;
    }

    private static Id accountId() {
        return [SELECT Id FROM Account WHERE Name = :ACCT_NAME LIMIT 1].Id;
    }

    private static String render(String templateName) {
        return WeaveEmailTemplateRenderer.renderEmail(templateId(templateName), accountId()).htmlBody;
    }

    private static Integer occurrences(String html, String needle) {
        return (html.length() - html.replace(needle, '').length()) / needle.length();
    }

    @IsTest
    static void groupedRowsAreContiguousUnderOneHeadingEach() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            String html = render('Group Show Template');
            Test.stopTest();

            Assert.areEqual(1, occurrences(html, 'G:New Customer'),
                'Each distinct group value gets exactly one heading: ' + html);
            Assert.areEqual(1, occurrences(html, 'G:Existing Customer'),
                'Each distinct group value gets exactly one heading: ' + html);

            // New Customer appears first (Opp A is first in SOQL order) and holds A then C
            Assert.isTrue(
                html.indexOf('G:New Customer') < html.indexOf('R:Opp A')
                && html.indexOf('R:Opp A') < html.indexOf('R:Opp C')
                && html.indexOf('R:Opp C') < html.indexOf('G:Existing Customer')
                && html.indexOf('G:Existing Customer') < html.indexOf('R:Opp B'),
                'Rows must be contiguous under their own heading, in first-appearance order: ' + html
            );
        }
    }

    @IsTest
    static void rowsWithNoGroupValueRenderLast() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = render('Group Show Template');
            Assert.isTrue(html.indexOf('R:Opp B') < html.indexOf('R:Opp D'),
                'The null-group block renders after every valued group: ' + html);
        }
    }

    @IsTest
    static void markerAttributeNeverReachesTheOutput() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Assert.isFalse(render('Group Show Template').contains('data-weave-group'),
                'The grouping marker must be stripped from the shown-heading render.');
            Assert.isFalse(render('Group Hide Template').contains('data-weave-group'),
                'The grouping marker must be stripped from the hidden-heading render.');
            Assert.isFalse(render('Group Bad Template').contains('data-weave-group'),
                'The grouping marker must be stripped even when the field is unusable.');
        }
    }

    @IsTest
    static void grandTotalStillSpansEveryGroup() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = render('Group Show Template');
            // Currency symbol depends on the org's own default currency, not a fixed one.
            Assert.isTrue(html.contains('SUM=') && html.contains('1,000.00'),
                'The footer total covers all rows across all groups: ' + html);
            Assert.isFalse(html.contains('{{Agg.'), 'No Agg tag may leak: ' + html);
        }
    }

    @IsTest
    static void hiddenGroupNameStillOrdersRowsByGroup() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = render('Group Hide Template');
            Assert.isFalse(html.contains('G:'), 'No heading row may render when the name is hidden: ' + html);
            Assert.isTrue(
                html.indexOf('R:Opp A') < html.indexOf('R:Opp C')
                && html.indexOf('R:Opp C') < html.indexOf('R:Opp B')
                && html.indexOf('R:Opp B') < html.indexOf('R:Opp D'),
                'Rows are still grouped together without a heading: ' + html
            );
            Assert.areEqual(4, occurrences(html, 'R:Opp'), 'Every row still renders once: ' + html);
        }
    }

    @IsTest
    static void subtotalRowTotalsOnlyItsOwnGroup() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            String html = render('Group Subtotal Template');
            Test.stopTest();

            // New Customer = Opp A (100) + Opp C (300); Existing = Opp B (200); null = Opp D (400)
            // Currency symbol depends on the org's own default currency, not a fixed one.
            Assert.isTrue(html.contains('SUB=') && html.contains('400.00 N=2'),
                'The New Customer block subtotals its own two rows: ' + html);
            Assert.isTrue(html.contains('SUB=') && html.contains('200.00 N=1'),
                'The Existing Customer block subtotals its single row: ' + html);
            Assert.isTrue(html.contains('SUB=') && html.contains('400.00 N=1'),
                'The null-Type block subtotals its single row: ' + html);
            // One subtotal row per group, and the grand total still spans all four rows
            Assert.areEqual(3, occurrences(html, 'ST:'), 'One subtotal row per group: ' + html);
            Assert.isTrue(html.contains('SUM=') && html.contains('1,000.00'),
                'The footer total still covers every group: ' + html);
            Assert.isFalse(html.contains('{{GroupAgg.'), 'No GroupAgg tag may leak: ' + html);
            Assert.isFalse(html.contains('data-weave-group-total'),
                'The subtotal marker must be stripped: ' + html);
        }
    }

    @IsTest
    static void subtotalRowIsDroppedWhenNothingIsGrouped() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = render('Group Subtotal No Group Template');
            Assert.isFalse(html.contains('SUB='),
                'A subtotal row outside a group has nothing to total: ' + html);
            Assert.isFalse(html.contains('{{GroupAgg.'), 'No GroupAgg tag may leak: ' + html);
            Assert.areEqual(4, occurrences(html, 'R:Opp'), 'Every data row still renders: ' + html);
        }
    }

    @IsTest
    static void validatorAcceptsGroupAggTags() {
        MergeFieldValidator.ValidationResult ok = MergeFieldValidator.validateTemplate(
            '{{GroupAgg.opps.SUM.Amount}} {{GroupAgg.opps.COUNT}}', 'Account'
        );
        Assert.isTrue(ok.isValid, 'Well-formed GroupAgg tags should validate: ' + ok.errors);

        MergeFieldValidator.ValidationResult badFn =
            MergeFieldValidator.validateMergeField('{{GroupAgg.opps.MEDIAN.Amount}}', 'Account');
        Assert.isFalse(badFn.isValid, 'An unsupported function should be an error.');
        Assert.areEqual('GroupAgg', badFn.errors[0].sourceType);
    }

    @IsTest
    static void unusableGroupFieldFallsBackToUngroupedRender() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = render('Group Bad Template');
            Assert.isFalse(html.contains('G:'), 'No heading renders when the group field is unusable: ' + html);
            Assert.isTrue(
                html.indexOf('R:Opp A') < html.indexOf('R:Opp B')
                && html.indexOf('R:Opp B') < html.indexOf('R:Opp C')
                && html.indexOf('R:Opp C') < html.indexOf('R:Opp D'),
                'Rows fall back to the query order: ' + html
            );
        }
    }
}
