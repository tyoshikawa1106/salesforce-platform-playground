/**
 * 取引先一括削除バッチ
 */
@IsTest
private with sharing class AccountDeleteBatchWrapperTest {

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 空の結果を初期化
     */
    @IsTest
    static void testAccountDeleteBatchWrapper1() {

        System.runAs(testUser) {
            Test.startTest();
            AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper();
            Test.stopTest();
            Assert.areEqual(0, wrapper.successCount, '成功件数の初期値');
            Assert.areEqual(0, wrapper.failureCount, '失敗件数の初期値');
            Assert.isTrue(wrapper.errorCounts.isEmpty(), '理由コードの初期値');
            Assert.areEqual('', wrapper.errorMessage, 'エラーなしの初期値');
        }
    }

    /**
     * 可変状態を共有せず複製
     */
    @IsTest
    static void testAccountDeleteBatchWrapper2() {

        System.runAs(testUser) {
            AccountDeleteBatchWrapper source = new AccountDeleteBatchWrapper();
            source.successCount = 2;
            source.failureCount = 1;
            source.errorCounts.put('DELETE_FAILED', 1);
            source.errorMessage = '実行できません。';
            Test.startTest();
            AccountDeleteBatchWrapper copied = new AccountDeleteBatchWrapper(source);
            Test.stopTest();
            Assert.areEqual(2, copied.successCount, '成功件数を引き継ぐ');
            Assert.areEqual(1, copied.failureCount, '失敗件数を引き継ぐ');
            Assert.areEqual(source.errorCounts, copied.errorCounts, '理由コードを引き継ぐ');
            Assert.areEqual(source.errorMessage, copied.errorMessage, 'エラーメッセージを引き継ぐ');
            copied.successCount++;
            copied.failureCount++;
            copied.errorCounts.put('DELETE_FAILED', 2);
            Assert.areEqual(2, source.successCount, 'コピーの更新が元の成功件数へ影響しない');
            Assert.areEqual(1, source.failureCount, 'コピーの更新が元の失敗件数へ影響しない');
            Assert.areEqual(1, source.errorCounts.get('DELETE_FAILED'), 'コピーのMapを独立させる');
        }
    }
}
