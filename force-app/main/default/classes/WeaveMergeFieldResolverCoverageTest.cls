@SuppressWarnings('PMD.ApexDoc,PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveMergeFieldResolverCoverageTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    private static GenericMergeFieldResolver.MergeContext accountContext() {
        GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
        ctx.parentRecord = new Account(Name = 'Acme & Sons', AnnualRevenue = 3011, NumberOfEmployees = 12);
        ctx.parentObjectApiName = 'Account';
        return ctx;
    }

    // ── Placeholder / field-path extraction ──────────────────────────────────

    @IsTest
    static void extractPlaceholders_handlesBlankAndValidTags() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            Set<String> blank = GenericMergeFieldResolver.extractPlaceholders(null);
            Set<String> found = GenericMergeFieldResolver.extractPlaceholders(
                'Hi {{ Parent.Name }} {{Section.Items}} {{Custom__c}} {{ not valid }}'
            );
            Test.stopTest();

            Assert.isTrue(blank.isEmpty());
            Assert.isTrue(found.contains('Parent.Name'));
            Assert.isTrue(found.contains('Section.Items'));
            Assert.isTrue(found.contains('Custom__c'));
            Assert.areEqual(3, found.size());
        }
    }

    @IsTest
    static void extractParentFieldPaths_stripsPrefixesAndSkipsAliasesChildAndSections() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            Set<String> paths = GenericMergeFieldResolver.extractParentFieldPaths(
                '{{Name}} {{Parent.Owner.Name}} {{Account.Industry}} {{Parent}} {{Section.X}} {{Child.Email}} {{Alias.Email}}',
                'Account',
                new Set<String>{ 'Alias', ' ', null }
            );
            Set<String> noAliases = GenericMergeFieldResolver.extractParentFieldPaths('{{Name}}', null, null);
            Test.stopTest();

            Assert.isTrue(paths.contains('Name'));
            Assert.isTrue(paths.contains('Owner.Name'));
            Assert.isTrue(paths.contains('Industry'));
            Assert.isFalse(paths.contains('Email'));
            Assert.isFalse(paths.contains('Alias.Email'));
            Assert.isFalse(paths.contains('Section.X'));
            Assert.areEqual(3, paths.size());
            Assert.isTrue(noAliases.contains('Name'));
        }
    }

    @IsTest
    static void extractChildFieldPaths_stripsPrefixesAndSkipsParentAndAliases() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            Set<String> paths = GenericMergeFieldResolver.extractChildFieldPaths(
                '{{FirstName}} {{Child.Email}} {{Contact.Phone}} {{Child}} {{Parent.Name}} {{Alias.Email}} {{Account.Name}} {{Section.X}}',
                'Contact',
                new Set<String>{ 'Alias' }
            );
            Set<String> noAliases = GenericMergeFieldResolver.extractChildFieldPaths('{{LastName}}', null, null);
            Test.stopTest();

            Assert.isTrue(paths.contains('FirstName'));
            Assert.isTrue(paths.contains('Email'));
            Assert.isTrue(paths.contains('Phone'));
            Assert.isTrue(paths.contains('Account.Name'), 'Relationship paths on the child are kept.');
            Assert.isFalse(paths.contains('Parent.Name'));
            Assert.isFalse(paths.contains('Alias.Email'));
            Assert.isTrue(noAliases.contains('LastName'));
        }
    }

    // ── resolveValue ─────────────────────────────────────────────────────────

    @IsTest
    static void resolveValue_coversEveryLookupBranch() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericMergeFieldResolver.MergeContext ctx = accountContext();
            ctx.childRecord = new Contact(FirstName = 'Grace', LastName = 'Hopper');
            ctx.childObjectApiName = 'Contact';
            ctx.aliasRecords.put('Primary', new Contact(FirstName = 'Ada'));
            ctx.aliasValues.put('Totals.Count', '42');
            ctx.sectionHtmlByKey.put('Items', '<ul></ul>');

            Test.startTest();
            Object section = GenericMergeFieldResolver.resolveValue('Section.Items', ctx);
            Object emptySection = GenericMergeFieldResolver.resolveValue('Section', ctx);
            Object aliasValue = GenericMergeFieldResolver.resolveValue('Totals.Count', ctx);
            Object parentValue = GenericMergeFieldResolver.resolveValue('Parent.Name', ctx);
            Object childValue = GenericMergeFieldResolver.resolveValue('Child.FirstName', ctx);
            Object aliasRecord = GenericMergeFieldResolver.resolveValue('Primary.FirstName', ctx);
            Object parentApiPrefix = GenericMergeFieldResolver.resolveValue('Account.Name', ctx);
            Object childApiPrefix = GenericMergeFieldResolver.resolveValue('Contact.LastName', ctx);
            Object bareChild = GenericMergeFieldResolver.resolveValue('FirstName', ctx);
            Object bareParentFallback = GenericMergeFieldResolver.resolveValue('Name', ctx);
            Object nullKey = GenericMergeFieldResolver.resolveValue(null, ctx);
            Object unsafeKey = GenericMergeFieldResolver.resolveValue('Name; DROP', ctx);
            Object nullContext = GenericMergeFieldResolver.resolveValue('Parent.Name', null);
            Test.stopTest();

            Assert.areEqual('<ul></ul>', section);
            Assert.isNull(emptySection);
            Assert.areEqual('42', aliasValue);
            Assert.areEqual('Acme & Sons', parentValue);
            Assert.areEqual('Grace', childValue);
            Assert.areEqual('Ada', aliasRecord);
            Assert.areEqual('Acme & Sons', parentApiPrefix);
            Assert.areEqual('Hopper', childApiPrefix);
            Assert.areEqual('Grace', bareChild);
            Assert.areEqual('Acme & Sons', bareParentFallback);
            Assert.isNull(nullKey);
            Assert.isNull(unsafeKey);
            Assert.isNull(nullContext);
        }
    }

    @IsTest
    static void resolveValue_returnsNullForMissingRecordsAndUnqueriedFields() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
            ctx.parentRecord = new Contact(LastName = 'Only');

            Test.startTest();
            Object noChild = GenericMergeFieldResolver.resolveValue('Child.Name', ctx);
            Object noRelationship = GenericMergeFieldResolver.resolveValue('Parent.Account.Name', ctx);
            Object badField = GenericMergeFieldResolver.resolveValue('Parent.Bogus__c', ctx);
            Test.stopTest();

            Assert.isNull(noChild);
            Assert.isNull(noRelationship);
            Assert.isNull(badField);
        }
    }

    @IsTest
    static void resolveValue_traversesQueriedRelationships() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Account account = new Account(Name = 'Rel Co');
            insert account;
            Contact contact = new Contact(LastName = 'Rel', AccountId = account.Id);
            insert contact;
            contact = [SELECT LastName, Account.Name FROM Contact WHERE Id = :contact.Id];

            GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
            ctx.parentRecord = contact;
            ctx.parentObjectApiName = 'Contact';

            Test.startTest();
            Object accountName = GenericMergeFieldResolver.resolveValue('Parent.Account.Name', ctx);
            Test.stopTest();

            Assert.areEqual('Rel Co', accountName);
        }
    }

    @IsTest
    static void isHtmlFormattedField_returnsFalseForPlainOrMissingFields() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            Boolean plain = GenericMergeFieldResolver.isHtmlFormattedField(new Account(Name = 'x'), 'Name');
            Boolean nullRecord = GenericMergeFieldResolver.isHtmlFormattedField(null, 'Name');
            Boolean blankPath = GenericMergeFieldResolver.isHtmlFormattedField(new Account(Name = 'x'), null);
            Test.stopTest();

            Assert.isFalse(plain);
            Assert.isFalse(nullRecord);
            Assert.isFalse(blankPath);
        }
    }

    // ── resolveTemplate / formatting ─────────────────────────────────────────

    @IsTest
    static void resolveTemplate_handlesBlankNullContextAndEscaping() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericMergeFieldResolver.MergeContext escaped = accountContext();
            GenericMergeFieldResolver.MergeContext raw = accountContext();
            raw.escapeHtml = false;
            GenericMergeFieldResolver.MergeContext nullFields = accountContext();
            nullFields.escapeHtml = null;
            nullFields.renderHtmlFormattedFields = null;
            nullFields.aliasRecords = null;
            nullFields.aliasValues = null;
            nullFields.sectionHtmlByKey = null;
            GenericMergeFieldResolver.MergeContext sections = accountContext();
            sections.sectionHtmlByKey.put('Rows', '<tr><td>1</td></tr>');
            sections.renderHtmlFormattedFields = true;

            Test.startTest();
            String blankTemplate = GenericMergeFieldResolver.resolveTemplate('  ', escaped);
            String nullTemplate = GenericMergeFieldResolver.resolveTemplate(null, escaped);
            String nullCtx = GenericMergeFieldResolver.resolveTemplate('Plain {{Missing__c}}', null);
            String escapedOut = GenericMergeFieldResolver.resolveTemplate('{{Parent.Name}}', escaped);
            String rawOut = GenericMergeFieldResolver.resolveTemplate('{{Parent.Name}}', raw);
            String nullsOut = GenericMergeFieldResolver.resolveTemplate('{{Parent.Name}}', nullFields);
            String sectionOut = GenericMergeFieldResolver.resolveTemplate('{{Section.Rows}}|{{Name}}', sections);
            Test.stopTest();

            Assert.areEqual('', blankTemplate);
            Assert.areEqual('', nullTemplate);
            Assert.areEqual('Plain ', nullCtx);
            Assert.areEqual('Acme &amp; Sons', escapedOut);
            Assert.areEqual('Acme & Sons', rawOut);
            Assert.areEqual('Acme &amp; Sons', nullsOut);
            Assert.isTrue(sectionOut.startsWith('<tr><td>1</td></tr>|'), 'Section HTML must not be escaped: ' + sectionOut);
        }
    }

    @IsTest
    static void resolveTemplate_formatsValuesByFieldType() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
            ctx.parentRecord = new Contact(
                LastName = 'Typed',
                DoNotCall = true,
                HasOptedOutOfEmail = false,
                Birthdate = Date.newInstance(2027, 5, 2)
            );
            ctx.parentObjectApiName = 'Contact';
            GenericMergeFieldResolver.MergeContext acct = accountContext();

            Test.startTest();
            String booleans = GenericMergeFieldResolver.resolveTemplate('{{DoNotCall}}/{{HasOptedOutOfEmail}}', ctx);
            String dateOut = GenericMergeFieldResolver.resolveTemplate('{{Birthdate}}', ctx);
            String numbers = GenericMergeFieldResolver.resolveTemplate('{{AnnualRevenue}}|{{NumberOfEmployees}}', acct);
            Test.stopTest();

            Assert.areEqual('Yes/No', booleans);
            Assert.isTrue(dateOut.contains('2027'), dateOut);
            Assert.isFalse(dateOut.contains('00:00:00'), dateOut);
            // Currency symbol depends on the org's own default currency, not a fixed one.
            Assert.isTrue(numbers.contains('3,011.00'), numbers);
            Assert.isTrue(numbers.contains('12'), numbers);
        }
    }

    @IsTest
    static void resolveTemplate_showCurrencySymbolFalseOmitsSymbolOnCurrencyField() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericMergeFieldResolver.MergeContext ctx = accountContext();
            ctx.showCurrencySymbol = false;

            Test.startTest();
            String output = GenericMergeFieldResolver.resolveTemplate('{{AnnualRevenue}}', ctx);
            Test.stopTest();

            Assert.areEqual('3,011.00', output);
        }
    }

    @IsTest
    static void resolveTemplate_percentFieldUsesPercentFormat() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericMergeFieldResolver.MergeContext ctx = new GenericMergeFieldResolver.MergeContext();
            ctx.parentRecord = new Opportunity(Name = 'Pct', Probability = 7);
            ctx.parentObjectApiName = 'Opportunity';

            Test.startTest();
            String output = GenericMergeFieldResolver.resolveTemplate('{{Probability}}', ctx);
            Test.stopTest();

            Assert.areEqual('7%', output);
        }
    }

    @IsTest
    static void formatValue_coversEveryDisplayStyle() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Datetime dt = Datetime.newInstance(2026, 3, 4, 5, 6, 7);
            Test.startTest();
            String currency1 = GenericMergeFieldResolver.formatValue(3011, 'Currency');
            String currency2 = GenericMergeFieldResolver.formatValue('abc', 'Currency');
            String currency3 = GenericMergeFieldResolver.formatValue(1234.5, 'Currency');
            String percent1 = GenericMergeFieldResolver.formatValue(10.0, 'Percent');
            String percent2 = GenericMergeFieldResolver.formatValue(12.5, 'Percent');
            String percent3 = GenericMergeFieldResolver.formatValue('abc', 'Percent');
            String date1 = GenericMergeFieldResolver.formatValue(Date.newInstance(2025, 12, 28), 'Date');
            String date2 = GenericMergeFieldResolver.formatValue(dt, 'Date');
            String date3 = GenericMergeFieldResolver.formatValue('2025-12-28', 'Date');
            String dateTime1 = GenericMergeFieldResolver.formatValue(dt, 'DateTime');
            String dateTime2 = GenericMergeFieldResolver.formatValue(Date.newInstance(2025, 12, 28), 'DateTime');
            String dateTime3 = GenericMergeFieldResolver.formatValue('text', 'DateTime');
            String number1 = GenericMergeFieldResolver.formatValue(3011, 'Number');
            String number2 = GenericMergeFieldResolver.formatValue('abc', 'Number');
            String bold = GenericMergeFieldResolver.formatValue('<b>x</b>', 'Bold');
            String italic = GenericMergeFieldResolver.formatValue('a & b', 'Italic');
            String normal = GenericMergeFieldResolver.formatValue('plain', (String) null);
            String blankValue = GenericMergeFieldResolver.formatValue('  ', 'Bold');
            String nullValue = GenericMergeFieldResolver.formatValue(null, 'Currency');
            Test.stopTest();

            // Currency symbol depends on the org's own default currency, not a fixed one.
            Assert.isTrue(currency1.endsWith('3,011.00'), currency1);
            Assert.areEqual('abc', currency2);
            Assert.isTrue(currency3.endsWith('1,234.50'), currency3);
            Assert.areEqual('10%', percent1);
            Assert.areEqual('12.5%', percent2);
            Assert.areEqual('abc', percent3);
            Assert.isTrue(date1.contains('2025'));
            Assert.isTrue(date2.contains('2026'));
            Assert.areEqual('2025-12-28', date3);
            Assert.isTrue(dateTime1.contains('2026'));
            Assert.isTrue(dateTime2.contains('2025'));
            Assert.areEqual('text', dateTime3);
            Assert.areEqual('3,011', number1);
            Assert.areEqual('abc', number2);
            Assert.areEqual('<strong>&lt;b&gt;x&lt;/b&gt;</strong>', bold);
            Assert.areEqual('<em>a &amp; b</em>', italic);
            Assert.areEqual('plain', normal);
            Assert.areEqual('', blankValue);
            Assert.areEqual('', nullValue);
        }
    }

    @IsTest
    static void formatValue_currencyUsesRecordIsoCodeElseOrgDefault() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            String eur = GenericMergeFieldResolver.formatValue(1234.5, 'Currency', 'EUR');
            String gbp = GenericMergeFieldResolver.formatValue(500, 'Currency', 'GBP');
            String unmapped = GenericMergeFieldResolver.formatValue(10, 'Currency', 'XYZ');
            String blankCode = GenericMergeFieldResolver.formatValue(3011, 'Currency', null);
            Test.stopTest();

            Assert.areEqual('€1,234.50', eur);
            Assert.areEqual('£500.00', gbp);
            Assert.areEqual('XYZ 10.00', unmapped);
            // No ISO code supplied (e.g. non-multi-currency org) — falls back to the org's own currency,
            // whatever that is, rather than a value hardcoded in the test.
            Assert.isTrue(blankCode.endsWith('3,011.00'), blankCode);
            Assert.isFalse(blankCode.startsWith('€'), blankCode);
            Assert.isFalse(blankCode.startsWith('£'), blankCode);
        }
    }

    @IsTest
    static void formatValue_showCurrencySymbolFalseOmitsSymbolButKeepsDecimalFormatting() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            String eurShown = GenericMergeFieldResolver.formatValue(1234.5, 'Currency', 'EUR', true);
            String eurHidden = GenericMergeFieldResolver.formatValue(1234.5, 'Currency', 'EUR', false);
            String unmappedHidden = GenericMergeFieldResolver.formatValue(10, 'Currency', 'XYZ', false);
            String defaultedOverload = GenericMergeFieldResolver.formatValue(500, 'Currency', 'GBP');
            Test.stopTest();

            Assert.areEqual('€1,234.50', eurShown);
            Assert.areEqual('1,234.50', eurHidden);
            Assert.areEqual('10.00', unmappedHidden);
            // 3-arg overload is unchanged (defaults to showing the symbol).
            Assert.areEqual('£500.00', defaultedOverload);
        }
    }

    @IsTest
    static void prepareResolvedValueForOutput_coversSectionRichTextAndEscapeModes() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            String section = GenericMergeFieldResolver.prepareResolvedValueForOutput('<p>s</p>', true, true, true);
            String nullValue = GenericMergeFieldResolver.prepareResolvedValueForOutput(null, true, false, false);
            String richText = GenericMergeFieldResolver.prepareResolvedValueForOutput('<p style="x">r</p>', true, false, true);
            String escaped = GenericMergeFieldResolver.prepareResolvedValueForOutput('<p>e</p>', true, false, false);
            String unescaped = GenericMergeFieldResolver.prepareResolvedValueForOutput('<p>u</p>', false, false, false);
            Test.stopTest();

            Assert.areEqual('<p>s</p>', section);
            Assert.areEqual('', nullValue);
            Assert.areEqual('<p>r</p>', richText, 'Rich text keeps safe tags but drops style attributes.');
            Assert.areEqual('&lt;p&gt;e&lt;/p&gt;', escaped);
            Assert.areEqual('<p>u</p>', unescaped);
        }
    }

    // ── Conditional blocks ───────────────────────────────────────────────────

    @IsTest
    static void resolveConditionals_returnsInputWhenThereAreNoBlocks() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            String nullResult = GenericMergeFieldResolver.resolveConditionals(null, accountContext());
            String blankResult = GenericMergeFieldResolver.resolveConditionals('  ', accountContext());
            String plain = GenericMergeFieldResolver.resolveConditionals('No blocks {{Name}}', accountContext());
            Test.stopTest();

            Assert.isNull(nullResult);
            Assert.areEqual('  ', blankResult);
            Assert.areEqual('No blocks {{Name}}', plain);
        }
    }

    @IsTest
    static void resolveConditionals_handlesIfElseTruthyAndFalsyBlocks() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericMergeFieldResolver.MergeContext ctx = accountContext();
            ctx.aliasValues.put('Empty', '');

            Test.startTest();
            String ifElseTrue = GenericMergeFieldResolver.resolveConditionals(
                '{{#IF Name == \'Acme & Sons\'}}yes{{:else}}no{{/IF}}', ctx);
            String ifElseFalse = GenericMergeFieldResolver.resolveConditionals(
                '{{#IF Name == \'Other\'}}yes{{:else}}no{{/IF}}', ctx);
            String ifOnlyTrue = GenericMergeFieldResolver.resolveConditionals(
                '[{{#IF NumberOfEmployees > 5}}many{{/IF}}]', ctx);
            String ifOnlyFalse = GenericMergeFieldResolver.resolveConditionals(
                '[{{#IF NumberOfEmployees > 50}}many{{/IF}}]', ctx);
            String truthy = GenericMergeFieldResolver.resolveConditionals('{{#Name}}has name{{/Name}}', ctx);
            String truthyEmpty = GenericMergeFieldResolver.resolveConditionals('[{{#Empty}}x{{/Empty}}]', ctx);
            String falsy = GenericMergeFieldResolver.resolveConditionals('{{^Empty}}no value{{/Empty}}', ctx);
            String falsyPresent = GenericMergeFieldResolver.resolveConditionals('[{{^Name}}x{{/Name}}]', ctx);
            String nested = GenericMergeFieldResolver.resolveConditionals(
                '{{#IF Name == \'Acme & Sons\'}}A{{#IF NumberOfEmployees >= 12}}B{{/IF}}{{/IF}}', ctx);
            Test.stopTest();

            Assert.areEqual('yes', ifElseTrue);
            Assert.areEqual('no', ifElseFalse);
            Assert.areEqual('[many]', ifOnlyTrue);
            Assert.areEqual('[]', ifOnlyFalse);
            Assert.areEqual('has name', truthy);
            Assert.areEqual('[]', truthyEmpty);
            Assert.areEqual('no value', falsy);
            Assert.areEqual('[]', falsyPresent);
            Assert.areEqual('AB', nested);
        }
    }

    @IsTest
    static void evaluateCondition_coversEveryOperatorAndTruthiness() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            GenericMergeFieldResolver.MergeContext ctx = accountContext();
            ctx.parentRecord = new Contact(LastName = 'Smith', DoNotCall = true, HasOptedOutOfEmail = false);
            Account numeric = new Account(Name = 'N', AnnualRevenue = 100, NumberOfEmployees = 0);
            GenericMergeFieldResolver.MergeContext numCtx = new GenericMergeFieldResolver.MergeContext();
            numCtx.parentRecord = numeric;

            Test.startTest();
            Boolean eq = GenericMergeFieldResolver.evaluateCondition('LastName == \'Smith\'', ctx);
            Boolean neq = GenericMergeFieldResolver.evaluateCondition('LastName != \'Jones\'', ctx);
            Boolean strGt = GenericMergeFieldResolver.evaluateCondition('LastName > \'A\'', ctx);
            Boolean numEq = GenericMergeFieldResolver.evaluateCondition('AnnualRevenue == 100', numCtx);
            Boolean numNeq = GenericMergeFieldResolver.evaluateCondition('AnnualRevenue != 5', numCtx);
            Boolean numGt = GenericMergeFieldResolver.evaluateCondition('AnnualRevenue > 99', numCtx);
            Boolean numLt = GenericMergeFieldResolver.evaluateCondition('AnnualRevenue < 101', numCtx);
            Boolean numGte = GenericMergeFieldResolver.evaluateCondition('AnnualRevenue >= 100', numCtx);
            Boolean numLte = GenericMergeFieldResolver.evaluateCondition('AnnualRevenue <= 99.5', numCtx);
            Boolean nonNumeric = GenericMergeFieldResolver.evaluateCondition('LastName > 5', ctx);
            Boolean boolTrue = GenericMergeFieldResolver.evaluateCondition('DoNotCall', ctx);
            Boolean boolFalse = GenericMergeFieldResolver.evaluateCondition('HasOptedOutOfEmail', ctx);
            Boolean decimalTruthy = GenericMergeFieldResolver.evaluateCondition('AnnualRevenue', numCtx);
            Boolean integerFalsy = GenericMergeFieldResolver.evaluateCondition('NumberOfEmployees', numCtx);
            Boolean stringTruthy = GenericMergeFieldResolver.evaluateCondition('LastName', ctx);
            Boolean missing = GenericMergeFieldResolver.evaluateCondition('Missing__c', ctx);
            Test.stopTest();

            Assert.isTrue(eq);
            Assert.isTrue(neq);
            Assert.isFalse(strGt, 'String comparison supports only equality operators.');
            Assert.isTrue(numEq);
            Assert.isTrue(numNeq);
            Assert.isTrue(numGt);
            Assert.isTrue(numLt);
            Assert.isTrue(numGte);
            Assert.isFalse(numLte);
            Assert.isFalse(nonNumeric);
            Assert.isTrue(boolTrue);
            Assert.isFalse(boolFalse);
            Assert.isTrue(decimalTruthy);
            Assert.isFalse(integerFalsy);
            Assert.isTrue(stringTruthy);
            Assert.isFalse(missing);
        }
    }
}
