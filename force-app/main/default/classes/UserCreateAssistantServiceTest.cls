/**
 * ユーザー作成アシスタント画面
 */
@IsTest
private with sharing class UserCreateAssistantServiceTest {
    private static UserCreateAssistantService service = new UserCreateAssistantService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 権限未取得・システム権限不足時の利用拒否
     */
    @IsTest
    static void testRequireAccess() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.areEqual(
                '利用権限の確認：実行ユーザーのシステム権限を取得できませんでした。もう一度お試しください。',
                getAccessError(new List<UserPermissionAccess>())
            );
            for (Boolean manageUsers : new List<Boolean>{ false, true }) {
                Map<String, Boolean> flags = new Map<String, Boolean>{
                    'PermissionsViewSetup' => false,
                    'PermissionsManageUsers' => manageUsers
                };
                UserPermissionAccess current = (UserPermissionAccess) JSON.deserialize(
                    JSON.serialize(flags),
                    UserPermissionAccess.class
                );
                Assert.areEqual(
                    '利用権限の確認：「設定・定義を参照」権限が必要です。システム管理者にお問い合わせください。',
                    getAccessError(new List<UserPermissionAccess>{ current })
                );
            }
            UserPermissionAccess missingManageUsers = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsViewSetup":true,"PermissionsManageUsers":false}',
                UserPermissionAccess.class
            );
            Assert.areEqual(
                '利用権限の確認：「ユーザーの管理」権限が必要です。システム管理者にお問い合わせください。',
                getAccessError(new List<UserPermissionAccess>{ missingManageUsers })
            );
            Test.stopTest();
        }
    }

    /**
     * ユーザー作成フォームの項目順とコピー元の制限を確認
     */
    @IsTest
    static void testCreateForm() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // ユーザー作成フォームの標準項目を表示順に配置
            User source = new User(
                Id = testAdminUser.Id,
                ProfileId = UserInfo.getProfileId(),
                LastName = '表示テスト',
                LocaleSidKey = 'ja_JP'
            );
            Profile profile = (Profile) JSON.deserialize(
                '{"Name":"試験プロファイル","UserLicense":{"Name":"試験ライセンス"}}',
                Profile.class
            );
            source.putSObject('Profile', profile);
            UserCreateAssistantFieldCatalog catalog = new UserCreateAssistantFieldCatalog();
            Map<String, String> groups = catalog.getFieldGroups();
            UserCreateAssistantWrapper form = service.createForm(groups, catalog.orderedNames, new List<User>{
                source
            });
            Map<String, Map<String, Object>> byName = new Map<String, Map<String, Object>>();
            List<String> leadingNames = new List<String>();
            Set<String> namesToCheck = new Set<String>{ 'Username', 'Email', 'Alias', 'LastName', 'FirstName' };
            for (Map<String, Object> field : form.fields) {
                String apiName = (String) field.get('apiName');
                byName.put(apiName, field);
                if (namesToCheck.contains(apiName)) {
                    leadingNames.add(apiName);
                }
            }
            Assert.areEqual(new List<String>{ 'LastName', 'FirstName', 'Alias', 'Email', 'Username' }, leadingNames);
            Assert.areEqual(true, byName.get('Username').get('compareUnique'));
            Assert.areEqual(true, byName.get('CommunityNickname').get('compareUnique'));
            Assert.areEqual(false, byName.get('Email').get('compareUnique'));
            Assert.areEqual(source.LastName, byName.get('LastName').get('value'));
            Assert.areEqual('試験ライセンス', byName.get('UserLicenseId').get('displayValue'));
            Assert.areEqual('試験プロファイル', byName.get('ProfileId').get('displayValue'));
            for (String locked : new List<String>{ 'ProfileId', 'UserRoleId', 'UserLicenseId' }) {
                Assert.isNotNull(byName.get(locked));
                Assert.areEqual(false, byName.get(locked).get('canCreate'));
                Assert.areEqual(false, byName.get(locked).get('canUpdate'));
            }

            // 取引先責任者に紐づくユーザーをコピー元としたフォーム作成を拒否
            List<User> sources = new List<User>{
                new User(Id = sampleId(User.SObjectType), ContactId = sampleId(Contact.SObjectType))
            };
            try {
                service.createForm(new Map<String, String>(), new List<String>(), sources);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isNotNull(e.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * ユーザーの照会項目に姓を含める
     */
    @IsTest
    static void testGetQueryFields() {
        System.runAs(testAdminUser) {
            UserCreateAssistantFieldCatalog catalog = new UserCreateAssistantFieldCatalog();
            catalog.getFieldGroups();
            Test.startTest();
            List<String> queryFields = service.getQueryFields(catalog.orderedNames);
            Test.stopTest();
            Assert.isTrue(queryFields.contains('LastName'));
        }
    }

    /**
     * コピー元の変更項目と本人・外部ユーザーの制限を確認
     */
    @IsTest
    static void testPrepareUser() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 取引先責任者に紐づくユーザーをコピー元とした保存準備を拒否
            List<User> sources = new List<User>{
                new User(Id = sampleId(User.SObjectType), ContactId = sampleId(Contact.SObjectType))
            };
            for (UserCreateAssistantFieldInput.Side side : UserCreateAssistantFieldInput.Side.values()) {
                try {
                    service.prepareUser(sources, '{"LastName":"検証"}', side);
                    Assert.fail();
                } catch (AuraHandledException e) {
                    Assert.isNotNull(e.getMessage());
                }
            }

            // コピー元の変更項目だけの更新
            User source = new User(
                Id = sampleId(User.SObjectType),
                LastName = '変更前',
                ProfileId = UserInfo.getProfileId()
            );
            User updateRecord = service.prepareUser(
                new List<User>{ source },
                '{"LastName":"変更後","Department":null}',
                UserCreateAssistantFieldInput.Side.SOURCE
            );
            Assert.areEqual(source.Id, updateRecord.Id);
            Assert.areEqual('変更後', updateRecord.LastName);
            Assert.isFalse(updateRecord.IsActive);
            Assert.isFalse(updateRecord.getPopulatedFieldsAsMap().containsKey('ProfileId'));

            // 利用者自身の無効化を拒否
            try {
                service.prepareUser(new List<User>{ testAdminUser }, '{}', UserCreateAssistantFieldInput.Side.SOURCE);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isNotNull(e.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * 直接付与・グループ・期限・付与済みの条件に応じた割り当てを確認
     */
    @IsTest
    static void testCreateAssignments() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 直接割り当てを選んだ場合のグループの除外
            Id directSetId = sampleId(PermissionSet.SObjectType);
            List<PermissionSetAssignment> directSource = new List<PermissionSetAssignment>{
                new PermissionSetAssignment(PermissionSetId = directSetId),
                new PermissionSetAssignment(PermissionSetGroupId = sampleId(PermissionSetGroup.SObjectType))
            };
            UserCreateAssistantWrapper directRequest = new UserCreateAssistantWrapper();
            directRequest.targetId = testAdminUser.Id;
            directRequest.copyPermissionSets = true;
            directRequest.copyPermissionSetGroups = false;
            List<PermissionSetAssignment> directResult = service.createAssignments(
                directRequest,
                directSource,
                new List<PermissionSetAssignment>()
            );
            Assert.areEqual(1, directResult.size());
            Assert.areEqual(directSetId, directResult[0].PermissionSetId);
            Assert.isNull(directResult[0].PermissionSetGroupId);

            verifyGroupAssignments();

            // 新規作成時に付与済みの割り当ての重複防止
            Id existingSetId = sampleId(PermissionSet.SObjectType);
            Id existingGroupId = sampleId(PermissionSetGroup.SObjectType);
            List<PermissionSetAssignment> existing = new List<PermissionSetAssignment>{
                new PermissionSetAssignment(PermissionSetId = existingSetId),
                new PermissionSetAssignment(PermissionSetGroupId = existingGroupId)
            };
            UserCreateAssistantWrapper existingRequest = new UserCreateAssistantWrapper();
            existingRequest.targetId = testAdminUser.Id;
            existingRequest.copyPermissionSets = true;
            existingRequest.copyPermissionSetGroups = true;
            List<PermissionSetAssignment> existingResult = service.createAssignments(
                existingRequest,
                existing,
                existing
            );
            Assert.isTrue(existingResult.isEmpty());

            // 期限切れ割り当ての引き継ぎ対象からの除外
            PermissionSetAssignment expired = new PermissionSetAssignment(
                PermissionSetId = sampleId(PermissionSet.SObjectType),
                ExpirationDate = System.now().addDays(-1)
            );
            UserCreateAssistantWrapper expiredRequest = new UserCreateAssistantWrapper();
            expiredRequest.targetId = testAdminUser.Id;
            expiredRequest.copyPermissionSets = true;
            expiredRequest.copyPermissionSetGroups = true;
            List<PermissionSetAssignment> expiredResult = service.createAssignments(
                expiredRequest,
                new List<PermissionSetAssignment>{ expired },
                new List<PermissionSetAssignment>()
            );
            Assert.isTrue(expiredResult.isEmpty());
            Test.stopTest();
        }
    }

    /**
     * グループの割り当てだけを期限付きで作成
     */
    private static void verifyGroupAssignments() {
        Id groupId = sampleId(PermissionSetGroup.SObjectType);
        Id setId = sampleId(PermissionSet.SObjectType);
        Datetime expiration = System.now().addDays(7);
        List<PermissionSetAssignment> source = new List<PermissionSetAssignment>{
            new PermissionSetAssignment(PermissionSetId = setId),
            new PermissionSetAssignment(
                PermissionSetId = setId,
                PermissionSetGroupId = groupId,
                ExpirationDate = expiration
            )
        };
        UserCreateAssistantWrapper request = new UserCreateAssistantWrapper();
        request.targetId = testAdminUser.Id;
        request.copyPermissionSets = false;
        request.copyPermissionSetGroups = true;
        List<PermissionSetAssignment> result = service.createAssignments(
            request,
            source,
            new List<PermissionSetAssignment>()
        );
        Assert.areEqual(1, result.size());
        Assert.areEqual(testAdminUser.Id, result[0].AssigneeId);
        Assert.areEqual(groupId, result[0].PermissionSetGroupId);
        Assert.isNull(result[0].PermissionSetId);
        Assert.areEqual(expiration, result[0].ExpirationDate);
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
        } catch (AuraHandledException e) {
            return e.getMessage();
        }
    }

    /**
     * 照会を必要としない割り当て変換用に識別子を区別
     * @param objectType テスト対象の設定オブジェクト
     * @return 対象型と同じ接頭辞を持つテスト用識別子
     */
    private static Id sampleId(Schema.SObjectType objectType) {
        return (Id) (objectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
    }

    /** コピー元の選択に必要なプロファイルIDだけを抽出 */
    @IsTest
    static void testGetSourceProfileIds() {
        System.runAs(testAdminUser) {
            Id profileId = UserInfo.getProfileId();
            Profile source = new Profile(Id = profileId);
            Test.startTest();
            List<Id> ids = service.getSourceProfileIds(new List<Profile>{ source });
            Assert.isTrue(service.getSourceProfileIds(new List<Profile>()).isEmpty());
            Test.stopTest();
            Assert.areEqual(new List<Id>{ profileId }, ids);
        }
    }
}