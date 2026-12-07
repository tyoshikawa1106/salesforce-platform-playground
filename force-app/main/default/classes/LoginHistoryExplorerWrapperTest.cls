/**
 * ログイン履歴エクスプローラー画面
 */
@IsTest
private class LoginHistoryExplorerWrapperTest {
    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 履歴がない月の空ページ
     */
    @IsTest
    static void testLoginHistoryExplorerWrapper() {
        System.runAs(testUser) {
            Test.startTest();
            LoginHistoryExplorerWrapper page = new LoginHistoryExplorerWrapper();
            Assert.isTrue(page.records.isEmpty(), '空の結果を反復できる。');
            Assert.isNull(page.nextId, '空なら続きはない。');
            Test.stopTest();
        }
    }
}