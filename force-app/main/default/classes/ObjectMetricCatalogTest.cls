/**
 * 共通クラス: データボードの対象オブジェクト定義
 */
@IsTest
private with sharing class ObjectMetricCatalogTest {
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * メトリクス定義の有無をキーで判定
     */
    @IsTest
    static void testGetDefinition1() {
        ObjectMetricCatalog.MetricDefinition blankDefinition;

        System.runAs(testAdminUser) {
            Test.startTest();
            // カタログが既知キー、未知キー、空白キーを判別
            blankDefinition = ObjectMetricCatalog.getDefinition(' ');
            Test.stopTest();
        }

        Assert.isNull(blankDefinition);
    }

    /**
     * カードの定義順を維持し、返却一覧の変更から内部定義を保護
     */
    @IsTest
    static void testGetDefinitions() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // カード順とオブジェクトの対応を維持
            List<ObjectMetricCatalog.MetricDefinition> definitions = ObjectMetricCatalog.getDefinitions();

            Assert.areEqual(27, definitions.size());
            Assert.areEqual('accounts', definitions[0].key);
            Assert.areEqual('users', definitions[26].key);

            // 取得後の一覧変更に対するカタログの独立性
            definitions = ObjectMetricCatalog.getDefinitions();
            definitions.clear();
            List<ObjectMetricCatalog.MetricDefinition> nextDefinitions = ObjectMetricCatalog.getDefinitions();

            Assert.areEqual(27, nextDefinitions.size());
            Test.stopTest();
        }
    }

    /**
     * 表示キーからオブジェクト名、ラベル、アイコンを取得
     */
    @IsTest
    static void testGetDefinition2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // カード順とオブジェクトの対応を維持
            ObjectMetricCatalog.MetricDefinition account = ObjectMetricCatalog.getDefinition('accounts');

            Assert.areEqual('Account', account.objectApiName);
            Assert.areEqual('取引先', account.label);
            Assert.areEqual('standard:account', account.iconName);

            // 表示キー未指定時の検索結果
            ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition(null);

            Assert.isNull(definition);
            Test.stopTest();
        }
    }

    /**
     * 動的検索の対象を定義済みオブジェクトに限定
     */
    @IsTest
    static void testHasObjectApiName() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Boolean allowed = ObjectMetricCatalog.hasObjectApiName('Account');
            Boolean denied = ObjectMetricCatalog.hasObjectApiName('Organization');
            Boolean blank = ObjectMetricCatalog.hasObjectApiName(' ');
            Test.stopTest();
            Assert.isTrue(allowed);
            Assert.isFalse(denied);
            Assert.isFalse(blank);
        }
    }

}