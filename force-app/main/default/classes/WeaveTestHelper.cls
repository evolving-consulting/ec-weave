@SuppressWarnings('PMD.ApexDoc')
@IsTest
public class WeaveTestHelper {

    public static User insertTestUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        User u = new User(
            Alias             = 'wvadmin',
            Email             = 'weavetestadmin@example.com',
            EmailEncodingKey  = 'UTF-8',
            FirstName         = 'Weave',
            LastName          = 'TestAdmin',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey      = 'en_US',
            ProfileId         = p.Id,
            TimeZoneSidKey    = 'America/Los_Angeles',
            UserName          = 'weavetestadmin' + Crypto.getRandomInteger() + '@example.com.invalid'
        );
        insert u;
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'Weave_Builder_Access' LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        return u;
    }

    public static User getTestUser() {
        return [SELECT Id FROM User WHERE Alias = 'wvadmin' AND IsActive = true LIMIT 1];
    }
}
