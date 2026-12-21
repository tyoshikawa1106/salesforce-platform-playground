/**
 * ユーザー作成アシスタント画面
 */
@IsTest
private with sharing class UserCreateAssistantFieldCatalogTest {
    private static UserCreateAssistantFieldCatalog catalog = new UserCreateAssistantFieldCatalog();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ユーザー入力項目の区分と表示順を確認
     */
    @IsTest
    static void testGetFieldGroups() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 標準画面の項目と固定ライセンス
            Map<String, String> groups = catalog.getFieldGroups();

            Assert.areEqual(
                new List<String>{ 'LastName', 'UserRoleId', 'FirstName', 'UserLicenseId', 'Alias', 'ProfileId' },
                new List<String>{
                    catalog.orderedNames[0],
                    catalog.orderedNames[1],
                    catalog.orderedNames[2],
                    catalog.orderedNames[3],
                    catalog.orderedNames[4],
                    catalog.orderedNames[5]
                }
            );
            Assert.areEqual('一般情報', groups.get('Username'));
            Assert.areEqual(groups.get('ProfileId'), groups.get('UserLicenseId'));
            Assert.areEqual('地域の設定', groups.get('TimeZoneSidKey'));
            Assert.isFalse(groups.containsKey('Id'));
            Assert.isFalse(groups.containsKey('ContactId'));

            // 暗号化項目・地理位置の親項目の表示・照会・書き込みからの除外
            groups = catalog.getFieldGroups();
            Set<String> columns = new Set<String>(
                new UserCreateAssistantService().getQueryFields(catalog.orderedNames)
            );

            Assert.isTrue(columns.contains('Username'));
            for (
                Schema.SObjectField token : User.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
                    .fields.getMap()
                    .values()
            ) {
                Schema.DescribeFieldResult field = token.getDescribe();
                if (
                    field.isEncrypted() ||
                    field.getType() == Schema.DisplayType.EncryptedString ||
                    field.getType() == Schema.DisplayType.Location
                ) {
                    Assert.isFalse(groups.containsKey(field.getName()));
                    Assert.isFalse(catalog.orderedNames.contains(field.getName()));
                    Assert.isFalse(columns.contains(field.getName()));
                }
            }
            Test.stopTest();
        }
    }

    /**
     * プロファイルは読み取り専用、上司は参照項目として入力形式を判定
     */
    @IsTest
    static void testGetInputType() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Schema.DescribeFieldResult profile = UserCreateAssistantFieldCatalog.getUserField('ProfileId');
            String fixedType = UserCreateAssistantFieldCatalog.getInputType(profile);
            String referenceType = UserCreateAssistantFieldCatalog.getInputType(User.ManagerId.getDescribe());
            Test.stopTest();
            Assert.areEqual('readonly', fixedType);
            Assert.areEqual('reference', referenceType);
            Assert.areEqual('checkbox', UserCreateAssistantFieldCatalog.getInputType(User.IsActive.getDescribe()));
            Assert.areEqual(
                'referenceId',
                UserCreateAssistantFieldCatalog.getInputType(User.DelegatedApproverId.getDescribe())
            );
            Assert.areEqual(
                'text',
                UserCreateAssistantFieldCatalog.getInputType(User.FederationIdentifier.getDescribe())
            );
        }
    }

    /**
     * 有効状態は必須、電話番号は任意と判定
     */
    @IsTest
    static void testIsRequired() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Boolean mustSelectActive = UserCreateAssistantFieldCatalog.isRequired(User.IsActive.getDescribe());
            Boolean needsPhone = UserCreateAssistantFieldCatalog.isRequired(User.Phone.getDescribe());
            Test.stopTest();
            Assert.isTrue(mustSelectActive);
            Assert.isFalse(needsPhone);
        }
    }
}