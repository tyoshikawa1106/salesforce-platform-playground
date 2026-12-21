/**
 * Apexバッチエクスプローラー画面
 */
@IsTest
private with sharing class ApexBatchExplorerServiceTest {
    private static ApexBatchExplorerService service = new ApexBatchExplorerService();

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 履歴タブの対象ジョブ種別と次ページの日時・IDを確認
     */
    @IsTest
    static void testGetCriteria() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ApexBatchExplorerService.Filters filters = new ApexBatchExplorerService.Filters();
            filters.tab = 'history';
            ApexBatchExplorerService.Criteria criteria = service.getCriteria(filters);
            Assert.areEqual(new Set<String>{ 'BatchApex' }, criteria.types);

            AsyncApexJob job = (AsyncApexJob) JSON.deserialize(
                '{"Id":"707000000000001","CreatedDate":"2026-01-01T00:00:00Z","ApexClass":{"Name":"A",' +
                    '"NamespacePrefix":"pkg"},"CreatedBy":{"Name":"担当者"}}',
                AsyncApexJob.class
            );
            ApexBatchExplorerWrapper history = service.buildJobs(new List<AsyncApexJob>{ job, job }, 1);
            filters = new ApexBatchExplorerService.Filters();
            filters.tab = 'history';
            filters.cursor = history.nextCursor;
            ApexBatchExplorerService.Criteria next = service.getCriteria(filters);
            Assert.areEqual(job.Id, next.beforeId);
            Assert.areEqual(job.CreatedDate, next.beforeTime);
            filters = new ApexBatchExplorerService.Filters();
            filters.tab = 'batch';
            criteria = service.getCriteria(filters);
            Assert.areEqual('Batchable', criteria.interfaceName);
            Assert.areEqual('Database', criteria.namespacePrefix);
            filters.tab = 'scheduler';
            criteria = service.getCriteria(filters);
            Assert.areEqual('Schedulable', criteria.interfaceName);
            Assert.areEqual('System', criteria.namespacePrefix);
            Test.stopTest();
        }
    }

    /**
     * 有効な権限情報がない場合は閲覧を許可しない
     */
    @IsTest
    static void testCanView() {
        System.runAs(testAdminUser) {
            Test.startTest();
            Assert.isFalse(service.canView(new List<UserPermissionAccess>()));
            Test.stopTest();
        }
    }

    /**
     * クラスの登録・更新情報と次ページの開始位置を確認
     */
    @IsTest
    static void testBuildClasses() {
        System.runAs(testAdminUser) {
            Test.startTest();
            ApexTypeImplementor first = (ApexTypeImplementor) JSON.deserialize(
                '{"DurableId":"A","ClassName":"ExampleBatch","ApexClass":{"CreatedBy":{"Name":"登録者"},' +
                    '"LastModifiedBy":{"Name":"更新者"},"ApiVersion":63.0,"CreatedDate":"2025-01-01T01:00:00Z",' +
                    '"LastModifiedDate":"2026-02-01T02:00:00Z"}}',
                ApexTypeImplementor.class
            );
            ApexTypeImplementor second = (ApexTypeImplementor) JSON.deserialize(
                '{"DurableId":"B","ClassName":"OtherBatch"}',
                ApexTypeImplementor.class
            );
            ApexBatchExplorerWrapper page = service.buildClasses(
                new List<ApexTypeImplementor>{ first, second },
                null,
                1
            );
            Assert.areEqual(1, page.rows.size());
            Assert.areEqual('A', page.rows[0].get('id'));
            Assert.areEqual('ExampleBatch', page.rows[0].get('className'));
            Assert.areEqual(
                new Set<String>{
                    'id',
                    'className',
                    'namespace',
                    'apiVersion',
                    'created',
                    'modified',
                    'createdBy',
                    'modifiedBy',
                    'codeLength'
                },
                page.rows[0].keySet()
            );
            Assert.areEqual(Datetime.newInstanceGmt(2025, 1, 1, 1, 0, 0), page.rows[0].get('created'));
            Assert.areEqual(Datetime.newInstanceGmt(2026, 2, 1, 2, 0, 0), page.rows[0].get('modified'));
            Assert.areEqual('登録者', page.rows[0].get('createdBy'));
            Assert.areEqual('更新者', page.rows[0].get('modifiedBy'));
            Assert.areEqual(63.0, page.rows[0].get('apiVersion'));
            Assert.areEqual('A', page.nextCursor);

            // 内部クラスの予約を外側のクラスの予約として数えない
            ApexTypeImplementor outerClass = (ApexTypeImplementor) JSON.deserialize(
                '{"ClassName":"Daily","ApexClassId":"01p000000000001"}',
                ApexTypeImplementor.class
            );
            ApexTypeImplementor innerClass = (ApexTypeImplementor) JSON.deserialize(
                '{"ClassName":"Daily.Sub","ApexClassId":"01p000000000001"}',
                ApexTypeImplementor.class
            );
            Map<Id, List<String>> names = new Map<Id, List<String>>{
                outerClass.ApexClassId => new List<String>{ '朝', '夜' }
            };
            ApexBatchExplorerWrapper schedulers = service.buildClasses(
                new List<ApexTypeImplementor>{ outerClass, innerClass },
                names,
                2
            );
            Assert.areEqual(2, schedulers.rows[0].get('count'));
            Assert.areEqual('朝、夜', schedulers.rows[0].get('reservations'));
            Assert.isFalse(schedulers.rows[1].containsKey('count'));
            Test.stopTest();
        }
    }

    /**
     * クラスごとにコールアウト可否と状態保持の有無を表示
     */
    @IsTest
    static void testBuildBatchRows() {
        System.runAs(testAdminUser) {
            List<Map<String, Object>> rows = new List<Map<String, Object>>{
                new Map<String, Object>{ 'className' => 'Outer.Work' },
                new Map<String, Object>{ 'namespace' => 'pkg', 'className' => 'Outer.Work' }
            };
            List<ApexTypeImplementor> interfaces = (List<ApexTypeImplementor>) JSON.deserialize(
                '[{"ClassName":"Outer.Work","InterfaceName":"AllowsCallouts"},{"ClassNamespacePrefix":"pkg","ClassName":"Outer.Work","InterfaceName":"Stateful"}]',
                List<ApexTypeImplementor>.class
            );
            Test.startTest();
            List<Map<String, Object>> enrichedRows = service.buildBatchRows(rows, interfaces);
            Test.stopTest();
            Assert.areEqual('あり', enrichedRows[0].get('allowsCallouts'));
            Assert.areEqual('なし', enrichedRows[0].get('stateful'));
            Assert.areEqual('なし', enrichedRows[1].get('allowsCallouts'));
            Assert.areEqual('あり', enrichedRows[1].get('stateful'));
            Assert.isFalse(rows[0].containsKey('stateful'));
        }
    }

    /**
     * 予約の所有者と作成日時を表示し、未特定のスケジューラーは空にする
     */
    @IsTest
    static void testBuildSchedules() {
        System.runAs(testAdminUser) {
            Test.startTest();
            CronTrigger slot = (CronTrigger) JSON.deserialize(
                '{"OwnerId":"005000000000001","State":"WAITING","CreatedDate":"2026-01-01T01:00:00Z",' +
                    '"CronJobDetail":{"Name":"夜間","JobType":"7"}}',
                CronTrigger.class
            );
            User owner = (User) JSON.deserialize('{"Id":"005000000000001","Name":"山田 太郎"}', User.class);
            ApexBatchExplorerWrapper schedule = service.buildSchedules(
                new List<CronTrigger>{ slot },
                new List<AggregateResult>(),
                new List<User>{ owner }
            );
            ApexBatchExplorerWrapper hidden = service.buildSchedules(
                new List<CronTrigger>{ slot },
                new List<AggregateResult>(),
                new List<User>()
            );
            Assert.areEqual(1, hidden.rows.size());
            Assert.isNull(hidden.rows[0].get('ownerName'));
            Assert.areEqual(1, schedule.rows.size());
            Assert.areEqual('山田 太郎', schedule.rows[0].get('ownerName'));
            Assert.isFalse(schedule.rows[0].containsKey('targetBatch'));
            Assert.isNull(schedule.rows[0].get('scheduler'));
            Assert.areEqual(Datetime.newInstanceGmt(2026, 1, 1, 1, 0, 0), schedule.rows[0].get('created'));
            Test.stopTest();
        }
    }

    /**
     * 履歴の名前空間付きクラス名と状況の詳細を確認
     */
    @IsTest
    static void testBuildJobs() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AsyncApexJob job = (AsyncApexJob) JSON.deserialize(
                '{"Id":"707000000000001","ExtendedStatus":"First error: example","CreatedDate":"2026-01-01T00:00:00Z","ApexClass":{"Name":"A",' +
                    '"NamespacePrefix":"pkg"},"CreatedBy":{"Name":"担当者"}}',
                AsyncApexJob.class
            );
            ApexBatchExplorerWrapper history = service.buildJobs(new List<AsyncApexJob>{ job, job }, 1);
            Assert.areEqual('pkg.A', history.rows[0].get('className'));
            Assert.areEqual('First error: example', history.rows[0].get('extendedStatus'));
            Test.stopTest();
        }
    }

    /** 予約の識別子を照会条件へ反映 */
    @IsTest
    static void testGetScheduleIds() {
        System.runAs(testAdminUser) {
            CronTrigger schedule = (CronTrigger) JSON.deserialize('{"Id":"08e000000000001"}', CronTrigger.class);
            Test.startTest();
            Set<Id> ids = service.getScheduleIds(new List<CronTrigger>{ schedule });
            Test.stopTest();
            Assert.areEqual(new Set<Id>{ schedule.Id }, ids);
        }
    }

    /** 関連ジョブのない予約をクラスに割り当てない */
    @IsTest
    static void testGetReservations() {
        System.runAs(testAdminUser) {
            CronTrigger schedule = (CronTrigger) JSON.deserialize('{"Id":"08e000000000001"}', CronTrigger.class);
            Test.startTest();
            Map<Id, List<String>> reservations = service.getReservations(
                new List<CronTrigger>{ schedule },
                new List<AggregateResult>()
            );
            Test.stopTest();
            Assert.isTrue(reservations.isEmpty());
        }
    }

    /** 同じ所有者の予約を一つの参照先にまとめる */
    @IsTest
    static void testCollectOwnerIds() {
        System.runAs(testAdminUser) {
            CronTrigger schedule = (CronTrigger) JSON.deserialize(
                JSON.serialize(new Map<String, Id>{ 'OwnerId' => testAdminUser.Id }),
                CronTrigger.class
            );
            Test.startTest();
            Set<Id> ids = service.collectOwnerIds(new List<CronTrigger>{ schedule, schedule });
            Test.stopTest();
            Assert.areEqual(new Set<Id>{ testAdminUser.Id }, ids);
        }
    }

    /** 履歴のジョブ識別子と予約の時刻表示を各タブの列に対応付ける */
    @IsTest
    static void testGetColumns() {
        System.runAs(testAdminUser) {
            ApexBatchExplorerService.ColumnBuilder builder = new ApexBatchExplorerService.ColumnBuilder();
            Test.startTest();
            List<Map<String, String>> history = builder.getColumns('history');
            List<Map<String, String>> schedule = builder.getColumns('schedule');
            List<Map<String, String>> batches = builder.getColumns('batch');
            List<Map<String, String>> schedulers = builder.getColumns('scheduler');
            Assert.areEqual('allowsCallouts', batches[3].get('fieldName'));
            Assert.areEqual('stateful', batches[4].get('fieldName'));
            Assert.areEqual('count', schedulers[3].get('fieldName'));
            Assert.areEqual('reservations', schedulers[4].get('fieldName'));
            Test.stopTest();
            Assert.areEqual(11, history.size());
            Assert.areEqual('extendedStatus', history[4].get('fieldName'));
            Assert.areEqual('id', history[0].get('fieldName'));
            Assert.areEqual('cron', schedule[3].get('fieldName'));
            Assert.areEqual('予約タイムゾーン', schedule[4].get('label'));
        }
    }
}