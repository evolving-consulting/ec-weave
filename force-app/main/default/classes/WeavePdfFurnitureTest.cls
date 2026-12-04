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

    // ── furnitureCss: running elements drawn into the page margins ───────────

    @IsTest
    static void furnitureCss_pinsBothToTheMargin() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String css = WeavePdfService.furnitureCss(true, true, 1.25, 0.8);

            // position:fixed is deliberately absent: `bottom` is dropped from the output by
            // Salesforce's renderer and a negative `top` makes Blob.toPdf fail outright.
            Assert.isTrue(css.contains('.weave-pdf-header{position:running('), 'Header runs: ' + css);
            Assert.isTrue(css.contains('.weave-pdf-footer{position:running('), 'Footer runs: ' + css);
            Assert.isFalse(css.contains('position:fixed'), 'fixed positioning does not work in this renderer');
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
            // The number box sits in the same bottom margin band as the running footer, one
            // corner over, so it no longer needs a strip of its own underneath.
            Assert.areEqual(plain, numbered, 'Page numbers share the footer band');
        }
    }

    // ── wrapForPdf: the whole document stylesheet ────────────────────────────

    @IsTest
    static void wrapForPdf_documentWithFurnitureGetsPageRuleAndMarginBoxes() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePdfService.wrapForPdf(bodyWithFurniture(), 'Refund', false, '', '', 1.0, 0.75);

            Assert.isTrue(html.contains('@page{'), 'Furniture forces an @page rule even at Letter portrait');
            Assert.isTrue(html.contains('margin-top:1.0in'), 'Top margin reserved for the header');
            Assert.isTrue(html.contains('margin-bottom:0.75in'), 'Bottom margin reserved for the footer');
            Assert.isTrue(html.contains('@top-center{content:element('),
                'The header is drawn into the top margin box on every page: ' + html);
            Assert.isTrue(html.contains('@bottom-center{content:element('), 'And the footer');
            Assert.isTrue(html.contains('position:running('), 'Both leave the flow as running elements');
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
            Assert.isTrue(html.contains('margin-bottom:1.5in'), 'And the footer reservation with it');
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

    // ── page counters: {{Page.Number}} wherever it was written ───────────────

    @IsTest
    static void wrapForPdf_documentEmitsCounterRules() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePdfService.wrapForPdf(bodyWithFurniture(), 'Refund', false, '', '', 1.0, 0.75);

            Assert.isTrue(
                html.contains('.' + WeaveGlobalMergeTags.PAGE_NUMBER_CLASS + '::after{content:counter(page);}'),
                'Page number span is filled from counter(page). Got: ' + html
            );
            Assert.isTrue(
                html.contains('.' + WeaveGlobalMergeTags.PAGE_COUNT_CLASS + '::after{content:counter(pages);}'),
                'Page count span is filled from counter(pages).'
            );
        }
    }

    @IsTest
    static void wrapForPdf_canvasEmitsCounterRules() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePdfService.wrapForPdf(bodyWithFurniture(), 'Deck', true, '', '', 1.0, 0.75);

            Assert.isTrue(
                html.contains('.' + WeaveGlobalMergeTags.PAGE_NUMBER_CLASS + '::after{content:counter(page);}'),
                'Canvas documents number their pages the same way.'
            );
        }
    }

    @IsTest
    static void pageNumberTagBecomesACounterSpanInsideFurniture() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String authored = '{{#PageFooter}}<span class="badge">{{Page.Number}}</span>{{/PageFooter}}';
            String resolved = WeaveGlobalMergeTags.resolve(authored);
            String assembled = WeavePageFurniture.assemble(WeavePageFurniture.extract(resolved));

            Assert.isTrue(
                assembled.contains('<span class="badge">' + WeaveGlobalMergeTags.PAGE_NUMBER_HTML + '</span>'),
                'The counter span keeps whatever styling the author wrapped around it. Got: ' + assembled
            );
            Assert.isTrue(WeavePageFurniture.hasPinnedFooter(assembled), 'and it rides in the pinned footer');
            Assert.isFalse(assembled.contains('{{'), 'no literal tag survives');
        }
    }

    @IsTest
    static void hoistFooterForPdf_movesTheFooterAheadOfTheContent() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String assembled = bodyWithFurniture();
            String hoisted = WeavePageFurniture.hoistFooterForPdf(assembled);

            Assert.isTrue(
                hoisted.startsWith('<div class="' + WeavePageFurniture.FOOTER_CLASS + '">'),
                'A running footer has to be declared before the pages it prints on: ' + hoisted
            );
            Assert.isTrue(hoisted.contains('<p>Body</p>'), 'and the body survives the move');
            Assert.isTrue(hoisted.contains('Letterhead'), 'as does the header');
            Assert.areEqual(assembled.length(), hoisted.length(), 'nothing is added or lost');
        }
    }

    @IsTest
    static void hoistFooterForPdf_leavesFooterlessMarkupAlone() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String plain = '<p>Just a document</p>';
            Assert.areEqual(plain, WeavePageFurniture.hoistFooterForPdf(plain), 'nothing to hoist');
        }
    }

    @IsTest
    static void wrapForPdf_hoistsTheFooterIntoTheDocument() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePdfService.wrapForPdf(bodyWithFurniture(), 'Refund', false, '', '', 1.0, 0.75);

            Assert.isTrue(
                html.contains('<body><div class="' + WeavePageFurniture.FOOTER_CLASS + '">'),
                'The PDF body opens with the running footer: ' + html
            );
        }
    }

    // ── Flush-to-edge (Phase 4 consistency audit: §1) ─────────────────────────

    @IsTest
    static void furnitureCss_defaultsToFlushMarginReset() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String css = WeavePdfService.furnitureCss(true, true, 1.0, 0.75, true, true);

            Assert.isTrue(css.contains('.' + WeavePageFurniture.HEADER_CLASS + '{position:running(')
                && css.contains('margin:0;padding:0;'), 'Flush header gets the margin/padding reset: ' + css);
        }
    }

    @IsTest
    static void furnitureCss_flushFalseOmitsTheMarginReset() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String css = WeavePdfService.furnitureCss(true, true, 1.0, 0.75, false, false);

            Assert.isFalse(css.contains('margin:0;padding:0;'),
                'A brand that opts out of flush-to-edge keeps its own authored spacing: ' + css);
            Assert.isTrue(css.contains('position:running('), 'Still pinned to the margin, just not reset: ' + css);
        }
    }

    @IsTest
    static void wrapForPdf_flushDefaultMatchesLegacySevenArgOverload() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            // The 7-arg overload (used by existing tests and callers) must behave exactly like
            // the 11-arg one with flush defaulted true and no side margins — no silent drift
            // between the two signatures.
            String legacy = WeavePdfService.wrapForPdf(bodyWithFurniture(), 'Refund', false, '', '', 1.0, 0.75);
            String explicit = WeavePdfService.wrapForPdf(bodyWithFurniture(), 'Refund', false, '', '', 1.0, 0.75, true, true, null, null);

            Assert.areEqual(legacy, explicit, 'Legacy and explicit-default forms produce identical output.');
        }
    }

    // ── Left/right page margins (Phase 4 consistency audit: §1) ───────────────

    @IsTest
    static void wrapForPdf_sideMarginsAppearInThePageRule() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePdfService.wrapForPdf('<p>Plain</p>', 'Plain', false, '', '', null, null, true, true, 1.25, 1.5);

            Assert.isTrue(html.contains('@page{'), 'Side margins alone force an @page rule even with no furniture: ' + html);
            Assert.isTrue(html.contains('margin-left:1.25in'), 'Left margin applied: ' + html);
            Assert.isTrue(html.contains('margin-right:1.5in'), 'Right margin applied: ' + html);
        }
    }

    @IsTest
    static void wrapForPdf_nullSideMarginsLeaveTheRendererDefaultAlone() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePdfService.wrapForPdf('<p>Plain</p>', 'Plain', false, '', '', null, null, true, true, null, null);

            Assert.isFalse(html.contains('margin-left'), 'No left-margin override requested: ' + html);
            Assert.isFalse(html.contains('margin-right'), 'No right-margin override requested: ' + html);
        }
    }

    @IsTest
    static void wrapForPdf_sideMarginsCombineWithFurnitureMargins() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePdfService.wrapForPdf(bodyWithFurniture(), 'Refund', false, '', '', 1.0, 0.75, true, true, 1.25, 1.5);

            Assert.isTrue(html.contains('margin-top:1.0in'), 'Header reservation still present: ' + html);
            Assert.isTrue(html.contains('margin-bottom:0.75in'), 'Footer reservation still present: ' + html);
            Assert.isTrue(html.contains('margin-left:1.25in'), 'Left margin combines with furniture margins: ' + html);
            Assert.isTrue(html.contains('margin-right:1.5in'), 'Right margin combines with furniture margins: ' + html);
        }
    }
}
