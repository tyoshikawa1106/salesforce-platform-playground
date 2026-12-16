/**
 * Sandboxマスキング画面
 */
@IsTest
private class SandboxMaskingSelectorTest {

    private static SandboxMaskingSelector selector = new SandboxMaskingSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * マスキング設定の取得結果
     */
    @IsTest
    static void testCountRecords() {
        System.runAs(testAdminUser) {
            Account account = new Account(Name = 'テスト');
            insert as user account;
            Test.startTest();
            Integer before = Limits.getQueries();
            Assert.areEqual(0, selector.countRecords('  ', ''));
            Assert.areEqual(before, Limits.getQueries());
            Assert.areEqual(1, selector.countRecords('Account', ''));
            Test.stopTest();
        }
    }

    /**
     * 任意項目の欠落とシステム管理項目の除外
     */
    @IsTest
    static void testSelectWritableFields() {
        System.runAs(testAdminUser) {
            Test.startTest();
            List<EntityParticle> fields = selector.selectWritableFields('ContentVersion', new Set<String>{'Title', 'FileExtension', 'Unknown__c'});
            Assert.areEqual(1, fields.size());
            Assert.areEqual('Title', fields[0].QualifiedApiName);
            Assert.isTrue(selector.selectWritableFields('ContentVersion', new Set<String>()).isEmpty());
            Test.stopTest();
        }
    }
}