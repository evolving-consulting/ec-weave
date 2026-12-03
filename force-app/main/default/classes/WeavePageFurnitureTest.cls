@SuppressWarnings('PMD.ApexDoc,PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeavePageFurnitureTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    // ── extract: lifting the blocks out of the flow ──────────────────────────

    @IsTest
    static void extract_pullsHeaderAndFooterOutOfBody() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = '{{#PageHeader}}<div>LETTERHEAD</div>{{/PageHeader}}'
                + '<p>Body text</p>'
                + '{{#PageFooter}}<div>CREDIT | ACME</div>{{/PageFooter}}';

            WeavePageFurniture.Parts parts = WeavePageFurniture.extract(html);

            Assert.areEqual('<div>LETTERHEAD</div>', parts.header, 'Header block content');
            Assert.areEqual('<div>CREDIT | ACME</div>', parts.footer, 'Footer block content');
            Assert.areEqual('<p>Body text</p>', parts.body, 'Body keeps only what was outside the blocks');
            Assert.isTrue(parts.hasHeader() && parts.hasFooter(), 'Both furniture pieces present');
        }
    }

    @IsTest
    static void extract_withoutBlocksLeavesHtmlUntouched() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = '<p>Just a document.</p>';
            WeavePageFurniture.Parts parts = WeavePageFurniture.extract(html);

            Assert.areEqual(html, parts.body, 'Body is unchanged');
            Assert.isFalse(parts.hasHeader(), 'No header');
            Assert.isFalse(parts.hasFooter(), 'No footer');
        }
    }

    @IsTest
    static void extract_concatenatesMultipleBlocksInOrder() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = '{{#PageHeader}}A{{/PageHeader}}mid{{#PageHeader}}B{{/PageHeader}}end';

            WeavePageFurniture.Parts parts = WeavePageFurniture.extract(html);

            Assert.areEqual('AB', parts.header, 'Both header blocks, in document order');
            Assert.areEqual('midend', parts.body, 'Body is what is left');
        }
    }

    @IsTest
    static void extract_toleratesWhitespaceAndCaseInTags() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = '{{# pageheader }}H{{/ PAGEHEADER }}body{{#PageFooter }}F{{/ pagefooter}}';

            WeavePageFurniture.Parts parts = WeavePageFurniture.extract(html);

            Assert.areEqual('H', parts.header, 'Header matched despite spacing and case');
            Assert.areEqual('F', parts.footer, 'Footer matched despite spacing and case');
            Assert.areEqual('body', parts.body, 'Body is what is left');
        }
    }

    @IsTest
    static void extract_spansMultipleLinesAndNestedMarkup() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = '{{#PageHeader}}\n<table>\n<tr><td>Logo</td></tr>\n</table>\n{{/PageHeader}}<p>x</p>';

            WeavePageFurniture.Parts parts = WeavePageFurniture.extract(html);

            Assert.isTrue(parts.header.contains('<table>'), 'Multi-line markup survives: ' + parts.header);
            Assert.areEqual('<p>x</p>', parts.body, 'Body is what is left');
        }
    }

    @IsTest
    static void extract_handlesNullAndBlank() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Assert.isFalse(WeavePageFurniture.extract(null).hasHeader(), 'Null is safe');
            Assert.areEqual('', WeavePageFurniture.extract('').body, 'Blank is safe');
        }
    }

    // ── assemble: header first, footer last ──────────────────────────────────

    @IsTest
    static void assemble_wrapsFurnitureInPinnedDivs() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            WeavePageFurniture.Parts parts = new WeavePageFurniture.Parts('<p>Body</p>', 'H', 'F');

            String html = WeavePageFurniture.assemble(parts);

            Assert.areEqual(
                '<div class="weave-pdf-header">H</div><p>Body</p><div class="weave-pdf-footer">F</div>',
                html,
                'Header first, body, footer last — the order email needs'
            );
        }
    }

    @IsTest
    static void assemble_omitsEmptyFurniture() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePageFurniture.assemble(new WeavePageFurniture.Parts('<p>Body</p>', '', ''));

            Assert.areEqual('<p>Body</p>', html, 'No blocks means no wrapper divs at all');
            Assert.areEqual('', WeavePageFurniture.assemble(null), 'Null parts is safe');
        }
    }

    // ── detection helpers used by the PDF stylesheet ─────────────────────────

    @IsTest
    static void pinnedDetection_matchesTheWrapperDivs() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePageFurniture.assemble(new WeavePageFurniture.Parts('b', 'H', ''));

            Assert.isTrue(WeavePageFurniture.hasPinnedHeader(html), 'Header div detected');
            Assert.isFalse(WeavePageFurniture.hasPinnedFooter(html), 'No footer div to detect');
            Assert.isFalse(WeavePageFurniture.hasPinnedHeader(null), 'Null is safe');
        }
    }

    @IsTest
    static void stripTags_removesMarkersButKeepsContent() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePageFurniture.stripTags('{{#PageHeader}}H{{/PageHeader}}body');

            Assert.areEqual('Hbody', html, 'Markers gone, content kept');
            Assert.areEqual('plain', WeavePageFurniture.stripTags('plain'), 'Untagged html untouched');
        }
    }
}
