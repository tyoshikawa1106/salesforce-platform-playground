/**
 * ユーザー作成アシスタント画面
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

    /**
     * 検出済みの重複に対する再照合・重複表示の抑止
     */
    @IsTest
    static void testNeedsUsernameCheck1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            UserCreateAssistantWrapper.SaveContext errors = new UserCreateAssistantWrapper.SaveContext('target');
            Database.SaveResult result = (Database.SaveResult)JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"LICENSE_LIMIT_EXCEEDED","message":"license limit reached"},' +
                '{"statusCode":"DUPLICATE_USERNAME","message":"username already in use"}]}', Database.SaveResult.class
            );
            errors.addUserError(result.getErrors()[0]);
            Assert.isTrue(errors.needsUsernameCheck(), 'ライセンス枠で止まった作成は名前を照合');
            errors.addUserError(result.getErrors()[1]);
            errors.addUserError(result.getErrors()[0]);
            Assert.isFalse(errors.needsUsernameCheck(), '重複の報告済みなら追加照会は不要');
        }
    }

    /**
     * 検出済みの重複に対する再照合・重複表示の抑止
     */
    @IsTest
    static void testToException1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            UserCreateAssistantWrapper.SaveContext errors = new UserCreateAssistantWrapper.SaveContext('target');
            Database.SaveResult result = (Database.SaveResult)JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"LICENSE_LIMIT_EXCEEDED","message":"license limit reached"},' +
                '{"statusCode":"DUPLICATE_USERNAME","message":"username already in use"}]}', Database.SaveResult.class
            );
            errors.addUserError(result.getErrors()[0]);
            errors.addUserError(result.getErrors()[1]);
            errors.addUserError(result.getErrors()[0]);
            List<String> lines = errors.toException().getMessage().split('\n');
            Assert.areEqual(2, lines.size(), '同じ修正方法を重複させない');
            Assert.isTrue(lines[0].contains('license limit reached'), '最初の理由を保持');
            Assert.isTrue(lines[1].contains('username already in use'), '次の理由を保持');
        }
    }

    /**
     * 個別の保存結果が取得できない DML 例外も案内へ変換
     */
    @IsTest
    static void testFromException() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            User missingId = new User(LastName = '試験');
            try {
                update as user missingId;
                Assert.fail('ID のない更新は拒否する');
            } catch (DmlException e) {
                UserCreateAssistantWrapper.SaveContext errors = new UserCreateAssistantWrapper.SaveContext('source');
                AuraHandledException guidance = errors.fromException(e, new List<PermissionSetAssignment>());
                Assert.isTrue(guidance.getMessage().contains('コピー元を更新できません'), 'コピー元の失敗を特定');
                Assert.isTrue(guidance.getMessage().contains(e.getDmlMessage(0)), 'Salesforce が返した行別の原文を表示');
            }
        }
    }

    /**
     * Salesforce が項目一覧を返さず本文だけで重複項目を示した場合
     */
    @IsTest
    static void testToException2() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Database.SaveResult rejected = (Database.SaveResult)JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"DUPLICATE_VALUE","message":"duplicate value found: FirstKey__c","fields":[]},' +
                '{"statusCode":"DUPLICATE_VALUE","message":"duplicate value found: SecondKey__c","fields":[]}]}',
                Database.SaveResult.class
            );
            UserCreateAssistantWrapper.SaveContext userIssues = new UserCreateAssistantWrapper.SaveContext('target');
            UserCreateAssistantWrapper.SaveContext grantIssues = new UserCreateAssistantWrapper.SaveContext('grant');
            for (Database.Error failure : rejected.getErrors()) {
                userIssues.addUserError(failure);
                grantIssues.addGrantError(null, failure);
            }
            List<String> userLines = userIssues.toException().getMessage().split('\n');
            List<String> grantLines = grantIssues.toException().getMessage().split('\n');
            Assert.areEqual(2, userLines.size(), '同じコードでも別の項目の原文を残す');
            Assert.areEqual(2, grantLines.size(), '権限割り当ての両方の原文を残す');
            for (Integer i = 0; i < rejected.getErrors().size(); i++) {
                String original = rejected.getErrors()[i].getMessage();
                Assert.isTrue(userLines[i].contains(original), 'ユーザーの行別原文を保持');
                Assert.isTrue(grantLines[i].contains(original), '割り当ての行別原文を保持');
            }
        }
    }

    /**
     * コピー元ユーザーの更新失敗時は新規ユーザー名の照合を省略
     */
    @IsTest
    static void testNeedsUsernameCheck2() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            UserCreateAssistantWrapper.SaveContext errors = new UserCreateAssistantWrapper.SaveContext('source');
            try {
                update as user new User(LastName = '試験');
                Assert.fail('ID のない更新は拒否する');
            } catch (DmlException e) {
                errors.fromException(e, new List<PermissionSetAssignment>());
                Assert.isFalse(errors.needsUsernameCheck(), 'コピー元更新で新規側の名前を照合しない');
            }
        }
    }
}