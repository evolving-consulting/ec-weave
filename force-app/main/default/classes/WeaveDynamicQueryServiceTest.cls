@SuppressWarnings('PMD.ApexDoc,PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveDynamicQueryServiceTest {

    @TestSetup
    static void makeData() {
        WeaveTestHelper.insertTestUser();
    }

    // ── Object / field validation ────────────────────────────────────────────

    @IsTest
    static void isValidObject_coversValidInvalidAndUnsafeNames() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            Assert.isTrue(GenericDynamicQueryService.isValidObject('Account'));
            Assert.isFalse(GenericDynamicQueryService.isValidObject('Not_A_Real_Object__c'));
            Assert.isFalse(GenericDynamicQueryService.isValidObject(null));
            Assert.isFalse(GenericDynamicQueryService.isValidObject('   '));
            Assert.isFalse(GenericDynamicQueryService.isValidObject('Account; DELETE'));
            Test.stopTest();
        }
    }

    @IsTest
    static void assertValidObject_throwsForInvalidAndPassesForValid() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            GenericDynamicQueryService.assertValidObject('Account');
            Boolean thrown = false;
            try {
                GenericDynamicQueryService.assertValidObject('Not_A_Real_Object__c');
            } catch (AuraHandledException e) {
                thrown = true;
            }
            Test.stopTest();
            Assert.isTrue(thrown, 'Unknown object must be rejected.');
        }
    }

    @IsTest
    static void isValidField_coversValidInvalidAndUnsafeNames() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            Assert.isTrue(GenericDynamicQueryService.isValidField('Account', 'Name'));
            Assert.isFalse(GenericDynamicQueryService.isValidField('Account', 'NotAField__c'));
            Assert.isFalse(GenericDynamicQueryService.isValidField('Not_A_Real_Object__c', 'Name'));
            Assert.isFalse(GenericDynamicQueryService.isValidField('Account', null));
            Assert.isFalse(GenericDynamicQueryService.isValidField('Account', ''));
            Assert.isFalse(GenericDynamicQueryService.isValidField('Account', 'Owner.Name'));
            Assert.isFalse(GenericDynamicQueryService.isValidField('Account', 'Name; DROP'));
            Test.stopTest();
        }
    }

    @IsTest
    static void assertValidField_throwsForInvalidAndPassesForValid() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            GenericDynamicQueryService.assertValidField('Account', 'Name');
            Boolean thrown = false;
            try {
                GenericDynamicQueryService.assertValidField('Account', 'NotAField__c');
            } catch (AuraHandledException e) {
                thrown = true;
            }
            Test.stopTest();
            Assert.isTrue(thrown, 'Unknown field must be rejected.');
        }
    }

    @IsTest
    static void isValidFieldPath_coversRelationshipTraversalAndRejections() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            Assert.isTrue(GenericDynamicQueryService.isValidFieldPath('Contact', 'LastName'));
            Assert.isTrue(GenericDynamicQueryService.isValidFieldPath('Contact', 'Account.Name'));
            Assert.isFalse(GenericDynamicQueryService.isValidFieldPath('Contact', 'Account.NotAField__c'));
            Assert.isFalse(GenericDynamicQueryService.isValidFieldPath('Contact', 'NotARelationship__r.Name'));
            Assert.isFalse(GenericDynamicQueryService.isValidFieldPath('Contact', 'Name FROM Account'));
            Assert.isFalse(GenericDynamicQueryService.isValidFieldPath('Contact', 'Account.Name;DELETE'));
            Assert.isFalse(GenericDynamicQueryService.isValidFieldPath('Contact', 'Account.OR'));
            Assert.isFalse(GenericDynamicQueryService.isValidFieldPath('Contact', null));
            Assert.isFalse(GenericDynamicQueryService.isValidFieldPath('Contact', ' '));
            Assert.isFalse(GenericDynamicQueryService.isValidFieldPath('Not_A_Real_Object__c', 'Name'));
            Test.stopTest();
        }
    }

    @IsTest
    static void assertValidFieldPath_throwsForInvalidPath() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Test.startTest();
            GenericDynamicQueryService.assertValidFieldPath('Contact', 'Account.Name');
            Boolean thrown = false;
            try {
                GenericDynamicQueryService.assertValidFieldPath('Contact', 'Account.Bogus__c');
            } catch (AuraHandledException e) {
                thrown = true;
            }
            Test.stopTest();
            Assert.isTrue(thrown, 'Invalid field path must be rejected.');
        }
    }

    // ── queryRecordById ──────────────────────────────────────────────────────

    @IsTest
    static void queryRecordById_returnsRecordWithRelationshipFields() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Account account = new Account(Name = 'Parent Co');
            insert account;
            Contact contact = new Contact(LastName = 'Smith', AccountId = account.Id);
            insert contact;

            Test.startTest();
            SObject result = GenericDynamicQueryService.queryRecordById(
                'Contact', contact.Id, new Set<String>{ 'LastName', 'Account.Name', '', null }
            );
            Test.stopTest();

            Assert.areEqual('Smith', result.get('LastName'));
            Assert.areEqual('Parent Co', result.getSObject('Account').get('Name'));
        }
    }

    @IsTest
    static void queryRecordById_withNullFieldSetReturnsIdOnlyRecord() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Account account = new Account(Name = 'Only Id');
            insert account;

            Test.startTest();
            SObject result = GenericDynamicQueryService.queryRecordById('Account', account.Id, null);
            Test.stopTest();

            Assert.areEqual(account.Id, result.Id);
        }
    }

    @IsTest
    static void queryRecordById_throwsForNullIdMissingRecordAndBadField() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Account account = new Account(Name = 'Exists');
            insert account;
            Id missingId = Id.valueOf('001000000000001AAA');

            Boolean nullIdThrown = false;
            Boolean missingThrown = false;
            Boolean badFieldThrown = false;
            Boolean badObjectThrown = false;

            Test.startTest();
            try {
                GenericDynamicQueryService.queryRecordById('Account', null, new Set<String>{ 'Name' });
            } catch (AuraHandledException e) {
                nullIdThrown = true;
            }
            try {
                GenericDynamicQueryService.queryRecordById('Account', missingId, new Set<String>{ 'Name' });
            } catch (AuraHandledException e) {
                missingThrown = true;
            }
            try {
                GenericDynamicQueryService.queryRecordById('Account', account.Id, new Set<String>{ 'Bogus__c' });
            } catch (AuraHandledException e) {
                badFieldThrown = true;
            }
            try {
                GenericDynamicQueryService.queryRecordById('Bogus__c', account.Id, new Set<String>{ 'Name' });
            } catch (AuraHandledException e) {
                badObjectThrown = true;
            }
            Test.stopTest();

            Assert.isTrue(nullIdThrown, 'Null Id must be rejected.');
            Assert.isTrue(missingThrown, 'Missing record must be rejected.');
            Assert.isTrue(badFieldThrown, 'Invalid field path must be rejected.');
            Assert.isTrue(badObjectThrown, 'Invalid object must be rejected.');
        }
    }

    // ── queryChildRecords ────────────────────────────────────────────────────

    private static Account insertParentWithContacts() {
        Account account = new Account(Name = 'Test Account');
        insert account;
        insert new List<Contact>{
            new Contact(FirstName = 'Jane', LastName = 'Smith', Email = 'jane@example.com', AccountId = account.Id, DoNotCall = true),
            new Contact(FirstName = 'Alan', LastName = 'Jones', Email = 'alan@example.com', AccountId = account.Id, DoNotCall = false),
            new Contact(FirstName = 'Zed', LastName = 'Adams', AccountId = account.Id, DoNotCall = false)
        };
        return account;
    }

    @IsTest
    static void queryChildRecords_appliesEqualityFilterAndSort() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Account account = insertParentWithContacts();

            Test.startTest();
            List<SObject> filtered = GenericDynamicQueryService.queryChildRecords(
                'Contact', 'AccountId', account.Id,
                new Set<String>{ 'FirstName', 'LastName', 'Email' },
                'LastName', 'ASC', 'LastName = \'Smith\''
            );
            List<SObject> descending = GenericDynamicQueryService.queryChildRecords(
                'Contact', 'AccountId', account.Id,
                new Set<String>{ 'LastName' }, 'LastName', 'desc', null
            );
            List<SObject> defaultSort = GenericDynamicQueryService.queryChildRecords(
                'Contact', 'AccountId', account.Id,
                new Set<String>{ 'LastName' }, null, null, null
            );
            Test.stopTest();

            Assert.areEqual(1, filtered.size());
            Assert.areEqual('Smith', filtered[0].get('LastName'));
            Assert.areEqual(3, descending.size());
            Assert.areEqual('Smith', descending[0].get('LastName'), 'DESC must put Smith first.');
            Assert.areEqual(3, defaultSort.size());
        }
    }

    @IsTest
    static void queryChildRecords_supportsNullLiteralFilter() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Account account = insertParentWithContacts();

            Test.startTest();
            List<SObject> result = GenericDynamicQueryService.queryChildRecords(
                'Contact', 'AccountId', account.Id, new Set<String>{ 'LastName' }, null, null, 'Email = null'
            );
            Test.stopTest();

            Assert.areEqual(1, result.size());
            Assert.areEqual('Adams', result[0].get('LastName'));
        }
    }

    @IsTest
    static void queryChildRecords_supportsMultipleAndFilters() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Account account = insertParentWithContacts();

            Test.startTest();
            List<SObject> result = GenericDynamicQueryService.queryChildRecords(
                'Contact', 'AccountId', account.Id, new Set<String>{ 'LastName' }, null, null, 'Email = null and LastName = \'Adams\''
            );
            Test.stopTest();

            Assert.areEqual(1, result.size());
            Assert.areEqual('Adams', result[0].get('LastName'));
        }
    }

    @IsTest
    static void queryChildRecords_supportsNumericLiteralFilter() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Account parent = new Account(Name = 'Parent');
            insert parent;
            insert new List<Account>{
                new Account(Name = 'Child A', ParentId = parent.Id, NumberOfEmployees = 10),
                new Account(Name = 'Child B', ParentId = parent.Id, NumberOfEmployees = 20)
            };

            Test.startTest();
            List<SObject> result = GenericDynamicQueryService.queryChildRecords(
                'Account', 'ParentId', parent.Id, new Set<String>{ 'Name' }, null, null, 'NumberOfEmployees = 10'
            );
            Test.stopTest();

            Assert.areEqual(1, result.size());
            Assert.areEqual('Child A', result[0].get('Name'));
        }
    }

    @IsTest
    static void queryChildRecords_rejectsUnsafeFilters() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Account account = insertParentWithContacts();
            List<String> unsafeFilters = new List<String>{
                'LastName = \'Smith\' OR Email != null',
                '(LastName = \'Smith\')',
                'LastName = \'Smith\'; DELETE',
                'LastName = :x',
                'LastName = \'a\', Email = \'b\'',
                'LastName = \'a\' -- comment',
                'LastName = \'a\' /* c */',
                'LastName = \'a\\\'',
                'SELECT Id FROM Contact',
                'LastName == \'Smith\'',
                'LastName',
                '= \'Smith\'',
                'LastName = Smith',
                'LastName = \'bad<char>\'',
                'LastName = ',
                'Bogus__c = \'x\''
            };

            Integer rejected = 0;
            Test.startTest();
            for (String filter : unsafeFilters) {
                try {
                    GenericDynamicQueryService.queryChildRecords(
                        'Contact', 'AccountId', account.Id, new Set<String>{ 'Email' }, null, null, filter
                    );
                } catch (AuraHandledException e) {
                    rejected++;
                }
            }
            Test.stopTest();

            Assert.areEqual(unsafeFilters.size(), rejected, 'Every unsafe or malformed filter must be rejected.');
        }
    }

    @IsTest
    static void queryChildRecords_rejectsBadSortLookupAndInputs() {
        System.runAs(WeaveTestHelper.getTestUser()) {
            Account account = insertParentWithContacts();
            Integer rejected = 0;

            Test.startTest();
            try {
                GenericDynamicQueryService.queryChildRecords(
                    'Contact', 'AccountId', account.Id, new Set<String>{ 'Email' }, 'LastName', 'SIDEWAYS', null);
            } catch (AuraHandledException e) {
                rejected++;
            }
            try {
                GenericDynamicQueryService.queryChildRecords(
                    'Contact', 'AccountId', account.Id, new Set<String>{ 'Email' }, 'Bogus__c', 'ASC', null);
            } catch (AuraHandledException e) {
                rejected++;
            }
            try {
                GenericDynamicQueryService.queryChildRecords(
                    'Contact', 'LastName', account.Id, new Set<String>{ 'Email' }, null, null, null);
            } catch (AuraHandledException e) {
                rejected++;
            }
            try {
                GenericDynamicQueryService.queryChildRecords(
                    'Contact', 'AccountId', null, new Set<String>{ 'Email' }, null, null, null);
            } catch (AuraHandledException e) {
                rejected++;
            }
            try {
                GenericDynamicQueryService.queryChildRecords(
                    'Bogus__c', 'AccountId', account.Id, new Set<String>{ 'Email' }, null, null, null);
            } catch (AuraHandledException e) {
                rejected++;
            }
            try {
                GenericDynamicQueryService.queryChildRecords(
                    'Contact', 'Bogus__c', account.Id, new Set<String>{ 'Email' }, null, null, null);
            } catch (AuraHandledException e) {
                rejected++;
            }
            Test.stopTest();

            Assert.areEqual(6, rejected, 'Each invalid input must raise AuraHandledException.');
        }
    }
}
