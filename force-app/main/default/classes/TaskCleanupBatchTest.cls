/**
 * 未完了ToDo削除バッチ
 */
@IsTest
private with sharing class TaskCleanupBatchTest {

    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 実行者が所有するToDoを削除し、別の所有者の非共有ToDoを候補抽出時と削除直前に保護
     */
    @IsTest
    static void testExecute1() {
        Profile limitedProfile = [
            SELECT
                 Id
            FROM
                Profile
            WHERE
                UserType = 'Standard'
            AND
                UserLicense.Name = 'Salesforce'
            AND
                PermissionsEditTask = true
            AND
                PermissionsViewAllData = false
            AND
                PermissionsModifyAllData = false
            ORDER BY Name
            LIMIT 1
        ];
        User runner = new User(
            ProfileId = limitedProfile.Id,
            Alias = 'testuser',
            LastName = 'ToDo実行者',
            Email = 'test-user@example.com',
            Username = 'test-user.' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)) + '@example.com',
            TimeZoneSidKey = 'Asia/Tokyo',
            LocaleSidKey = 'ja_JP',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'ja'
        );
        insert runner;

        Task ownTask = new Task(Subject = '実行者所有', OwnerId = runner.Id);
        Task privateTask = new Task(Subject = '他の所有者', OwnerId = testUser.Id);
        System.runAs(testUser) {
            insert new List<Task>{ownTask, privateTask};
            Datetime expired = System.now().addYears(-4);
            Test.setCreatedDate(ownTask.Id, expired);
            Test.setCreatedDate(privateTask.Id, expired);
        }

        System.runAs(runner) {
            Test.startTest();
            TaskCleanupBatch batch = new TaskCleanupBatch();
            Database.QueryLocatorIterator candidates = batch.start(null).iterator();
            Set<Id> selected = new Set<Id>();
            while (candidates.hasNext()) {
                Task candidate = (Task)candidates.next();
                selected.add(candidate.Id);
            }
            Assert.areEqual(new Set<Id>{ownTask.Id}, selected, '共有範囲内のToDoだけを候補にする');
            batch.execute(null, new List<Task>{ownTask, privateTask});
            Test.stopTest();
        }
        Set<Id> taskIds = new Set<Id>{ownTask.Id, privateTask.Id};
        Map<Id, Task> results = new Map<Id, Task>([
            SELECT
                 Id
                ,IsDeleted
            FROM
                Task
            WHERE
                Id IN: taskIds
            ALL ROWS
        ]);
        Assert.isTrue(results.get(ownTask.Id).IsDeleted, '実行者所有のToDoはごみ箱に移す');
        Assert.isFalse(results.get(privateTask.Id).IsDeleted, '処理単位に含まれても非共有のToDoは保持する');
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

        System.runAs(testUser) {
            Test.startTest();
            TaskCleanupBatch batch = new TaskCleanupBatch();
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
            Assert.isTrue(expiredResult.IsDeleted, '対象最終日の23時59分59秒の未完了ToDoはごみ箱に移動');
            Task recentResult = records.get(recent.Id);
            Assert.isFalse(recentResult.IsDeleted, '翌日0時のToDoは保持');
            List<AsyncApexJob> jobs = [
                SELECT
                     NumberOfErrors
                FROM
                    AsyncApexJob
                WHERE
                    Id =: jobId
            ];
            Assert.areEqual(0, jobs[0].NumberOfErrors, 'バッチがエラーなく完了');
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
        Assert.areEqual(2, occurrenceCount, '2回のToDoを持つシリーズを準備');
        occurrences[1].Status = 'Completed';
        update occurrences[1];
        Datetime now = System.now();
        Datetime oldDate = now.addYears(-4);
        Test.setCreatedDate(series.Id, oldDate);
        Test.setCreatedDate(occurrences[0].Id, oldDate);
        Test.setCreatedDate(occurrences[1].Id, oldDate);

        System.runAs(testUser) {
            Test.startTest();
            TaskCleanupBatch batch = new TaskCleanupBatch();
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
            Assert.isFalse(seriesResult.IsDeleted, 'シリーズ親を保持');
            Task openOccurrence = records.get(occurrences[0].Id);
            Assert.isTrue(openOccurrence.IsDeleted, '期限を過ぎた未完了の回は通常削除');
            Task closedOccurrence = records.get(occurrences[1].Id);
            Assert.isFalse(closedOccurrence.IsDeleted, '完了済みの回を保持');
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

        System.runAs(testUser) {
            Test.startTest();
            TaskCleanupBatch batch = new TaskCleanupBatch();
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
            Assert.areEqual(1, closedCount, '完了したToDoを保持');
        }
    }
}