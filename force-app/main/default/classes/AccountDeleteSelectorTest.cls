/**
 * 取引先一括削除画面
 */
@IsTest
private with sharing class AccountDeleteSelectorTest {

    private static AccountDeleteSelector selector = new AccountDeleteSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 実行者自身の最新ジョブだけを取得
     */
    @IsTest
    static void testGetJobs1() {
        User otherUser = new User(
            ProfileId = UserInfo.getProfileId(),
            Alias = 'testuser',
            LastName = 'Delete job owner test',
            Email = 'test-user@example.com',
            Username = 'test-user.' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)) + '@example.com',
            TimeZoneSidKey = 'Asia/Tokyo',
            LocaleSidKey = 'ja_JP',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'ja'
        );
        insert otherUser;

        System.runAs(testAdminUser) {
            Test.startTest();
            Id jobId = Database.executeBatch(new AccountDeleteBatch(), 2000);
            Assert.areEqual(jobId, selector.getJobs(null)[0].Id);

            assertJobHidden(otherUser, null);
            System.abortJob(jobId);
            Test.stopTest();
        }
    }

    /**
     * 別ジョブが存在しても指定したジョブを追跡
     */
    @IsTest
    static void testGetJobs2() {
        User otherUser = new User(
            ProfileId = UserInfo.getProfileId(),
            Alias = 'testuser',
            LastName = 'Delete job owner test',
            Email = 'test-user@example.com',
            Username = 'test-user.' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)) + '@example.com',
            TimeZoneSidKey = 'Asia/Tokyo',
            LocaleSidKey = 'ja_JP',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'ja'
        );
        insert otherUser;

        System.runAs(testAdminUser) {
            Test.startTest();
            Id firstId = Database.executeBatch(new AccountDeleteBatch(), 2000);
            System.abortJob(firstId);
            Id secondId = Database.executeBatch(new AccountDeleteBatch(), 2000);
            Assert.areEqual(firstId, selector.getJobs(firstId)[0].Id);

            assertJobHidden(otherUser, firstId);
            System.abortJob(secondId);
            Assert.areEqual(firstId, selector.getJobs(firstId)[0].Id);
            Test.stopTest();
        }
    }

    /**
     * 登録済み削除ジョブの重複判定
     */
    @IsTest
    static void testGetActiveJobs() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id jobId = Database.executeBatch(new AccountDeleteBatch(), 2000);
            List<AsyncApexJob> jobs = selector.getActiveJobs();
            Assert.areEqual(1, jobs.size());
            Assert.areEqual(jobId, jobs[0].Id);
            System.abortJob(jobId);
            Test.stopTest();
        }
    }

    /**
     * 別の所有者から削除ジョブを参照できないことを確認
     * @param testAdminUser ジョブの実行者とは異なる同一プロファイルのユーザー
     * @param jobId 確認するジョブのID。最新ジョブを確認するときはnull
     */
    private static void assertJobHidden(User testAdminUser, Id jobId) {
        System.runAs(testAdminUser) {
            Assert.isTrue(selector.getJobs(jobId).isEmpty());
        }
    }
}