/**
 * The PDF side of page furniture: that a pinned header/footer actually gets taken out of the
 * flow, parked in the page margin, and given room so body text does not run underneath it.
 */
@SuppressWarnings('PMD.ApexDoc,PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeavePdfFurnitureTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    private static String bodyWithFurniture() {
        return WeavePageFurniture.assemble(
            new WeavePageFurniture.Parts('<p>Body</p>', '<div>Letterhead</div>', '<div>CREDIT | ACME</div>')
        );
    }

    // ── furnitureCss: fixed boxes that live in the margin ────────────────────

    @IsTest
    static void furnitureCss_pinsBothToTheMargin() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String css = WeavePdfService.furnitureCss(true, true, 1.25, 0.8);

            Assert.isTrue(css.contains('.weave-pdf-header{position:fixed;'), 'Header is fixed: ' + css);
            Assert.isTrue(css.contains('top:-1.25in'), 'Header sits in the top margin, not the content box');
            Assert.isTrue(css.contains('.weave-pdf-footer{position:fixed;'), 'Footer is fixed');
            Assert.isTrue(css.contains('bottom:-0.8in'), 'Footer sits in the bottom margin');
        }
    }

    @IsTest
    static void furnitureCss_emitsNothingWithoutFurniture() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Assert.areEqual('', WeavePdfService.furnitureCss(false, false, 1.0, 0.75),
                'A document with no furniture gets no furniture CSS');
        }
    }

    // ── furniturePageMargins: room reserved on the page ──────────────────────

    @IsTest
    static void furniturePageMargins_reserveOnlyTheEdgesInUse() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String margins = WeavePdfService.furniturePageMargins(true, false, 1.0, 0.75, false);

            Assert.isTrue(margins.contains('margin-top:1.0in'), 'Top reserved: ' + margins);
            Assert.isFalse(margins.contains('margin-bottom'), 'Bottom untouched when there is no footer');
            Assert.areEqual('', WeavePdfService.furniturePageMargins(false, false, 1.0, 0.75, false),
                'No furniture means no margin override at all');
        }
    }

    @IsTest
    static void furniturePageMargins_footerClearsThePageNumberBox() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String plain = WeavePdfService.furniturePageMargins(false, true, 1.0, 0.75, false);
            String numbered = WeavePdfService.furniturePageMargins(false, true, 1.0, 0.75, true);

            Assert.isTrue(plain.contains('margin-bottom:0.75in'), 'Footer height alone: ' + plain);
            Assert.isTrue(numbered.contains('margin-bottom:1.15in'),
                'Page numbers need their own strip below the footer: ' + numbered);
        }
    }

    // ── wrapForPdf: the whole document stylesheet ────────────────────────────

    @IsTest
    static void wrapForPdf_documentWithFurnitureGetsPageRuleAndFixedBoxes() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePdfService.wrapForPdf(bodyWithFurniture(), 'Refund', false, '', '', 1.0, 0.75);

            Assert.isTrue(html.contains('@page{'), 'Furniture forces an @page rule even at Letter portrait');
            Assert.isTrue(html.contains('margin-top:1.0in'), 'Top margin reserved for the header');
            Assert.isTrue(html.contains('margin-bottom:0.75in'), 'Bottom margin reserved for the footer');
            Assert.isTrue(html.contains('.weave-pdf-header{position:fixed;'),
                'The document path now pins the header, like the canvas path always did');
            Assert.isTrue(html.contains('.weave-pdf-footer{position:fixed;'), 'And the footer');
        }
    }

    @IsTest
    static void wrapForPdf_dropsBodyPaddingOnEdgesTheMarginCovers() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePdfService.wrapForPdf(bodyWithFurniture(), 'Refund', false, '', '', 1.0, 0.75);

            Assert.isTrue(html.contains('padding:0 16pt 0 16pt;'),
                'Vertical padding gives way to the page margin; horizontal inset is unchanged: ' + html);
        }
    }

    @IsTest
    static void wrapForPdf_documentWithoutFurnitureIsUnchanged() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePdfService.wrapForPdf('<p>Plain</p>', 'Plain', false, '', '', 1.0, 0.75);

            Assert.isFalse(html.contains('@page{'), 'No size, no numbers, no furniture — no @page rule');
            Assert.isTrue(html.contains('padding:16pt 16pt 16pt 16pt;'), 'Original padding kept: ' + html);
            Assert.isFalse(html.contains('weave-pdf-header{'), 'No furniture CSS emitted');
        }
    }

    @IsTest
    static void wrapForPdf_honoursBrandHeightOverrides() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePdfService.wrapForPdf(bodyWithFurniture(), 'Tall', false, '', '', 2.0, 1.5);

            Assert.isTrue(html.contains('margin-top:2.0in'), 'Taller header reserves more room');
            Assert.isTrue(html.contains('top:-2.0in'), 'And the box moves with it');
            Assert.isTrue(html.contains('margin-bottom:1.5in'), 'Same for the footer');
        }
    }

    @IsTest
    static void wrapForPdf_canvasKeepsZeroMarginsButReservesForFurniture() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String withFurniture = WeavePdfService.wrapForPdf(bodyWithFurniture(), 'Canvas', true, '', '', 1.0, 0.75);
            String plain = WeavePdfService.wrapForPdf('<p>Canvas</p>', 'Canvas', true, '', '', 1.0, 0.75);

            Assert.isTrue(withFurniture.contains('margin:0;margin-top:1.0in'),
                'Canvas pages stay edge-to-edge but still make room for furniture: ' + withFurniture);
            Assert.isTrue(plain.contains('@page{margin:0;'), 'A bare canvas page is unchanged: ' + plain);
        }
    }

    @IsTest
    static void resolveFurnitureHeights_fallsBackToDefaults() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Decimal[] heights = WeavePdfService.resolveFurnitureHeights(null);

            Assert.areEqual(WeavePageFurniture.DEFAULT_HEADER_HEIGHT_IN, heights[0], 'Default header height');
            Assert.areEqual(WeavePageFurniture.DEFAULT_FOOTER_HEIGHT_IN, heights[1], 'Default footer height');
        }
    }
}
