/**
 * 未完了ToDoの一括削除テスト
 */
@IsTest
private with sharing class TaskCleanupBatchTest {

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 非同期バッチを通した通常削除と対象外の保持
     */
    @IsTest
    static void softDeletesOnlyExpiredOpenTasks() {
        Task expired = new Task(Subject = '削除対象');
        Task recent = new Task(Subject = '最近作成');
        insert new List<Task>{expired, recent};
        Test.setCreatedDate(expired.Id, System.now().addYears(-4));

        System.runAs(testUser) {
            Test.startTest();
            Id jobId = Database.executeBatch(new TaskCleanupBatch());
            Test.stopTest();

            Set<Id> ids = new Set<Id>{expired.Id, recent.Id};
            Map<Id, Task> records = new Map<Id, Task>([SELECT Id, IsDeleted FROM Task WHERE Id IN :ids ALL ROWS]);
            Assert.isTrue(records.get(expired.Id).IsDeleted, '期限を過ぎた未完了ToDoはごみ箱に移動');
            Assert.isFalse(records.get(recent.Id).IsDeleted, '最近作成したToDoは保持');
            Assert.areEqual(0, [SELECT NumberOfErrors FROM AsyncApexJob WHERE Id = :jobId].NumberOfErrors, 'バッチがエラーなく完了');
        }
    }

    /**
     * シリーズ内の未完了の回だけをごみ箱へ移動
     */
    @IsTest
    static void preservesSeriesAndClosedSibling() {
        Date firstDay = Date.today();
        Task series = new Task(
            Subject = 'シリーズ内の削除', IsRecurrence = true, RecurrenceType = 'RecursDaily',
            RecurrenceInterval = 1, RecurrenceStartDateOnly = firstDay,
            RecurrenceEndDateOnly = firstDay.addDays(1), RecurrenceTimeZoneSidKey = 'Asia/Tokyo'
        );
        insert series;
        List<Task> occurrences = [
            SELECT Id, Status FROM Task
            WHERE RecurrenceActivityId = :series.Id AND IsRecurrence = false ORDER BY ActivityDate
        ];
        Assert.areEqual(2, occurrences.size(), '2回のToDoを持つシリーズを準備');
        occurrences[1].Status = 'Completed';
        update occurrences[1];
        Datetime oldDate = System.now().addYears(-4);
        Test.setCreatedDate(series.Id, oldDate);
        Test.setCreatedDate(occurrences[0].Id, oldDate);
        Test.setCreatedDate(occurrences[1].Id, oldDate);

        System.runAs(testUser) {
            Test.startTest();
            Database.executeBatch(new TaskCleanupBatch());
            Test.stopTest();

            Set<Id> ids = new Set<Id>{series.Id, occurrences[0].Id, occurrences[1].Id};
            Map<Id, Task> records = new Map<Id, Task>([SELECT Id, IsDeleted FROM Task WHERE Id IN :ids ALL ROWS]);
            Assert.isFalse(records.get(series.Id).IsDeleted, 'シリーズ親を保持');
            Assert.isTrue(records.get(occurrences[0].Id).IsDeleted, '期限を過ぎた未完了の回は通常削除');
            Assert.isFalse(records.get(occurrences[1].Id).IsDeleted, '完了済みの回を保持');
        }
    }

    /**
     * 開始時に未完了でも削除直前に完了していれば保持
     */
    @IsTest
    static void keepsTaskClosedAfterStart() {
        Task candidate = new Task(Subject = '開始後に完了');
        insert candidate;
        Test.setCreatedDate(candidate.Id, System.now().addYears(-4));

        System.runAs(testUser) {
            Test.startTest();
            TaskCleanupBatch batch = new TaskCleanupBatch();
            Database.QueryLocatorIterator candidates = batch.start(null).iterator();
            List<Task> scope = new List<Task>{(Task)candidates.next()};
            candidate.Status = 'Completed';
            update candidate;
            batch.execute(null, scope);
            Test.stopTest();

            Assert.areEqual(1, [SELECT COUNT() FROM Task WHERE Id = :candidate.Id AND IsClosed = true], '完了したToDoを保持');
        }
    }
}
