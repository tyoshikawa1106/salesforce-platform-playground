/**
 * 未完了ToDoの候補と削除直前の抽出テスト
 */
@IsTest
private with sharing class TaskCleanupBatchSelectorTest {

    private static TaskCleanupBatchSelector selector = new TaskCleanupBatchSelector();
    private static User testUser = new User(Id = UserInfo.getUserId());

    /**
     * 対象最終日と翌日・完了状態・処理単位の識別
     */
    @IsTest
    static void selectsOnlyEligibleTasksWithinScope() {
        Date lastEligibleDate = Date.today().addYears(-3);
        Datetime cutoff = Datetime.newInstance(lastEligibleDate.addDays(1), Time.newInstance(0, 0, 0, 0));
        List<Task> tasks = new List<Task>{
            new Task(Subject = '対象最終日の深夜', Status = 'In Progress'),
            new Task(Subject = '翌日0時'),
            new Task(Subject = '完了', Status = 'Completed'),
            new Task(Subject = '別の処理単位')
        };
        insert tasks;
        Test.setCreatedDate(tasks[0].Id, cutoff.addSeconds(-1));
        Test.setCreatedDate(tasks[1].Id, cutoff);
        Datetime previousDay = cutoff.addDays(-1);
        Test.setCreatedDate(tasks[2].Id, previousDay);
        Test.setCreatedDate(tasks[3].Id, previousDay);
        List<Task> scope = new List<Task>{tasks[0], tasks[1], tasks[2]};

        System.runAs(testUser) {
            Test.startTest();
            Database.QueryLocator locator = selector.getCandidates(cutoff);
            Database.QueryLocatorIterator candidates = locator.iterator();
            Set<Id> ids = new Set<Id>();
            while (candidates.hasNext()) {
                SObject candidate = candidates.next();
                ids.add(candidate.Id);
            }
            List<Task> locked = selector.getDeletableTasks(scope, cutoff);
            Integer queriesBeforeEmptyScope = Limits.getQueries();
            List<Task> empty = selector.getDeletableTasks(new List<Task>(), cutoff);
            Integer emptyScopeQueries = Limits.getQueries() - queriesBeforeEmptyScope;
            Test.stopTest();

            Assert.areEqual(new Set<Id>{tasks[0].Id, tasks[3].Id}, ids, '対象最終日の23時59分59秒を含み翌日0時を除外');
            Map<Id, Task> lockedById = new Map<Id, Task>(locked);
            Set<Id> lockedIds = lockedById.keySet();
            Assert.areEqual(new Set<Id>{tasks[0].Id}, lockedIds, '指定した処理単位内で再判定');
            Boolean emptyScopeHasNoTasks = empty.isEmpty();
            Assert.isTrue(emptyScopeHasNoTasks, '空の処理単位には対象がない');
            Assert.areEqual(0, emptyScopeQueries, '空の処理単位は照会を省略');
        }
    }

    /**
     * 完了済みの回まで連動削除するシリーズ親を保護
     */
    @IsTest
    static void excludesRecurringSeriesParent() {
        Date firstDay = Date.today();
        Task series = new Task(
            Subject = '繰り返し', IsRecurrence = true, RecurrenceType = 'RecursDaily',
            RecurrenceInterval = 1, RecurrenceStartDateOnly = firstDay,
            RecurrenceEndDateOnly = firstDay.addDays(1), RecurrenceTimeZoneSidKey = 'Asia/Tokyo'
        );
        insert series;
        Date lastEligibleDate = Date.today().addYears(-3);
        Datetime cutoff = Datetime.newInstance(lastEligibleDate.addDays(1), Time.newInstance(0, 0, 0, 0));
        Test.setCreatedDate(series.Id, cutoff.addSeconds(-1));

        System.runAs(testUser) {
            Test.startTest();
            Database.QueryLocator locator = selector.getCandidates(cutoff);
            Database.QueryLocatorIterator candidates = locator.iterator();
            List<Task> locked = selector.getDeletableTasks(new List<Task>{series}, cutoff);
            Test.stopTest();

            Boolean hasCandidate = candidates.hasNext();
            Assert.isFalse(hasCandidate, '古いシリーズ親を開始時の候補から除外');
            Boolean hasNoLockedTasks = locked.isEmpty();
            Assert.isTrue(hasNoLockedTasks, 'シリーズ親を指定しても削除対象から除外');
        }
    }
}