/**
 * ログイン履歴エクスプローラー画面
 */
public with sharing class LoginHistoryExplorerController {

    private static LoginHistoryExplorerService service = new LoginHistoryExplorerService();
    private static LoginHistoryExplorerSelector selector = new LoginHistoryExplorerSelector();

    private static final Integer PAGE_SIZE = 1000;

    /**
     * 履歴項目と検索基準時刻
     * @return 実行ユーザーの言語の列見出しとサーバー時刻。
     */
    @AuraEnabled
    public static LoginHistoryExplorerWrapper initialize() {
        requireAccess();
        LoginHistoryExplorerWrapper wrapper = new LoginHistoryExplorerWrapper();
        // 参照できる履歴項目のラベルを初期表示に使用
        wrapper.labels = service.getFieldLabels();
        wrapper.cutoff = System.now();
        return wrapper;
    }

    /**
     * 検索条件に一致する履歴ページ
     * @param request 月・条件・基準時刻・前ページ末尾を含む JSON。
     * @return 最大 1,000 件の履歴と次ページの境界。
     */
    @AuraEnabled
    public static LoginHistoryExplorerWrapper load(String request) {
        requireAccess();
        LoginHistoryExplorerService.Criteria criteria = getCriteria(request);
        // 表示可能な項目に限定して次ページの有無を判定する行まで取得
        Map<String, String> labels = service.getFieldLabels();
        // 取得可能な列に限定して履歴を先読み
        List<LoginHistory> records = selector.getRecords(criteria, PAGE_SIZE + 1, labels.keySet());
        // 一覧と次の取得位置を絞り込み条件に合わせて作成
        // SOQLで絞り込めない列の一致条件を確定
        Map<String, String> terms = criteria.getHistoryTerms();
        // 取得行に列条件を適用し表示ページを構成
        LoginHistoryExplorerWrapper wrapper = service.buildPage(records, PAGE_SIZE, terms);
        if (criteria.includeUserLabels != false) {
            Set<Id> userIds = service.collectUserIds(wrapper.records);
            List<User> users = selector.getUsers(userIds);
            // 参照できるユーザーの氏名とログイン名をID別に整理
            LoginHistoryExplorerService.UserLabels userLabels = service.buildUserLabels(users);
            // 履歴のユーザー名列にログイン名を反映
            wrapper.usernames = userLabels.usernames;
            // ルックアップの表示用に氏名を反映
            wrapper.displayNames = userLabels.displayNames;
        }
        wrapper.cutoff = criteria.cutoff;
        return wrapper;
    }

    /**
     * 検索基準時刻における CSV 対象件数
     * @param request ページ境界を含まない検索条件。
     * @return 一致件数。
     */
    @AuraEnabled
    public static Integer countMatches(String request) {
        requireAccess();
        LoginHistoryExplorerService.Criteria criteria = getCriteria(request);
        // 件数照会の前に取得後の照合条件を確認
        Map<String, String> terms = criteria.getHistoryTerms();
        // 列ごとの照合が必要な場合は一括件数照会を拒否
        if (!terms.isEmpty()) {
            throw new AuraHandledException('表示列の照合が必要な件数はページ単位で取得してください。');
        }
        Integer count = selector.countRecords(criteria);
        return count;
    }

    /**
     * 履歴の参照権限の検証
     */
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
        throw new AuraHandledException('ログイン履歴の監視権限が必要です。システム管理者にお問い合わせください。');
    }

    /**
     * ログイン履歴の検索条件の取得
     * @param request 操作要求と対象条件
     * @return ログイン履歴の検索条件
     */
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