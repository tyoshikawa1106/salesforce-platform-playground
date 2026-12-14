/**
 * Sandboxマスキング画面
 */
@IsTest
private class SandboxMaskingSelectorTest {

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
            Assert.areEqual(1, new SandboxMaskingSelector().countRecords('Account', ''));
            Test.stopTest();
        }
    }

    /**
     * 任意項目の欠落とシステム管理項目の除外
     */
    @IsTest
    static void testWritableFields() {
        System.runAs(testAdminUser) {
            SandboxMaskingSelector selector = new SandboxMaskingSelector();
            Test.startTest();
            List<EntityParticle> fields = selector.writableFields('ContentVersion', new Set<String>{'Title', 'FileExtension', 'Unknown__c'});
            Assert.areEqual(1, fields.size());
            Assert.areEqual('Title', fields[0].QualifiedApiName);
            Assert.isTrue(selector.writableFields('ContentVersion', new Set<String>()).isEmpty());
            Test.stopTest();
        }
    }
}