/**
 * 取引先一括削除バッチ
 */
@IsTest
private with sharing class AccountDeleteBatchWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 初期値と複製した集計状態の独立性を確認
     */
    @IsTest
    static void testAccountDeleteBatchWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 空の結果を初期化
            AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper();
            Assert.areEqual(0, wrapper.successCount);
            Assert.areEqual(0, wrapper.failureCount);
            Assert.isTrue(wrapper.errorCounts.isEmpty());
            Assert.areEqual('', wrapper.errorMessage);

            // 可変状態を共有せず複製
            AccountDeleteBatchWrapper source = new AccountDeleteBatchWrapper();
            source.successCount = 2;
            source.failureCount = 1;
            source.errorCounts.put('DELETE_FAILED', 1);
            source.errorMessage = '実行できません。';
            AccountDeleteBatchWrapper copied = new AccountDeleteBatchWrapper(source);
            Assert.areEqual(2, copied.successCount);
            Assert.areEqual(1, copied.failureCount);
            Assert.areEqual(source.errorCounts, copied.errorCounts);
            Assert.areEqual(source.errorMessage, copied.errorMessage);
            copied.successCount++;
            copied.failureCount++;
            copied.errorCounts.put('DELETE_FAILED', 2);
            Assert.areEqual(2, source.successCount);
            Assert.areEqual(1, source.failureCount);
            Assert.areEqual(1, source.errorCounts.get('DELETE_FAILED'));
            Test.stopTest();
        }
    }
}