/**
 * 未完了ToDo削除バッチ
 */
@IsTest
private with sharing class TaskCleanupBatchServiceTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * うるう日の3暦年前は2月末日まで対象
     */
    @IsTest
    static void testGetCutoffExclusive() {
        Date startDate = Date.newInstance(2024, 2, 29);

        System.runAs(testAdminUser) {
            Test.startTest();
            TaskCleanupBatchService service = new TaskCleanupBatchService();
            Datetime cutoff = service.getCutoffExclusive(startDate);
            Test.stopTest();

            Datetime expected = Datetime.newInstance(2021, 3, 1, 0, 0, 0);
            Assert.areEqual(expected, cutoff);
        }
    }

    /**
     * 削除済みの ToDo を再度削除できない場合の理由とステータスを確認
     */
    @IsTest
    static void testDescribeFailure() {
        System.runAs(testAdminUser) {
            Task removed = new Task(Subject = '削除済みのToDo');
            insert as user removed;
            delete as user removed;
            Test.startTest();
            try {
                delete as user removed;
                Assert.fail();
            } catch (DmlException e) {
                String reason = TaskCleanupBatchService.describeFailure(e);
                Assert.areEqual(e.getDmlMessage(0) + '（' + e.getDmlType(0) + '）', reason);
            }
            Test.stopTest();
        }
    }
}