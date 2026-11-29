/** Sandboxマスキングの Selector の動作を確認 */
@IsTest
private class SandboxMaskingSelectorTest {
    @IsTest
    static void verifiesSelectorBehavior() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Account account = new Account(Name = 'テスト');
            insert as user account;
            Assert.areEqual(1, new SandboxMaskingSelector().countRecords('Account', ''));
        }
    }
}
