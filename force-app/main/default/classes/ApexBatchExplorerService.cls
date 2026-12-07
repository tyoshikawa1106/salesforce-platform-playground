/**
 * Apex バッチ エクスプローラー画面
 */
public with sharing class ApexBatchExplorerService {
    private static final Set<String> JOB_TYPES = new Set<String>{'BatchApex','ScheduledApex','Queueable','Future'};
    private static final Set<String> TABS = new Set<String>{'batch','scheduler','schedule','history'};
    /**
     * Apex バッチ エクスプローラー画面
     */
    public class Filters {
        public String tab;
        public String cursor;
        public Datetime cutoff;
    }

    /**
     * Apex バッチ エクスプローラー画面
     */
    public class Criteria {
        public String iface;
        public String ns;
        public Set<String> types = new Set<String>();
        public Datetime cutoff;
        public String boundary;
        public Datetime beforeTime;
        public Id beforeId;
        public String tab;

        /** 全対象種別の履歴を取得するためのページ境界を復元。 */
        public void setHistory() {
            types = JOB_TYPES.clone();
            if (String.isBlank(boundary)) { return; }
            List<String> parts = boundary.split('[|]');
            if (parts.size() != 2) { throw new IllegalArgumentException('ページ境界が不正です。'); }
            beforeTime = Datetime.newInstance(Long.valueOf(parts[0]));
            beforeId = Id.valueOf(parts[1]);
        }
    }

    /** 設定参照権限の確認。
     * @param permissions 利用者の実効権限
     * @return 設定参照可能のときtrue
     */
    public Boolean canView(List<UserPermissionAccess> permissions) {
        return !permissions.isEmpty() && permissions[0].PermissionsViewSetup;
    }

    /** タブと入力値を標準の照会条件に変換。
     * @param filters 画面で選んだ条件
     * @return タブの対象種別と取得境界
     */
    public Criteria getCriteria(Filters filters) {
        if (filters == null || !TABS.contains(filters.tab)) { throw new IllegalArgumentException('タブが不正です。'); }
        Criteria result = new Criteria();
        result.tab = filters.tab;
        result.boundary = filters.cursor;
        result.cutoff = filters.cutoff ?? System.now();
        if (result.cutoff > System.now()) { throw new IllegalArgumentException('基準日時が不正です。'); }
        switch on result.tab {
            when 'history' { result.setHistory(); }
            when 'batch' { result.iface = 'Batchable'; result.ns = 'Database'; }
            when 'scheduler' { result.iface = 'Schedulable'; result.ns = 'System'; }
        }
        return result;
    }

    /** パッケージを含むクラス表記。
     * @param ns クラスの名前空間
     * @param name クラス名
     * @return 画面とCSVに表示する名前
     */
    private String qualified(String ns, String name) {
        return String.isBlank(ns) ? name : ns + '.' + name;
    }

    /** 予約の照合対象を集める。
     * @param schedules 予約
     * @return 標準IDの集合
     */
    public Set<Id> getScheduleIds(List<CronTrigger> schedules) {
        return new Map<Id,CronTrigger>(schedules).keySet();
    }

    /** 登録名とクラス名を別列に保つ予約一覧。
     * @param schedules 予約
     * @param links ScheduledApexから確認できた予約IDとクラスの組
     * @param ownerNames 所有者IDごとの氏名
     * @return 予約1件につき1行
     */
    public ApexBatchExplorerWrapper buildSchedules(List<CronTrigger> schedules, List<AggregateResult> links, Map<Id,String> ownerNames) {
        ApexBatchExplorerWrapper wrapper = new ApexBatchExplorerWrapper();
        Map<Id,List<String>> names = new Map<Id,List<String>>();
        for (AggregateResult link : links) {
            Id key = (Id)link.get('triggerKey');
            if (!names.containsKey(key)) { names.put(key,new List<String>()); }
            names.get(key).add(qualified((String)link.get('ns'),(String)link.get('classLabel')));
        }
        for (CronTrigger schedule : schedules) {
            List<String> matches = names.get(schedule.Id);
            String scheduler = matches != null && matches.size() == 1 ? matches[0] : null;
            wrapper.rows.add(new Map<String,Object>{
                'id' => schedule.Id, 'name' => schedule.CronJobDetail.Name, 'state' => schedule.State,
                'zone' => schedule.TimeZoneSidKey, 'nextFire' => schedule.NextFireTime, 'cron' => schedule.CronExpression,
                'kind' => schedule.CronJobDetail.JobType, 'scheduler' => schedule.CronJobDetail.JobType == '9' ? null : scheduler,
                'previousFire' => schedule.PreviousFireTime, 'startTime' => schedule.StartTime, 'endTime' => schedule.EndTime,
                'ownerName' => ownerNames.get(schedule.OwnerId), 'created' => schedule.CreatedDate
            });
        }
        return wrapper;
    }

    /** クラス定義と、スケジューラクラスで照合できた予約を表示行に変換。
     * @param definition クラス定義
     * @param reservations スケジューラタブの予約明細
     * @return 画面に表示するクラス情報
     */
    private Map<String,Object> classRow(ApexTypeImplementor definition, Map<Id,List<String>> reservations) {
        ApexClass info = definition.ApexClass;
        Map<String,Object> row = new Map<String,Object>{
            'id' => definition.DurableId, 'className' => definition.ClassName, 'namespace' => definition.ClassNamespacePrefix,
            'apiVersion' => info?.ApiVersion, 'created' => info?.CreatedDate, 'modified' => info?.LastModifiedDate,
            'createdBy' => info?.CreatedBy?.Name, 'modifiedBy' => info?.LastModifiedBy?.Name
        };
        // 予約を照合しないBatchタブのみ、クラスの状況・文字数を返す。
        if (reservations == null) {
            row.put('classStatus',info?.Status);
            row.put('codeLength',info?.LengthWithoutComments);
            return row;
        }
        // 内部クラスは外側のクラスIDしか得られないため、予約を特定できない。
        if (definition.ClassName.contains('.')) { return row; }
        List<String> names = reservations.get(definition.ApexClassId) ?? new List<String>();
        row.put('count', names.size());
        row.put('reservations', String.join(names,'、'));
        return row;
    }

    /** 予約が特定できたものだけをスケジューラの明細に含める。
     * @param schedules 予約ごとの登録情報
     * @param links スケジューラクラスと予約の組
     * @return クラスID単位の予約名と予約ID
     */
    public Map<Id,List<String>> getReservations(List<CronTrigger> schedules, List<AggregateResult> links) {
        Map<Id,List<String>> reservations = new Map<Id,List<String>>();
        Map<Id,CronTrigger> byId = new Map<Id,CronTrigger>(schedules);
        for (AggregateResult link : links) {
            Id key = (Id)link.get('classKey');
            CronTrigger record = byId.get((Id)link.get('triggerKey'));
            if (!reservations.containsKey(key)) { reservations.put(key,new List<String>()); }
            reservations.get(key).add(record.CronJobDetail.Name + ' (' + record.Id + ')');
        }
        return reservations;
    }

    /** クラス定義を1ページに整形。
     * @param definitions 実装クラスの定義
     * @param reservations スケジューラタブのクラスIDごとの予約明細
     * @param size ページに表示する件数
     * @return クラス一覧と境界
     */
    public ApexBatchExplorerWrapper buildClasses(List<ApexTypeImplementor> definitions, Map<Id,List<String>> reservations, Integer size) {
        ApexBatchExplorerWrapper wrapper = new ApexBatchExplorerWrapper();
        for (Integer i = 0; i < Math.min(definitions.size(),size); i++) { wrapper.rows.add(classRow(definitions[i],reservations)); }
        if (definitions.size() > size) { wrapper.nextCursor = definitions[size-1].DurableId; }
        return wrapper;
    }

    /** クラス名と名前空間を照合し、標準インターフェースの実装有無を付与する。
     * @param rows バッチクラスの表示行
     * @param interfaces 標準インターフェースの実装情報
     */
    public void addBatchInterfaces(List<Map<String,Object>> rows, List<ApexTypeImplementor> interfaces) {
        Set<String> callouts = new Set<String>();
        Set<String> stateful = new Set<String>();
        for (ApexTypeImplementor item : interfaces) {
            String key = batchTypeKey(item.ClassNamespacePrefix,item.ClassName);
            if (item.InterfaceName == 'AllowsCallouts') { callouts.add(key); }
            if (item.InterfaceName == 'Stateful') { stateful.add(key); }
        }
        // 同じ外側のクラスに属する内部クラスも個別に照合する。
        for (Map<String,Object> row : rows) {
            String key = batchTypeKey((String)row.get('namespace'),(String)row.get('className'));
            row.put('allowsCallouts',callouts.contains(key) ? 'あり' : 'なし');
            row.put('stateful',stateful.contains(key) ? 'あり' : 'なし');
        }
    }

    /** 名前空間と内部クラスを含む型名から照合キーを作る。
     * @param ns クラスの名前空間
     * @param className 実装クラス名
     * @return 同名クラスを区別するキー
     */
    private String batchTypeKey(String ns, String className) {
        return (ns ?? '') + '/' + className;
    }

    /** ジョブ履歴と日時・IDの複合ページ境界。
     * @param jobs 投入日時の降順で照会した実行履歴
     * @param size 返却上限
     * @return ジョブ1件につき1行
     */
    public ApexBatchExplorerWrapper buildJobs(List<AsyncApexJob> jobs, Integer size) {
        ApexBatchExplorerWrapper wrapper = new ApexBatchExplorerWrapper();
        for (Integer i = 0; i < Math.min(jobs.size(),size); i++) {
            AsyncApexJob job = jobs[i];
            wrapper.rows.add(new Map<String,Object>{
                'id' => job.Id, 'className' => qualified(job.ApexClass?.NamespacePrefix,job.ApexClass?.Name), 'kind' => job.JobType,
                'state' => job.Status, 'submitted' => job.CreatedDate, 'completed' => job.CompletedDate,
                'submitter' => job.CreatedBy?.Name, 'processed' => job.JobItemsProcessed,
                'total' => job.TotalJobItems, 'errors' => job.NumberOfErrors
            });
        }
        if (jobs.size() > size) {
            AsyncApexJob last = jobs[size-1];
            wrapper.nextCursor = last.CreatedDate.getTime() + '|' + last.Id;
        }
        return wrapper;
    }
}