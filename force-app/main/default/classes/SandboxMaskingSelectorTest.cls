/**
 * マスキング対象の件数照会テスト
 */
@IsTest
private class SandboxMaskingSelectorTest {
    /**
     * マスキング設定の取得結果
     */
    @IsTest
    static void verifiesSelectorBehavior() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Account account = new Account(Name = 'テスト');
            insert as user account;
            Assert.areEqual(1, new SandboxMaskingSelector().countRecords('Account', ''));
        }
    }
}