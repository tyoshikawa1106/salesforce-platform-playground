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
            if (!service.canView(permissions)) { throw new AuraHandledException('設定・定義を参照する権限が必要です。システム管理者にお問い合わせください。'); }
            ApexBatchExplorerService.Filters filters = (ApexBatchExplorerService.Filters)JSON.deserialize(request,ApexBatchExplorerService.Filters.class);
            ApexBatchExplorerService.Criteria criteria = service.getCriteria(filters);
            ApexBatchExplorerWrapper wrapper;
            if (criteria.tab == 'history') {
                List<AsyncApexJob> jobs = selector.getJobs(criteria,PAGE_SIZE+1);
                wrapper = service.buildJobs(jobs,PAGE_SIZE);
            } else {
                wrapper = loadInventory(criteria);
            }
            // ヘッダーはタブの最初の取得時だけ返す。
            if (String.isBlank(filters.cursor)) { wrapper.columns = selector.getColumns(criteria.tab); }
            wrapper.cutoff = criteria.cutoff;
            return wrapper;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException('一覧を取得できません。参照権限を確認してから、もう一度お試しください。');
        }
    }

    /** 定義または予約を起点に確認可能な標準情報だけを集める。
     * @param criteria 検証済みの検索条件
     * @return 予約またはクラスのページ
     */
    private static ApexBatchExplorerWrapper loadInventory(ApexBatchExplorerService.Criteria criteria) {
        Map<Id,List<String>> reservations;
        if (criteria.tab == 'schedule' || criteria.tab == 'scheduler') {
            List<CronTrigger> schedules = selector.getSchedules(criteria.cutoff);
            List<AggregateResult> links = selector.getLinks(service.getScheduleIds(schedules));
            if (criteria.tab == 'schedule') { return service.buildSchedules(schedules,links,selector.getOwnerNames(schedules)); }
            reservations = service.getReservations(schedules,links);
        }
        List<ApexTypeImplementor> definitions = selector.getDefinitions(criteria,PAGE_SIZE+1);
        ApexBatchExplorerWrapper page = service.buildClasses(definitions,reservations,PAGE_SIZE);
        if (criteria.tab == 'batch') {
            service.addBatchInterfaces(page.rows,selector.getBatchInterfaces(definitions));
        }
        return page;
    }
}