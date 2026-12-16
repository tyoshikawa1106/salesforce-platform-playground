/**
 * Apexバッチエクスプローラー画面
 */
@IsTest
private class ApexBatchExplorerServiceTest {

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
            Assert.areEqual(new Set<String>{'BatchApex','ScheduledApex','Queueable','Future'},criteria.types);

            AsyncApexJob job = (AsyncApexJob)JSON.deserialize('{"Id":"707000000000001","CreatedDate":"2026-01-01T00:00:00Z","ApexClass":{"Name":"A",' +
                '"NamespacePrefix":"pkg"},"CreatedBy":{"Name":"担当者"}}',AsyncApexJob.class);
            ApexBatchExplorerWrapper history = service.buildJobs(new List<AsyncApexJob>{job,job},1);
            filters = new ApexBatchExplorerService.Filters();
            filters.tab = 'history';
            filters.cursor = history.nextCursor;
            ApexBatchExplorerService.Criteria next = service.getCriteria(filters);
            Assert.areEqual(job.Id,next.beforeId);
            Assert.areEqual(job.CreatedDate,next.beforeTime);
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
            ApexTypeImplementor first = (ApexTypeImplementor)JSON.deserialize('{"DurableId":"A","ClassName":"ExampleBatch","ApexClass":{"CreatedBy":{"Name":"登録者"},' +
                '"LastModifiedBy":{"Name":"更新者"},"ApiVersion":63.0,"CreatedDate":"2025-01-01T01:00:00Z",' +
                '"LastModifiedDate":"2026-02-01T02:00:00Z"}}',ApexTypeImplementor.class);
            ApexTypeImplementor second = (ApexTypeImplementor)JSON.deserialize('{"DurableId":"B","ClassName":"OtherBatch"}',ApexTypeImplementor.class);
            ApexBatchExplorerWrapper page = service.buildClasses(new List<ApexTypeImplementor>{first,second},null,1);
            Assert.areEqual(1,page.rows.size());
            Assert.areEqual('A',page.rows[0].get('id'));
            Assert.areEqual('ExampleBatch',page.rows[0].get('className'));
            Assert.areEqual(new Set<String>{'id','className','namespace','apiVersion','created','modified','createdBy','modifiedBy','classStatus','codeLength'},page.rows[0].keySet());
            Assert.areEqual(Datetime.newInstanceGmt(2025,1,1,1,0,0),page.rows[0].get('created'));
            Assert.areEqual(Datetime.newInstanceGmt(2026,2,1,2,0,0),page.rows[0].get('modified'));
            Assert.areEqual('登録者',page.rows[0].get('createdBy'));
            Assert.areEqual('更新者',page.rows[0].get('modifiedBy'));
            Assert.areEqual(63.0,page.rows[0].get('apiVersion'));
            Assert.areEqual('A',page.nextCursor);
            Test.stopTest();
        }
    }

    /**
     * クラスごとにコールアウト可否と状態保持の有無を表示
     */
    @IsTest
    static void testBuildBatchRows() {
        System.runAs(testAdminUser) {
            List<Map<String,Object>> rows = new List<Map<String,Object>>{
                new Map<String,Object>{'className'=>'Outer.Work'},
                new Map<String,Object>{'namespace'=>'pkg','className'=>'Outer.Work'}
            };
            List<ApexTypeImplementor> interfaces = (List<ApexTypeImplementor>)JSON.deserialize(
                '[{"ClassName":"Outer.Work","InterfaceName":"AllowsCallouts"},{"ClassNamespacePrefix":"pkg","ClassName":"Outer.Work","InterfaceName":"Stateful"}]',
                List<ApexTypeImplementor>.class);
            Test.startTest();
            List<Map<String,Object>> enrichedRows = service.buildBatchRows(rows, interfaces);
            Test.stopTest();
            Assert.areEqual('あり',enrichedRows[0].get('allowsCallouts'));
            Assert.areEqual('なし',enrichedRows[0].get('stateful'));
            Assert.areEqual('なし',enrichedRows[1].get('allowsCallouts'));
            Assert.areEqual('あり',enrichedRows[1].get('stateful'));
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
            CronTrigger slot = (CronTrigger)JSON.deserialize('{"OwnerId":"005000000000001","State":"WAITING","CreatedDate":"2026-01-01T01:00:00Z",' +
                '"CronJobDetail":{"Name":"夜間","JobType":"7"}}',CronTrigger.class);
            User owner = (User)JSON.deserialize('{"Id":"005000000000001","Name":"山田 太郎"}', User.class);
            ApexBatchExplorerWrapper schedule = service.buildSchedules(new List<CronTrigger>{slot}, new List<AggregateResult>(), new List<User>{owner});
            ApexBatchExplorerWrapper hidden = service.buildSchedules(new List<CronTrigger>{slot}, new List<AggregateResult>(), new List<User>());
            Assert.areEqual(1, hidden.rows.size());
            Assert.isNull(hidden.rows[0].get('ownerName'));
            Assert.areEqual(1, schedule.rows.size());
            Assert.areEqual('山田 太郎',schedule.rows[0].get('ownerName'));
            Assert.isFalse(schedule.rows[0].containsKey('targetBatch'));
            Assert.isNull(schedule.rows[0].get('scheduler'));
            Assert.areEqual(Datetime.newInstanceGmt(2026,1,1,1,0,0),schedule.rows[0].get('created'));
            Test.stopTest();
        }
    }

    /**
     * 履歴のクラス名に名前空間を付ける
     */
    @IsTest
    static void testBuildJobs() {
        System.runAs(testAdminUser) {
            Test.startTest();
            AsyncApexJob job = (AsyncApexJob)JSON.deserialize('{"Id":"707000000000001","CreatedDate":"2026-01-01T00:00:00Z","ApexClass":{"Name":"A",' +
                '"NamespacePrefix":"pkg"},"CreatedBy":{"Name":"担当者"}}',AsyncApexJob.class);
            ApexBatchExplorerWrapper history = service.buildJobs(new List<AsyncApexJob>{job,job},1);
            Assert.areEqual('pkg.A',history.rows[0].get('className'));
            Test.stopTest();
        }
    }

}