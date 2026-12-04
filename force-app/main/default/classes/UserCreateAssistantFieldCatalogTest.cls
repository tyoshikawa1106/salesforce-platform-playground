/**
 * ユーザー作成画面の標準項目・入出力条件の検証
 */
@IsTest
private with sharing class UserCreateAssistantFieldCatalogTest {

    private static UserCreateAssistantFieldCatalog catalog = new UserCreateAssistantFieldCatalog();
    private static User testUser = new User(Id = UserInfo.getUserId());

    @IsTest
    static void testGetFieldGroups() {
        System.runAs(testUser) {
            Test.startTest();
            // 標準画面の項目と固定ライセンス
            Map<String, String> groups = catalog.getFieldGroups();

            Assert.areEqual(new List<String>{'LastName', 'UserRoleId', 'FirstName', 'UserLicenseId', 'Alias', 'ProfileId'},
                new List<String>{catalog.orderedNames[0], catalog.orderedNames[1], catalog.orderedNames[2],
                    catalog.orderedNames[3], catalog.orderedNames[4], catalog.orderedNames[5]}, '一般情報の先頭は標準画面の行順');
            Assert.areEqual('一般情報', groups.get('Username'), 'ユーザー名を基本情報に表示');
            Assert.areEqual(groups.get('ProfileId'), groups.get('UserLicenseId'), 'プロファイルとライセンスを同じ区分に表示');
            Assert.areEqual('地域の設定', groups.get('TimeZoneSidKey'), '地域関連の項目をまとめる');
            Assert.isFalse(groups.containsKey('Id'), 'レコード ID はフォーム項目に含めない');
            Assert.isFalse(groups.containsKey('ContactId'), '取引先責任者 ID は表示・保存の対象外');

            // 暗号化項目・地理位置の親項目の表示・照会・書き込みからの除外
            groups = catalog.getFieldGroups();
            Set<String> columns = new Set<String>(new UserCreateAssistantService().getQueryFields(catalog.orderedNames));

            Assert.isTrue(columns.contains('Username'), '通常のユーザー項目は引き続き取得');
            for (Schema.SObjectField token : User.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).fields.getMap().values()) {
                Schema.DescribeFieldResult field = token.getDescribe();
                if (field.isEncrypted() || field.getType() == Schema.DisplayType.EncryptedString || field.getType() == Schema.DisplayType.Location) {
                    Assert.isFalse(groups.containsKey(field.getName()), '入力項目から除外');
                    Assert.isFalse(catalog.orderedNames.contains(field.getName()), 'フォームの両列から除外');
                    Assert.isFalse(columns.contains(field.getName()), 'コピー元を読む SOQL から除外');
                }
            }
            Test.stopTest();
        }
    }

    /**
     * 固定項目と参照先・任意の標準項目の編集条件を識別
     */
    @IsTest
    static void testGetInputType() {
        System.runAs(testUser) {
            Test.startTest();
            Schema.DescribeFieldResult profile = UserCreateAssistantFieldCatalog.getUserField('ProfileId');
            String fixedType = UserCreateAssistantFieldCatalog.getInputType(profile);
            String referenceType = UserCreateAssistantFieldCatalog.getInputType(User.ManagerId.getDescribe());
            Test.stopTest();
            Assert.areEqual('readonly', fixedType, 'プロファイルは固定');
            Assert.areEqual('reference', referenceType, '上司はユーザーを参照');
            Assert.areEqual('checkbox', UserCreateAssistantFieldCatalog.getInputType(User.IsActive.getDescribe()), '有効はチェックボックス');
            Assert.areEqual('referenceId', UserCreateAssistantFieldCatalog.getInputType(User.DelegatedApproverId.getDescribe()), '代理承認者は複数の参照先を ID で指定');
            Assert.areEqual('text', UserCreateAssistantFieldCatalog.getInputType(User.FederationIdentifier.getDescribe()), 'SAML 統合 ID はテキストで入力');
        }
    }

    /**
     * 固定項目と参照先・任意の標準項目の編集条件を識別
     */
    @IsTest
    static void testIsRequired() {
        System.runAs(testUser) {
            Test.startTest();
            Boolean mustSelectActive = UserCreateAssistantFieldCatalog.isRequired(User.IsActive.getDescribe());
            Boolean needsPhone = UserCreateAssistantFieldCatalog.isRequired(User.Phone.getDescribe());
            Test.stopTest();
            Assert.isTrue(mustSelectActive, '有効状態は新規側で選択する');
            Assert.isFalse(needsPhone, '任意の標準項目を必須にしない');
        }
    }
}