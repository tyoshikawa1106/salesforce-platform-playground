/**
 * 未完了ToDo削除バッチ
 */
@IsTest
private with sharing class TaskCleanupBatchTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ログインユーザーの削除候補のうち、処理単位に含まれるToDoだけを削除
     */
    @IsTest
    static void testExecute1() {
        System.runAs(testAdminUser) {
            Task target = new Task(Subject = '今回の処理対象', OwnerId = testAdminUser.Id);
            Task remaining = new Task(Subject = '次の処理対象', OwnerId = testAdminUser.Id);
            insert new List<Task>{target, remaining};
            Datetime expired = System.now().addYears(-4);
            Test.setCreatedDate(target.Id, expired);
            Test.setCreatedDate(remaining.Id, expired);

            Test.startTest();
            TaskCleanupBatch batch = new TaskCleanupBatch();
            OrgEnvironment.sandboxOverride = true;
            Database.QueryLocatorIterator candidates = batch.start(null).iterator();
            Set<Id> selected = new Set<Id>();
            while (candidates.hasNext()) {
                Task candidate = (Task)candidates.next();
                selected.add(candidate.Id);
            }
            Assert.areEqual(new Set<Id>{target.Id, remaining.Id}, selected);
            batch.execute(null, new List<Task>{target});
            Test.stopTest();

            Map<Id, Task> results = new Map<Id, Task>([
                SELECT
                     Id
                    ,IsDeleted
                FROM
                    Task
                WHERE
                    Id IN: selected
                ALL ROWS
            ]);
            Assert.isTrue(results.get(target.Id).IsDeleted);
            Assert.isFalse(results.get(remaining.Id).IsDeleted);
        }
    }

    /**
     * 非同期バッチを通した通常削除と対象外の保持
     */
    @IsTest
    static void testExecute2() {
        Task expired = new Task(Subject = '削除対象');
        Task recent = new Task(Subject = '対象最終日の翌日');
        insert new List<Task>{expired, recent};
        Date lastEligibleDate = Date.today().addYears(-3);
        Datetime lastSecond = Datetime.newInstance(lastEligibleDate, Time.newInstance(23, 59, 59, 0));
        Test.setCreatedDate(expired.Id, lastSecond);
        Test.setCreatedDate(recent.Id, lastSecond.addSeconds(1));
        System.runAs(testAdminUser) {
            Test.startTest();
            TaskCleanupBatch batch = new TaskCleanupBatch();
            OrgEnvironment.sandboxOverride = true;
            Id jobId = Database.executeBatch(batch);
            Test.stopTest();

            Set<Id> ids = new Set<Id>{expired.Id, recent.Id};
            List<Task> tasks = [
                SELECT
                     Id
                    ,IsDeleted
                FROM
                    Task
                WHERE
                    Id IN: ids
                ALL ROWS
            ];
            Map<Id, Task> records = new Map<Id, Task>(tasks);
            Task expiredResult = records.get(expired.Id);
            Assert.isTrue(expiredResult.IsDeleted);
            Task recentResult = records.get(recent.Id);
            Assert.isFalse(recentResult.IsDeleted);
            List<AsyncApexJob> jobs = [
                SELECT
                     NumberOfErrors
                FROM
                    AsyncApexJob
                WHERE
                    Id =: jobId
            ];
            Assert.areEqual(0, jobs[0].NumberOfErrors);
        }
    }

    /**
     * シリーズ内の未完了の回だけをごみ箱へ移動
     */
    @IsTest
    static void testExecute3() {
        Date firstDay = Date.today();
        Task series = new Task(
            Subject = 'シリーズ内の削除', IsRecurrence = true, RecurrenceType = 'RecursDaily',
            RecurrenceInterval = 1, RecurrenceStartDateOnly = firstDay,
            RecurrenceEndDateOnly = firstDay.addDays(1), RecurrenceTimeZoneSidKey = 'Asia/Tokyo'
        );
        insert series;
        List<Task> occurrences = [
            SELECT
                 Id
                ,Status
            FROM
                Task
            WHERE
                RecurrenceActivityId =: series.Id
            AND
                IsRecurrence = false
            ORDER BY ActivityDate
        ];
        Integer occurrenceCount = occurrences.size();
        Assert.areEqual(2, occurrenceCount);
        occurrences[1].Status = 'Completed';
        update occurrences[1];
        Datetime now = System.now();
        Datetime oldDate = now.addYears(-4);
        Test.setCreatedDate(series.Id, oldDate);
        Test.setCreatedDate(occurrences[0].Id, oldDate);
        Test.setCreatedDate(occurrences[1].Id, oldDate);
        System.runAs(testAdminUser) {
            Test.startTest();
            TaskCleanupBatch batch = new TaskCleanupBatch();
            OrgEnvironment.sandboxOverride = true;
            Database.executeBatch(batch);
            Test.stopTest();

            Set<Id> ids = new Set<Id>{series.Id, occurrences[0].Id, occurrences[1].Id};
            List<Task> tasks = [
                SELECT
                     Id
                    ,IsDeleted
                FROM
                    Task
                WHERE
                    Id IN: ids
                ALL ROWS
            ];
            Map<Id, Task> records = new Map<Id, Task>(tasks);
            Task seriesResult = records.get(series.Id);
            Assert.isFalse(seriesResult.IsDeleted);
            Task openOccurrence = records.get(occurrences[0].Id);
            Assert.isTrue(openOccurrence.IsDeleted);
            Task closedOccurrence = records.get(occurrences[1].Id);
            Assert.isFalse(closedOccurrence.IsDeleted);
        }
    }

    /**
     * 開始時に未完了でも削除直前に完了していれば保持
     */
    @IsTest
    static void testExecute4() {
        Task candidate = new Task(Subject = '開始後に完了');
        insert candidate;
        Datetime now = System.now();
        Datetime oldDate = now.addYears(-4);
        Test.setCreatedDate(candidate.Id, oldDate);
        System.runAs(testAdminUser) {
            Test.startTest();
            TaskCleanupBatch batch = new TaskCleanupBatch();
            OrgEnvironment.sandboxOverride = true;
            Database.QueryLocator locator = batch.start(null);
            Database.QueryLocatorIterator candidates = locator.iterator();
            Task selected = (Task)candidates.next();
            List<Task> scope = new List<Task>{selected};
            candidate.Status = 'Completed';
            update candidate;
            batch.execute(null, scope);
            Test.stopTest();

            Integer closedCount = [
                SELECT
                     COUNT()
                FROM
                    Task
                WHERE
                    Id =: candidate.Id
                AND
                    IsClosed = true
            ];
            Assert.areEqual(1, closedCount);
        }
    }

    /**
     * Sandbox以外では直接起動でも候補取得と削除を拒否
     */
    @IsTest
    static void testStart() {
        System.runAs(testAdminUser) {
            TaskCleanupBatch batch = new TaskCleanupBatch();
            OrgEnvironment.sandboxOverride = false;
            Test.startTest();
            try {
                batch.start(null);
                Assert.fail();
            } catch (AsyncException e) {
                Assert.isTrue(e.getMessage().contains('Sandbox'));
            }
            try {
                batch.execute(null, new List<Task>());
                Assert.fail();
            } catch (AsyncException e) {
                Assert.isTrue(e.getMessage().contains('開始条件'));
            }
            Test.stopTest();
        }
    }

    /** 開始条件を満たしていても削除時点で対象外なら保持 */
    @IsTest
    static void testExecute5() {
        System.runAs(testAdminUser) {
            Task target = new Task(Subject = '削除直前の再判定');
            insert as user target;
            Test.setCreatedDate(target.Id, System.now().addYears(-4));
            TaskCleanupBatch batch = new TaskCleanupBatch();
            Test.startTest();
            OrgEnvironment.sandboxOverride = true;
            Assert.isTrue(batch.start(null).iterator().hasNext());
            OrgEnvironment.sandboxOverride = false;
            try {
                batch.execute(null, new List<Task>{ target });
                Assert.fail();
            } catch (AsyncException e) {
                Assert.isTrue(e.getMessage().contains('開始条件'));
            }
            Test.stopTest();
            Assert.areEqual(1, [SELECT COUNT() FROM Task WHERE Id = :target.Id WITH USER_MODE]);
        }
    }
}