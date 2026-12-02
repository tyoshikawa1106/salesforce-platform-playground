/** ログイン履歴のWrapperの振る舞いを検証する。 */
@IsTest
private class LoginHistoryExplorerWrapperTest {
    private static User testUser = new User(Id = UserInfo.getUserId());

    /** 履歴のない月も空のページで応答する。 */
    @IsTest
    static void startsWithEmptyPage() {
        System.runAs(testUser) {
            Test.startTest();
            LoginHistoryExplorerWrapper page = new LoginHistoryExplorerWrapper();
            Assert.isTrue(page.records.isEmpty(), '空の結果を反復できる。');
            Assert.isNull(page.nextId, '空なら続きはない。');
            Test.stopTest();
        }
    }
}
