/**
 * 未完了ToDo削除バッチ
 */
@IsTest
private with sharing class TaskCleanupBatchServiceTest {

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * うるう日の3暦年前は2月末日まで対象
     */
    @IsTest
    static void testGetCutoffExclusive() {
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

    /**
     * 未保存の ToDo を削除できない場合の理由とステータスを確認
     */
    @IsTest
    static void testDescribeFailure() {
        System.runAs(testUser) {
            Task unsaved = new Task(Subject = '未保存のToDo');
            Test.startTest();
            try {
                delete as user unsaved;
                Assert.fail('IDがないToDoの削除は失敗する');
            } catch (DmlException e) {
                String reason = TaskCleanupBatchService.describeFailure(e);
                Assert.areEqual(e.getDmlMessage(0) + '（' + e.getDmlType(0) + '）', reason, '削除失敗の本文とステータスを保持');
            }
            Test.stopTest();
        }
    }
}