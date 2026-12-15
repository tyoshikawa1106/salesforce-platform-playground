/**
 * ログイン履歴エクスプローラー画面
 */
@IsTest
private class LoginHistoryExplorerWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 履歴がない月の空ページ
     */
    @IsTest
    static void testLoginHistoryExplorerWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            LoginHistoryExplorerWrapper page = new LoginHistoryExplorerWrapper();
            Assert.isTrue(page.records.isEmpty());
            Assert.isNull(page.nextId);
            Test.stopTest();
        }
    }
}