/**
 * Apex バッチ エクスプローラー画面
 */
public with sharing class ApexBatchExplorerSelector {
    /** 標準項目は実行ユーザーの項目ラベルを、計算列は日本語の列見出しを返す。
     * @param tab 一覧タブ
     * @return 表示順に並んだ画面・CSV共通の列
     */
    public List<Map<String,String>> getColumns(String tab) {
        List<Map<String,String>> columns = new List<Map<String,String>>();
        if (tab == 'history') {
            return new List<Map<String,String>>{
                column('id',AsyncApexJob.Id.getDescribe().getLabel()),
                column('className',ApexClass.Name.getDescribe().getLabel()),
                column('kind',AsyncApexJob.JobType.getDescribe().getLabel()),
                column('state',AsyncApexJob.Status.getDescribe().getLabel()),
                column('completed',AsyncApexJob.CompletedDate.getDescribe().getLabel()),
                column('submitter',User.Name.getDescribe().getLabel()),
                column('processed',AsyncApexJob.JobItemsProcessed.getDescribe().getLabel()),
                column('total',AsyncApexJob.TotalJobItems.getDescribe().getLabel()),
                column('errors',AsyncApexJob.NumberOfErrors.getDescribe().getLabel()),
                column('submitted',AsyncApexJob.CreatedDate.getDescribe().getLabel())
            };
        } else if (tab == 'schedule') {
            columns.add(column('name',CronJobDetail.Name.getDescribe().getLabel()));
            columns.add(column('state',CronTrigger.State.getDescribe().getLabel()));
            columns.add(column('timing','実行タイミング'));
            columns.add(column('cron','Cron式'));
            columns.add(column('zone','予約タイムゾーン'));
            columns.add(column('nextFire',CronTrigger.NextFireTime.getDescribe().getLabel()));
            columns.add(column('kind',CronJobDetail.JobType.getDescribe().getLabel()));
            columns.add(column('scheduler','スケジューラクラス'));
            columns.add(column('previousFire',CronTrigger.PreviousFireTime.getDescribe().getLabel()));
            columns.add(column('startTime',CronTrigger.StartTime.getDescribe().getLabel()));
            columns.add(column('endTime',CronTrigger.EndTime.getDescribe().getLabel()));
            columns.add(column('ownerName',User.Name.getDescribe().getLabel()));
            columns.add(column('created',CronTrigger.CreatedDate.getDescribe().getLabel()));
        } else {
            columns.add(column('className',ApexTypeImplementor.ClassName.getDescribe().getLabel()));
            columns.add(column('namespace',ApexTypeImplementor.ClassNamespacePrefix.getDescribe().getLabel()));
            columns.add(column('apiVersion',ApexClass.ApiVersion.getDescribe().getLabel()));
            if (tab == 'batch') {
                columns.add(column('allowsCallouts','外部コールアウト許可'));
                columns.add(column('stateful','状態保持'));
                columns.add(column('classStatus',ApexClass.Status.getDescribe().getLabel()));
                columns.add(column('codeLength',ApexClass.LengthWithoutComments.getDescribe().getLabel()));
            } else {
                columns.add(column('count','紐づけ済み予約数'));
                columns.add(column('reservations','予約明細'));
            }
            columns.add(column('created',ApexClass.CreatedDate.getDescribe().getLabel()));
            columns.add(column('createdBy',ApexClass.CreatedById.getDescribe().getLabel()));
            columns.add(column('modified',ApexClass.LastModifiedDate.getDescribe().getLabel()));
            columns.add(column('modifiedBy',ApexClass.LastModifiedById.getDescribe().getLabel()));
        }
        return columns;
    }

    /** 表示行のキーを列ラベルに対応させる。
     * @param fieldName 表示行のキー
     * @param label 画面・CSVの列見出し
     * @return データテーブルの列定義
     */
    private Map<String,String> column(String fieldName, String label) {
        // ID列と参照先の氏名列は、項目ラベル末尾のIDを省いた見出しを使う。
        String heading = label.removeEnd('ID').trim();
        return new Map<String,String>{'fieldName'=>fieldName,'label'=>String.isBlank(heading) ? 'ジョブ' : heading};
    }

    /** 現在の利用者の設定参照権限。
     * @return 利用者に適用される設定参照権限。
     */
    public List<UserPermissionAccess> getPermissions() {
        return [SELECT PermissionsViewSetup FROM UserPermissionAccess WITH USER_MODE LIMIT 1];
    }

    /** 終了していないApex予約。
     * @param cutoff 取得開始時刻
     * @return 利用者が参照できる現在の予約
     */
    public List<CronTrigger> getSchedules(Datetime cutoff) {
        return [
            SELECT Id, CreatedDate, CronExpression, TimeZoneSidKey, NextFireTime, PreviousFireTime, StartTime, EndTime, State,
                OwnerId, CronJobDetail.Name, CronJobDetail.JobType
            FROM CronTrigger
            WHERE CronJobDetail.JobType IN ('7','9') AND State NOT IN ('COMPLETE','DELETED') AND CreatedDate <= :cutoff
            WITH USER_MODE ORDER BY CronJobDetail.Name, Id
        ];
    }

    /** 参照できる予約所有者の氏名を一括取得する。
     * @param schedules 表示対象の予約
     * @return 所有者IDごとの氏名
     */
    public Map<Id,String> getOwnerNames(List<CronTrigger> schedules) {
        Set<Id> ownerIds = new Set<Id>();
        for (CronTrigger schedule : schedules) { ownerIds.add(schedule.OwnerId); }
        Map<Id,String> names = new Map<Id,String>();
        if (!ownerIds.isEmpty()) {
            for (User owner : [SELECT Id, Name FROM User WHERE Id IN :ownerIds WITH USER_MODE]) {
                names.put(owner.Id,owner.Name);
            }
        }
        return names;
    }

    /** 予約IDからスケジュール登録されたクラスを特定する。
     * @param triggerIds 現在の予約ID
     * @return 予約とクラスの重複しない組み合わせ
     */
    public List<AggregateResult> getLinks(Set<Id> triggerIds) {
        if (triggerIds.isEmpty()) { return new List<AggregateResult>(); }
        return [
            SELECT CronTriggerId triggerKey, ApexClassId classKey, ApexClass.Name classLabel, ApexClass.NamespacePrefix ns
            FROM AsyncApexJob
            WHERE JobType = 'ScheduledApex' AND CronTriggerId IN :triggerIds AND ApexClassId != null
            WITH USER_MODE GROUP BY CronTriggerId, ApexClassId, ApexClass.Name, ApexClass.NamespacePrefix
        ];
    }

    /** 指定した標準インターフェースを実装する具象クラスのページ。
     * @param criteria 検証済みのインターフェースとページ境界
     * @param size 次ページの有無を検出する取得件数
     * @return DurableId順の実装クラス
     */
    public List<ApexTypeImplementor> getDefinitions(ApexBatchExplorerService.Criteria criteria, Integer size) {
        Map<String, Object> binds = new Map<String, Object>{
            'iface' => criteria.iface, 'ns' => criteria.ns, 'size' => size, 'boundary' => criteria.boundary
        };
        String boundary = String.isBlank(criteria.boundary) ? '' : ' AND DurableId > :boundary';
        // クラス定義共通の監査情報と、タブで実際に使う項目を取得する。
        String tabFields = criteria.tab == 'batch' ? ', ApexClass.Status, ApexClass.LengthWithoutComments' : ', ApexClassId';
        return Database.queryWithBinds('SELECT DurableId, ClassName, ClassNamespacePrefix, ApexClass.ApiVersion, ' +
            'ApexClass.CreatedDate, ApexClass.LastModifiedDate, ApexClass.CreatedBy.Name, ApexClass.LastModifiedBy.Name' +
            tabFields + ' FROM ApexTypeImplementor ' +
            'WHERE InterfaceName = :iface AND InterfaceNamespacePrefix = :ns AND InterfaceApexClassId = null AND IsConcrete = true' +
            boundary + ' ORDER BY DurableId LIMIT :size', binds, AccessLevel.USER_MODE);
    }

    /** ページ内のクラス名に対応する標準のバッチインターフェースを一括取得する。
     * @param definitions 対象のバッチクラス定義
     * @return インターフェース名と実装クラスの名前空間・クラス名
     */
    public List<ApexTypeImplementor> getBatchInterfaces(List<ApexTypeImplementor> definitions) {
        Set<String> classNames = new Set<String>();
        for (ApexTypeImplementor definition : definitions) { classNames.add(definition.ClassName); }
        if (classNames.isEmpty()) { return new List<ApexTypeImplementor>(); }
        return [
            SELECT ClassNamespacePrefix, ClassName, InterfaceName FROM ApexTypeImplementor
            WHERE InterfaceName IN ('AllowsCallouts','Stateful') AND InterfaceNamespacePrefix = 'Database'
                AND InterfaceApexClassId = null AND IsConcrete = true AND ClassName IN :classNames
            WITH USER_MODE
        ];
    }

    /** 保持されているジョブを投入日時・IDの降順で照会。
     * @param criteria 対象種別、基準時刻、取得境界
     * @param size 取得件数
     * @return ジョブ履歴と投入者
     */
    public List<AsyncApexJob> getJobs(ApexBatchExplorerService.Criteria criteria, Integer size) {
        Map<String, Object> binds = new Map<String, Object>{
            'types' => criteria.types, 'cutoff' => criteria.cutoff,
            'before' => criteria.beforeTime, 'lastId' => criteria.beforeId, 'size' => size
        };
        String boundary = criteria.beforeId == null ? '' : ' AND (CreatedDate < :before OR (CreatedDate = :before AND Id < :lastId))';
        return Database.queryWithBinds('SELECT Id,ApexClass.Name,ApexClass.NamespacePrefix,CreatedBy.Name,CreatedDate,CompletedDate,' +
            'JobType,Status,JobItemsProcessed,TotalJobItems,NumberOfErrors FROM AsyncApexJob WHERE JobType IN :types ' +
            'AND CreatedDate <= :cutoff' + boundary +
            ' ORDER BY CreatedDate DESC, Id DESC LIMIT :size', binds, AccessLevel.USER_MODE);
    }
}