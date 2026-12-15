/**
 * テストデータ一括削除画面
 */
@IsTest
private with sharing class TestDataDeleteServiceTest {

    private static TestDataDeleteService service = new TestDataDeleteService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 権限と削除計画に応じた画面情報を確認
     */
    @IsTest
    static void testCreateView() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 実行権限と組織種別から画面の表示内容と取得範囲を決定
            // すべてのデータの編集権限がなければ拒否
            UserPermissionAccess permissionsPermission = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsModifyAllData":false}',
                UserPermissionAccess.class
            );
            TestDataDeleteWrapper permissionsResult = service.createView(
                new List<UserPermissionAccess>{ permissionsPermission },
                TestDataDeleteService.Environment.DEVELOPMENT
            );
            Assert.isTrue(permissionsResult.errorMessage.contains('すべてのデータの編集'));
            Assert.isTrue(permissionsResult.objectNames.isEmpty());

            // 本番環境を拒否
            permissionsResult = service.createView(
                new List<UserPermissionAccess>(),
                TestDataDeleteService.Environment.DISALLOWED
            );
            Assert.isTrue(permissionsResult.errorMessage.contains('開発組織'));

            // 全ファイル照会権限がない場合の削除条件
            permissionsPermission = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsModifyAllData":true,"PermissionsQueryAllFiles":false}',
                UserPermissionAccess.class
            );

            permissionsResult = service.createView(
                new List<UserPermissionAccess>{ permissionsPermission },
                TestDataDeleteService.Environment.DEVELOPMENT
            );

            Assert.isTrue(permissionsResult.objectNames.contains('ContentDocument'));
            Assert.isFalse(permissionsResult.errorMessage.contains('すべてのファイルを照会'));

            // 実効権限から削除計画と表示名を生成
            UserPermissionAccess planPermission = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsModifyAllData":true,"PermissionsQueryAllFiles":true}',
                UserPermissionAccess.class
            );
            TestDataDeleteWrapper planResult = service.createView(
                new List<UserPermissionAccess>{ planPermission },
                TestDataDeleteService.Environment.DEVELOPMENT
            );
            Assert.isTrue(planResult.objectNames.contains('Account'));
            Assert.isTrue(planResult.labels.containsKey('Account'));
            Test.stopTest();
        }
    }

    /**
     * 固定計画外のオブジェクトを拒否
     */
    @IsTest
    static void testCheckObject() {
        System.runAs(testAdminUser) {
            Test.startTest();
            TestDataDeleteWrapper initial = new TestDataDeleteWrapper();
            initial.objectNames.add('Account');
            TestDataDeleteWrapper result = service.checkObject(initial, 'User');
            Assert.isTrue(result.errorMessage.contains('対象では'));
            Assert.areEqual('', initial.errorMessage);
            Test.stopTest();
        }
    }

    /**
     * 確認のない削除要求と実行中の重複開始を拒否
     */
    @IsTest
    static void testCheckStart() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 未確認の削除要求を拒否
            TestDataDeleteWrapper result = service.checkStart(
                new TestDataDeleteWrapper(),
                new List<AsyncApexJob>(),
                ''
            );
            Assert.isTrue(result.errorMessage.contains('確認'));

            // 実行中ジョブがあれば拒否
            result = service.checkStart(
                new TestDataDeleteWrapper(),
                new List<AsyncApexJob>{ new AsyncApexJob() },
                'DELETE_ALL'
            );
            Assert.areEqual('RUNNING', result.executionState);
            Assert.isTrue(result.errorMessage.contains('実行中'));
            Test.stopTest();
        }
    }

    /**
     * 削除計画の要求間の独立性
     */
    @IsTest
    static void testGetObjectNames() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<String> first = service.getObjectNames();
            List<String> second = service.getObjectNames();
            first.clear();
            Test.stopTest();
            Assert.areEqual('ContentDocument', second[0]);
            Assert.areEqual('Account', second[second.size() - 1]);
            Assert.isTrue(second.indexOf('Contact') < second.indexOf('Account'));
            Assert.isTrue(second.indexOf('PricebookEntry') < second.indexOf('Product2'));
            Assert.areEqual(second.size(), new Set<String>(second).size());
        }
    }

    /**
     * 組織種別・有効期限と組織情報の有無による実行環境の判定
     */
    @IsTest
    static void testGetEnvironment() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Datetime now = System.now();
            List<Organization> allowed = new List<Organization>{
                organization(false, 'Developer Edition', null),
                organization(true, 'Enterprise Edition', now.addDays(1))
            };
            List<Organization> denied = new List<Organization>{
                organization(true, 'Developer Edition', null),
                organization(false, 'Enterprise Edition', null),
                organization(false, 'Enterprise Edition', now.addDays(1)),
                organization(true, 'Developer Edition', now.addDays(-1))
            };
            for (Organization org : allowed) {
                Assert.areEqual(TestDataDeleteService.Environment.DEVELOPMENT, service.getEnvironment(new List<Organization>{org}));
            }
            for (Organization org : denied) {
                Assert.areEqual(TestDataDeleteService.Environment.DISALLOWED, service.getEnvironment(new List<Organization>{org}));
            }
            Assert.areEqual(TestDataDeleteService.Environment.DISALLOWED, service.getEnvironment(new List<Organization>()));
            Assert.areEqual(TestDataDeleteService.Environment.DISALLOWED, service.getEnvironment(null));
            Test.stopTest();
        }
    }

    /**
     * 未有効の機能と権限不足を取得済み情報から区別
     */
    @IsTest
    static void testCreateTargets() {
        System.runAs(testAdminUser) {
            Map<String, Schema.DescribeSObjectResult> descriptions = new Map<String, Schema.DescribeSObjectResult>{ 'Account' => Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED) };
            Test.startTest();
            TestDataDeleteWrapper wrapper = service.createTargets(descriptions, new Set<String>());
            Test.stopTest();
            Assert.isTrue(wrapper.unavailableObjects.contains('Contact'));
            Assert.isFalse(wrapper.unavailableObjects.contains('Account'));
            Assert.areEqual('Accountの参照・削除権限が必要です。システム管理者にお問い合わせください。', wrapper.errorMessage);
        }
    }

    /**
     * 削除対象の組織条件の準備
     * @param sandbox Sandboxとして扱うか
     * @param edition 組織のエディション
     * @param expiration 組織の有効期限
     * @return 削除対象の組織条件
     */
    private static Organization organization(Boolean sandbox, String edition, Datetime expiration) {
        return (Organization) JSON.deserialize(
            JSON.serialize(
                new Map<String, Object>{
                    'IsSandbox' => sandbox,
                    'OrganizationType' => edition,
                    'TrialExpirationDate' => expiration
                }
            ),
            Organization.class
        );
    }
}