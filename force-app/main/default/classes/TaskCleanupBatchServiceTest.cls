/**
 * 未完了ToDoの保管期限のテスト
 */
@IsTest
private with sharing class TaskCleanupBatchServiceTest {

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * うるう日をまたいでも3暦年前の同時刻を使用
     */
    @IsTest
    static void preservesTimeAcrossLeapYear() {
        Datetime startedAt = Datetime.newInstanceGMT(2026, 3, 1, 12, 34, 56);

        System.runAs(testUser) {
            Test.startTest();
            TaskCleanupBatchService service = new TaskCleanupBatchService();
            Datetime cutoff = service.getCutoff(startedAt);
            Test.stopTest();

            Datetime expected = Datetime.newInstanceGMT(2023, 3, 1, 12, 34, 56);
            Assert.areEqual(expected, cutoff, '3暦年前の同時刻が上限');
        }
    }
}
