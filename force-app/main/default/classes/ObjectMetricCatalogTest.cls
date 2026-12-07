/**
 * 共通クラス: データボードの対象オブジェクト定義
 */
@IsTest
private with sharing class ObjectMetricCatalogTest {
    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * メトリクス定義の有無をキーで判定
     */
    @IsTest
    static void testHasDefinition() {
        Boolean hasAccounts;
        Boolean hasUnknownMetric;

        System.runAs(testUser) {
            Test.startTest();
            // カタログが既知キー、未知キー、空白キーを判別
            hasAccounts = ObjectMetricCatalog.hasDefinition('accounts');
            hasUnknownMetric = ObjectMetricCatalog.hasDefinition('unknown');
            Test.stopTest();
        }

        Assert.isTrue(
            hasAccounts,
            'Catalog は設定済みメトリクスキーを存在ありとして返す必要あり'
        );
        Assert.isFalse(
            hasUnknownMetric,
            'Catalog は未知のメトリクスキーを存在なしとして返す必要あり'
        );
    }

    /**
     * メトリクス定義の有無をキーで判定
     */
    @IsTest
    static void testGetDefinition1() {
        ObjectMetricCatalog.MetricDefinition blankDefinition;

        System.runAs(testUser) {
            Test.startTest();
            // カタログが既知キー、未知キー、空白キーを判別
            blankDefinition = ObjectMetricCatalog.getDefinition(' ');
            Test.stopTest();
        }

        Assert.isNull(
            blankDefinition,
            '空白のメトリクスキーは定義に解決しない必要あり'
        );
    }

    @IsTest
    static void testGetDefinitions() {
        System.runAs(testUser) {
            Test.startTest();
            // カード順とオブジェクトの対応を維持
            List<ObjectMetricCatalog.MetricDefinition> definitions = ObjectMetricCatalog.getDefinitions();

            Assert.areEqual(27, definitions.size(), '定義済みの全カードを返す');
            Assert.areEqual('accounts', definitions[0].key, '取引先を先頭へ表示');
            Assert.areEqual('users', definitions[26].key, 'ユーザーを末尾へ表示');

            // 取得後の一覧変更に対するカタログの独立性
            definitions = ObjectMetricCatalog.getDefinitions();
            definitions.clear();
            List<ObjectMetricCatalog.MetricDefinition> nextDefinitions = ObjectMetricCatalog.getDefinitions();

            Assert.areEqual(27, nextDefinitions.size(), '返却一覧の変更を内部定義へ反映しない');
            Test.stopTest();
        }
    }

    @IsTest
    static void testGetDefinition2() {
        System.runAs(testUser) {
            Test.startTest();
            // カード順とオブジェクトの対応を維持
            ObjectMetricCatalog.MetricDefinition account = ObjectMetricCatalog.getDefinition('accounts');

            Assert.areEqual('Account', account.objectApiName, '表示キーを正式なオブジェクトへ対応');
            Assert.areEqual('取引先', account.label, '表示ラベルを維持');
            Assert.areEqual('standard:account', account.iconName, '対象アイコンを維持');

            // 表示キー未指定時の検索結果
            ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition(null);

            Assert.isNull(definition, 'nullキーは未定義');
            Test.stopTest();
        }
    }

    /**
     * 動的検索の対象を定義済みオブジェクトに限定
     */
    @IsTest
    static void testHasObjectApiName() {
        System.runAs(testUser) {
            Test.startTest();
            Boolean allowed = ObjectMetricCatalog.hasObjectApiName('Account');
            Boolean denied = ObjectMetricCatalog.hasObjectApiName('Organization');
            Boolean blank = ObjectMetricCatalog.hasObjectApiName(' ');
            Test.stopTest();
            Assert.isTrue(allowed, '定義済みの対象を許可');
            Assert.isFalse(denied, '未定義の対象を拒否');
            Assert.isFalse(blank, '空白を対象にしない');
        }
    }

}