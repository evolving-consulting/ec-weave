@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class MergeFieldValidatorTest {

    // ── validateTemplate — blank input ────────────────────────────────────────

    @IsTest
    static void validateTemplate_blankContent_returnsValidResult() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('', 'Contact');
        System.assertEquals(true, r.isValid);
        System.assertEquals(0, r.errors.size());
    }

    @IsTest
    static void validateTemplate_nullContent_returnsValidResult() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate(null, 'Contact');
        System.assertEquals(true, r.isValid);
    }

    // ── validateTemplate — no tags ────────────────────────────────────────────

    @IsTest
    static void validateTemplate_noTags_returnsValid() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('<p>Hello World</p>', 'Contact');
        System.assertEquals(true, r.isValid);
        System.assertEquals(0, r.errors.size());
    }

    // ── Section tags ──────────────────────────────────────────────────────────

    @IsTest
    static void validateTemplate_validSectionTag_noErrors() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Section.MyQuery}}', 'Contact');
        System.assertEquals(true, r.isValid);
        System.assertEquals(0, r.errors.size());
    }

    @IsTest
    static void validateTemplate_invalidSectionTag_addsError() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Section}}', 'Contact');
        System.assertEquals(false, r.isValid);
        System.assertEquals(1, r.errors.size());
        System.assert(r.errors[0].sourceType == 'Section');
    }

    // ── Brand tags ────────────────────────────────────────────────────────────

    @IsTest
    static void validateTemplate_validBrandTag_noWarnings() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Brand.LogoUrl}}', 'Contact');
        System.assertEquals(true, r.isValid);
        System.assertEquals(0, r.warnings.size());
    }

    @IsTest
    static void validateTemplate_invalidBrandTag_addsWarning() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Brand.NonExistentAttr}}', 'Contact');
        System.assertEquals(1, r.warnings.size());
        System.assert(r.warnings[0].sourceType == 'Brand');
    }

    // ── Standard aliases (Sender, Organization) ───────────────────────────────

    @IsTest
    static void validateTemplate_senderWithField_valid() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Sender.Name}}', 'Contact');
        System.assertEquals(true, r.isValid);
        System.assertEquals(0, r.errors.size());
    }

    @IsTest
    static void validateTemplate_senderWithoutField_addsError() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Sender}}', 'Contact');
        System.assertEquals(false, r.isValid);
        System.assertEquals(1, r.errors.size());
    }

    @IsTest
    static void validateTemplate_organizationWithField_valid() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Organization.Name}}', 'Contact');
        System.assertEquals(true, r.isValid);
    }

    // ── Flow tags ─────────────────────────────────────────────────────────────

    @IsTest
    static void validateTemplate_validFlowTag_noErrors() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Flow.myVariable}}', 'Contact');
        System.assertEquals(true, r.isValid);
        System.assertEquals(0, r.errors.size());
    }

    @IsTest
    static void validateTemplate_flowTagWrongSegments_addsError() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Flow}}', 'Contact');
        System.assertEquals(false, r.isValid);
    }

    @IsTest
    static void validateTemplate_flowTagInvalidCharacters_treatedAsPlainText() {
        // Tags whose segments start with a digit (e.g. 123invalid) are not extracted
        // by the merge-tag pattern, so the template is treated as having no tags and is valid.
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Flow.123invalid}}', 'Contact');
        System.assertEquals(true, r.isValid);
        System.assertEquals(0, r.errors.size());
    }

    // ── DataCloud tags ────────────────────────────────────────────────────────

    @IsTest
    static void validateTemplate_validDataCloudTag_noErrors() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{DataCloud.MyObject.MyAttr}}', 'Contact');
        System.assertEquals(true, r.isValid);
    }

    @IsTest
    static void validateTemplate_dataCloudTagWrongSegments_addsError() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{DataCloud.MyObject}}', 'Contact');
        System.assertEquals(false, r.isValid);
        System.assertEquals(1, r.errors.size());
    }

    // ── Parent tags ───────────────────────────────────────────────────────────

    @IsTest
    static void validateTemplate_parentTagWithField_valid() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Parent.Name}}', 'Contact');
        System.assertEquals(true, r.isValid);
    }

    @IsTest
    static void validateTemplate_parentTagWithoutField_addsError() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Parent}}', 'Contact');
        System.assertEquals(false, r.isValid);
    }

    @IsTest
    static void validateTemplate_parentTagValidField_noWarning() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Parent.LastName}}', 'Contact');
        System.assertEquals(true, r.isValid);
        System.assertEquals(0, r.warnings.size());
    }

    @IsTest
    static void validateTemplate_parentTagUnknownField_addsWarning() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Parent.NonExistentFieldXyz__c}}', 'Contact');
        System.assertEquals(1, r.warnings.size());
    }

    // ── Bare field lookup ─────────────────────────────────────────────────────

    @IsTest
    static void validateTemplate_bareValidField_noWarning() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{LastName}}', 'Contact');
        System.assertEquals(0, r.warnings.size());
    }

    @IsTest
    static void validateTemplate_bareUnknownField_addsWarning() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{TotallyFakeFieldXyz}}', 'Contact');
        System.assertEquals(1, r.warnings.size());
    }

    @IsTest
    static void validateTemplate_objectApiNamePrefix_valid() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate('{{Contact.LastName}}', 'Contact');
        System.assertEquals(true, r.isValid);
        System.assertEquals(0, r.errors.size());
    }

    // ── Deduplication — same tag twice ────────────────────────────────────────

    @IsTest
    static void validateTemplate_duplicateTags_validatedOnce() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate(
            '{{Section}} {{Section}}', 'Contact'
        );
        System.assertEquals(1, r.errors.size(), 'Duplicate tags should only produce one error.');
    }

    // ── validateMergeField ────────────────────────────────────────────────────

    @IsTest
    static void validateMergeField_blankInput_returnsValid() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateMergeField('', 'Contact');
        System.assertEquals(true, r.isValid);
    }

    @IsTest
    static void validateMergeField_withBraces_stripsAndValidates() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateMergeField('{{Section.TestQuery}}', 'Contact');
        System.assertEquals(true, r.isValid);
    }

    @IsTest
    static void validateMergeField_withoutBraces_validatesDirectly() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateMergeField('Flow.myVar', 'Contact');
        System.assertEquals(true, r.isValid);
    }

    @IsTest
    static void validateMergeField_invalidFlowWithBraces_addsError() {
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateMergeField('{{Flow.123bad}}', 'Contact');
        System.assertEquals(false, r.isValid);
    }

    // ── validateTag — blank tag ───────────────────────────────────────────────

    @IsTest
    static void validateTag_blankTag_noErrors() {
        MergeFieldValidator.ValidationResult r = new MergeFieldValidator.ValidationResult();
        MergeFieldValidator.validateTag('', 'Contact', r);
        System.assertEquals(0, r.errors.size());
    }

    // ── ValidationMessage ─────────────────────────────────────────────────────

    @IsTest
    static void validationMessage_constructor_setsFields() {
        MergeFieldValidator.ValidationMessage msg = new MergeFieldValidator.ValidationMessage(
            '{{Test}}', 'Some message', 'Parent'
        );
        System.assertEquals('{{Test}}', msg.tag);
        System.assertEquals('Some message', msg.message);
        System.assertEquals('Parent', msg.sourceType);
    }

    // ── All Brand attrs valid ─────────────────────────────────────────────────

    @IsTest
    static void validateTemplate_allValidBrandAttrs_noWarnings() {
        String content = '{{Brand.PrimaryColor}} {{Brand.SecondaryColor}} {{Brand.LogoUrl}} ' +
                         '{{Brand.DisplayName}} {{Brand.PhysicalAddress}} {{Brand.UnsubscribeLink}}';
        MergeFieldValidator.ValidationResult r = MergeFieldValidator.validateTemplate(content, null);
        System.assertEquals(0, r.warnings.size());
    }
}
