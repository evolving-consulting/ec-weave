@SuppressWarnings('PMD.MethodNamingConventions,PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class WeaveReplyToResolverTest {

    @IsTest
    static void literalAddress_returnedTrimmed() {
        System.assertEquals('help@example.com',
            WeaveReplyToResolver.resolve('  help@example.com ', null, AccessLevel.USER_MODE), 'Literal passes through');
        System.assertEquals(null,
            WeaveReplyToResolver.resolve('not-an-email', null, AccessLevel.USER_MODE), 'Invalid literal is dropped');
        System.assertEquals(null,
            WeaveReplyToResolver.resolve('', null, AccessLevel.USER_MODE), 'Blank resolves to null');
    }

    @IsTest
    static void ownerTag_resolvesOwnerEmail() {
        Account a = new Account(Name = 'Reply Owner');
        insert a;
        Test.startTest();
        String v = WeaveReplyToResolver.resolve('{{Parent.Owner.Email}}', a.Id, AccessLevel.USER_MODE);
        Test.stopTest();
        System.assertEquals(UserInfo.getUserEmail().toLowerCase(), v.toLowerCase(), 'Owner email resolved');
    }

    @IsTest
    static void emailFieldTag_resolvesFieldAndRelationshipPath() {
        Account a = new Account(Name = 'Reply Acc');
        insert a;
        Contact c = new Contact(LastName = 'Reply', Email = 'contact@example.com', AccountId = a.Id);
        insert c;
        System.assertEquals('contact@example.com',
            WeaveReplyToResolver.resolve('{{Parent.Email}}', c.Id, AccessLevel.USER_MODE), 'Direct field');
        System.assertEquals(UserInfo.getUserEmail().toLowerCase(),
            WeaveReplyToResolver.resolve('{{ Parent.Account.Owner.Email }}', c.Id, AccessLevel.SYSTEM_MODE).toLowerCase(),
            'Relationship path');
    }

    @IsTest
    static void badTagOrValue_returnsNullWithoutThrowing() {
        Account a = new Account(Name = 'Reply Bad');
        insert a;
        System.assertEquals(null,
            WeaveReplyToResolver.resolve('{{Parent.Name}}', a.Id, AccessLevel.USER_MODE), 'Non-email value dropped');
        System.assertEquals(null,
            WeaveReplyToResolver.resolve('{{Parent.No_Such_Field__c}}', a.Id, AccessLevel.USER_MODE), 'Bad field swallowed');
        System.assertEquals(null,
            WeaveReplyToResolver.resolve('{{Parent.Owner.Email}}', null, AccessLevel.USER_MODE), 'No record');
        Contact c = new Contact(LastName = 'NoEmail');
        insert c;
        System.assertEquals(null,
            WeaveReplyToResolver.resolve('{{Parent.Email}}', c.Id, AccessLevel.USER_MODE), 'Blank field');
    }

    @IsTest
    static void validate_messages() {
        System.assertEquals(null, WeaveReplyToResolver.validate(null), 'Blank ok');
        System.assertEquals(null, WeaveReplyToResolver.validate('a@b.co'), 'Email ok');
        System.assertEquals(null, WeaveReplyToResolver.validate('{{Parent.Owner.Email}}'), 'Tag ok');
        System.assertNotEquals(null, WeaveReplyToResolver.validate('nope'), 'Bad email');
        System.assertNotEquals(null, WeaveReplyToResolver.validate('{{Owner.Email}}'), 'Non-parent tag');
        System.assertNotEquals(null, WeaveReplyToResolver.validate('{{Parent.Email}} x'), 'Extra text');
    }
}
