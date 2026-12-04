/**
 * 画面の実効権限、許可対象、確認条件を検証
 */
@IsTest
private with sharing class TestDataDeleteServiceTest {

    private static TestDataDeleteService service = new TestDataDeleteService();
    private static User testUser = new User(Id = UserInfo.getUserId());

    @IsTest
    static void testCreateView1() {
        System.runAs(testUser) {
            Test.startTest();
            // すべてのデータの編集権限がなければ拒否
            UserPermissionAccess permission = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsModifyAllData":false}',
                UserPermissionAccess.class
            );
            TestDataDeleteWrapper result = service.createView(
                new List<UserPermissionAccess>{ permission },
                TestDataDeleteService.Environment.DEVELOPMENT
            );
            Assert.isTrue(result.errorMessage.contains('すべてのデータの編集'), '権限名を案内');
            Assert.isTrue(result.objectNames.isEmpty(), '未許可なら対象を取得しない');

            // 本番環境を拒否
            result = service.createView(
                new List<UserPermissionAccess>(),
                TestDataDeleteService.Environment.DISALLOWED
            );
            Assert.isTrue(result.errorMessage.contains('開発組織'), '本番を拒否');

            // 全ファイル照会権限がない場合の削除条件
            permission = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsModifyAllData":true,"PermissionsQueryAllFiles":false}',
                UserPermissionAccess.class
            );

            result = service.createView(
                new List<UserPermissionAccess>{ permission },
                TestDataDeleteService.Environment.DEVELOPMENT
            );

            Assert.isTrue(result.objectNames.contains('ContentDocument'), '全ファイル照会権限なしでも削除計画を生成');
            Assert.isFalse(result.errorMessage.contains('すべてのファイルを照会'), '全ファイル照会権限を必須にしない');
            Test.stopTest();
        }
    }

    /**
     * 固定計画外のオブジェクトを拒否
     */
    @IsTest
    static void testCheckObject() {

        System.runAs(testUser) {
            Test.startTest();
            TestDataDeleteWrapper initial = new TestDataDeleteWrapper();
            initial.objectNames.add('Account');
            TestDataDeleteWrapper result = service.checkObject(initial, 'User');
            Assert.isTrue(result.errorMessage.contains('対象では'), '任意のAPI名で検索しない');
            Assert.areEqual('', initial.errorMessage, '入力に副作用なし');
            Test.stopTest();
        }
    }

    @IsTest
    static void testCheckStart() {
        System.runAs(testUser) {
            Test.startTest();
            // 未確認の削除要求を拒否
            TestDataDeleteWrapper result = service.checkStart(
                new TestDataDeleteWrapper(),
                new List<AsyncApexJob>(),
                ''
            );
            Assert.isTrue(result.errorMessage.contains('確認'), '画面での確認が必須');

            // 実行中ジョブがあれば拒否
            result = service.checkStart(
                new TestDataDeleteWrapper(),
                new List<AsyncApexJob>{ new AsyncApexJob() },
                'DELETE_ALL'
            );
            Assert.areEqual('RUNNING', result.executionState, '実行中を明示');
            Assert.isTrue(result.errorMessage.contains('実行中'), '重複開始を拒否');
            Test.stopTest();
        }
    }

    /**
     * 実効権限から削除計画と表示名を生成
     */
    @IsTest
    static void testCreateView2() {

        System.runAs(testUser) {
            Test.startTest();
            UserPermissionAccess permission = (UserPermissionAccess) JSON.deserialize(
                '{"PermissionsModifyAllData":true,"PermissionsQueryAllFiles":true}',
                UserPermissionAccess.class
            );
            TestDataDeleteWrapper result = service.createView(
                new List<UserPermissionAccess>{ permission },
                TestDataDeleteService.Environment.DEVELOPMENT
            );
            Assert.isTrue(result.objectNames.contains('Account'), '対象一覧を生成');
            Assert.isTrue(result.labels.containsKey('Account'), '表示名を生成');
            Test.stopTest();
        }
    }

    /**
     * 削除計画の要求間の独立性
     */
    @IsTest
    static void testGetObjectNames() {

        System.runAs(testUser) {
            Test.startTest();
            List<String> first = service.getObjectNames();
            List<String> second = service.getObjectNames();
            first.clear();
            Test.stopTest();
            Assert.areEqual('ContentDocument', second[0], 'ファイルを先に削除');
            Assert.areEqual('Account', second[second.size() - 1], '取引先を最後に削除');
            Assert.isTrue(second.indexOf('Contact') < second.indexOf('Account'), '子を親より先に削除');
            Assert.isTrue(second.indexOf('PricebookEntry') < second.indexOf('Product2'), '価格を商品より先に削除');
            Assert.areEqual(second.size(), new Set<String>(second).size(), '同じ対象を重複登録しない');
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

    /**
     * 組織種別・有効期限と組織情報の有無による実行環境の判定
     */
    @IsTest
    static void testGetEnvironment() {
        System.runAs(testUser) {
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
                Assert.areEqual(TestDataDeleteService.Environment.DEVELOPMENT, service.getEnvironment(new List<Organization>{org}), 'Developer Edition と有効期限内の Scratch Org を許可 ' + org);
            }
            for (Organization org : denied) {
                Assert.areEqual(TestDataDeleteService.Environment.DISALLOWED, service.getEnvironment(new List<Organization>{org}), 'Sandbox・本番・Trial・期限切れ Scratch Org を拒否 ' + org);
            }
            Assert.areEqual(TestDataDeleteService.Environment.DISALLOWED, service.getEnvironment(new List<Organization>()), '組織が空の場合は拒否');
            Assert.areEqual(TestDataDeleteService.Environment.DISALLOWED, service.getEnvironment(null), '未取得時は拒否');
            Test.stopTest();
        }
    }

    /**
     * 未有効の機能と権限不足を取得済み情報から区別
     */
    @IsTest
    static void testCreateTargets() {

        System.runAs(testUser) {
            Map<String, Schema.DescribeSObjectResult> descriptions = new Map<String, Schema.DescribeSObjectResult>{ 'Account' => Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED) };
            Test.startTest();
            TestDataDeleteWrapper wrapper = service.createTargets(descriptions, new Set<String>());
            Test.stopTest();
            Assert.isTrue(wrapper.unavailableObjects.contains('Contact'), '定義がない対象だけを未有効と表示');
            Assert.isFalse(wrapper.unavailableObjects.contains('Account'), '権限不足を未有効と誤認しない');
            Assert.areEqual('Accountの参照・削除権限が必要です。', wrapper.errorMessage, '権限不足を開始前に案内');
        }
    }

}