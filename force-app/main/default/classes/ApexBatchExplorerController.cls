/**
 * Apexバッチエクスプローラー画面
 */
public with sharing class ApexBatchExplorerController {
    private static ApexBatchExplorerSelector selector = new ApexBatchExplorerSelector();
    private static ApexBatchExplorerService service = new ApexBatchExplorerService();

    private static final Integer PAGE_SIZE = 250;

    /** 実行ユーザーの設定参照権限で監査用一覧を1ページ取得する。
     * @param request タブ、取得境界、基準日時を含むJSON
     * @return 表示行・次ページ境界・基準日時
     */
    @AuraEnabled
    public static ApexBatchExplorerWrapper loadPage(String request) {
        try {
            List<UserPermissionAccess> permissions = selector.getPermissions();
            // 実行者の設定参照権限を確認
            Boolean allowed = service.canView(permissions);
            // 権限がない場合は予約や履歴を照会しない
            if (!allowed) {
                throw new AuraHandledException(
                    '設定・定義を参照する権限が必要です。システム管理者にお問い合わせください。'
                );
            }
            ApexBatchExplorerService.Filters filters = (ApexBatchExplorerService.Filters) JSON.deserialize(
                request,
                ApexBatchExplorerService.Filters.class
            );
            ApexBatchExplorerService.Criteria criteria = service.getCriteria(filters);
            ApexBatchExplorerWrapper wrapper = loadRows(criteria);
            // 列見出しは最初のページだけに付与
            if (String.isBlank(filters.cursor)) {
                // 複数ページがあるときだけ検索条件に一致する総数を照会
                wrapper.totalCount = String.isBlank(wrapper.nextCursor)
                    ? wrapper.rows.size()
                    : selector.countMatches(criteria);
                wrapper.columns = new ApexBatchExplorerService.ColumnBuilder().getColumns(criteria.tab);
            }
            wrapper.cutoff = criteria.cutoff;
            return wrapper;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            // 内部例外を公開せず、画面と呼び出し元に同じ案内を返す
            String message = '一覧を取得できません。参照権限を確認してから、もう一度お試しください。';
            AuraHandledException error = new AuraHandledException(message);
            error.setMessage(message);
            throw error;
        }
    }

    /** タブの検索条件に応じて1ページ分の明細を取得する。
     * @param criteria 対象タブと検索条件
     * @return 明細と次ページ境界
     */
    private static ApexBatchExplorerWrapper loadRows(ApexBatchExplorerService.Criteria criteria) {
        if (criteria.tab == 'history') {
            List<AsyncApexJob> jobs = selector.getJobs(criteria, PAGE_SIZE + 1);
            return service.buildJobs(jobs, PAGE_SIZE);
        }
        return loadInventory(criteria);
    }

    /** 定義または予約を起点に確認可能な標準情報だけを集める。
     * @param criteria 検証済みの検索条件
     * @return 予約またはクラスのページ
     */
    private static ApexBatchExplorerWrapper loadInventory(ApexBatchExplorerService.Criteria criteria) {
        Map<Id, List<String>> reservations;
        if (criteria.tab == 'schedule' || criteria.tab == 'scheduler') {
            List<CronTrigger> schedules = selector.getSchedules(criteria.cutoff);
            // 照会可能な予約だけを関連付けの対象にする
            Set<Id> triggerIds = service.getScheduleIds(schedules);
            // 実行履歴から予約と実装クラスの関連を取得
            List<AggregateResult> links = selector.getLinks(triggerIds);
            // 所有者名が必要なジョブ予定タブだけで追加照会
            if (criteria.tab == 'schedule') {
                // 予約に含まれる所有者を一括取得
                Set<Id> ownerIds = service.collectOwnerIds(schedules);
                // 参照可能な所有者の氏名を照会
                List<User> owners = selector.selectOwners(ownerIds);
                // 予約と実行クラスに参照可能な所有者名を付与
                ApexBatchExplorerWrapper wrapper = service.buildSchedules(schedules, links, owners);
                // クラス単位の集計に進まず予約単位の明細を返却
                return wrapper;
            }
            reservations = service.getReservations(schedules, links);
        }
        List<ApexTypeImplementor> definitions = selector.getDefinitions(criteria, PAGE_SIZE + 1);
        // クラス定義と予約情報から一覧の行を作成
        ApexBatchExplorerWrapper wrapper = service.buildClasses(definitions, reservations, PAGE_SIZE);
        if (criteria.tab == 'batch') {
            // 実装クラスの外部通信と状態保持の対応状況を照会
            List<ApexTypeImplementor> implementations = selector.getBatchInterfaces(definitions);
            // 対応状況を表示対象の各クラスに反映
            wrapper.rows = service.buildBatchRows(wrapper.rows, implementations);
        }
        // 選択タブの表示項目を確定して返却
        return wrapper;
    }
}