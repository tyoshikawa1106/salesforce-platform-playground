/** Sandboxマスキングの BatchSelector の動作を確認 */
@IsTest
private class SandboxMaskingBatchSelectorTest {
    @IsTest
    static void verifiesBatchSelectorBehavior() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Account account = new Account(Name = 'テスト');
            insert as user account;
            Database.QueryLocatorIterator rows = new SandboxMaskingBatchSelector().records('Account', '', 'Id').iterator();
            Assert.isTrue(rows.hasNext());
            Assert.areEqual(account.Id, rows.next().Id);
        }
    }
}
