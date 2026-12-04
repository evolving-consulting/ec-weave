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

    /**
     * A runtime sender: Standard User with Weave_User only.
     *
     * The difference from insertTestUser() that tests rely on is what this user does NOT have.
     * Weave_Builder_Access grants the DCE_Bulk_Send custom permission, so the admin test user
     * can never exercise a gate that is supposed to stop an ordinary sender.
     */
    public static User insertRuntimeUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias             = 'wvuser',
            Email             = 'weavetestuser@example.com',
            EmailEncodingKey  = 'UTF-8',
            FirstName         = 'Weave',
            LastName          = 'TestUser',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey      = 'en_US',
            ProfileId         = p.Id,
            TimeZoneSidKey    = 'America/Los_Angeles',
            UserName          = 'weavetestuser' + Crypto.getRandomInteger() + '@example.com.invalid'
        );
        insert u;
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'Weave_User' LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        return u;
    }

    public static User getRuntimeUser() {
        return [SELECT Id FROM User WHERE Alias = 'wvuser' AND IsActive = true LIMIT 1];
    }

    /**
     * A profile with no object access, for tests that need a user who cannot edit a record.
     *
     * 'Read Only' is absent from some org shapes (it is missing from this project's Developer
     * Edition scratch org), so fall back to 'Minimum Access - Salesforce' and finally to any
     * standard profile rather than letting the query throw.
     */
    public static Profile restrictedProfile() {
        for (String name : new List<String>{ 'Read Only', 'Minimum Access - Salesforce' }) {
            List<Profile> found = [SELECT Id FROM Profile WHERE Name = :name LIMIT 1];
            if (!found.isEmpty()) return found[0];
        }
        return [SELECT Id FROM Profile WHERE UserType = 'Standard' ORDER BY Name LIMIT 1];
    }
}
