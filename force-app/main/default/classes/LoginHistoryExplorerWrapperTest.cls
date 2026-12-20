/**
 * ログイン履歴エクスプローラー画面
 */
@IsTest
private with sharing class LoginHistoryExplorerWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 履歴がない月の空ページ
     */
    @IsTest
    static void testLoginHistoryExplorerWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            LoginHistoryExplorerWrapper wrapper = new LoginHistoryExplorerWrapper();
            Assert.isTrue(wrapper.records.isEmpty());
            Assert.isNull(wrapper.nextId);
            Assert.isNull(wrapper.nextTime);
            Assert.isNull(wrapper.cutoff);
            Test.stopTest();
        }
    }
}