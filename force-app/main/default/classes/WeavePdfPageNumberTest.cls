@SuppressWarnings('PMD.ApexDoc,PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeavePdfPageNumberTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    // ── buildPageNumberBox: format string → CSS margin box ───────────────────

    @IsTest
    static void buildPageNumberBox_emitsBothCounters() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            String box = WeavePdfService.buildPageNumberBox('Page {{Page.Number}} of {{Page.Count}}', 'Center');
            Test.stopTest();

            Assert.isTrue(box.startsWith('@bottom-center{'), 'Center maps to @bottom-center: ' + box);
            Assert.isTrue(box.contains('counter(page)'), 'Page.Number becomes counter(page)');
            Assert.isTrue(box.contains('counter(pages)'), 'Page.Count becomes counter(pages)');
            Assert.isTrue(box.contains('"Page "'), 'Leading literal is a quoted CSS string: ' + box);
            Assert.isTrue(box.contains('" of "'), 'Middle literal is a quoted CSS string: ' + box);
        }
    }

    @IsTest
    static void buildPageNumberBox_mapsPositions() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Assert.isTrue(
                WeavePdfService.buildPageNumberBox('{{Page.Number}}', 'Left').startsWith('@bottom-left{'),
                'Left position'
            );
            Assert.isTrue(
                WeavePdfService.buildPageNumberBox('{{Page.Number}}', 'Right').startsWith('@bottom-right{'),
                'Right position'
            );
            Assert.isTrue(
                WeavePdfService.buildPageNumberBox('{{Page.Number}}', null).startsWith('@bottom-center{'),
                'Null position falls back to centre'
            );
        }
    }

    @IsTest
    static void buildPageNumberBox_blankFormatUsesDefault() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String box = WeavePdfService.buildPageNumberBox('', 'Center');
            Assert.isTrue(box.contains('counter(page)'), 'Default format still numbers pages: ' + box);
            Assert.isTrue(box.contains('counter(pages)'), 'Default format includes the total: ' + box);
        }
    }

    @IsTest
    static void buildPageNumberBox_escapesQuotesInLiteralText() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String box = WeavePdfService.buildPageNumberBox('He said "hi" {{Page.Number}}', 'Center');
            Assert.isTrue(box.contains('\\"hi\\"'), 'Double quotes are escaped for the CSS string: ' + box);
        }
    }

    @IsTest
    static void buildPageNumberBox_handlesFormatWithNoTags() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String box = WeavePdfService.buildPageNumberBox('Confidential', 'Center');
            Assert.isTrue(box.contains('"Confidential"'), 'Plain text still renders as a footer: ' + box);
            Assert.isFalse(box.contains('counter('), 'No counters when the format has no page tags');
        }
    }

    @IsTest
    static void buildPageNumberBox_toleratesPaddedTags() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String box = WeavePdfService.buildPageNumberBox('{{ Page.Number }}', 'Center');
            Assert.isTrue(box.contains('counter(page)'), 'Whitespace inside braces still resolves: ' + box);
        }
    }

    // ── wrapForPdf: @page must be emitted even at the default page size ──────

    @IsTest
    static void wrapForPdf_emitsPageRuleForLetterWhenNumbering() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String box = WeavePdfService.buildPageNumberBox('Page {{Page.Number}}', 'Center');

            Test.startTest();
            // Blank size = Letter portrait, the renderer default and the common case.
            String html = WeavePdfService.wrapForPdf('<p>body</p>', 'Doc', false, '', box);
            Test.stopTest();

            Assert.isTrue(html.contains('@page{'), 'A page rule must be emitted for Letter: ' + html);
            Assert.isTrue(html.contains('@bottom-center{'), 'The margin box must reach the stylesheet');
            Assert.isTrue(html.contains('counter(page)'), 'The counter must reach the stylesheet');
        }
    }

    @IsTest
    static void wrapForPdf_omitsPageRuleWhenNothingNeedsIt() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePdfService.wrapForPdf('<p>body</p>', 'Doc', false, '', '');
            Assert.isFalse(html.contains('@page{'), 'No size and no numbering means no page rule');
        }
    }

    @IsTest
    static void wrapForPdf_combinesSizeAndNumberBox() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String box = WeavePdfService.buildPageNumberBox('{{Page.Number}}', 'Right');
            String html = WeavePdfService.wrapForPdf('<p>body</p>', 'Doc', false, 'size:8.5in 14.0in;', box);
            Assert.isTrue(html.contains('size:8.5in 14.0in;'), 'Legal size preserved');
            Assert.isTrue(html.contains('@bottom-right{'), 'Number box preserved alongside the size');
        }
    }

    @IsTest
    static void wrapForPdf_canvasGetsBottomMarginForTheNumberBox() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String box = WeavePdfService.buildPageNumberBox('{{Page.Number}}', 'Center');

            String withBox = WeavePdfService.wrapForPdf('<p>c</p>', 'Doc', true, '', box);
            Assert.isTrue(withBox.contains('margin:0;') && withBox.contains('margin-bottom:0.4in;'),
                'Canvas reserves room for the number box: ' + withBox);

            String without = WeavePdfService.wrapForPdf('<p>c</p>', 'Doc', true, '', '');
            Assert.isTrue(without.contains('margin:0;'), 'Canvas stays edge-to-edge without numbering');
        }
    }

    @IsTest
    static void wrapForPdf_documentCssKeepsTableRowsWhole() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeavePdfService.wrapForPdf('<table><tr><td>x</td></tr></table>', 'Doc', false, '', '');
            Assert.isTrue(html.contains('thead{display:table-header-group;}'), 'Headers repeat across pages');
            Assert.isTrue(html.contains('tr{page-break-inside:avoid;}'), 'Rows do not split across pages');
            Assert.isTrue(html.contains('.weave-page-break{'), 'Author page breaks still supported');
        }
    }

    // ── resolvePageNumberBox: brand configuration ────────────────────────────

    @IsTest
    static void resolvePageNumberBox_returnsBlankWhenDisabledOrUnbranded() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Assert.areEqual('', WeavePdfService.resolvePageNumberBox(null), 'No template id');

            Weave_Brand__c brand = new Weave_Brand__c(
                Name = 'No Numbers', API_Name__c = 'no_numbers', Status__c = 'Active',
                Page_Number_Enabled__c = false
            );
            insert brand;
            Weave_Template_Config__c tmpl = new Weave_Template_Config__c(
                Name = 'T1', API_Name__c = 't1', Status__c = 'Draft',
                Parent_Object_API_Name__c = 'Account', Brand__c = brand.Id
            );
            insert tmpl;

            Test.startTest();
            String box = WeavePdfService.resolvePageNumberBox(tmpl.Id);
            Test.stopTest();

            Assert.areEqual('', box, 'Numbering off means no margin box');
        }
    }

    @IsTest
    static void resolvePageNumberBox_readsBrandConfiguration() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Weave_Brand__c brand = new Weave_Brand__c(
                Name = 'Numbered', API_Name__c = 'numbered', Status__c = 'Active',
                Page_Number_Enabled__c = true,
                Page_Number_Format__c = 'Sheet {{Page.Number}}/{{Page.Count}}',
                Page_Number_Position__c = 'Right'
            );
            insert brand;
            Weave_Template_Config__c tmpl = new Weave_Template_Config__c(
                Name = 'T2', API_Name__c = 't2', Status__c = 'Draft',
                Parent_Object_API_Name__c = 'Account', Brand__c = brand.Id
            );
            insert tmpl;

            Test.startTest();
            String box = WeavePdfService.resolvePageNumberBox(tmpl.Id);
            Test.stopTest();

            Assert.isTrue(box.startsWith('@bottom-right{'), 'Brand position honoured: ' + box);
            Assert.isTrue(box.contains('"Sheet "'), 'Brand format honoured: ' + box);
            Assert.isTrue(box.contains('counter(pages)'), 'Total page counter present');
        }
    }

    @IsTest
    static void resolvePageNumberBox_returnsBlankForTemplateWithoutBrand() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Weave_Template_Config__c tmpl = new Weave_Template_Config__c(
                Name = 'T3', API_Name__c = 't3', Status__c = 'Draft',
                Parent_Object_API_Name__c = 'Account'
            );
            insert tmpl;
            Assert.areEqual('', WeavePdfService.resolvePageNumberBox(tmpl.Id), 'No brand, no numbering');
        }
    }

    // ── Brand round-trip through the service ─────────────────────────────────

    @IsTest
    static void brandService_roundTripsPageNumberFields() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            WeaveTemplateSecurityService.enableManagementForTest();
            WeaveBuilderDTOs.WeaveBrandDTO dto = new WeaveBuilderDTOs.WeaveBrandDTO();
            dto.name = 'Round Trip';
            dto.pageNumberEnabled = true;
            dto.pageNumberFormat = 'Page {{Page.Number}}';
            dto.pageNumberPosition = 'Left';

            Test.startTest();
            WeaveBuilderDTOs.WeaveBrandDTO saved = WeaveBrandService.saveBrand(dto);
            WeaveBuilderDTOs.WeaveBrandDTO reloaded = WeaveBrandService.loadBrand(saved.id);
            Test.stopTest();

            Assert.isTrue(reloaded.pageNumberEnabled, 'Enabled flag persists');
            Assert.areEqual('Page {{Page.Number}}', reloaded.pageNumberFormat, 'Format persists');
            Assert.areEqual('Left', reloaded.pageNumberPosition, 'Position persists');
        }
    }

    @IsTest
    static void brandService_defaultsPageNumberFieldsWhenBlank() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            WeaveTemplateSecurityService.enableManagementForTest();
            WeaveBuilderDTOs.WeaveBrandDTO dto = new WeaveBuilderDTOs.WeaveBrandDTO();
            dto.name = 'Defaults';
            dto.pageNumberFormat = null;
            dto.pageNumberPosition = null;

            Test.startTest();
            WeaveBuilderDTOs.WeaveBrandDTO saved = WeaveBrandService.saveBrand(dto);
            Test.stopTest();

            Assert.isFalse(saved.pageNumberEnabled, 'Numbering is off by default');
            Assert.areEqual('Center', saved.pageNumberPosition, 'Position defaults to centre');
            Assert.isTrue(saved.pageNumberFormat.contains('{{Page.Number}}'), 'Format defaults sensibly');
        }
    }

    // ── Brand header/footer HTML persists verbatim ───────────────────────────

    @IsTest
    static void brandService_roundTripsHeaderAndFooterHtml() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String header = '<table width="600"><tr><td>Header {{Today}}</td></tr></table>';
            String footer = '<p>Footer {{Brand.DisplayName}}</p>';

            WeaveTemplateSecurityService.enableManagementForTest();
            WeaveBuilderDTOs.WeaveBrandDTO dto = new WeaveBuilderDTOs.WeaveBrandDTO();
            dto.name = 'HTML Brand';
            dto.headerHtml = header;
            dto.footerHtml = footer;

            Test.startTest();
            WeaveBuilderDTOs.WeaveBrandDTO saved = WeaveBrandService.saveBrand(dto);
            WeaveBuilderDTOs.WeaveBrandDTO reloaded = WeaveBrandService.loadBrand(saved.id);
            Test.stopTest();

            Assert.areEqual(header, reloaded.headerHtml, 'Header HTML must persist byte for byte');
            Assert.areEqual(footer, reloaded.footerHtml, 'Footer HTML must persist byte for byte');
        }
    }
}
