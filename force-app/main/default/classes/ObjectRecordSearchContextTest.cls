/**
 * レコード検索の設定と参照権限テスト
 */
@IsTest
private with sharing class ObjectRecordSearchContextTest {

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * コンストラクタに渡した検索設定を公開
     */
    @IsTest
    static void testObjectRecordSearchContext() {
        System.runAs(testUser) {
            Test.startTest();
            ObjectRecordSearchContext context = createContext();
            Assert.areEqual(
                'accounts',
                context.config.metricKey,
                'Context は LWC config wrapper を公開する必要あり'
            );
            Test.stopTest();
        }
    }

    /**
     * 照会項目には実在する表示項目を含める
     */
    @IsTest
    static void testGetQueryFieldApiNames() {
        System.runAs(testUser) {
            Test.startTest();
            ObjectRecordSearchContext context = createContext();
            Assert.isTrue(context.getQueryFieldApiNames().contains('Industry'), '設定済みの実在項目を検索へ含める');
            Assert.isFalse(context.getQueryFieldApiNames().contains('MissingField__c'), '存在しない表示項目を検索から除外');
            Test.stopTest();
        }
    }

    /**
     * 設定済み表示項目でのソートを許可
     */
    @IsTest
    static void testGetAllowedFieldApiNames() {
        System.runAs(testUser) {
            Test.startTest();
            ObjectRecordSearchContext context = createContext();
            Assert.isTrue(
                context.getAllowedFieldApiNames().contains('Industry'),
                'Context は設定済み表示項目のソートを許可する必要あり'
            );
            Test.stopTest();
        }
    }

    /**
     * カーソルの解析に使う項目型を保持
     */
    @IsTest
    static void testGetAllowedFieldDescribe() {
        System.runAs(testUser) {
            Test.startTest();
            ObjectRecordSearchContext context = createContext();
            Assert.areEqual(
                Schema.DisplayType.PICKLIST,
                context.getAllowedFieldDescribe('Industry').getType(),
                'Context はカーソル解析用の項目 describe を保つ必要あり'
            );
            Test.stopTest();
        }
    }

    /**
     * 取引先で実在する項目と存在しない項目を設定する
     * @return テスト対象の検索コンテキスト
     */
    private static ObjectRecordSearchContext createContext() {
        ObjectMetricCatalog.MetricDefinition definition = ObjectMetricCatalog.getDefinition(
            'accounts'
        );
        Schema.DescribeSObjectResult objectDescribe = Account.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        );
        List<ObjectRecordSearchFieldWrapper> displayFields = new List<ObjectRecordSearchFieldWrapper>{
            new ObjectRecordSearchFieldWrapper('Industry', 'Industry', 'text'),
            new ObjectRecordSearchFieldWrapper('MissingField__c', '存在しない項目', 'text')
        };
        return new ObjectRecordSearchContext(
            new ObjectRecordSearchConfigWrapper(
                    definition,
                    Account.Name.getDescribe(),
                    objectDescribe
                )
                .withDisplayFields(displayFields),
            Account.Name.getDescribe(),
            objectDescribe
        );
    }
}