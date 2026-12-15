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
            Assert.areEqual('利用権限の確認：実行ユーザーのシステム権限を取得できませんでした。もう一度お試しください。', getAccessError(new List<UserPermissionAccess>()));
            for (Boolean manageUsers : new List<Boolean>{ false, true }) {
                Map<String, Boolean> flags = new Map<String, Boolean>{ 'PermissionsViewSetup' => false, 'PermissionsManageUsers' => manageUsers };
                UserPermissionAccess current = (UserPermissionAccess) JSON.deserialize(JSON.serialize(flags), UserPermissionAccess.class);
                Assert.areEqual('利用権限の確認：「設定・定義を参照」権限が必要です。システム管理者にお問い合わせください。', getAccessError(new List<UserPermissionAccess>{ current }));
            }
            UserPermissionAccess missingManageUsers = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsViewSetup":true,"PermissionsManageUsers":false}', UserPermissionAccess.class);
            Assert.areEqual('利用権限の確認：「ユーザーの管理」権限が必要です。システム管理者にお問い合わせください。', getAccessError(new List<UserPermissionAccess>{ missingManageUsers }));
            Test.stopTest();
        }
    }

    /**
     * ユーザー作成フォームの標準項目を表示順に配置
     */
    @IsTest
    static void testCreateForm1() {
        User source = new User(Id = testAdminUser.Id, ProfileId = UserInfo.getProfileId(), LastName = '表示テスト', LocaleSidKey = 'ja_JP');
        Profile profile = (Profile)JSON.deserialize('{"Name":"試験プロファイル","UserLicense":{"Name":"試験ライセンス"}}', Profile.class);
        source.putSObject('Profile', profile);

        System.runAs(testAdminUser) {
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
     * 取引先責任者に紐づくユーザーをコピー元としたフォーム作成を拒否
     */
    @IsTest
    static void testCreateForm2() {
        List<User> sources = new List<User>{new User(Id = sampleId(User.SObjectType), ContactId = sampleId(Contact.SObjectType))};
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                service.createForm(new Map<String,String>(), new List<String>(), sources);
                Assert.fail();
            } catch (AuraHandledException expected) {
                Assert.isNotNull(expected.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * 取引先責任者に紐づくユーザーをコピー元とした保存準備を拒否
     */
    @IsTest
    static void testPrepareUser1() {
        List<User> sources = new List<User>{new User(Id = sampleId(User.SObjectType), ContactId = sampleId(Contact.SObjectType))};
        System.runAs(testAdminUser) {
            Test.startTest();
            for (UserCreateAssistantFieldInput.Side side : UserCreateAssistantFieldInput.Side.values()) {
                try {
                    service.prepareUser(sources, '{"LastName":"検証"}', side);
                    Assert.fail();
                } catch (AuraHandledException expected) {
                    Assert.isNotNull(expected.getMessage());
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

        System.runAs(testAdminUser) {
            Test.startTest();
            User updateRecord = service.prepareUser(new List<User>{ source }, '{"LastName":"変更後","Department":null}', UserCreateAssistantFieldInput.Side.SOURCE);
            Test.stopTest();
            Assert.areEqual(source.Id, updateRecord.Id);
            Assert.areEqual('変更後', updateRecord.LastName);
            Assert.isFalse(updateRecord.IsActive);
            Assert.isFalse(updateRecord.getPopulatedFieldsAsMap().containsKey('ProfileId'));
        }
    }

    /**
     * 利用者自身の無効化を拒否
     */
    @IsTest
    static void testPrepareUser3() {
        System.runAs(testAdminUser) {
            Test.startTest();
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
     * 直接割り当てを選んだ場合のグループの除外
     */
    @IsTest
    static void testCreateAssignments1() {
        Id setId = sampleId(PermissionSet.SObjectType);
        List<PermissionSetAssignment> source = new List<PermissionSetAssignment>{
            new PermissionSetAssignment(PermissionSetId = setId),
            new PermissionSetAssignment(PermissionSetGroupId = sampleId(PermissionSetGroup.SObjectType))
        };

        System.runAs(testAdminUser) {
            UserCreateAssistantWrapper request = new UserCreateAssistantWrapper();
            request.targetId = testAdminUser.Id;
            request.copyPermissionSets = true;
            request.copyPermissionSetGroups = false;
            Test.startTest();
            List<PermissionSetAssignment> result = service.createAssignments(request, source, new List<PermissionSetAssignment>());
            Test.stopTest();
            Assert.areEqual(1, result.size());
            Assert.areEqual(setId, result[0].PermissionSetId);
            Assert.isNull(result[0].PermissionSetGroupId);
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

        System.runAs(testAdminUser) {
            UserCreateAssistantWrapper request = new UserCreateAssistantWrapper();
            request.targetId = testAdminUser.Id;
            request.copyPermissionSets = false;
            request.copyPermissionSetGroups = true;
            Test.startTest();
            List<PermissionSetAssignment> result = service.createAssignments(request, source, new List<PermissionSetAssignment>());
            Test.stopTest();
            Assert.areEqual(1, result.size());
            Assert.areEqual(testAdminUser.Id, result[0].AssigneeId);
            Assert.areEqual(groupId, result[0].PermissionSetGroupId);
            Assert.isNull(result[0].PermissionSetId);
            Assert.areEqual(expiration, result[0].ExpirationDate);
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

        System.runAs(testAdminUser) {
            UserCreateAssistantWrapper request = new UserCreateAssistantWrapper();
            request.targetId = testAdminUser.Id;
            request.copyPermissionSets = true;
            request.copyPermissionSetGroups = true;
            Test.startTest();
            List<PermissionSetAssignment> result = service.createAssignments(request, existing, existing);
            Test.stopTest();
            Assert.isTrue(result.isEmpty());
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

        System.runAs(testAdminUser) {
            UserCreateAssistantWrapper request = new UserCreateAssistantWrapper();
            request.targetId = testAdminUser.Id;
            request.copyPermissionSets = true;
            request.copyPermissionSetGroups = true;
            Test.startTest();
            List<PermissionSetAssignment> result = service.createAssignments(request, new List<PermissionSetAssignment>{ expired }, new List<PermissionSetAssignment>());
            Test.stopTest();
            Assert.isTrue(result.isEmpty());
        }
    }

    /**
     * ユーザー登録エラーの組み合わせに応じてユーザー名の再確認要否を判定
     */
    @IsTest
    static void testNeedsUsernameCheck1() {
        System.runAs(testAdminUser) {
            UserCreateAssistantWrapper.SaveContext errors = new UserCreateAssistantWrapper.SaveContext('target');
            Database.SaveResult result = (Database.SaveResult)JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"LICENSE_LIMIT_EXCEEDED","message":"license limit reached"},' +
                '{"statusCode":"DUPLICATE_USERNAME","message":"username already in use"}]}', Database.SaveResult.class
            );
            Test.startTest();
            errors.addUserError(result.getErrors()[0]);
            Assert.isTrue(errors.needsUsernameCheck());
            errors.addUserError(result.getErrors()[1]);
            errors.addUserError(result.getErrors()[0]);
            Assert.isFalse(errors.needsUsernameCheck());
            Test.stopTest();
        }
    }

    /**
     * ライセンス上限とユーザー名重複のエラーを改行して順番に通知
     */
    @IsTest
    static void testToException1() {
        System.runAs(testAdminUser) {
            UserCreateAssistantWrapper.SaveContext errors = new UserCreateAssistantWrapper.SaveContext('target');
            Database.SaveResult result = (Database.SaveResult)JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"LICENSE_LIMIT_EXCEEDED","message":"license limit reached"},' +
                '{"statusCode":"DUPLICATE_USERNAME","message":"username already in use"}]}', Database.SaveResult.class
            );
            Test.startTest();
            errors.addUserError(result.getErrors()[0]);
            errors.addUserError(result.getErrors()[1]);
            errors.addUserError(result.getErrors()[0]);
            List<String> lines = errors.toException().getMessage().split('\n');
            Test.stopTest();
            Assert.areEqual(2, lines.size());
            Assert.isTrue(lines[0].contains('license limit reached'));
            Assert.isTrue(lines[1].contains('username already in use'));
        }
    }

    /**
     * 個別の保存結果が取得できない DML 例外も案内へ変換
     */
    @IsTest
    static void testFromException() {
        System.runAs(testAdminUser) {
            User missingId = new User(LastName = '試験');
            Test.startTest();
            try {
                update as user missingId;
                Assert.fail();
            } catch (DmlException e) {
                UserCreateAssistantWrapper.SaveContext errors = new UserCreateAssistantWrapper.SaveContext('source');
                AuraHandledException guidance = errors.fromException(e, new List<PermissionSetAssignment>());
                Assert.isTrue(guidance.getMessage().contains('コピー元を更新できません'));
                Assert.isTrue(guidance.getMessage().contains(e.getDmlMessage(0)));
            }
            Test.stopTest();
        }
    }

    /**
     * Salesforce が項目一覧を返さず本文だけで重複項目を示した場合
     */
    @IsTest
    static void testToException2() {
        System.runAs(testAdminUser) {
            Database.SaveResult rejected = (Database.SaveResult)JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"DUPLICATE_VALUE","message":"duplicate value found: FirstKey__c","fields":[]},' +
                '{"statusCode":"DUPLICATE_VALUE","message":"duplicate value found: SecondKey__c","fields":[]}]}',
                Database.SaveResult.class
            );
            UserCreateAssistantWrapper.SaveContext userIssues = new UserCreateAssistantWrapper.SaveContext('target');
            UserCreateAssistantWrapper.SaveContext grantIssues = new UserCreateAssistantWrapper.SaveContext('grant');
            Test.startTest();
            for (Database.Error failure : rejected.getErrors()) {
                userIssues.addUserError(failure);
                grantIssues.addGrantError(null, failure);
            }
            List<String> userLines = userIssues.toException().getMessage().split('\n');
            List<String> grantLines = grantIssues.toException().getMessage().split('\n');
            Test.stopTest();
            Assert.areEqual(2, userLines.size());
            Assert.areEqual(2, grantLines.size());
            for (Integer i = 0; i < rejected.getErrors().size(); i++) {
                String original = rejected.getErrors()[i].getMessage();
                Assert.isTrue(userLines[i].contains(original));
                Assert.isTrue(grantLines[i].contains(original));
            }
        }
    }

    /**
     * コピー元ユーザーの更新失敗時は新規ユーザー名の照合を省略
     */
    @IsTest
    static void testNeedsUsernameCheck2() {
        System.runAs(testAdminUser) {
            UserCreateAssistantWrapper.SaveContext errors = new UserCreateAssistantWrapper.SaveContext('source');
            Test.startTest();
            try {
                update as user new User(LastName = '試験');
                Assert.fail();
            } catch (DmlException e) {
                errors.fromException(e, new List<PermissionSetAssignment>());
                Assert.isFalse(errors.needsUsernameCheck());
            }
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
     * 照会を必要としない割り当て変換用に識別子を区別
     * @param objectType テスト対象の設定オブジェクト
     * @return 対象型と同じ接頭辞を持つテスト用識別子
     */
    private static Id sampleId(Schema.SObjectType objectType) {
        return (Id)(objectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001');
    }
}