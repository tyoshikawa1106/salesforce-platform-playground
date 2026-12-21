/**
 * Sandboxマスキングバッチ
 */
@IsTest
private with sharing class SandboxMaskingBatchSelectorTest {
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
            insert as user new List<Account>{ account, excluded };
            Test.startTest();
            Database.QueryLocatorIterator rows = selector.selectRecords(
                'Account',
                ' WHERE Name = \'テスト\'',
                'Id'
            ).iterator();
            Test.stopTest();
            Assert.isTrue(rows.hasNext());
            Assert.areEqual(account.Id, rows.next().Id);
            Assert.isFalse(rows.hasNext());
        }
    }

    /**
     * ジョブID未指定時は照会を省略し、存在しないIDで他のジョブを返さない
     */
    @IsTest
    static void testSelectJobs() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Integer before = Limits.getQueries();
            List<AsyncApexJob> jobs = selector.selectJobs(null);
            Assert.areEqual(before, Limits.getQueries());
            Assert.isTrue(jobs.isEmpty());
            // 未指定と異なり、有効な形式で存在しないIDは照会で判定
            Id missingId = Id.valueOf(
                AsyncApexJob.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000000'
            );
            jobs = selector.selectJobs(missingId);
            Integer queries = Limits.getQueries();
            Test.stopTest();
            Assert.areEqual(before + 1, queries);
            Assert.isTrue(jobs.isEmpty());
        }
    }
}