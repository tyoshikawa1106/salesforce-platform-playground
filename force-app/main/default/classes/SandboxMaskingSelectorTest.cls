/**
 * マスキング対象の件数照会テスト
 */
@IsTest
private class SandboxMaskingSelectorTest {
    /**
     * マスキング設定の取得結果
     */
    @IsTest
    static void testCountRecords() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Account account = new Account(Name = 'テスト');
            insert as user account;
            Assert.areEqual(1, new SandboxMaskingSelector().countRecords('Account', ''));
        }
    }

    /**
     * 任意項目の欠落とシステム管理項目の除外
     */
    @IsTest
    static void testWritableFields() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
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