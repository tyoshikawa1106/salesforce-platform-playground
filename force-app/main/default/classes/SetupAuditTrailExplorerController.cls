/**
 * 設定変更履歴エクスプローラー画面
 */
public with sharing class SetupAuditTrailExplorerController {
    private static SetupAuditTrailExplorerService service = new SetupAuditTrailExplorerService();
    private static SetupAuditTrailExplorerSelector selector = new SetupAuditTrailExplorerSelector();

    private static final Integer CSV_PAGE_SIZE = 2000;
    private static final Integer CSV_READ_SIZE = 200;
    private static final Integer CHART_PAGE_SIZE = 5000;

    /**
     * 設定変更履歴エクスプローラー画面
     */
    @TestVisible
    private class MonthRequest extends SetupAuditTrailExplorerSelector.Criteria {
        public Date monthStart;
        public Date day;
        public Datetime cutoff;
        public String section;
        public Boolean matchIndex;
        public Boolean chart;
        public Boolean includeDelegateNames;
        public Boolean csv;
        public Integer pageSize;
    }

    /**
     * 一覧・CSV の項目ラベル
     * 読み取り専用。表示中は項目ラベルをキャッシュし、定義や言語を変更した場合は再取得する。
     * @return 実行ユーザーの言語で取得した項目API名とラベルの対応。
     */
    @AuraEnabled(cacheable=true)
    public static Map<String, String> getColumnLabels() {
        requireCurrentUserAccess();
        // 画面とCSVで同じ列ラベルを使用
        Map<String, String> labels = service.getColumnLabels();
        // 画面とCSVに共通する見出しを返却
        return labels;
    }

    /**
     * 一覧・分析共通の検索基準時刻
     * @return 検索に含める履歴の作成日時の上限（この日時を含まない）。
     */
    @AuraEnabled
    public static Datetime startSearch() {
        requireCurrentUserAccess();
        return System.now();
    }

    /**
     * 検索基準時刻における候補のページ取得
     * @param criteriaJson 表示月の初日、検索開始時刻、続きの日時とIDを含む検索条件
     * @return 表示月の候補と続きの境界
     */
    @AuraEnabled
    public static SetupAuditTrailExplorerWrapper loadOptionsAt(String criteriaJson) {
        requireCurrentUserAccess();
        return loadFilterOptions(readCriteria(criteriaJson));
    }

    /**
     * 監査履歴の絞り込み候補の取得
     * @param criteria 確定済みの検索条件
     * @return 監査履歴の絞り込み候補
     */
    private static SetupAuditTrailExplorerWrapper loadFilterOptions(MonthRequest criteria) {
        service.checkCursor(criteria.nextId, criteria.nextTime);
        List<SetupAuditTrail> rows = readSourcePage(
            criteria,
            SetupAuditTrailExplorerSelector.Projection.OPTIONS,
            CHART_PAGE_SIZE + 1
        );
        SetupAuditTrailExplorerWrapper wrapper = service.summarizeOptions(rows, CHART_PAGE_SIZE);
        // 絞り込み候補に対応する代理ユーザーを照会
        List<User> delegates = selector.selectDelegates(new Set<String>(wrapper.options.get('delegateUser')));
        // 候補のログイン名を画面に表示する氏名と対応付ける
        wrapper.delegateNames = service.getDelegateNames(delegates);
        return wrapper;
    }

    /**
     * 検索条件に一致する件数
     * @param criteriaJson クライアントが指定した検索条件。
     * @return 条件に一致する件数。
     */
    @AuraEnabled
    public static Integer countMatches(String criteriaJson) {
        requireCurrentUserAccess();
        // 入力条件を検証してから件数照会に使用
        MonthRequest criteria = readCriteria(criteriaJson);
        // 指定条件で件数照会できる履歴の総数を取得
        Integer matchedCount = selector.countMatches(criteria);
        // 指定範囲に一致する件数を返却
        return matchedCount;
    }

    /**
     * 参照可能な全履歴のページ取得
     * @param cutoff 初回は未指定。続きは最初の応答で返した取得上限。
     * @param nextId 直前ページの境界レコードID。
     * @param nextTime 直前ページの境界日時。
     * @return 取得ページと続きのカーソル。
     */
    @AuraEnabled
    public static SetupAuditTrailExplorerWrapper exportAllHistory(Datetime cutoff, Id nextId, Datetime nextTime) {
        requireCurrentUserAccess();
        service.checkCursor(nextId, nextTime);
        SetupAuditTrailExplorerSelector.Criteria criteria = new SetupAuditTrailExplorerSelector.Criteria();
        criteria.endAt = cutoff ?? System.now();
        criteria.nextId = nextId;
        criteria.nextTime = nextTime;
        return loadCsvPage(criteria, criteria.endAt);
    }

    /**
     * 対象月の用途別ページ取得
     * @param criteriaJson クライアントが指定した検索条件、用途、ページ境界。
     * @return 取得ページと続きのカーソル。
     */
    @AuraEnabled
    public static SetupAuditTrailExplorerWrapper load(String criteriaJson) {
        requireCurrentUserAccess();
        MonthRequest criteria = readCriteria(criteriaJson);
        service.checkCursor(criteria.nextId, criteria.nextTime);
        if (criteria.csv == true) {
            return loadCsvPage(criteria, criteria.cutoff);
        }
        if (criteria.matchIndex == true) {
            List<SetupAuditTrail> matches = readSourcePage(
                criteria,
                SetupAuditTrailExplorerSelector.Projection.MATCH_INDEX,
                CHART_PAGE_SIZE + 1
            );
            // 選択したセクションの履歴と次ページ境界を取得
            SetupAuditTrailExplorerWrapper wrapper = service.summarizeMatches(
                matches,
                CHART_PAGE_SIZE,
                criteria.section
            );
            // 一致件数と次回の集計開始位置を返却
            return wrapper;
        }
        if (criteria.chart == true) {
            List<SetupAuditTrail> rows = readSourcePage(
                criteria,
                SetupAuditTrailExplorerSelector.Projection.CHART,
                CHART_PAGE_SIZE + 1
            );
            // 取得した履歴をグラフ表示用に集計
            SetupAuditTrailExplorerWrapper wrapper = service.summarizeChart(rows, CHART_PAGE_SIZE);
            // 旧形式の要求には氏名を返す
            if (criteria.includeDelegateNames != false) {
                // グラフの代理実行者を表示名と対応付ける
                wrapper.delegateNames = getDelegateNamesFor(rows);
            }
            // 表示期間の集計と続きの有無を返却
            return wrapper;
        }
        Integer sizeLimit = Math.max(1, Math.min(2000, criteria.pageSize ?? 50));
        List<SetupAuditTrail> rows = selector.selectPage(
            criteria,
            SetupAuditTrailExplorerSelector.Projection.DETAIL,
            sizeLimit + 1
        );
        // 表示件数の範囲で履歴明細を構成
        SetupAuditTrailExplorerWrapper wrapper = service.summarizeDetails(rows, sizeLimit);
        // 明細と続きの取得位置を返却
        return wrapper;
    }

    /**
     * 設定変更履歴のページ取得
     * @param criteria 確定済みの検索条件
     * @param projection 取得する項目の用途
     * @param sizeLimit 取得件数の上限
     * @return 設定変更履歴のページ取得
     */
    private static List<SetupAuditTrail> readSourcePage(
        SetupAuditTrailExplorerSelector.Criteria criteria,
        SetupAuditTrailExplorerSelector.Projection projection,
        Integer sizeLimit
    ) {
        List<SetupAuditTrail> rows = selector.selectPage(criteria, projection, sizeLimit);
        // 先読み済みの続きが空なら、履歴の再取得を案内
        if (criteria.nextId != null && rows.isEmpty()) {
            throw new AuraHandledException('続きの履歴を取得できませんでした。もう一度お試しください。');
        }
        return rows;
    }

    /**
     * 代理実行者の表示名の取得
     * @param rows 取得済みの監査履歴
     * @return 代理実行者の表示名
     */
    private static Map<String, String> getDelegateNamesFor(List<SetupAuditTrail> rows) {
        // 代理ユーザーのログイン名を重複なく抽出
        Set<String> delegates = service.collectDelegateNames(rows);
        // 集計対象の代理ユーザーに限定して氏名を照会
        List<User> users = selector.selectDelegates(delegates);
        // 分析画面で使用するログイン名ごとの表示名を返却
        Map<String, String> names = service.getDelegateNames(users);
        // 照会対象の代理ユーザー名を返却
        return names;
    }

    /**
     * 基準日時を維持したまま、文字数と件数が上限に収まるCSV明細を取得
     * @param criteria 確定済みの検索条件と前ページの境界
     * @param exportCutoff エクスポート開始時の基準日時
     * @return 続きがある場合のみ最終収録行の日時とIDを含むCSVページ
     */
    private static SetupAuditTrailExplorerWrapper loadCsvPage(
        SetupAuditTrailExplorerSelector.Criteria criteria,
        Datetime exportCutoff
    ) {
        // ちょうど上限で終わるページと続きがあるページを先読みで区別
        Database.QueryLocator source = selector.selectCsvRows(criteria, CSV_PAGE_SIZE + 1);
        // 取得済みの結果を一方向に読み、途中で検索条件を組み直さない
        Database.QueryLocatorIterator rows = source.iterator();
        // 応答に収まる件数と文字数の判定をページ内で共有
        SetupAuditTrailExplorerService.CsvPage page = new SetupAuditTrailExplorerService.CsvPage(CSV_PAGE_SIZE);
        // 文字数の上限でページが確定したら残りの本文は読み取らない
        while (page.wrapper.nextId == null && rows.hasNext()) {
            // 収録前の大きな本文を一度に保持しない
            List<SetupAuditTrail> batch = new List<SetupAuditTrail>();
            // 照会済みの明細を表示順に小分けで渡す
            while (batch.size() < CSV_READ_SIZE && rows.hasNext()) {
                // 先読み行も含めて収録の可否はServiceで判定
                batch.add((SetupAuditTrail) rows.next());
            }
            // 文字数を超えた行を次の応答に繰り越す
            page.appendRows(batch);
        }
        // 後続ページに同じ検索基準時刻を引き継ぐ
        SetupAuditTrailExplorerWrapper wrapper = page.wrapper;
        wrapper.cutoff = exportCutoff;
        // 一覧と同じ並び順で確定した明細だけを返却
        return wrapper;
    }

    /**
     * 設定変更履歴の閲覧権限確認
     */
    private static void requireCurrentUserAccess() {
        // 実行ユーザーの実効権限を取得
        List<UserPermissionAccess> permissions;
        try {
            // 本人の実効権限に限定して取得
            permissions = selector.getPermissions();
        } catch (QueryException e) {
            // 照会不能の場合は未確認として操作を拒否
            permissions = new List<UserPermissionAccess>();
        }
        // 履歴の参照を許可された場合だけ後続の検索へ進む
        service.requireAccess(permissions);
    }

    /**
     * 対象月・日と検索基準時刻から照会期間を確定
     * @param criteriaJson 検索条件を格納したJSON
     * @return 開始日時と終了境界を設定した検索条件
     */
    @TestVisible
    private static MonthRequest readCriteria(String criteriaJson) {
        MonthRequest criteria;
        try {
            criteria = String.isBlank(criteriaJson)
                ? null
                : (MonthRequest) JSON.deserialize(criteriaJson, MonthRequest.class);
        } catch (JSONException e) {
            throw new AuraHandledException('検索条件の形式を確認してください。');
        }
        if (criteria == null) {
            throw new AuraHandledException('検索条件を指定してください。');
        }
        if (criteria.csv == true) {
            // 後続ページも同じ取得開始時刻に固定
            criteria.cutoff = criteria.cutoff ?? System.now();
        }
        // 入力を検証してから対象期間を確定
        service.checkPeriod(criteria.monthStart, criteria.day);
        // 選択日または対象月の初日を検索開始日時に設定
        criteria.startAt = service.getMidnight(criteria.day ?? criteria.monthStart);
        // 月別・日別ともに検索開始後に追加された履歴を除外
        criteria.endAt = service.getPeriodEnd(criteria.monthStart, criteria.day, criteria.cutoff);
        // ページ取得と件数照会で同じ期間を使用
        return criteria;
    }
}