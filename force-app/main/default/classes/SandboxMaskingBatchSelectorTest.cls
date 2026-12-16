/**
 * Sandboxマスキングバッチ
 */
@IsTest
private class SandboxMaskingBatchSelectorTest {

    private static SandboxMaskingBatchSelector selector = new SandboxMaskingBatchSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 抽出条件に一致した取引先だけをバッチ対象に選択
     */
    @IsTest
    static void testSelectRecords() {
        System.runAs(testAdminUser) {
            Account account = new Account(Name = 'テスト');
            Account excluded = new Account(Name = '対象外');
            insert as user new List<Account>{account, excluded};
            Test.startTest();
            Database.QueryLocatorIterator rows = selector.selectRecords('Account', ' WHERE Name = \'テスト\'', 'Id').iterator();
            Test.stopTest();
            Assert.isTrue(rows.hasNext());
            Assert.areEqual(account.Id, rows.next().Id);
            Assert.isFalse(rows.hasNext());
        }
    }

    /**
     * ジョブID未指定時の照会省略
     */
    @IsTest
    static void testSelectJobs() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Integer before = Limits.getQueries();
            List<AsyncApexJob> jobs = selector.selectJobs(null);
            Assert.areEqual(before, Limits.getQueries());
            Test.stopTest();
            Assert.isTrue(jobs.isEmpty());
        }
    }
}