@SuppressWarnings('PMD.ApexDoc,PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveGlobalMergeTagsTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    // ── values() ──────────────────────────────────────────────────────────────

    @IsTest
    static void values_populatesDateUserAndOrgTags() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            Map<String, String> v = WeaveGlobalMergeTags.values();
            Test.stopTest();

            Assert.areEqual(Date.today().format(), v.get('Today'), 'Today should be the locale-formatted date');
            Assert.areEqual(String.valueOf(Date.today()), v.get('Today.ISO'), 'ISO form should be yyyy-MM-dd');
            Assert.areEqual(String.valueOf(Date.today().year()), v.get('Year'), 'Year should be the current year');
            Assert.isTrue(String.isNotBlank(v.get('Today.Long')), 'Long date should render');
            Assert.isTrue(v.containsKey('Now'), 'Now should be present');
            Assert.isTrue(v.containsKey('User.FullName'), 'Running-user tags should be present');
            Assert.areEqual(UserInfo.getUserEmail(), v.get('User.Email'), 'User.Email should be the running user');
            Assert.isTrue(v.containsKey('Org.Name'), 'Org tags should be present');
        }
    }

    @IsTest
    static void values_blanksPageTagsOutsidePdf() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Map<String, String> v = WeaveGlobalMergeTags.values();
            Assert.areEqual(
                WeaveGlobalMergeTags.PAGE_NUMBER_HTML, v.get('Page.Number'),
                'Page.Number is an empty span the PDF counter fills'
            );
            Assert.areEqual(
                WeaveGlobalMergeTags.PAGE_COUNT_HTML, v.get('Page.Count'),
                'Page.Count is an empty span the PDF counter fills'
            );
        }
    }

    @IsTest
    static void values_pageBreakIsRealMarkup() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeaveGlobalMergeTags.values().get('Page.Break');
            Assert.isTrue(html.contains('weave-page-break'), 'Carries the class the PDF stylesheet targets');
            Assert.isTrue(html.contains('page-break-before:always'), 'Inline style works without the stylesheet');
        }
    }

    @IsTest
    static void resolve_pageBreakBecomesADiv() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            String html = WeaveGlobalMergeTags.resolve('<p>one</p>{{Page.Break}}<p>two</p>');
            Test.stopTest();

            Assert.isFalse(html.contains('{{'), 'Tag is consumed: ' + html);
            Assert.isTrue(html.contains('page-break-before:always'), 'Break markup emitted');
            Assert.isTrue(html.indexOf('one') < html.indexOf('weave-page-break'), 'Break lands in position');
        }
    }

    @IsTest
    static void resolveTemplate_pageBreakSurvivesTheGenericResolver() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
            ctx.parentRecord = new Account(Name = 'Acme');
            ctx.parentObjectApiName = 'Account';
            ctx.escapeHtml = false;
            WeaveGlobalMergeTags.applyTo(ctx);

            Test.startTest();
            String html = GenericMergeFieldResolver.resolveTemplate('a{{Page.Break}}b', ctx);
            Test.stopTest();

            Assert.isTrue(html.contains('<div class="weave-page-break"'), 'Markup must not be escaped: ' + html);
        }
    }

    @IsTest
    static void values_includesUserAndOrgAddresses() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Map<String, String> v = WeaveGlobalMergeTags.values();
            Assert.isTrue(v.containsKey('User.Address'), 'Sender address tag present');
            Assert.isTrue(v.containsKey('Org.Address'), 'Org address tag present');
            Assert.isNotNull(v.get('User.Address'), 'Never null, even with no address on the user');
        }
    }

    @IsTest
    static void tagKeys_includesEveryFamily() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Set<String> keys = WeaveGlobalMergeTags.tagKeys();
            Assert.isTrue(keys.contains('Today'), 'date family');
            Assert.isTrue(keys.contains('User.FullName'), 'user family');
            Assert.isTrue(keys.contains('Org.Name'), 'org family');
            Assert.isTrue(keys.contains('Page.Number'), 'page family');
        }
    }

    // ── resolve() — the brand header/footer pass ─────────────────────────────

    @IsTest
    static void resolve_replacesTagsInBrandHtml() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            String html = WeaveGlobalMergeTags.resolve(
                '<p>Generated {{Today}} by {{User.FullName}} at {{Org.Name}}</p>'
            );
            Test.stopTest();

            Assert.isFalse(html.contains('{{'), 'No literal tags should survive: ' + html);
            Assert.isTrue(html.contains(Date.today().format()), 'Today should be substituted');
        }
    }

    @IsTest
    static void resolve_toleratesWhitespaceInsideBraces() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeaveGlobalMergeTags.resolve('Date: {{ Today }}');
            Assert.isFalse(html.contains('{{'), 'Padded tags should resolve too: ' + html);
            Assert.isTrue(html.contains(Date.today().format()), 'Value should be present');
        }
    }

    @IsTest
    static void resolve_passesThroughHtmlWithNoTags() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Assert.areEqual('<p>plain</p>', WeaveGlobalMergeTags.resolve('<p>plain</p>'), 'Unchanged');
            Assert.areEqual(null, WeaveGlobalMergeTags.resolve(null), 'Null in, null out');
        }
    }

    @IsTest
    static void resolve_leavesUnknownBrandTagsAlone() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            String html = WeaveGlobalMergeTags.resolve('{{Brand.LogoUrl}} and {{Today}}');
            Assert.isTrue(html.contains('{{Brand.LogoUrl}}'), 'Brand tags belong to the brand pass');
            Assert.isFalse(html.contains('{{Today}}'), 'Global tags resolve here');
        }
    }

    // ── Date offsets ─────────────────────────────────────────────────────────

    @IsTest
    static void resolve_handlesPlusAndMinusDateOffsets() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            String html = WeaveGlobalMergeTags.resolve('Due {{Today.Plus30}}, sent {{Today.Minus7}}');
            Test.stopTest();

            Assert.isTrue(html.contains(Date.today().addDays(30).format()), 'Plus30 should add 30 days');
            Assert.isTrue(html.contains(Date.today().addDays(-7).format()), 'Minus7 should subtract 7 days');
            Assert.isFalse(html.contains('{{'), 'No literal tags should survive: ' + html);
        }
    }

    @IsTest
    static void resolveOffsetTag_returnsBlankForNonOffsets() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Assert.areEqual('', WeaveGlobalMergeTags.resolveOffsetTag('Today'), 'Not an offset');
            Assert.areEqual('', WeaveGlobalMergeTags.resolveOffsetTag(null), 'Null is not an offset');
            Assert.areEqual(
                Date.today().addDays(5).format(),
                WeaveGlobalMergeTags.resolveOffsetTag('Today.Plus5'),
                'Plus5'
            );
        }
    }

    @IsTest
    static void isGlobalTag_recognisesKnownTagsAndOffsets() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Assert.isTrue(WeaveGlobalMergeTags.isGlobalTag('Today'), 'Known tag');
            Assert.isTrue(WeaveGlobalMergeTags.isGlobalTag('Today.Plus90'), 'Offset tag');
            Assert.isTrue(WeaveGlobalMergeTags.isGlobalTag('User.Email'), 'User tag');
            Assert.isFalse(WeaveGlobalMergeTags.isGlobalTag('Parent.Name'), 'Parent tags are not global');
            Assert.isFalse(WeaveGlobalMergeTags.isGlobalTag(null), 'Null is not a tag');
            Assert.isFalse(WeaveGlobalMergeTags.isGlobalTag('  '), 'Blank is not a tag');
        }
    }

    // ── applyTo() — MergeContext injection ───────────────────────────────────

    @IsTest
    static void applyTo_injectsGlobalsIntoContext() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
            ctx.parentRecord = new Account(Name = 'Acme');
            ctx.parentObjectApiName = 'Account';

            Test.startTest();
            WeaveGlobalMergeTags.applyTo(ctx);
            String resolved = GenericMergeFieldResolver.resolveTemplate('{{Parent.Name}} on {{Today}}', ctx);
            Test.stopTest();

            Assert.isTrue(resolved.contains('Acme'), 'Parent field still resolves');
            Assert.isTrue(resolved.contains(Date.today().format()), 'Global tag resolves through the context');
        }
    }

    @IsTest
    static void applyTo_doesNotOverwriteExistingAliasValues() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
            ctx.aliasValues = new Map<String, String>{ 'Today' => 'PINNED' };

            WeaveGlobalMergeTags.applyTo(ctx);

            Assert.areEqual('PINNED', ctx.aliasValues.get('Today'), 'Caller-supplied values win');
            Assert.isTrue(ctx.aliasValues.containsKey('Year'), 'Other globals still added');
        }
    }

    @IsTest
    static void applyTo_handlesNullContextAndNullAliasMap() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            WeaveGlobalMergeTags.applyTo(null); // must not throw

            GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
            ctx.aliasValues = null;
            WeaveGlobalMergeTags.applyTo(ctx);
            Assert.isNotNull(ctx.aliasValues, 'A null alias map should be created');
            Assert.isTrue(ctx.aliasValues.containsKey('Today'), 'Globals populated');
        }
    }

    @IsTest
    static void resetCache_forcesRecomputation() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Map<String, String> first = WeaveGlobalMergeTags.values();
            WeaveGlobalMergeTags.resetCache();
            Map<String, String> second = WeaveGlobalMergeTags.values();
            Assert.areEqual(first.get('Today'), second.get('Today'), 'Same day, same value');
        }
    }

    // ── Validator no longer warns on global tags ─────────────────────────────

    @IsTest
    static void validator_acceptsGlobalTags() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            MergeFieldValidator.ValidationResult result =
                MergeFieldValidator.validateTemplate('{{Today}} {{Today.Plus30}} {{User.FullName}}', 'Account');
            Test.stopTest();

            Assert.areEqual(0, result.errors.size(), 'Global tags are not errors');
            Assert.areEqual(0, result.warnings.size(), 'Global tags should not warn: ' + result.warnings);
        }
    }
}
