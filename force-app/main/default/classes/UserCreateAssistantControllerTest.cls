/**
 * ユーザー作成アシスタント画面
 */
@IsTest
private with sharing class UserCreateAssistantControllerTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * コピー元の選択から参照項目を取得
     */
    @IsTest
    static void testGetSourceProfileIds() {
        User source = buildUser('参照元');
        System.runAs(testAdminUser) {
            insert source;
            Test.startTest();
            UserCreateAssistantWrapper form = UserCreateAssistantController.getForm(source.Id);
            List<Id> profileIds = UserCreateAssistantController.getSourceProfileIds();
            Test.stopTest();
            Map<String, Object> lastName;
            for (Map<String, Object> field : form.fields) {
                if (field.get('apiName') == 'LastName') {
                    lastName = field;
                }
            }
            Assert.isNotNull(lastName);
            Assert.isTrue(profileIds.contains(source.ProfileId));
            Assert.areEqual(source.LastName, lastName.get('value'));
        }
    }

    /**
     * 取得対象未指定時のフォーム要求の拒否
     */
    @IsTest
    static void testGetForm() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                UserCreateAssistantController.getForm(null);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isNotNull(e.getMessage());
            }
            Test.stopTest();
        }
    }

    /** 確認後にロールが変わった場合は元ユーザーも無効化しない。 */
    @IsTest
    static void testSaveUserChangedRole() {
        System.runAs(testAdminUser) {
            User source = buildUser('ロール変更');
            insert source;
            UserCreateAssistantWrapper request = buildRequest(source, buildTarget('作成しない'));
            request.deactivateSource = true;
            UserRole role = new UserRole(Name = '確認後の変更');
            insert role;
            update new User(Id = source.Id, UserRoleId = role.Id);
            Test.startTest();
            try {
                UserCreateAssistantController.saveUser(request);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('プロファイルまたはロール'));
                List<User> originals = [SELECT IsActive FROM User WHERE Id = :source.Id];
                Assert.isTrue(originals[0].IsActive);
            }
            Test.stopTest();
        }
    }

    /**
     * 元の利用者を維持しながら同じロールとプロファイルで作成
     */
    @IsTest
    static void testSaveUser1() {
        User source = buildUser('変更しない元');
        Map<String, Object> target = buildTarget('別の新規');
        System.runAs(testAdminUser) {
            UserRole role = new UserRole(Name = 'ユーザー作成試験');
            insert role;
            source.UserRoleId = role.Id;
            insert source;
            PermissionSet direct = new PermissionSet(Name = 'UserCreateNoCopy', Label = '引継対象外');
            insert direct;
            insert new PermissionSetAssignment(AssigneeId = source.Id, PermissionSetId = direct.Id);
            UserCreateAssistantWrapper request = buildRequest(source, target);
            request.sendResetEmail = true;
            Test.startTest();
            Id createdId = UserCreateAssistantController.saveUser(request);
            Test.stopTest();
            List<User> createdRows = [
                SELECT IsActive, LastName, ProfileId, UserRoleId, Username
                FROM User
                WHERE Id = :createdId
            ];
            Assert.areEqual(1, createdRows.size());
            User created = createdRows[0];
            List<User> originalRows = [
                SELECT IsActive, LastName
                FROM User
                WHERE Id = :source.Id
            ];
            Assert.areEqual(1, originalRows.size());
            User original = originalRows[0];
            Assert.areEqual(target.get('Username'), created.Username);
            Assert.areEqual(target.get('LastName'), created.LastName);
            Assert.isTrue(created.IsActive);
            Assert.areEqual(role.Id, created.UserRoleId);
            Assert.areEqual(source.ProfileId, created.ProfileId);
            Assert.isTrue(original.IsActive);
            Assert.areEqual(source.LastName, original.LastName);
            Integer assignmentCount = [
                SELECT COUNT()
                FROM PermissionSetAssignment
                WHERE AssigneeId = :createdId AND PermissionSetId = :direct.Id
            ];
            Assert.areEqual(0, assignmentCount);
        }
    }

    /**
     * 無効を指定した旧クライアントからの作成要求を拒否
     */
    @IsTest
    static void testSaveUser2() {
        System.runAs(testAdminUser) {
            User source = buildUser('無効な元');
            source.IsActive = false;
            insert source;
            Map<String, Object> target = buildTarget('新規');
            target.put('IsActive', false);
            UserCreateAssistantWrapper request = buildRequest(source, target);
            Test.startTest();
            try {
                UserCreateAssistantController.saveUser(request);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isNotNull(e.getMessage());
            }
            target.put('IsActive', true);
            request.targetValuesJson = JSON.serialize(target);
            Id createdId = UserCreateAssistantController.saveUser(request);
            Test.stopTest();
            List<User> queriedUserRows = [
                SELECT IsActive
                FROM User
                WHERE Id = :createdId
            ];
            Assert.areEqual(1, queriedUserRows.size());
            User queriedUser = queriedUserRows[0];
            Assert.isTrue(queriedUser.IsActive);
            List<User> sourceUserAfterSaveRows = [
                SELECT IsActive
                FROM User
                WHERE Id = :source.Id
            ];
            Assert.areEqual(1, sourceUserAfterSaveRows.size());
            User sourceUserAfterSave = sourceUserAfterSaveRows[0];
            Assert.isFalse(sourceUserAfterSave.IsActive);
        }
    }

    /**
     * 元の利用者を編集・無効化して有効な割り当てを引き継ぐ
     */
    @IsTest
    static void testSaveUser3() {
        User source = buildUser('引継元');
        Map<String, Object> target = buildTarget('引継先');
        System.runAs(testAdminUser) {
            insert source;
            PermissionSet direct = new PermissionSet(Name = 'UserCreateDirect', Label = '直接割り当て');
            PermissionSet member = new PermissionSet(Name = 'UserCreateMember', Label = 'グループ経由');
            insert new List<PermissionSet>{ direct, member };
            PermissionSetGroup groupRecord = createAssignableGroup(member.Id, 'UserCreateGroup');
            insert new List<PermissionSetAssignment>{
                new PermissionSetAssignment(AssigneeId = source.Id, PermissionSetId = direct.Id),
                new PermissionSetAssignment(AssigneeId = source.Id, PermissionSetGroupId = groupRecord.Id)
            };
            UserCreateAssistantWrapper request = buildRequest(source, target);
            request.deactivateSource = true;
            request.copyPermissionSets = true;
            request.copyPermissionSetGroups = true;
            request.sourceValuesJson = '{"LastName":"退任済"}';
            Test.startTest();
            Id createdId = UserCreateAssistantController.saveUser(request);
            Test.stopTest();
            List<User> originalRows = [
                SELECT IsActive, LastName
                FROM User
                WHERE Id = :source.Id
            ];
            Assert.areEqual(1, originalRows.size());
            User original = originalRows[0];
            Assert.isFalse(original.IsActive);
            Assert.areEqual('退任済', original.LastName);
            Integer directCount = [
                SELECT COUNT()
                FROM PermissionSetAssignment
                WHERE AssigneeId = :createdId AND PermissionSetId = :direct.Id
            ];
            Assert.areEqual(1, directCount);
            assertCopiedGroup(createdId, groupRecord.Id, member.Id);
        }
    }

    /**
     * 新規ユーザーの保存失敗時は元の編集と無効化を取り消す
     */
    @IsTest
    static void testSaveUser4() {
        User source = buildUser('元の氏名');
        Map<String, Object> target = buildTarget('失敗する新規');
        target.put('Username', source.Username);
        System.runAs(testAdminUser) {
            insert source;
            UserCreateAssistantWrapper request = buildRequest(source, target);
            request.deactivateSource = true;
            request.sourceValuesJson = '{"LastName":"編集後"}';
            Test.startTest();
            try {
                UserCreateAssistantController.saveUser(request);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(
                    (e.getMessage().contains('DUPLICATE_USERNAME') ||
                        e.getMessage().contains('同じ組織で「新規ユーザー」の「ユーザー名」'))
                );
            }
            Test.stopTest();
            List<User> originalRows = [
                SELECT IsActive, LastName
                FROM User
                WHERE Id = :source.Id
            ];
            Assert.areEqual(1, originalRows.size());
            User original = originalRows[0];
            Assert.isTrue(original.IsActive);
            Assert.areEqual(source.LastName, original.LastName);
        }
    }

    /**
     * 桁数超過時の保存拒否と Salesforce の原文
     */
    @IsTest
    static void testSaveUser5() {
        User source = buildUser('コピー元');
        Map<String, Object> target = buildTarget('入力確認');
        target.put('Alias', 'overlong-alias');
        System.runAs(testAdminUser) {
            insert source;
            Test.startTest();
            try {
                UserCreateAssistantController.saveUser(buildRequest(source, target));
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('STRING_TOO_LONG'));
                Assert.isTrue(e.getMessage().contains('overlong-alias'));
            }
            Test.stopTest();
        }
    }

    /**
     * 複数エラーとユーザー名重複の修正案内
     */
    @IsTest
    static void testCheckUserResult() {
        User source = buildUser('使用中');
        System.runAs(testAdminUser) {
            insert source;
            // 組織の残り枠に依存せず、同じユーザーへの複数エラー応答を再現
            Database.SaveResult rejected = (Database.SaveResult) JSON.deserialize(
                '{"success":false,"errors":[{"statusCode":"LICENSE_LIMIT_EXCEEDED",' +
                    '"message":"no licenses left"},{"statusCode":"STRING_TOO_LONG","message":"alias is too long",' +
                    '"fields":["Alias"]}]}',
                Database.SaveResult.class
            );
            Test.startTest();
            try {
                UserCreateAssistantController.checkUserResult(rejected, 'target', source);
                Assert.fail();
            } catch (AuraHandledException e) {
                List<String> reasons = e.getMessage().split('\n');
                Assert.areEqual(3, reasons.size());
                Assert.isTrue(reasons[0].contains('no licenses left'));
                Assert.isTrue(reasons[1].contains('alias is too long'));
                Assert.isTrue(reasons[2].contains('ユーザー名'));
            }
            Test.stopTest();
        }
    }

    /**
     * 割り当て失敗時のロールバックと引き継ぎなしの再試行
     */
    @IsTest
    static void testSaveUser6() {
        User source = buildUser('再試行元');
        Map<String, Object> target = buildTarget('再試行先');
        String targetUsername = (String) target.get('Username');
        System.runAs(testAdminUser) {
            insert source;
            PermissionSet initial = new PermissionSet(Name = 'UserCreateGroupInitial', Label = '変更前');
            PermissionSet additional = new PermissionSet(Name = 'UserCreateGroupAdditional', Label = '追加分');
            insert new List<PermissionSet>{ initial, additional };
            PermissionSetGroup groupRecord = createAssignableGroup(initial.Id, 'UserCreateGroupRetry');
            insert new PermissionSetAssignment(AssigneeId = source.Id, PermissionSetGroupId = groupRecord.Id);
            // 構成変更で未再計算にし、新規割り当てを行えない状態を用意
            insert new PermissionSetGroupComponent(
                PermissionSetId = additional.Id,
                PermissionSetGroupId = groupRecord.Id
            );
            UserCreateAssistantWrapper request = buildRequest(source, target);
            request.deactivateSource = true;
            request.copyPermissionSetGroups = true;
            Test.startTest();
            try {
                UserCreateAssistantController.saveUser(request);
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.isNotNull(e.getMessage());
            }
            assertRolledBack(source.Id, targetUsername);
            request.copyPermissionSetGroups = false;
            Id targetId = UserCreateAssistantController.saveUser(request);
            Test.stopTest();
            List<User> queriedUserAfterRetryRows = [
                SELECT Username
                FROM User
                WHERE Id = :targetId
            ];
            Assert.areEqual(1, queriedUserAfterRetryRows.size());
            User queriedUserAfterRetry = queriedUserAfterRetryRows[0];
            Assert.areEqual(targetUsername, queriedUserAfterRetry.Username);
            Integer assignmentCount = [
                SELECT COUNT()
                FROM PermissionSetAssignment
                WHERE AssigneeId = :targetId AND PermissionSetGroupId = :groupRecord.Id
            ];
            Assert.areEqual(0, assignmentCount);
        }
    }

    /**
     * グループの引き継ぎを確認し、グループ内の権限セットの二重付与を検出
     * @param userId 作成したユーザーID
     * @param groupId 引き継ぐグループID
     * @param memberId グループ内の権限セットID
     */
    private static void assertCopiedGroup(Id userId, Id groupId, Id memberId) {
        Integer groupCount = [
            SELECT COUNT()
            FROM PermissionSetAssignment
            WHERE AssigneeId = :userId AND PermissionSetGroupId = :groupId
        ];
        Integer duplicateCount = [
            SELECT COUNT()
            FROM PermissionSetAssignment
            WHERE AssigneeId = :userId AND PermissionSetId = :memberId AND PermissionSetGroupId = NULL
        ];
        Assert.areEqual(1, groupCount);
        Assert.areEqual(0, duplicateCount);
    }

    /**
     * 割り当て失敗後に新規ユーザーが残らずコピー元が有効なことを確認
     * @param sourceId コピー元ユーザーID
     * @param targetUsername 作成を試みたユーザー名
     */
    private static void assertRolledBack(Id sourceId, String targetUsername) {
        Integer userCount = [SELECT COUNT() FROM User WHERE Username = :targetUsername];
        List<User> originalRows = [SELECT IsActive FROM User WHERE Id = :sourceId];
        Assert.areEqual(1, originalRows.size());
        User original = originalRows[0];
        Assert.areEqual(0, userCount);
        Assert.isTrue(original.IsActive);
    }

    /**
     * 試験用の権限セットを含み、コピー元に割り当て可能なグループを作成
     * @param memberId グループに含めるテスト用権限セット
     * @param developerName テスト用グループの API 名
     * @return 権限を計算済みのグループ
     */
    private static PermissionSetGroup createAssignableGroup(Id memberId, String developerName) {
        PermissionSetGroup groupRecord = new PermissionSetGroup();
        groupRecord.DeveloperName = developerName;
        groupRecord.MasterLabel = developerName;
        insert groupRecord;
        insert new PermissionSetGroupComponent(PermissionSetId = memberId, PermissionSetGroupId = groupRecord.Id);
        Test.calculatePermissionSetGroup(groupRecord.Id);
        return groupRecord;
    }

    /**
     * 割り当て・無効化を選択しない新規作成リクエスト
     * @param source コピー元ユーザー
     * @param target 新規側への入力項目
     * @return テストの入力やモードを追加できる保存リクエスト
     */
    private static UserCreateAssistantWrapper buildRequest(User source, Map<String, Object> target) {
        UserCreateAssistantWrapper request = new UserCreateAssistantWrapper();
        request.sourceId = source.Id;
        request.originalProfileId = source.ProfileId;
        request.originalRoleId = source.UserRoleId;
        request.deactivateSource = false;
        request.copyPermissionSets = false;
        request.copyPermissionSetGroups = false;
        request.sourceValuesJson = '{}';
        request.targetValuesJson = JSON.serialize(target);
        return request;
    }

    /**
     * テスト間で重複しない識別子を持つユーザーを準備
     * @param lastName テストで照合する利用者の姓
     * @return 一意なユーザー名とニックネームを持つ未保存ユーザー
     */
    private static User buildUser(String lastName) {
        String uniqueKey = EncodingUtil.convertToHex(Crypto.generateAesKey(128));
        User userRecord = new User();
        userRecord.LastName = lastName;
        userRecord.ProfileId = UserInfo.getProfileId();
        userRecord.IsActive = true;
        userRecord.Alias = 'ucatest';
        userRecord.Email = 'user-create-test@example.com';
        userRecord.Username = uniqueKey + '@example.com';
        userRecord.CommunityNickname = uniqueKey;
        userRecord.TimeZoneSidKey = 'Asia/Tokyo';
        userRecord.LocaleSidKey = UserInfo.getLocale();
        userRecord.LanguageLocaleKey = UserInfo.getLanguage();
        userRecord.EmailEncodingKey = 'UTF-8';
        return userRecord;
    }

    /**
     * 新規ユーザーの送信項目のシリアライズ
     * @param lastName 新規ユーザーの姓
     * @return 固定項目を除く新規側の入力値
     */
    private static Map<String, Object> buildTarget(String lastName) {
        Map<String, Object> target = new Map<String, Object>(buildUser(lastName).getPopulatedFieldsAsMap());
        target.remove('ProfileId');
        return target;
    }
}