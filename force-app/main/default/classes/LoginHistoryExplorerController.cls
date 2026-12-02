/** ログイン履歴の各操作で権限を確認し、条件の検証と取得を制御する。 */
public with sharing class LoginHistoryExplorerController {
    private static LoginHistoryExplorerService service = new LoginHistoryExplorerService();
    private static LoginHistoryExplorerSelector selector = new LoginHistoryExplorerSelector();

    private static final Integer PAGE_SIZE = 1000;

    /** 項目名と初回検索の基準時刻を取得する。
     * @return 実行ユーザーの言語の列見出しとサーバー時刻。
     */
    @AuraEnabled
    public static LoginHistoryExplorerWrapper initialize() {
        requireAccess();
        LoginHistoryExplorerWrapper wrapper = new LoginHistoryExplorerWrapper();
        wrapper.labels = selector.getFieldLabels();
        wrapper.cutoff = System.now();
        return wrapper;
    }

    /** 指定した検索条件のページを読む。
     * @param request 月・条件・基準時刻・前ページ末尾を含む JSON。
     * @return 最大 1,000 件の履歴と次ページの境界。
     */
    @AuraEnabled
    public static LoginHistoryExplorerWrapper load(String request) {
        requireAccess();
        LoginHistoryExplorerService.Criteria criteria = getCriteria(request);
        List<LoginHistory> records = selector.getRecords(criteria, PAGE_SIZE + 1);
        LoginHistoryExplorerWrapper wrapper = service.buildPage(records, PAGE_SIZE, criteria.historyTerms());
        Set<Id> userIds = service.collectUserIds(wrapper.records);
        List<User> users = selector.getUsers(userIds);
        wrapper.usernames = service.mapUsernames(users);
        wrapper.cutoff = criteria.cutoff;
        return wrapper;
    }

    /** 指定条件に一致するログインイベントを1ページから抽出
     * @param request キーと月内のイベント索引境界
     * @return 照合済みのイベントと次の照合位置
     */
    @AuraEnabled
    public static LoginHistoryExplorerWrapper searchEvents(String request) {
        // 既存の履歴監視権限に加えてイベントの実効参照権限を照会時に適用する
        requireAccess();
        LoginHistoryExplorerService.Criteria criteria = getCriteria(request);
        if (!service.canScanEvents(criteria)) {
            throw new AuraHandledException('対象月とイベント調査の検索条件を確認してください。');
        }
        try {
            List<SObject> events = selector.getEvents(criteria, PAGE_SIZE + 1);
            return service.matchEvents(events, criteria, PAGE_SIZE);
        } catch (QueryException error) {
            throw new AuraHandledException('ログインイベントを取得できませんでした。イベントの利用可否と参照権限を確認して再試行してください。');
        }
    }

    /** 一覧と同じ条件・基準時刻で出力前の件数を取得する。
     * @param request ページ境界を含まない検索条件。
     * @return 一致件数。
     */
    @AuraEnabled
    public static Integer countMatches(String request) {
        requireAccess();
        LoginHistoryExplorerService.Criteria criteria = getCriteria(request);
        if (!criteria.historyTerms().isEmpty()) {
            throw new AuraHandledException('表示列の照合が必要な件数はページ単位で取得してください。');
        }
        Integer count = selector.countRecords(criteria);
        return count;
    }

    private static void requireAccess() {
        try {
            List<UserPermissionAccess> permissions = selector.getPermissions();
            Boolean allowed = service.canMonitor(permissions);
            if (allowed) {
                return;
            }
        } catch (QueryException e) {
            throw new AuraHandledException('ログイン履歴の監視権限を確認できません。');
        }
        throw new AuraHandledException('ログイン履歴の監視権限が必要です。');
    }

    private static LoginHistoryExplorerService.Criteria getCriteria(String request) {
        try {
            LoginHistoryExplorerService.Criteria criteria = service.readCriteria(request);
            if (criteria != null) {
                return criteria;
            }
        } catch (JSONException e) {
            throw new AuraHandledException('検索条件を読み取れません。');
        }
        throw new AuraHandledException('対象月またはページ境界が不正です。');
    }
}
