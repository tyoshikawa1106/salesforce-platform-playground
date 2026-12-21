/**
 * 組織エクスプローラー画面
 */
@IsTest
private with sharing class OrgExplorerAccessPolicyTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 読み取り項目をID・氏名・有効状態に限定
     */
    @IsTest
    static void testGetUserFields1() {
        System.runAs(testAdminUser) {
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.usersEnabled = true;
            access.managerEnabled = false;
            access.membershipEnabled = false;
            access.titleEnabled = false;
            access.departmentEnabled = false;
            access.emailEnabled = false;
            access.employeeNumberEnabled = false;
            access.profileEnabled = false;
            Test.startTest();
            List<String> fields = access.getUserFields('MANAGER_MEMBERS');
            Test.stopTest();
            Assert.areEqual(new List<String>{ 'Id', 'Name', 'IsActive' }, fields);
        }
    }

    /**
     * 参照権限に従ってメンバー一覧の列と表示順を決定
     */
    @IsTest
    static void testGetMemberColumns1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 参照できない任意項目を除外
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.usersEnabled = true;
            access.managerEnabled = false;
            access.membershipEnabled = false;
            access.titleEnabled = false;
            access.departmentEnabled = false;
            access.emailEnabled = false;
            access.employeeNumberEnabled = false;
            access.profileEnabled = false;

            List<String> columns = access.getMemberColumns('ROLE_MEMBERS');

            Assert.areEqual(new List<String>{ 'label', 'isActive' }, columns);

            // 範囲に必要な項目とロール列だけを選択
            access = new OrgExplorerAccessPolicy();
            access.usersEnabled = true;
            access.managerEnabled = true;
            access.membershipEnabled = true;
            access.rolesEnabled = true;
            access.profileEnabled = true;
            access.employeeNumberEnabled = true;

            columns = access.getMemberColumns('MANAGER_MEMBERS');
            access.rolesEnabled = false;
            List<String> deniedColumns = access.getMemberColumns('MANAGER_MEMBERS');

            Assert.areEqual(columns.indexOf('employeeNumber') + 1, columns.indexOf('profileName'));
            Assert.areEqual(columns.indexOf('profileName') + 1, columns.indexOf('roleName'));
            Assert.isFalse(deniedColumns.contains('roleName'));
            Test.stopTest();
        }
    }

    /**
     * 表示できる項目がない場合はカードの項目ラベルを返さない
     */
    @IsTest
    static void testGetCardFieldLabels1() {
        System.runAs(testAdminUser) {
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.usersEnabled = true;
            access.managerEnabled = false;
            access.membershipEnabled = false;
            access.titleEnabled = false;
            access.departmentEnabled = false;
            access.emailEnabled = false;
            access.employeeNumberEnabled = false;
            access.profileEnabled = false;
            Test.startTest();
            Map<String, String> cardLabels = access.getCardFieldLabels();
            Test.stopTest();
            Assert.isTrue(cardLabels.isEmpty());
        }
    }

    /**
     * 参照できない項目を見出しから除外し、ロール列の重複を防ぐ
     */
    @IsTest
    static void testGetMemberColumnLabels1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 参照できない任意項目を除外
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.usersEnabled = true;
            access.managerEnabled = false;
            access.membershipEnabled = false;
            access.titleEnabled = false;
            access.departmentEnabled = false;
            access.emailEnabled = false;
            access.employeeNumberEnabled = false;
            access.profileEnabled = false;

            Map<String, String> columnLabels = access.getMemberColumnLabels('ROLE_MEMBERS');

            Assert.areEqual(new Set<String>{ 'label', 'isActive' }, columnLabels.keySet());

            // 範囲に必要な項目とロール列だけを選択
            access = new OrgExplorerAccessPolicy();
            access.usersEnabled = true;
            access.managerEnabled = true;
            access.membershipEnabled = true;
            access.rolesEnabled = true;
            access.profileEnabled = true;
            access.employeeNumberEnabled = true;

            Map<String, String> labels = access.getMemberColumnLabels('MANAGER_MEMBERS');
            access.rolesEnabled = false;
            Map<String, String> deniedLabels = access.getMemberColumnLabels('MANAGER_MEMBERS');

            Assert.isFalse(labels.containsKey('roleName'));
            Assert.isFalse(deniedLabels.containsKey('roleName'));
            Test.stopTest();
        }
    }

    /**
     * メンバー一覧とカードに同じ項目ラベルを表示
     */
    @IsTest
    static void testGetMemberColumnLabels2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 非公開の連絡先項目をノード検索から除外
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.usersEnabled = true;
            access.managerEnabled = true;
            access.membershipEnabled = true;
            access.rolesEnabled = true;
            access.titleEnabled = true;
            access.departmentEnabled = true;
            access.emailEnabled = true;
            access.employeeNumberEnabled = true;
            access.profileEnabled = true;

            Map<String, String> columnLabels = access.getMemberColumnLabels('ROLE_MEMBERS');

            Assert.areEqual(User.Department.getDescribe().getLabel(), columnLabels.get('department'));
            Assert.areEqual(User.Title.getDescribe().getLabel(), columnLabels.get('title'));
            Assert.areEqual(User.EmployeeNumber.getDescribe().getLabel(), columnLabels.get('employeeNumber'));
            Assert.isFalse(columnLabels.containsKey('role'));
            Assert.isFalse(columnLabels.containsKey('managerName'));

            // ユーザーを参照できない場合の空の表示列
            access = new OrgExplorerAccessPolicy();
            access.usersEnabled = false;

            Map<String, String> labels = access.getMemberColumnLabels('ROLE_MEMBERS');

            Assert.isTrue(labels.isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 部署・役職・ロールの項目ラベルをカードに設定
     */
    @IsTest
    static void testGetCardFieldLabels2() {
        System.runAs(testAdminUser) {
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.usersEnabled = true;
            access.managerEnabled = true;
            access.membershipEnabled = true;
            access.rolesEnabled = true;
            access.titleEnabled = true;
            access.departmentEnabled = true;
            access.emailEnabled = true;
            access.employeeNumberEnabled = true;
            access.profileEnabled = true;
            Test.startTest();
            Map<String, String> cardLabels = access.getCardFieldLabels();
            Test.stopTest();
            Assert.areEqual(
                new Map<String, String>{
                    'department' => User.Department.getDescribe().getLabel(),
                    'title' => User.Title.getDescribe().getLabel(),
                    'role' => User.UserRoleId.getDescribe().getLabel()
                },
                cardLabels
            );
        }
    }

    /**
     * 階層ノードの取得項目からメンバー詳細専用の連絡先情報を除外
     */
    @IsTest
    static void testGetUserFields2() {
        System.runAs(testAdminUser) {
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.usersEnabled = true;
            access.managerEnabled = true;
            access.membershipEnabled = true;
            access.rolesEnabled = true;
            access.titleEnabled = true;
            access.departmentEnabled = true;
            access.emailEnabled = true;
            access.employeeNumberEnabled = true;
            access.profileEnabled = true;
            Test.startTest();
            List<String> nodeFields = access.getUserFields('MANAGER_STRUCTURE');
            List<String> memberFields = access.getUserFields('MANAGER_MEMBERS');
            Test.stopTest();
            Assert.areEqual(
                new List<String>{ 'Id', 'Name', 'IsActive', 'ManagerId', 'UserRoleId', 'Title', 'Department' },
                nodeFields
            );
            Assert.areEqual(
                new List<String>{
                    'Id',
                    'Name',
                    'IsActive',
                    'ManagerId',
                    'UserRoleId',
                    'Title',
                    'Department',
                    'Email',
                    'EmployeeNumber',
                    'ProfileId'
                },
                memberFields
            );
        }
    }

    /**
     * 必須項目の参照権限がない場合は列を公開しない
     */
    @IsTest
    static void testGetMemberColumns2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 非公開の連絡先項目をノード検索から除外
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.usersEnabled = true;
            access.managerEnabled = true;
            access.membershipEnabled = true;
            access.rolesEnabled = true;
            access.titleEnabled = true;
            access.departmentEnabled = true;
            access.emailEnabled = true;
            access.employeeNumberEnabled = true;
            access.profileEnabled = true;

            List<String> columns = access.getMemberColumns('ROLE_MEMBERS');

            Assert.areEqual(
                new List<String>{
                    'label',
                    'email',
                    'department',
                    'title',
                    'managerName',
                    'employeeNumber',
                    'profileName',
                    'isActive'
                },
                columns
            );

            // ユーザーを参照できない場合の空の表示列
            access = new OrgExplorerAccessPolicy();
            access.usersEnabled = false;

            columns = access.getMemberColumns('ROLE_MEMBERS');

            Assert.isTrue(columns.isEmpty());
            Test.stopTest();
        }
    }

    /**
     * 範囲に必要な項目とロール列だけを選択
     */
    @IsTest
    static void testGetUserFields3() {
        System.runAs(testAdminUser) {
            OrgExplorerAccessPolicy access = new OrgExplorerAccessPolicy();
            access.usersEnabled = true;
            access.managerEnabled = true;
            access.membershipEnabled = true;
            access.rolesEnabled = true;
            access.profileEnabled = true;
            access.employeeNumberEnabled = true;
            Test.startTest();
            List<String> candidateFields = access.getUserFields('MANAGER_SEARCH');
            List<String> roleFields = access.getUserFields('ROLE_MEMBERS');
            List<String> managerFields = access.getUserFields('MANAGER_MEMBERS');
            access.rolesEnabled = false;
            List<String> deniedFields = access.getUserFields('MANAGER_MEMBERS');
            Test.stopTest();
            Assert.isFalse(candidateFields.contains('ManagerId'));
            Assert.isFalse(candidateFields.contains('UserRoleId'));
            Assert.isFalse(candidateFields.contains('EmployeeNumber'));
            Assert.isTrue(roleFields.contains('EmployeeNumber'));
            Assert.isTrue(managerFields.contains('EmployeeNumber'));
            Assert.isFalse(roleFields.contains('UserRoleId'));
            Assert.isTrue(managerFields.contains('UserRoleId'));
            Assert.isFalse(deniedFields.contains('UserRoleId'));
        }
    }

    /**
     * 画面に公開する例外の文言を限定
     */
    @IsTest
    static void testCreateException() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 内部失敗を固定の公開エラーへ変換
            OrgExplorerAccessPolicy.requireValidRequest(null);
            OrgExplorerAccessPolicy.requireValidRequest('');
            AuraHandledException error = OrgExplorerAccessPolicy.createException('SERVER_ERROR');

            Assert.areEqual('取得できませんでした。時間をおいてもう一度お試しください。', error.getMessage());

            // 参照拒否を内部の照会情報なしで通知
            error = OrgExplorerAccessPolicy.createException('ACCESS_DENIED');

            Assert.areEqual('参照権限が必要です。システム管理者にお問い合わせください。', error.getMessage());

            // 内部例外を固定メッセージへ変換し、公開済み例外を保持
            AuraHandledException unknown = OrgExplorerAccessPolicy.createPublicException(
                new IllegalArgumentException('非公開の引数')
            );
            AuraHandledException fallback = OrgExplorerAccessPolicy.createException('UNKNOWN');

            Assert.areEqual(unknown.getMessage(), fallback.getMessage());
            Test.stopTest();
        }
    }

    /**
     * 検証失敗時のエラー応答
     */
    @IsTest
    static void testRequireValidRequest() {
        System.runAs(testAdminUser) {
            Test.startTest();
            try {
                OrgExplorerAccessPolicy.requireValidRequest('INVALID_REQUEST');
                Assert.fail();
            } catch (AuraHandledException e) {
                Assert.areEqual('入力内容を確認してください。', e.getMessage());
            }
            Test.stopTest();
        }
    }

    /**
     * 内部例外を固定メッセージへ変換し、公開済み例外を保持
     */
    @IsTest
    static void testCreatePublicException() {
        System.runAs(testAdminUser) {
            AuraHandledException published = OrgExplorerAccessPolicy.createException('NOT_FOUND_OR_UNAVAILABLE');
            Test.startTest();
            AuraHandledException retained = OrgExplorerAccessPolicy.createPublicException(published);
            AuraHandledException queryFailure = OrgExplorerAccessPolicy.createPublicException(
                new QueryException('非公開の検索語')
            );
            AuraHandledException cursorFailure = OrgExplorerAccessPolicy.createPublicException(
                new System.FatalCursorException('非公開の継続位置')
            );
            AuraHandledException unknown = OrgExplorerAccessPolicy.createPublicException(
                new IllegalArgumentException('非公開の引数')
            );
            Test.stopTest();
            Assert.areEqual(published, retained);
            Assert.areEqual('参照権限が必要です。システム管理者にお問い合わせください。', queryFailure.getMessage());
            Assert.areEqual(
                'ページの有効期限または条件が変わりました。再読込してください。',
                cursorFailure.getMessage()
            );
            Assert.areEqual('取得できませんでした。時間をおいてもう一度お試しください。', unknown.getMessage());
        }
    }
}