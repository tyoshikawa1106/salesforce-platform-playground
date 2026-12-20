/**
 * Apexバッチエクスプローラー画面
 */
@IsTest
private with sharing class ApexBatchExplorerWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 初期状態の一覧とカーソルは空で、基準日時は未設定
     */
    @IsTest
    static void testApexBatchExplorerWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ApexBatchExplorerWrapper wrapper = new ApexBatchExplorerWrapper();
            Assert.isTrue(wrapper.rows.isEmpty());
            Assert.areEqual('',wrapper.nextCursor);
            Assert.isNull(wrapper.columns);
            Assert.isNull(wrapper.cutoff);
            Test.stopTest();
        }
    }
}