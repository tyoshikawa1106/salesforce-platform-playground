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
        Datetime now = System.now();
        Datetime oldDate = now.addYears(-4);
        Test.setCreatedDate(expired.Id, oldDate);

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
            Assert.isTrue(expiredResult.IsDeleted, '期限を過ぎた未完了ToDoはごみ箱に移動');
            Task recentResult = records.get(recent.Id);
            Assert.isFalse(recentResult.IsDeleted, '最近作成したToDoは保持');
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
    static void preservesSeriesAndClosedSibling() {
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
    static void keepsTaskClosedAfterStart() {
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

    /**
     * 自動プロセスユーザーが別の所有者の期限切れToDoを整理し、完了・期限内を保持
     */
    @IsTest
    static void cleansSandboxTasksAsAutomatedProcess() {
        System.runAs(testUser) {
            Task expired = new Task(Subject = '保管期限超過');
            Task closing = new Task(Subject = '候補抽出の後で完了');
            Task recent = new Task(Subject = '期限内');
            insert new List<Task>{ expired, closing, recent };
            Datetime oldDate = System.now().addYears(-4);
            Test.setCreatedDate(expired.Id, oldDate);
            Test.setCreatedDate(closing.Id, oldDate);
            Id orgId = UserInfo.getOrganizationId();

            Test.startTest();
            Test.testSandboxPostCopyScript(new AutomatedCleanup(expired.Id, closing.Id, recent.Id), orgId, orgId, 'cleanup', true);
            Test.stopTest();

            Set<Id> ids = new Set<Id>{ expired.Id, closing.Id, recent.Id };
            Map<Id, Task> result = new Map<Id, Task>([
                SELECT Id, IsDeleted FROM Task WHERE Id IN :ids ALL ROWS
            ]);
            Assert.isTrue(result.get(expired.Id).IsDeleted, '別の所有者の期限切れToDoを通常削除');
            Assert.isFalse(result.get(closing.Id).IsDeleted, '抽出後に完了したToDoを保護');
            Assert.isFalse(result.get(recent.Id).IsDeleted, '期限内のToDoを保護');
        }
    }

    /**
     * 手動実行でも管理者の実効権限を確認してSandboxの整理を受付
     */
    @IsTest
    static void cleansSandboxTasksWithModifyAllData() {
        System.runAs(testUser) {
            Task expired = new Task(Subject = '管理者による整理');
            insert expired;
            Test.setCreatedDate(expired.Id, System.now().addYears(-4));

            Test.startTest();
            TaskCleanupBatch batch = new TaskCleanupBatch();
            Assert.isFalse(batch.canCleanEntireSandbox(false), '管理者でもSandbox以外で全体削除へ昇格しない');
            Assert.isTrue(batch.canCleanEntireSandbox(true), '全データ編集権限があるSandboxでは全体削除を許可');
            Database.QueryLocator candidates = batch.getCandidates(true);
            Assert.isTrue(candidates.iterator().hasNext(), '管理者のSandbox経路で候補を取得');
            batch.deleteExpiredTasks(true, new List<Task>());
            batch.deleteExpiredTasks(true, new List<Task>{ expired });
            Test.stopTest();

            Assert.areEqual(0, [SELECT COUNT() FROM Task WHERE Id = :expired.Id], '期限超過分を削除');
        }
    }

    /**
     * 全データ編集の未付与または実効権限の取得結果がない場合の昇格拒否
     */
    @IsTest
    static void deniesCleanupWithoutModifyAllData() {
        System.runAs(testUser) {
            UserPermissionAccess denied = (UserPermissionAccess)JSON.deserialize(
                '{"PermissionsModifyAllData":false}', UserPermissionAccess.class
            );
            Test.startTest();
            Boolean unprivileged = TaskCleanupBatch.hasAdministrativeAccess(new List<UserPermissionAccess>{ denied });
            Boolean missing = TaskCleanupBatch.hasAdministrativeAccess(new List<UserPermissionAccess>());
            Test.stopTest();

            Assert.isFalse(unprivileged, '一般ユーザーをシステムモードへ昇格させない');
            Assert.isFalse(missing, '実効権限を取得できない場合も昇格させない');
        }
    }

    /**
     * Sandboxの実行主体と同じ権限で、候補抽出から再確認・削除までを検証
     */
    private with sharing class AutomatedCleanup implements SandboxPostCopy {
        private Id expiredId;
        private Id closingId;
        private Id recentId;

        /**
         * テスト対象のToDoを指定
         * @param expiredId 期限を過ぎた未完了ToDo
         * @param closingId 抽出後に完了するToDo
         * @param recentId 保管期限内のToDo
         */
        private AutomatedCleanup(Id expiredId, Id closingId, Id recentId) {
            this.expiredId = expiredId;
            this.closingId = closingId;
            this.recentId = recentId;
        }

        /**
         * Salesforceの自動プロセスユーザーでSandbox経路を呼び出す
         * @param context コピー情報
         */
        public void runApexClass(SandboxContext context) {
            Assert.areEqual('AutomatedProcess', UserInfo.getUserType(), 'コピー後の実行ユーザー種別');
            TaskCleanupBatch batch = new TaskCleanupBatch();
            Assert.isFalse(batch.canCleanEntireSandbox(false), '自動プロセスでもSandbox以外では昇格しない');
            Assert.isTrue(batch.canCleanEntireSandbox(true), 'Sandboxの自動プロセスには全体削除を許可');
            Database.QueryLocator candidates = batch.getCandidates(true);
            Database.QueryLocatorIterator rows = candidates.iterator();
            Set<Id> ids = new Set<Id>();
            while (rows.hasNext()) {
                Task row = (Task)rows.next();
                ids.add(row.Id);
            }
            Assert.areEqual(new Set<Id>{ expiredId, closingId }, ids, '期限を過ぎた未完了ToDoだけを抽出');
            Task closed = new Task(Id = closingId, Status = 'Completed');
            update as system closed;
            batch.deleteExpiredTasks(true, new List<Task>{new Task(Id = expiredId), closed, new Task(Id = recentId)});
        }
    }
}
