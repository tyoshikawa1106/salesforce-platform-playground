/**
 * ユーザー作成フォームの表示・入力と割り当ての検証
 */
@IsTest
private with sharing class UserCreateAssistantServiceTest {

    private static UserCreateAssistantService service = new UserCreateAssistantService();
    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 権限未取得・システム権限不足時の利用拒否
     */
    @IsTest
    static void testRequireAccess() {

        System.runAs(testUser) {
            Test.startTest();
            Assert.areEqual('利用権限の確認：実行ユーザーのシステム権限を取得できませんでした。', getAccessError(new List<UserPermissionAccess>()), '取得失敗を表示');
            for (Boolean manageUsers : new List<Boolean>{ false, true }) {
                Map<String, Boolean> flags = new Map<String, Boolean>{ 'PermissionsViewSetup' => false, 'PermissionsManageUsers' => manageUsers };
                UserPermissionAccess current = (UserPermissionAccess) JSON.deserialize(JSON.serialize(flags), UserPermissionAccess.class);
                Assert.areEqual('利用権限の確認：「設定・定義を参照」権限が必要です。', getAccessError(new List<UserPermissionAccess>{ current }), '設定参照を先に確認');
            }
            UserPermissionAccess missingManageUsers = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsViewSetup":true,"PermissionsManageUsers":false}', UserPermissionAccess.class);
            Assert.areEqual('利用権限の確認：「ユーザーの管理」権限が必要です。', getAccessError(new List<UserPermissionAccess>{ missingManageUsers }), 'ユーザー管理を確認');
            Test.stopTest();
        }

    }

    /**
     * アクセス拒否理由の取得
     * @param permissions 実行ユーザーの権限情報
     * @return アクセス拒否理由
     */
    private static String getAccessError(List<UserPermissionAccess> permissions) {
        try {
            service.requireAccess(permissions);
            return null;
        } catch (AuraHandledException expected) {
            return expected.getMessage();
        }
    }

    /**
     * ライセンス・ロール・プロファイルとコピー元の表示値を保持
     */
    @IsTest
    static void testCreateForm1() {
        User source = new User(Id = testUser.Id, ProfileId = UserInfo.getProfileId(), LastName = '表示テスト', LocaleSidKey = 'ja_JP');
        Profile profile = (Profile)JSON.deserialize('{"Name":"試験プロファイル","UserLicense":{"Name":"試験ライセンス"}}', Profile.class);
        source.putSObject('Profile', profile);

        System.runAs(testUser) {
            Test.startTest();
            UserCreateAssistantFieldCatalog catalog = new UserCreateAssistantFieldCatalog();
            Map<String, String> groups = catalog.getFieldGroups();
            UserCreateAssistantWrapper form = service.createForm(groups, catalog.orderedNames, new List<User>{ source });
            Test.stopTest();
            Map<String, Map<String, Object>> byName = new Map<String, Map<String, Object>>();
            List<String> leadingNames = new List<String>();
            Set<String> namesToCheck = new Set<String>{ 'Username', 'Email', 'Alias', 'LastName', 'FirstName' };
            for (Map<String, Object> field : form.fields) {
                String apiName = (String)field.get('apiName');
                byName.put(apiName, field);
                if (namesToCheck.contains(apiName)) {
                    leadingNames.add(apiName);
                }
            }
            Assert.areEqual(new List<String>{ 'LastName', 'FirstName', 'Alias', 'Email', 'Username' }, leadingNames, '基本情報を標準画面の順序で表示');
            Assert.areEqual(true, byName.get('Username').get('compareUnique'), 'ユーザー名の一致を通知する');
            Assert.areEqual(true, byName.get('CommunityNickname').get('compareUnique'), 'ニックネームの一致を通知する');
            Assert.areEqual(false, byName.get('Email').get('compareUnique'), 'メールの一致は許容する');
            Assert.areEqual(source.LastName, byName.get('LastName').get('value'), 'コピー元の値を参照欄に渡す');
            Assert.areEqual('試験ライセンス', byName.get('UserLicenseId').get('displayValue'), '参照先のライセンス名を表示');
            Assert.areEqual('試験プロファイル', byName.get('ProfileId').get('displayValue'), '参照先のプロファイル名を表示');
            for (String locked : new List<String>{ 'ProfileId', 'UserRoleId', 'UserLicenseId' }) {
                Assert.isNotNull(byName.get(locked), '固定項目も参照欄に表示する: ' + locked);
                Assert.areEqual(false, byName.get(locked).get('canCreate'), '固定項目を新規側で編集できない: ' + locked);
                Assert.areEqual(false, byName.get(locked).get('canUpdate'), '固定項目を元の利用者についても編集できない: ' + locked);
            }
        }
    }

    /**
     * ライセンス・ロール・プロファイルとコピー元の表示値を保持
     */
    @IsTest
    static void testGetQueryFields() {
        System.runAs(testUser) {
            UserCreateAssistantFieldCatalog catalog = new UserCreateAssistantFieldCatalog();
            catalog.getFieldGroups();
            Test.startTest();
            List<String> queryFields = service.getQueryFields(catalog.orderedNames);
            Test.stopTest();
            Assert.isTrue(queryFields.contains('LastName'), 'コピー元の姓を取得対象に含める');
        }
    }

    /**
     * 取引先責任者に紐づくユーザーのコピー元指定の拒否
     */
    @IsTest
    static void testCreateForm2() {
        List<User> sources = new List<User>{new User(Id = sampleId(User.SObjectType), ContactId = sampleId(Contact.SObjectType))};
        System.runAs(testUser) {
            Test.startTest();
            try {
                service.createForm(new Map<String,String>(), new List<String>(), sources);
                Assert.fail('取引先責任者に紐づくユーザーの読み込みを拒否');
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected.getMessage(), 'コピー元の再選択を案内');
            }
            Test.stopTest();
        }
    }

    /**
     * 取引先責任者に紐づくユーザーのコピー元指定の拒否
     */
    @IsTest
    static void testPrepareUser1() {
        List<User> sources = new List<User>{new User(Id = sampleId(User.SObjectType), ContactId = sampleId(Contact.SObjectType))};
        System.runAs(testUser) {
            Test.startTest();
            for (UserCreateAssistantFieldInput.Side side : UserCreateAssistantFieldInput.Side.values()) {
                try {
                    service.prepareUser(sources, '{"LastName":"検証"}', side);
                    Assert.fail('保存時にもコミュニティユーザーを拒否');
                } catch (AuraHandledException expected) {
                    Assert.isNotNull(expected.getMessage(), '外部ユーザーの無効化も新規側の作成も拒否');
                }
            }
            Test.stopTest();
        }
    }

    /**
     * コピー元の変更項目だけの更新
     */
    @IsTest
    static void testPrepareUser2() {
        User source = new User(Id = sampleId(User.SObjectType), LastName = '変更前', ProfileId = UserInfo.getProfileId());

        System.runAs(testUser) {
            Test.startTest();
            User updateRecord = service.prepareUser(new List<User>{ source }, '{"LastName":"変更後","Department":null}', UserCreateAssistantFieldInput.Side.SOURCE);
            Test.stopTest();
            Assert.areEqual(source.Id, updateRecord.Id, '選択中のコピー元を更新');
            Assert.areEqual('変更後', updateRecord.LastName, '入力された姓を適用');
            Assert.isFalse(updateRecord.IsActive, '編集モードでの保存はコピー元を無効化');
            Assert.isFalse(updateRecord.getPopulatedFieldsAsMap().containsKey('ProfileId'), '既存のプロファイルを上書きしない');
        }

    }

    /**
     * 利用者自身の無効化を拒否
     */
    @IsTest
    static void testPrepareUser3() {

        System.runAs(testUser) {
            Test.startTest();
            try {
                service.prepareUser(new List<User>{ testUser }, '{}', UserCreateAssistantFieldInput.Side.SOURCE);
                Assert.fail('ログイン中のユーザーを無効化できない');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e.getMessage(), '操作できない理由を通知');
            }
            Test.stopTest();
        }

    }

    /**
     * 直接割り当てを選んだ場合のグループの除外
     */
    @IsTest
    static void testCreateAssignments1() {
        Id setId = sampleId(PermissionSet.SObjectType);
        List<PermissionSetAssignment> source = new List<PermissionSetAssignment>{
            new PermissionSetAssignment(PermissionSetId = setId),
            new PermissionSetAssignment(PermissionSetGroupId = sampleId(PermissionSetGroup.SObjectType))
        };

        System.runAs(testUser) {
            UserCreateAssistantWrapper request = new UserCreateAssistantWrapper();
            request.targetId = testUser.Id;
            request.copyPermissionSets = true;
            request.copyPermissionSetGroups = false;
            Test.startTest();
            List<PermissionSetAssignment> result = service.createAssignments(request, source, new List<PermissionSetAssignment>());
            Test.stopTest();
            Assert.areEqual(1, result.size(), '直接割り当てだけを作成する');
            Assert.areEqual(setId, result[0].PermissionSetId, '元の権限セットを引き継ぐ');
            Assert.isNull(result[0].PermissionSetGroupId, 'グループを付与しない');
        }

    }

    /**
     * グループの割り当てだけを期限付きで作成
     */
    @IsTest
    static void testCreateAssignments2() {
        Id groupId = sampleId(PermissionSetGroup.SObjectType);
        Id setId = sampleId(PermissionSet.SObjectType);
        Datetime expiration = System.now().addDays(7);
        List<PermissionSetAssignment> source = new List<PermissionSetAssignment>{
            new PermissionSetAssignment(PermissionSetId = setId),
            new PermissionSetAssignment(PermissionSetId = setId, PermissionSetGroupId = groupId, ExpirationDate = expiration)
        };

        System.runAs(testUser) {
            UserCreateAssistantWrapper request = new UserCreateAssistantWrapper();
            request.targetId = testUser.Id;
            request.copyPermissionSets = false;
            request.copyPermissionSetGroups = true;
            Test.startTest();
            List<PermissionSetAssignment> result = service.createAssignments(request, source, new List<PermissionSetAssignment>());
            Test.stopTest();
            Assert.areEqual(1, result.size(), 'グループだけを作成する');
            Assert.areEqual(testUser.Id, result[0].AssigneeId, '新しい利用者に割り当てる');
            Assert.areEqual(groupId, result[0].PermissionSetGroupId, '元のグループを維持');
            Assert.isNull(result[0].PermissionSetId, '集約された権限セットを直接付与しない');
            Assert.areEqual(expiration, result[0].ExpirationDate, '有効期限を延長しない');
        }

    }

    /**
     * 新規作成時に付与済みの割り当ての重複防止
     */
    @IsTest
    static void testCreateAssignments3() {
        Id setId = sampleId(PermissionSet.SObjectType);
        Id groupId = sampleId(PermissionSetGroup.SObjectType);
        List<PermissionSetAssignment> existing = new List<PermissionSetAssignment>{
            new PermissionSetAssignment(PermissionSetId = setId),
            new PermissionSetAssignment(PermissionSetGroupId = groupId)
        };

        System.runAs(testUser) {
            UserCreateAssistantWrapper request = new UserCreateAssistantWrapper();
            request.targetId = testUser.Id;
            request.copyPermissionSets = true;
            request.copyPermissionSetGroups = true;
            Test.startTest();
            List<PermissionSetAssignment> result = service.createAssignments(request, existing, existing);
            Test.stopTest();
            Assert.isTrue(result.isEmpty(), '自動付与済みの割り当てを再登録しない');
        }

    }

    /**
     * 期限切れ割り当ての引き継ぎ対象からの除外
     */
    @IsTest
    static void testCreateAssignments4() {
        PermissionSetAssignment expired = new PermissionSetAssignment(
            PermissionSetId = sampleId(PermissionSet.SObjectType), ExpirationDate = System.now().addDays(-1)
        );

        System.runAs(testUser) {
            UserCreateAssistantWrapper request = new UserCreateAssistantWrapper();
            request.targetId = testUser.Id;
            request.copyPermissionSets = true;
            request.copyPermissionSetGroups = true;
            Test.startTest();
            List<PermissionSetAssignment> result = service.createAssignments(request, new List<PermissionSetAssignment>{ expired }, new List<PermissionSetAssignment>());
            Test.stopTest();
            Assert.isTrue(result.isEmpty(), '取得後に期限切れとなった権限を再付与しない');
        }

    }

    /**
     * 照会を必要としない割り当て変換用に識別子を区別
     * @param objectType テスト対象の設定オブジェクト
     * @return 対象型と同じ接頭辞を持つテスト用識別子
     */
    private static Id sampleId(Schema.SObjectType objectType) {
        return (Id)(objectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
    }
}