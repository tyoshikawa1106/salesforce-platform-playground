/**
 * ユーザー作成アシスタント画面
 */
@IsTest
private with sharing class UserCreateAssistantSelectorTest {

    private static UserCreateAssistantSelector selector = new UserCreateAssistantSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 実行中の管理者に適用される設定参照・ユーザー管理権限を照会
     */
    @IsTest
    static void testGetPermissions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<UserPermissionAccess> permissions = selector.getPermissions();
            Test.stopTest();
            Assert.areEqual(1, permissions.size());
            Assert.isTrue(permissions[0].PermissionsViewSetup);
            Assert.isTrue(permissions[0].PermissionsManageUsers);
        }
    }

    /**
     * 取引先責任者の有無にかかわらず社外ライセンスを候補から除く
     */
    @IsTest
    static void testSelectSourceProfiles() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Set<Id> allowed = new Map<Id, Profile>(selector.selectSourceProfiles()).keySet();
            Test.stopTest();
            Assert.isTrue(allowed.contains(UserInfo.getProfileId()));
            List<Profile> otherProfiles = [
                SELECT
                     Id
                    ,UserLicense.LicenseDefinitionKey
                FROM
                    Profile
                WHERE
                    UserType != 'Standard'
            ];
            for (Profile item : otherProfiles) {
                Assert.areEqual(item.UserLicense.LicenseDefinitionKey == 'CSN_User', allowed.contains(item.Id));
            }
        }
    }

    /**
     * 選択されたユーザーの表示に必要な項目だけを取得
     */
    @IsTest
    static void testGetUsers() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 表示項目と保存に必要な固定項目を同じユーザーから取得
            List<User> display = selector.getUsers(testAdminUser.Id, new List<String>{ 'Id', 'Username' });

            Assert.areEqual(1, display.size());
            Assert.areEqual(UserInfo.getUserName(), display[0].Username);

            // ユーザー・参照項目未指定時の照会省略
            Assert.isTrue(selector.getUsers(null, new List<String>{ 'Id' }).isEmpty());
            Assert.isTrue(selector.getUsers(testAdminUser.Id, new List<String>()).isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 保存要求に対応するコピー元のユーザーとプロファイルを取得
     */
    @IsTest
    static void testGetSourceForSave() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 表示項目と保存に必要な固定項目を同じユーザーから取得
            List<User> saveSource = selector.getSourceForSave(testAdminUser.Id);

            Assert.areEqual(1, saveSource.size());
            Assert.areEqual(testAdminUser.Id, saveSource[0].Id);
            Assert.areEqual(UserInfo.getProfileId(), saveSource[0].ProfileId);

            // ユーザー・参照項目未指定時の照会省略
            Assert.isTrue(selector.getSourceForSave(null).isEmpty());
            Test.stopTest();
        }
    }

    /**
     * ユーザー・参照項目未指定時の照会省略
     */
    @IsTest
    static void testGetAssignments1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isTrue(selector.getAssignments(null).isEmpty());
            Assert.areEqual(0, Limits.getQueries());
            Test.stopTest();
        }
    }

    /**
     * 元ユーザーの直接割り当てだけを取得
     */
    @IsTest
    static void testGetAssignments2() {
        System.runAs(testAdminUser) {
            User source = new User(
                ProfileId = UserInfo.getProfileId(), Alias = 'ucatest', LastName = '割り当て照会元',
                Email = 'owner@example.com', Username = EncodingUtil.convertToHex(Crypto.generateAesKey(128)) + '@example.com',
                TimeZoneSidKey = 'Asia/Tokyo', LocaleSidKey = UserInfo.getLocale(),
                LanguageLocaleKey = UserInfo.getLanguage(), EmailEncodingKey = 'UTF-8'
            );
            insert source;
            PermissionSet direct = new PermissionSet(Name = 'UserCreateSelectorDirect', Label = '照会試験');
            insert direct;
            insert new PermissionSetAssignment(AssigneeId = source.Id, PermissionSetId = direct.Id);
            Test.startTest();
            List<PermissionSetAssignment> assigned = selector.getAssignments(source.Id);
            Test.stopTest();
            Assert.areEqual(1, assigned.size());
            Assert.areEqual(direct.Id, assigned[0].PermissionSetId);
        }
    }

    /**
     * 未入力のユーザー名では照会せず既存のユーザー名だけを重複と判定
     */
    @IsTest
    static void testIsUsernameInUse() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Integer before = Limits.getQueries();
            Assert.isFalse(selector.isUsernameInUse('  '));
            Assert.isFalse(selector.isUsernameInUse(null));
            Assert.areEqual(before, Limits.getQueries());
            Assert.isTrue(selector.isUsernameInUse(UserInfo.getUserName()));
            Test.stopTest();
        }
    }
}