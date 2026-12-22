/**
 * Apexバッチエクスプローラー画面
 */
public with sharing class ApexBatchExplorerService {
    private static final Set<String> JOB_TYPES = new Set<String>{ 'BatchApex' };
    private static final Set<String> TABS = new Set<String>{ 'batch', 'scheduler', 'schedule', 'history' };

    /**
     * Apexバッチエクスプローラー画面
     */
    public class Filters {
        public String tab;
        public String cursor;
        public String search;
        public Boolean exactMatch;
        public Datetime cutoff;
    }

    /**
     * Apexバッチエクスプローラー画面
     */
    public class Criteria {
        public String search;
        public Boolean exactMatch;
        public String interfaceName;
        public String namespacePrefix;
        public Set<String> types = new Set<String>();
        public Datetime cutoff;
        public String boundary;
        public Datetime beforeTime;
        public Id beforeId;
        public String tab;

        /** バッチ履歴を取得するためのページ境界を復元。 */
        public void setHistory() {
            // 検索ごとに対象ジョブ種別の変更を独立させる
            this.types.addAll(JOB_TYPES);
            // 初回表示では履歴の開始位置を指定しない
            if (String.isBlank(this.boundary)) {
                return;
            }
            // 同一時刻のジョブを区別するため日時とIDを分離
            List<String> parts = this.boundary.split('[|]');
            if (parts.size() != 2) {
                throw new IllegalArgumentException('ページ境界が不正です。');
            }
            // 次ページから除外する直前の境界日時を復元
            this.beforeTime = Datetime.newInstance(Long.valueOf(parts[0]));
            // 境界日時に並ぶジョブの再開位置を復元
            this.beforeId = Id.valueOf(parts[1]);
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
        if (filters == null || !TABS.contains(filters.tab)) {
            throw new IllegalArgumentException('タブが不正です。');
        }
        Criteria result = new Criteria();
        result.tab = filters.tab;
        result.search = filters.search?.trim();
        result.exactMatch = filters.exactMatch != false;
        result.boundary = filters.cursor;
        result.cutoff = filters.cutoff ?? System.now();
        if (result.cutoff > System.now()) {
            throw new IllegalArgumentException('基準日時が不正です。');
        }
        switch on result.tab {
            when 'history' {
                result.setHistory();
            }
            when 'batch' {
                result.interfaceName = 'Batchable';
                result.namespacePrefix = 'Database';
            }
            when 'scheduler' {
                result.interfaceName = 'Schedulable';
                result.namespacePrefix = 'System';
            }
        }
        return result;
    }

    /** パッケージを含むクラス表記。
     * @param namespacePrefix クラスの名前空間
     * @param name クラス名
     * @return 画面とCSVに表示する名前
     */
    private String getQualifiedName(String namespacePrefix, String name) {
        // 名前空間のあるクラスだけ接頭辞を付与
        return String.isBlank(namespacePrefix) ? name : namespacePrefix + '.' + name;
    }

    /** 予約の照合対象を集める。
     * @param schedules 予約
     * @return 標準IDの集合
     */
    public Set<Id> getScheduleIds(List<CronTrigger> schedules) {
        return new Map<Id, CronTrigger>(schedules).keySet();
    }

    /** 登録名とクラス名を別列に保つ予約一覧。
     * @param schedules 予約
     * @param links ScheduledApexから確認できた予約IDとクラスの組
     * @param owners 実行者から参照可能な所有者の一覧
     * @return 予約1件につき1行
     */
    public ApexBatchExplorerWrapper buildSchedules(
        List<CronTrigger> schedules,
        List<AggregateResult> links,
        List<User> owners
    ) {
        // 一覧の各予約から照会済みの所有者を参照
        Map<Id, User> ownerMap = new Map<Id, User>(owners);
        ApexBatchExplorerWrapper wrapper = new ApexBatchExplorerWrapper();
        Map<Id, List<String>> names = new Map<Id, List<String>>();
        for (AggregateResult link : links) {
            Id key = (Id) link.get('triggerKey');
            if (!names.containsKey(key)) {
                names.put(key, new List<String>());
            }
            // 同名のスケジューラを名前空間で区別して予約に関連付ける
            names.get(key).add(getQualifiedName((String) link.get('namespacePrefix'), (String) link.get('classLabel')));
        }
        for (CronTrigger schedule : schedules) {
            List<String> matches = names.get(schedule.Id);
            String scheduler = matches != null && matches.size() == 1 ? matches[0] : null;
            wrapper.rows.add(new Map<String, Object>{
                'id' => schedule.Id,
                'name' => schedule.CronJobDetail.Name,
                'state' => schedule.State,
                'zone' => schedule.TimeZoneSidKey,
                'nextFire' => schedule.NextFireTime,
                'cron' => schedule.CronExpression,
                'kind' => schedule.CronJobDetail.JobType,
                'scheduler' => schedule.CronJobDetail.JobType == '9' ? null : scheduler,
                'previousFire' => schedule.PreviousFireTime,
                'startTime' => schedule.StartTime,
                'endTime' => schedule.EndTime,
                'ownerName' => ownerMap.get(schedule.OwnerId)?.Name,
                'created' => schedule.CreatedDate
            });
        }
        return wrapper;
    }

    /** クラス定義と、スケジューラクラスで照合できた予約を表示行に変換。
     * @param definition クラス定義
     * @param reservations スケジューラタブの予約明細
     * @return 画面に表示するクラス情報
     */
    private Map<String, Object> createClassRow(ApexTypeImplementor definition, Map<Id, List<String>> reservations) {
        ApexClass info = definition.ApexClass;
        Map<String, Object> row = new Map<String, Object>{
            'id' => definition.DurableId,
            'className' => definition.ClassName,
            'namespace' => definition.ClassNamespacePrefix,
            'apiVersion' => info?.ApiVersion,
            'created' => info?.CreatedDate,
            'modified' => info?.LastModifiedDate,
            'createdBy' => info?.CreatedBy?.Name,
            'modifiedBy' => info?.LastModifiedBy?.Name
        };
        // 予約を照合しないBatchタブのみ、クラスの文字数を返す
        if (reservations == null) {
            row.put('codeLength', info?.LengthWithoutComments);
            return row;
        }
        // 内部クラスは外側のクラスIDしか得られないため、予約を特定できない
        if (definition.ClassName.contains('.')) {
            return row;
        }
        List<String> names = reservations.get(definition.ApexClassId) ?? new List<String>();
        row.put('count', names.size());
        row.put('reservations', String.join(names, '、'));
        return row;
    }

    /** 予約が特定できたものだけをスケジューラの明細に含める。
     * @param schedules 予約ごとの登録情報
     * @param links スケジューラクラスと予約の組
     * @return クラスID単位の予約名と予約ID
     */
    public Map<Id, List<String>> getReservations(List<CronTrigger> schedules, List<AggregateResult> links) {
        Map<Id, List<String>> reservations = new Map<Id, List<String>>();
        Map<Id, CronTrigger> byId = new Map<Id, CronTrigger>(schedules);
        for (AggregateResult link : links) {
            Id key = (Id) link.get('classKey');
            CronTrigger record = byId.get((Id) link.get('triggerKey'));
            if (!reservations.containsKey(key)) {
                reservations.put(key, new List<String>());
            }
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
    public ApexBatchExplorerWrapper buildClasses(
        List<ApexTypeImplementor> definitions,
        Map<Id, List<String>> reservations,
        Integer size
    ) {
        ApexBatchExplorerWrapper wrapper = new ApexBatchExplorerWrapper();
        // 先読み分を除いたクラスだけを一覧に掲載
        for (Integer i = 0; i < Math.min(definitions.size(), size); i++) {
            wrapper.rows.add(createClassRow(definitions[i], reservations));
        }
        if (definitions.size() > size) {
            wrapper.nextCursor = definitions[size - 1].DurableId;
        }
        return wrapper;
    }

    /** クラス名と名前空間を照合し、標準インターフェースの実装有無を付与する。
     * @param rows バッチクラスの表示行
     * @param interfaces 標準インターフェースの実装情報
     * @return 実装の有無を追加した新しい表示行
     */
    public List<Map<String, Object>> buildBatchRows(
        List<Map<String, Object>> rows,
        List<ApexTypeImplementor> interfaces
    ) {
        Set<String> callouts = new Set<String>();
        Set<String> stateful = new Set<String>();
        for (ApexTypeImplementor item : interfaces) {
            // 実装インターフェースを名前空間とクラス名の組で識別
            String key = createBatchTypeKey(item.ClassNamespacePrefix, item.ClassName);
            if (item.InterfaceName == 'AllowsCallouts') {
                callouts.add(key);
            }
            if (item.InterfaceName == 'Stateful') {
                stateful.add(key);
            }
        }
        // 同じ外側のクラスに属する内部クラスも個別に照合する
        List<Map<String, Object>> enrichedRows = new List<Map<String, Object>>();
        // 元の表示順を保ってインターフェース情報を照合
        for (Map<String, Object> source : rows) {
            Map<String, Object> row = source.clone();
            // 一覧の各行と実装インターフェースを照合
            String key = createBatchTypeKey((String) row.get('namespace'), (String) row.get('className'));
            row.put('allowsCallouts', callouts.contains(key) ? 'あり' : 'なし');
            row.put('stateful', stateful.contains(key) ? 'あり' : 'なし');
            // 照合済みの行を表示順に追加
            enrichedRows.add(row);
        }
        // 対応状況を補った一覧を返却
        return enrichedRows;
    }

    /** 名前空間と内部クラスを含む型名から照合キーを作る。
     * @param namespacePrefix クラスの名前空間
     * @param className 実装クラス名
     * @return 同名クラスを区別するキー
     */
    private String createBatchTypeKey(String namespacePrefix, String className) {
        // 名前空間とクラス名の組で同名クラスを区別
        return (namespacePrefix ?? '') + '/' + className;
    }

    /** ジョブ履歴と日時・IDの複合ページ境界。
     * @param jobs 投入日時の降順で照会した実行履歴
     * @param size 返却上限
     * @return ジョブ1件につき1行
     */
    public ApexBatchExplorerWrapper buildJobs(List<AsyncApexJob> jobs, Integer size) {
        ApexBatchExplorerWrapper wrapper = new ApexBatchExplorerWrapper();
        for (Integer i = 0; i < Math.min(jobs.size(), size); i++) {
            AsyncApexJob job = jobs[i];
            wrapper.rows.add(new Map<String, Object>{
                'id' => job.Id,
                'className' => getQualifiedName(job.ApexClass?.NamespacePrefix, job.ApexClass?.Name),
                'kind' => job.JobType,
                'state' => job.Status,
                'extendedStatus' => job.ExtendedStatus,
                'submitted' => job.CreatedDate,
                'completed' => job.CompletedDate,
                'submitter' => job.CreatedBy?.Name,
                'processed' => job.JobItemsProcessed,
                'total' => job.TotalJobItems,
                'errors' => job.NumberOfErrors
            });
        }
        if (jobs.size() > size) {
            AsyncApexJob last = jobs[size - 1];
            wrapper.nextCursor = last.CreatedDate.getTime() + '|' + last.Id;
        }
        return wrapper;
    }

    /**
     * Apexバッチ一覧とCSVで共有する列定義
     */
    public class ColumnBuilder {
        /**
         * 画面とCSVの列定義の組み立て
         * @param tab 一覧タブ
         * @return 表示順に並んだ画面・CSV共通の列
         */
        public List<Map<String, String>> getColumns(String tab) {
            // タブ内の表示順に列を保持
            List<Map<String, String>> columns = new List<Map<String, String>>();
            // ジョブ履歴では実行状況と処理件数を表示
            if (tab == 'history') {
                // 履歴は実行結果と処理件数を中心に構成
                return new List<Map<String, String>>{
                    createColumn('id', AsyncApexJob.Id.getDescribe().getLabel()),
                    createColumn('className', ApexClass.Name.getDescribe().getLabel()),
                    createColumn('kind', AsyncApexJob.JobType.getDescribe().getLabel()),
                    createColumn('state', AsyncApexJob.Status.getDescribe().getLabel()),
                    createColumn('extendedStatus', AsyncApexJob.ExtendedStatus.getDescribe().getLabel()),
                    createColumn('completed', AsyncApexJob.CompletedDate.getDescribe().getLabel()),
                    createColumn('processed', AsyncApexJob.JobItemsProcessed.getDescribe().getLabel()),
                    createColumn('total', AsyncApexJob.TotalJobItems.getDescribe().getLabel()),
                    createColumn('errors', AsyncApexJob.NumberOfErrors.getDescribe().getLabel()),
                    createColumn('submitted', AsyncApexJob.CreatedDate.getDescribe().getLabel()),
                    createColumn('submitter', User.Name.getDescribe().getLabel())
                };
            } else if (tab == 'schedule') {
                // 予約を識別するジョブ名を先頭に配置
                columns.add(createColumn('name', CronJobDetail.Name.getDescribe().getLabel()));
                // 現在の予約状態を表示
                columns.add(createColumn('state', CronTrigger.State.getDescribe().getLabel()));
                // 利用者向けの実行タイミングを表示
                columns.add(createColumn('timing', '実行タイミング'));
                // 登録内容を確認できるように元のCron式を併記
                columns.add(createColumn('cron', 'Cron式'));
                // 実行時刻の基準となるタイムゾーンを表示
                columns.add(createColumn('zone', '予約タイムゾーン'));
                // 次回の実行予定を表示
                columns.add(createColumn('nextFire', CronTrigger.NextFireTime.getDescribe().getLabel()));
                // 予約のジョブ種別を表示
                columns.add(createColumn('kind', CronJobDetail.JobType.getDescribe().getLabel()));
                // 実行するスケジューラクラスを表示
                columns.add(createColumn('scheduler', 'スケジューラクラス'));
                // 直近の実行時刻を表示
                columns.add(createColumn('previousFire', CronTrigger.PreviousFireTime.getDescribe().getLabel()));
                // 予約の有効期間の開始を表示
                columns.add(createColumn('startTime', CronTrigger.StartTime.getDescribe().getLabel()));
                // 予約の有効期間の終了を表示
                columns.add(createColumn('endTime', CronTrigger.EndTime.getDescribe().getLabel()));
                // 予約の所有者を表示
                columns.add(createColumn('ownerName', User.Name.getDescribe().getLabel()));
                // 予約を登録した日時を表示
                columns.add(createColumn('created', CronTrigger.CreatedDate.getDescribe().getLabel()));
            } else {
                // クラスを識別する実装名を先頭に配置
                columns.add(createColumn('className', ApexTypeImplementor.ClassName.getDescribe().getLabel()));
                // 同名のクラスを区別する名前空間を併記
                columns.add(
                    createColumn('namespace', ApexTypeImplementor.ClassNamespacePrefix.getDescribe().getLabel())
                );
                // クラスのコンパイル対象バージョンを表示
                columns.add(createColumn('apiVersion', ApexClass.ApiVersion.getDescribe().getLabel()));
                // バッチ専用の実装情報とスケジューラ専用の予約情報を区別
                if (tab == 'batch') {
                    // 外部通信の可否を表示
                    columns.add(createColumn('allowsCallouts', '外部コールアウト許可'));
                    // スコープ間の状態保持の有無を表示
                    columns.add(createColumn('stateful', '状態保持'));
                    // コメントを除いたコード量を表示
                    columns.add(createColumn('codeLength', ApexClass.LengthWithoutComments.getDescribe().getLabel()));
                } else {
                    // スケジューラに対応する予約件数を表示
                    columns.add(createColumn('count', '紐づけ済み予約数'));
                    // 対応する予約を個別に確認できる明細を追加
                    columns.add(createColumn('reservations', '予約明細'));
                }
                // クラスを作成した日時を表示
                columns.add(createColumn('created', ApexClass.CreatedDate.getDescribe().getLabel()));
                // クラスの作成者を表示
                columns.add(createColumn('createdBy', ApexClass.CreatedById.getDescribe().getLabel()));
                // 最終更新日時を表示
                columns.add(createColumn('modified', ApexClass.LastModifiedDate.getDescribe().getLabel()));
                // 最終更新者を表示
                columns.add(createColumn('modifiedBy', ApexClass.LastModifiedById.getDescribe().getLabel()));
            }
            // CSVにも同じ順序の列を返却
            return columns;
        }

        /**
         * 一覧表示用の列見出しの整形
         * @param fieldName 表示行のキー
         * @param label 画面・CSVの列見出し
         * @return データテーブルの列定義
         */
        private Map<String, String> createColumn(String fieldName, String label) {
            // ID列と参照先の氏名列は、項目ラベル末尾のIDを省いた見出しを使う
            String heading = label.removeEnd('ID').trim();
            // ID単独の列はジョブを識別する見出しに置換
            return new Map<String, String>{
                'fieldName' => fieldName,
                'label' => String.isBlank(heading) ? 'ジョブ' : heading
            };
        }
    }

    /**
     * 予約の所有者IDの抽出
     * @param schedules 画面に表示する予約一覧
     * @return 照会対象の所有者ID集合
     */
    public Set<Id> collectOwnerIds(List<CronTrigger> schedules) {
        // 複数の予約を持つ所有者を一度だけ照会
        Set<Id> ids = new Set<Id>();
        // 表示対象の予約だけを走査
        for (CronTrigger schedule : schedules) {
            // 所有者の重複を除いて集約
            ids.add(schedule.OwnerId);
        }
        // 照会範囲を予約所有者に限定
        return ids;
    }
}