/**
 * 汎用レコード検索画面
 */
@IsTest
private with sharing class ObjectRecordSearchResultWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 検索結果と継続状態の設定、未設定時の初期値を確認
     */
    @IsTest
    static void testWithPageState() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 検索結果と次ページ有無を公開
            ObjectRecordSearchConfigWrapper config = createConfigWrapper();
            ObjectRecordSearchResultWrapper populatedWrapper;

            populatedWrapper = new ObjectRecordSearchResultWrapper(
                config,
                new List<ObjectRecordSearchRowWrapper>()
            )
                .withPageState(2, null, 50);

            Assert.areEqual('accounts', populatedWrapper.config.metricKey);
            Assert.areEqual(0, populatedWrapper.records.size());
            Assert.areEqual(50, populatedWrapper.pageSize);
            Assert.areEqual(2, populatedWrapper.pageNumber);
            Assert.areEqual(50, populatedWrapper.nextIndex);
            Assert.isFalse(populatedWrapper.hasNextPage);

            // null のレコード一覧と取得位置を既定値へ変換
            ObjectRecordSearchResultWrapper emptyWrapper;

            emptyWrapper = new ObjectRecordSearchResultWrapper(
                createConfigWrapper(),
                null
            )
                .withPageState(null, null, null);

            Assert.isTrue(emptyWrapper.records.isEmpty());
            Assert.areEqual(50, emptyWrapper.pageSize);
            Assert.areEqual(1, emptyWrapper.pageNumber);
            Assert.areEqual(0, emptyWrapper.nextIndex);
            Assert.isFalse(emptyWrapper.hasNextPage);
            Test.stopTest();
        }
    }

    /**
     * 検索設定のテスト入力
     * @return 検索設定のテスト入力
     */
    private static ObjectRecordSearchConfigWrapper createConfigWrapper() {
        Schema.DescribeSObjectResult objectDescribe = Account.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        );
        return new ObjectRecordSearchConfigWrapper(
            ObjectMetricCatalog.getDefinition('accounts'),
            Account.Name.getDescribe(),
            objectDescribe
        )
            .withDisplayFields(new List<ObjectRecordSearchFieldWrapper>());
    }
}