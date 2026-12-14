/**
 * テストデータ一括削除画面
 */
@IsTest
private with sharing class TestDataDeleteSelectorTest {

    private static TestDataDeleteSelector selector = new TestDataDeleteSelector();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ジョブ ID 未指定時の最新ジョブ照会の省略
     */
    @IsTest
    static void testGetJobs1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Integer beforeQueries = Limits.getQueries();
            Assert.isTrue(selector.getJobs(null).isEmpty());
            Assert.areEqual(beforeQueries, Limits.getQueries());
            Test.stopTest();
        }
    }

    /**
     * 名称に関係なく対象オブジェクトの残件数を取得
     */
    @IsTest
    static void testGetRemaining() {
        System.runAs(testAdminUser) {
            insert new Account(Name = '手作業相当');
            Test.startTest();
            Integer remaining = selector.getRemaining('Account');
            Test.stopTest();
            Assert.areEqual(1, remaining);
        }
    }

    /**
     * テストデータ削除の権限判定に使う実行ユーザー情報を取得
     */
    @IsTest
    static void testGetPermissions() {
        System.runAs(testAdminUser) {
            insert new Account(Name = '手作業相当');
            Test.startTest();
            List<UserPermissionAccess> permissions = selector.getPermissions();
            Test.stopTest();
            Assert.areEqual(1, permissions.size());
        }
    }

    /**
     * テストデータ削除の実行中ジョブがなければ空の一覧を返す
     */
    @IsTest
    static void testGetActiveJobs() {
        System.runAs(testAdminUser) {
            insert new Account(Name = '手作業相当');
            Test.startTest();
            List<AsyncApexJob> active = selector.getActiveJobs();
            Test.stopTest();
            Assert.isTrue(active.isEmpty());
        }
    }

    /**
     * テストデータ削除の環境判定に使う組織情報を1件取得
     */
    @IsTest
    static void testGetOrganizations() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id jobId = Database.executeBatch(new TestDataDeleteBatch(new TestDataDeleteBatchWrapper()), 200);
            List<Organization> organizations = selector.getOrganizations();
            Assert.areEqual(1, organizations.size());
            System.abortJob(jobId);
            Test.stopTest();
        }
    }

    /**
     * 指定IDの削除ジョブを追跡用に取得
     */
    @IsTest
    static void testGetJobs2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Id jobId = Database.executeBatch(new TestDataDeleteBatch(new TestDataDeleteBatchWrapper()), 200);
            Assert.areEqual(jobId, selector.getJobs(jobId)[0].Id);
            System.abortJob(jobId);
            Test.stopTest();
        }
    }

}