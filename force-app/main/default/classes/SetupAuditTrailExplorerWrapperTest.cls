/**
 * 設定変更履歴エクスプローラー画面
 */
@IsTest
private with sharing class SetupAuditTrailExplorerWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 初期状態の空コレクション
     */
    @IsTest
    static void testSetupAuditTrailExplorerWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SetupAuditTrailExplorerWrapper wrapper = new SetupAuditTrailExplorerWrapper();
            SetupAuditTrailExplorerWrapper.Bucket bucket = new SetupAuditTrailExplorerWrapper.Bucket();
            Test.stopTest();
            // 先頭ページには前回検索の境界や集計条件を持ち越さない
            Assert.isNull(wrapper.nextId);
            Assert.isNull(wrapper.nextTime);
            Assert.isNull(wrapper.cutoff);
            Assert.isNull(wrapper.options);
            Assert.isNull(wrapper.userOptions);
            Assert.isNull(wrapper.userNames);
            Assert.isNull(wrapper.delegateNames);
            Assert.isNull(bucket.day);
            Assert.isNull(bucket.userId);
            Assert.isNull(bucket.userName);
            Assert.isNull(bucket.loginName);
            Assert.isNull(bucket.action);
            Assert.isNull(bucket.section);
            Assert.isNull(bucket.namespacePrefix);
            Assert.isNull(bucket.delegateUser);
            Assert.areEqual(0, bucket.count);
            Assert.areEqual(0, wrapper.records.size());
            Assert.areEqual(0, wrapper.buckets.size());
        }
    }
}