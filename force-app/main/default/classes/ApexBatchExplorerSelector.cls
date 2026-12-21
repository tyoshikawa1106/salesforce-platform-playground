/**
 * Apexバッチエクスプローラー画面
 */
public with sharing class ApexBatchExplorerSelector {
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
            SELECT
                Id,
                CreatedDate,
                CronExpression,
                TimeZoneSidKey,
                NextFireTime,
                PreviousFireTime,
                StartTime,
                EndTime,
                State,
                OwnerId,
                CronJobDetail.Name,
                CronJobDetail.JobType
            FROM CronTrigger
            WHERE
                CronJobDetail.JobType IN ('7', '9')
                AND State NOT IN ('COMPLETE', 'DELETED')
                AND CreatedDate <= :cutoff
            WITH USER_MODE
            ORDER BY CronJobDetail.Name, Id
        ];
    }

    /**
     * 予約所有者の一括照会
     * @param ownerIds 予約に含まれる所有者ID
     * @return 参照可能な所有者、対象未指定の場合は空の一覧
     */
    public List<User> selectOwners(Set<Id> ownerIds) {
        // 予約のないページではユーザーを照会しない
        if (ownerIds == null || ownerIds.isEmpty()) {
            // 所有者のいない予約一覧として処理を継続
            return new List<User>();
        }
        // 表示に必要な氏名を参照権限の範囲で取得
        return [SELECT Id, Name FROM User WHERE Id IN :ownerIds WITH USER_MODE];
    }

    /** 予約IDからスケジュール登録されたクラスを特定する。
     * @param triggerIds 現在の予約ID
     * @return 予約とクラスの重複しない組み合わせ
     */
    public List<AggregateResult> getLinks(Set<Id> triggerIds) {
        // 対象の予約がなければ実行履歴を照会しない
        if (triggerIds == null || triggerIds.isEmpty()) {
            return new List<AggregateResult>();
        }
        return [
            SELECT
                CronTriggerId triggerKey,
                ApexClassId classKey,
                ApexClass.Name classLabel,
                ApexClass.NamespacePrefix namespacePrefix
            FROM AsyncApexJob
            WHERE JobType = 'ScheduledApex' AND CronTriggerId IN :triggerIds AND ApexClassId != NULL
            WITH USER_MODE
            GROUP BY CronTriggerId, ApexClassId, ApexClass.Name, ApexClass.NamespacePrefix
        ];
    }

    /** 指定した標準インターフェースを実装する具象クラスのページ。
     * @param criteria 検証済みのインターフェースとページ境界
     * @param size 次ページの有無を検出する取得件数
     * @return DurableId順の実装クラス
     */
    public List<ApexTypeImplementor> getDefinitions(ApexBatchExplorerService.Criteria criteria, Integer size) {
        Map<String, Object> binds = new Map<String, Object>{
            'interfaceName' => criteria.interfaceName,
            'namespacePrefix' => criteria.namespacePrefix,
            'size' => size,
            'boundary' => criteria.boundary
        };
        String boundary = String.isBlank(criteria.boundary) ? '' : ' AND DurableId > :boundary';
        // クラス定義共通の監査情報と、タブで実際に使う項目を取得する
        String tabFields = criteria.tab == 'batch' ? ', ApexClass.LengthWithoutComments' : ', ApexClassId';
        return Database.queryWithBinds(
            'SELECT DurableId, ClassName, ClassNamespacePrefix, ApexClass.ApiVersion, ' +
                'ApexClass.CreatedDate, ApexClass.LastModifiedDate, ApexClass.CreatedBy.Name, ApexClass.LastModifiedBy.Name' +
                tabFields +
                ' FROM ApexTypeImplementor ' +
                'WHERE InterfaceName = :interfaceName AND InterfaceNamespacePrefix = :namespacePrefix AND InterfaceApexClassId = null AND IsConcrete = true' +
                boundary +
                ' ORDER BY DurableId LIMIT :size',
            binds,
            AccessLevel.USER_MODE
        );
    }

    /** ページ内のクラス名に対応する標準のバッチインターフェースを一括取得する。
     * @param definitions 対象のバッチクラス定義
     * @return インターフェース名と実装クラスの名前空間・クラス名
     */
    public List<ApexTypeImplementor> getBatchInterfaces(List<ApexTypeImplementor> definitions) {
        // クラスの指定がなければ実装情報を照会しない
        if (definitions == null || definitions.isEmpty()) {
            // 対象のないページには空の実装一覧を返却
            return new List<ApexTypeImplementor>();
        }
        // IN句に渡す実装クラス名を集約
        Set<String> classNames = new Set<String>();
        for (ApexTypeImplementor definition : definitions) {
            classNames.add(definition.ClassName);
        }
        return [
            SELECT ClassNamespacePrefix, ClassName, InterfaceName
            FROM ApexTypeImplementor
            WHERE
                InterfaceName IN ('AllowsCallouts', 'Stateful')
                AND InterfaceNamespacePrefix = 'Database'
                AND InterfaceApexClassId = NULL
                AND IsConcrete = TRUE
                AND ClassName IN :classNames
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
            'types' => criteria.types,
            'cutoff' => criteria.cutoff,
            'before' => criteria.beforeTime,
            'lastId' => criteria.beforeId,
            'size' => size
        };
        String boundary =
            criteria.beforeId == null ? '' : ' AND (CreatedDate < :before OR (CreatedDate = :before AND Id < :lastId))';
        return Database.queryWithBinds(
            'SELECT Id,ApexClass.Name,ApexClass.NamespacePrefix,CreatedBy.Name,CreatedDate,CompletedDate,' +
                'JobType,Status,ExtendedStatus,JobItemsProcessed,TotalJobItems,NumberOfErrors FROM AsyncApexJob WHERE JobType IN :types ' +
                'AND CreatedDate <= :cutoff' +
                boundary +
                ' ORDER BY CreatedDate DESC, Id DESC LIMIT :size',
            binds,
            AccessLevel.USER_MODE
        );
    }
}