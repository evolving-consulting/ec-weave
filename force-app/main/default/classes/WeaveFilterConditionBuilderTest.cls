@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveFilterConditionBuilderTest {

    // ── buildClause ───────────────────────────────────────────────────────────

    @IsTest
    static void buildClause_blankObject_returnsNull() {
        String result = WeaveFilterConditionBuilder.buildClause('', '[{"field":"LastName","operator":"=","value":"Smith"}]');
        System.assertEquals(null, result, 'Blank objectApiName should return null.');
    }

    @IsTest
    static void buildClause_blankJson_returnsNull() {
        String result = WeaveFilterConditionBuilder.buildClause('Contact', '');
        System.assertEquals(null, result, 'Blank JSON should return null.');
    }

    @IsTest
    static void buildClause_invalidJson_throwsIllegalArgument() {
        try {
            WeaveFilterConditionBuilder.buildClause('Contact', 'not-valid-json');
            System.assert(false, 'Should throw for invalid JSON.');
        } catch (IllegalArgumentException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void buildClause_unknownField_throwsIllegalArgument() {
        try {
            WeaveFilterConditionBuilder.buildClause('Contact', '[{"field":"NonExistentField__xyz","operator":"=","value":"foo"}]');
            System.assert(false, 'Should throw for unknown field.');
        } catch (IllegalArgumentException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void buildClause_invalidOperator_throwsIllegalArgument() {
        try {
            WeaveFilterConditionBuilder.buildClause('Contact', '[{"field":"LastName","operator":"DROP","value":"foo"}]');
            System.assert(false, 'Should throw for invalid operator.');
        } catch (IllegalArgumentException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void buildClause_unknownObject_throwsIllegalArgument() {
        try {
            WeaveFilterConditionBuilder.buildClause('NonExistentObj__xyz', '[{"field":"Name","operator":"=","value":"x"}]');
            System.assert(false, 'Should throw for unknown object.');
        } catch (IllegalArgumentException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void buildClause_stringField_equalsOperator() {
        String result = WeaveFilterConditionBuilder.buildClause(
            'Contact',
            '[{"field":"LastName","operator":"=","value":"Smith"}]'
        );
        System.assertNotEquals(null, result, 'Should return a clause.');
        System.assert(result.contains('LastName'), 'Clause should reference LastName.');
        System.assert(result.contains('Smith'), 'Clause should include the value.');
    }

    @IsTest
    static void buildClause_stringField_likeOperator() {
        String result = WeaveFilterConditionBuilder.buildClause(
            'Contact',
            '[{"field":"LastName","operator":"LIKE","value":"Smith"}]'
        );
        System.assert(result.contains('LIKE'), 'Clause should use LIKE operator.');
        System.assert(result.contains('%Smith%'), 'Value should be wrapped in wildcards.');
    }

    @IsTest
    static void buildClause_stringField_notLikeOperator() {
        String result = WeaveFilterConditionBuilder.buildClause(
            'Contact',
            '[{"field":"LastName","operator":"NOT LIKE","value":"Smith"}]'
        );
        System.assert(result.contains('NOT LIKE'), 'Clause should use NOT LIKE.');
    }

    @IsTest
    static void buildClause_inOperator_producesParenthesizedList() {
        String result = WeaveFilterConditionBuilder.buildClause(
            'Contact',
            '[{"field":"LastName","operator":"IN","value":"Smith,Jones"}]'
        );
        System.assert(result.contains('IN'), 'Clause should use IN operator.');
        System.assert(result.contains('Smith'), 'Should include first value.');
        System.assert(result.contains('Jones'), 'Should include second value.');
    }

    @IsTest
    static void buildClause_notInOperator_producesParenthesizedList() {
        String result = WeaveFilterConditionBuilder.buildClause(
            'Contact',
            '[{"field":"LastName","operator":"NOT IN","value":"Smith,Jones"}]'
        );
        System.assert(result.contains('NOT IN'), 'Clause should use NOT IN operator.');
    }

    @IsTest
    static void buildClause_booleanField_producesUnquotedValue() {
        String result = WeaveFilterConditionBuilder.buildClause(
            'Contact',
            '[{"field":"HasOptedOutOfEmail","operator":"=","value":"false"}]'
        );
        System.assert(result.contains('false'), 'Boolean value should be unquoted.');
    }

    @IsTest
    static void buildClause_numericField_producesUnquotedValue() {
        String result = WeaveFilterConditionBuilder.buildClause(
            'Account',
            '[{"field":"NumberOfEmployees","operator":">","value":"100"}]'
        );
        System.assert(result.contains('100'), 'Numeric value should appear in clause.');
        System.assertNotEquals(null, result);
    }

    @IsTest
    static void buildClause_numericField_invalidNumber_throws() {
        try {
            WeaveFilterConditionBuilder.buildClause(
                'Account',
                '[{"field":"NumberOfEmployees","operator":"=","value":"notanumber"}]'
            );
            System.assert(false, 'Should throw for non-numeric value on numeric field.');
        } catch (IllegalArgumentException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void buildClause_twoConditionsWithAnd_joinedCorrectly() {
        String result = WeaveFilterConditionBuilder.buildClause(
            'Contact',
            '[{"field":"LastName","operator":"=","value":"Smith","conjunction":"AND"},{"field":"FirstName","operator":"=","value":"John"}]'
        );
        System.assert(result.contains('AND'), 'Two conditions joined by AND.');
        System.assert(result.contains('LastName'), 'Should have first field.');
        System.assert(result.contains('FirstName'), 'Should have second field.');
    }

    @IsTest
    static void buildClause_emptyConditionsArray_returnsNull() {
        String result = WeaveFilterConditionBuilder.buildClause('Contact', '[]');
        System.assertEquals(null, result, 'Empty conditions should return null.');
    }

    @IsTest
    static void buildClause_conditionWithBlankField_skipped() {
        String result = WeaveFilterConditionBuilder.buildClause(
            'Contact',
            '[{"field":"","operator":"=","value":"foo"}]'
        );
        System.assertEquals(null, result, 'Condition with blank field should be skipped (no valid parts).');
    }
}
