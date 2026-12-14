/**
 * Sandboxマスキングバッチ
 */
@IsTest
private class SandboxMaskingBatchSelectorTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * バッチ対象レコードの取得条件
     */
    @IsTest
    static void testRecords() {
        System.runAs(testAdminUser) {
            Account account = new Account(Name = 'テスト');
            insert as user account;
            Test.startTest();
            Database.QueryLocatorIterator rows = new SandboxMaskingBatchSelector().records('Account', '', 'Id').iterator();
            Test.stopTest();
            Assert.isTrue(rows.hasNext());
            Assert.areEqual(account.Id, rows.next().Id);
        }
    }
}