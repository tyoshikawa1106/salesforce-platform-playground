/**
 * 設定変更履歴エクスプローラー画面
 */
@IsTest
private class SetupAuditTrailExplorerWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 初期状態の空コレクション
     */
    @IsTest
    static void testSetupAuditTrailExplorerWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            SetupAuditTrailExplorerWrapper result = new SetupAuditTrailExplorerWrapper();
            SetupAuditTrailExplorerWrapper.Bucket bucket = new SetupAuditTrailExplorerWrapper.Bucket();
            Test.stopTest();
            Assert.areEqual(0, bucket.count);
            Assert.areEqual(0, result.records.size());
            Assert.areEqual(0, result.buckets.size());
        }
    }
}