/**
 * 未完了ToDoの保管期限のテスト
 */
@IsTest
private with sharing class TaskCleanupBatchServiceTest {

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * うるう日の3暦年前は2月末日まで対象
     */
    @IsTest
    static void includesLastDayOfFebruaryForLeapDayStart() {
        Date startDate = Date.newInstance(2024, 2, 29);

        System.runAs(testUser) {
            Test.startTest();
            TaskCleanupBatchService service = new TaskCleanupBatchService();
            Datetime cutoff = service.getCutoffExclusive(startDate);
            Test.stopTest();

            Datetime expected = Datetime.newInstance(2021, 3, 1, 0, 0, 0);
            Assert.areEqual(expected, cutoff, '実行ユーザーの現地時刻で3月1日0時から保持');
        }
    }
}