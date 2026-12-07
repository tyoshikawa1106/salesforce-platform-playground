/**
 * 設定変更履歴エクスプローラー画面
 */
public with sharing class SetupAuditTrailExplorerController {
    private static final Integer CSV_PAGE_SIZE = 2000;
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
     * @return 実行ユーザーの言語で取得した項目API名とラベルの対応。
     */
    @AuraEnabled(cacheable=true)
    public static Map<String, String> getColumnLabels() {
        requireCurrentUserAccess();
        Map<String, String> labels = new Map<String, String>();
        for (Schema.SObjectField field : new List<Schema.SObjectField>{
            SetupAuditTrail.CreatedDate, User.Username, SetupAuditTrail.ResponsibleNamespacePrefix,
            SetupAuditTrail.Action, SetupAuditTrail.Display, SetupAuditTrail.Section, SetupAuditTrail.DelegateUser,
            SetupAuditTrail.Id, SetupAuditTrail.CreatedById, SetupAuditTrail.SystemModstamp, SetupAuditTrail.CreatedByContext, SetupAuditTrail.CreatedByIssuer
        }) {
            Schema.DescribeFieldResult definition = field.getDescribe();
            labels.put(definition.getName(), definition.getLabel());
        }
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
     * 月別の履歴件数
     * @param monthStart 対象月の初日。
     * @return 対象月の件数。
     */
    @AuraEnabled
    public static Integer countMonth(Date monthStart) {
        requireCurrentUserAccess();
        MonthRequest criteria = new MonthRequest();
        criteria.monthStart = monthStart;
        setPeriod(criteria);
        return SetupAuditTrailExplorerSelector.countMatches(criteria);
    }

    /**
     * 対象月の絞り込み候補
     * @param monthStart 対象月の初日。
     * @param nextId 直前ページの境界レコードID。
     * @param nextTime 直前ページの境界日時。
     * @return 取得ページと続きのカーソル。
     */
    @AuraEnabled
    public static SetupAuditTrailExplorerWrapper loadDistinctFilterOptions(Date monthStart, Id nextId, Datetime nextTime) {
        requireCurrentUserAccess();
        MonthRequest criteria = new MonthRequest();
        criteria.monthStart = monthStart;
        criteria.nextId = nextId;
        criteria.nextTime = nextTime;
        setPeriod(criteria);
        return loadFilterOptions(criteria);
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
        SetupAuditTrailExplorerService.checkCursor(criteria.nextId, criteria.nextTime);
        List<SetupAuditTrail> rows = readSourcePage(
            criteria, SetupAuditTrailExplorerSelector.Projection.OPTIONS, CHART_PAGE_SIZE + 1
        );
        SetupAuditTrailExplorerWrapper wrapper = SetupAuditTrailExplorerService.summarizeOptions(rows, CHART_PAGE_SIZE);
        wrapper.delegateNames = SetupAuditTrailExplorerSelector.selectDelegateNames(new Set<String>(wrapper.options.get('delegateUser')));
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
        return SetupAuditTrailExplorerSelector.countMatches(readCriteria(criteriaJson));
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
        SetupAuditTrailExplorerService.checkCursor(nextId, nextTime);
        SetupAuditTrailExplorerSelector.Criteria criteria = new SetupAuditTrailExplorerSelector.Criteria();
        criteria.endAt = cutoff ?? System.now();
        criteria.nextId = nextId;
        criteria.nextTime = nextTime;
        return loadDetails(criteria, CSV_PAGE_SIZE, criteria.endAt);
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
        SetupAuditTrailExplorerService.checkCursor(criteria.nextId, criteria.nextTime);
        if (criteria.csv == true) {
            return loadDetails(criteria, CSV_PAGE_SIZE, criteria.cutoff);
        }
        if (criteria.matchIndex == true) {
            List<SetupAuditTrail> matches = readSourcePage(
                criteria, SetupAuditTrailExplorerSelector.Projection.MATCH_INDEX, CHART_PAGE_SIZE + 1
            );
            return SetupAuditTrailExplorerService.summarizeMatches(matches, CHART_PAGE_SIZE, criteria.section);
        }
        if (criteria.chart == true) {
            List<SetupAuditTrail> rows = readSourcePage(
                criteria, SetupAuditTrailExplorerSelector.Projection.CHART, CHART_PAGE_SIZE + 1
            );
            SetupAuditTrailExplorerWrapper chart = SetupAuditTrailExplorerService.summarizeChart(rows, CHART_PAGE_SIZE);
            // 旧形式の要求には氏名を返す
            if (criteria.includeDelegateNames != false) {
                chart.delegateNames = delegateNamesFor(rows);
            }
            return chart;
        }
        Integer sizeLimit = Math.max(1, Math.min(2000, criteria.pageSize ?? 50));
        List<SetupAuditTrail> rows = SetupAuditTrailExplorerSelector.selectPage(
            criteria, SetupAuditTrailExplorerSelector.Projection.DETAIL, sizeLimit + 1
        );
        return SetupAuditTrailExplorerService.summarizeDetails(rows, sizeLimit);
    }

    /**
     * 設定変更履歴のページ取得
     * @param criteria 確定済みの検索条件
     * @param projection 取得する項目の用途
     * @param sizeLimit 取得件数の上限
     * @return 設定変更履歴のページ取得
     */
    private static List<SetupAuditTrail> readSourcePage(
        SetupAuditTrailExplorerSelector.Criteria criteria, SetupAuditTrailExplorerSelector.Projection projection, Integer sizeLimit
    ) {
        List<SetupAuditTrail> rows = SetupAuditTrailExplorerSelector.selectPage(criteria, projection, sizeLimit);
        // 先読み済みの続きが空なら、履歴の再取得を案内
        if (criteria.nextId != null && rows.isEmpty()) {
            throw new AuraHandledException('続きの履歴を取得できませんでした。もう一度取得してください。');
        }
        return rows;
    }

    /**
     * 代理実行者の表示名の取得
     * @param rows 取得済みの監査履歴
     * @return 代理実行者の表示名
     */
    private static Map<String, String> delegateNamesFor(List<SetupAuditTrail> rows) {
        Set<String> delegates = new Set<String>();
        for (SetupAuditTrail row : rows) {
            if (String.isNotBlank(row.DelegateUser)) {
                delegates.add(row.DelegateUser);
            }
        }
        return SetupAuditTrailExplorerSelector.selectDelegateNames(delegates);
    }

    /**
     * 監査履歴の明細取得
     * @param criteria 確定済みの検索条件
     * @param sizeLimit 取得件数の上限
     * @param exportCutoff エクスポート対象の基準日時
     * @return 監査履歴の明細取得
     */
    private static SetupAuditTrailExplorerWrapper loadDetails(SetupAuditTrailExplorerSelector.Criteria criteria, Integer sizeLimit, Datetime exportCutoff) {
        SetupAuditTrailExplorerService.CsvPage page = new SetupAuditTrailExplorerService.CsvPage(sizeLimit);
        // 一覧と同じ照会で原文を取得し、大きな本文を一括でヒープに載せない。
        while (true) {
            Integer batchSize = Math.min(200, sizeLimit - page.result.records.size() + 1);
            List<SetupAuditTrail> batch = SetupAuditTrailExplorerSelector.selectPage(
                criteria, SetupAuditTrailExplorerSelector.Projection.DETAIL, batchSize
            );
            if (!page.append(batch) || batch.size() < batchSize) {
                break;
            }
            SetupAuditTrail last = batch[batch.size() - 1];
            criteria.nextTime = last.CreatedDate;
            criteria.nextId = last.Id;
        }
        SetupAuditTrailExplorerWrapper wrapper = page.result;
        wrapper.cutoff = exportCutoff;
        return wrapper;
    }

    /**
     * 設定変更履歴の閲覧権限確認
     */
    private static void requireCurrentUserAccess() {
        SetupAuditTrailExplorerService.requireAccess(SetupAuditTrailExplorerSelector.getPermissions());
    }

    /**
     * 監査履歴の検索条件の読み取り
     * @param criteriaJson 検索条件を格納したJSON
     * @return 監査履歴の検索条件の読み取り
     */
    @TestVisible
    private static MonthRequest readCriteria(String criteriaJson) {
        MonthRequest criteria;
        try {
            criteria = String.isBlank(criteriaJson) ? null : (MonthRequest) JSON.deserialize(criteriaJson, MonthRequest.class);
        } catch (JSONException invalidJson) {
            throw new AuraHandledException('検索条件の形式を確認してください。');
        }
        if (criteria == null) {
            throw new AuraHandledException('検索条件を指定してください。');
        }
        if (criteria.csv == true) {
            // 後続ページも同じ取得開始時刻に固定
            criteria.cutoff = criteria.cutoff ?? System.now();
        }
        setPeriod(criteria);
        return criteria;
    }

    /**
     * 監査履歴の検索期間の設定
     * @param criteria 確定済みの検索条件
     */
    private static void setPeriod(MonthRequest criteria) {
        SetupAuditTrailExplorerService.checkPeriod(criteria.monthStart, criteria.day);
        criteria.startAt = SetupAuditTrailExplorerService.midnight(criteria.day ?? criteria.monthStart);
        Date endDay = criteria.day == null ? criteria.monthStart.addMonths(1) : criteria.day.addDays(1);
        Datetime periodEnd = SetupAuditTrailExplorerService.midnight(endDay);
        criteria.endAt = criteria.cutoff != null && criteria.cutoff < periodEnd ? criteria.cutoff : periodEnd;
    }
}