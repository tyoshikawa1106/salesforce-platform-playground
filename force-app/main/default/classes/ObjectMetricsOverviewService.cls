/**
 * データボード画面
 */
public with sharing class ObjectMetricsOverviewService {
    // 件数取得による負荷と画面表示値を最大 50,000 件へ制限
    private static final Integer MAX_DISPLAY_COUNT = 50000;
    // 同期 Apex の SOQL 上限に余裕を残す件数取得計画の最大数
    public static final Integer MAX_COUNT_QUERY_COUNT = 50;

    private final Integer countQueryLimit;

    /**
     * 件数照会の上限設定
     */
    public ObjectMetricsOverviewService() {
        // 同期SOQLに余裕を残す上限を維持
        this.countQueryLimit = MAX_COUNT_QUERY_COUNT;
    }

    /**
     * 上限を指定した初期化
     * @param countQueryLimit 正の件数取得計画上限
     */
    @TestVisible
    private ObjectMetricsOverviewService(Integer countQueryLimit) {
        // インスタンスごとに不変の上限を保持
        this.countQueryLimit = countQueryLimit;
    }

    /**
     * カタログの件数照会計画
     *
     * @param definitions カタログ定義済みのオブジェクトメトリクス
     * @return カタログ順の件数取得計画
     * @throws IllegalArgumentException 計画数が明示上限を超える場合
     */
    public List<CountQuery> createCountQueries(List<ObjectMetricCatalog.MetricDefinition> definitions) {
        // null の定義一覧は空の取得計画へ正規化
        List<ObjectMetricCatalog.MetricDefinition> safeDefinitions =
            definitions == null ? new List<ObjectMetricCatalog.MetricDefinition>() : definitions;
        // 固定カタログの肥大化による同期 SOQL 上限超過を実行前に拒否
        Integer definitionCount = safeDefinitions.size();
        if (definitionCount > this.countQueryLimit) {
            throw new IllegalArgumentException('オブジェクト件数の取得対象が上限を超えています。');
        }
        // カタログ順の取得計画を保持する非 null の List を作成
        List<CountQuery> countQueries = new List<CountQuery>();
        // 全体定義の取得を計画ごとに繰り返さない
        Map<String, Schema.SObjectType> objectTypes = Schema.getGlobalDescribe();
        // 許可リストと組織権限を検証した取得計画へ変換
        for (ObjectMetricCatalog.MetricDefinition definition : safeDefinitions) {
            // 定義に対応する利用者権限の件数 SOQL を作成
            Schema.SObjectType objectType = objectTypes.get(definition?.objectApiName);
            // 定義と実際の参照・検索可否を同じ計画判定へ渡す
            Schema.DescribeSObjectResult description = objectType?.getDescribe(SObjectDescribeOptions.DEFERRED);
            // 許可されたメタデータだけで問い合わせを生成
            String query = createCountQuery(
                definition,
                objectType != null,
                description?.isAccessible() == true && description.isQueryable()
            );
            // 不正な定義はキーなしの空クエリとして安全に保持
            String metricKey = definition == null ? '' : definition.key;
            // 未加工結果との対応を保つ件数取得計画を追加
            CountQuery countQuery = new CountQuery(metricKey, query);
            countQueries.add(countQuery);
        }
        // Coordinator がそのまま実行できる取得計画を返却
        return countQueries;
    }

    /**
     * オブジェクト別の件数 SOQL
     *
     * @param definition カタログ定義済みのオブジェクトメトリクス
     * @param objectAvailable 組織に対象オブジェクトが存在するか
     * @param readable 参照と問い合わせが許可されるか
     * @return 利用者権限で実行する件数 SOQL、取得対象外の場合は空文字
     */
    @TestVisible
    private String createCountQuery(
        ObjectMetricCatalog.MetricDefinition definition,
        Boolean objectAvailable,
        Boolean readable
    ) {
        // カタログ外または組織に存在しない定義は SOQL 対象外にする
        Boolean isCatalogDefinition =
            definition != null && ObjectMetricCatalog.hasObjectApiName(definition.objectApiName);
        if (!isCatalogDefinition) {
            return '';
        }
        // 組織にない対象を問い合わせず未取得として扱う
        if (!objectAvailable) {
            return '';
        }
        // 参照または問い合わせできない対象を除外
        if (!readable) {
            return '';
        }
        // User は有効ユーザーだけを件数対象にする
        String whereClause = definition.objectApiName == 'User' ? ' WHERE' + ' IsActive = TRUE' : '';
        // 表示上限で COUNT を止める利用者権限の SOQL を作成
        return (
            'SELECT' +
            ' COUNT() ' +
            'FROM ' +
            definition.objectApiName +
            whereClause +
            ' WITH USER_MODE ' +
            'LIMIT ' +
            MAX_DISPLAY_COUNT
        );
    }

    /**
     * カードキーと件数の対応付け
     *
     * @param countQueries カタログ順の件数取得計画
     * @param visibleRecordCounts Coordinator が返した取得状態付きの件数
     * @return メトリクスキー別の表示上限付き件数
     */
    public Map<String, ObjectMetricCount> createMetricValues(
        List<CountQuery> countQueries,
        List<ObjectMetricCount> visibleRecordCounts
    ) {
        // null の取得計画は空の一覧へ正規化
        List<CountQuery> safeCountQueries = countQueries == null ? new List<CountQuery>() : countQueries;
        // null の取得結果は空の一覧へ正規化
        List<ObjectMetricCount> safeVisibleRecordCounts =
            visibleRecordCounts == null ? new List<ObjectMetricCount>() : visibleRecordCounts;
        // カタログ順の結果を保持する非 null の Map を作成
        Map<String, ObjectMetricCount> metricValues = new Map<String, ObjectMetricCount>();
        // 取得計画数を loop 条件の固定値として保持
        Integer countQueryCount = safeCountQueries.size();
        // 取得計画と同じ位置の件数と取得状態をメトリクスへ対応付け
        for (Integer index = 0; index < countQueryCount; index++) {
            // 現在位置の取得計画を参照
            CountQuery countQuery = safeCountQueries[index];
            // キーなしの不正な取得計画は集計対象外にする
            Boolean hasMetricKey = countQuery != null && String.isNotBlank(countQuery.metricKey);
            if (!hasMetricKey) {
                continue;
            }
            // 件数型で確定済みの値を再加工せず同じキーへ対応付け
            ObjectMetricCount metricValue =
                index < safeVisibleRecordCounts.size() ? safeVisibleRecordCounts[index] : null;
            // 不足した結果だけを未取得の初期状態へ揃える
            metricValue = metricValue ?? new ObjectMetricCount();
            metricValues.put(countQuery.metricKey, metricValue);
        }
        // 画面サマリへ変換できる集計結果を返却
        return metricValues;
    }

    /**
     * 表示順の件数サマリ
     *
     * @param metricValues 表示キー別の件数、キーは ObjectMetricCatalog の定義キーと対応
     * @return カタログ定義順に整列したオブジェクト件数サマリ
     */
    public ObjectMetricsOverviewSummaryWrapper createObjectMetrics(Map<String, ObjectMetricCount> metricValues) {
        // null 入力でも全カードをゼロ件で返せるよう空 Map に正規化
        Map<String, ObjectMetricCount> safeMetricValues =
            metricValues == null ? new Map<String, ObjectMetricCount>() : metricValues;
        // カタログ定義順のカードを保持する非 null の List を作成
        List<ObjectMetricsOverviewItemWrapper> metricItems = new List<ObjectMetricsOverviewItemWrapper>();
        // 表示順を固定したカタログ定義を取得
        List<ObjectMetricCatalog.MetricDefinition> definitions = ObjectMetricCatalog.getDefinitions();
        // カタログ定義順を保って画面表示用カードを組み立て
        for (ObjectMetricCatalog.MetricDefinition definition : definitions) {
            // 定義キーに対応する上限処理済み件数を取得
            ObjectMetricCount metricValue = safeMetricValues.get(definition.key);
            // 定義と件数結果を 1 枚の LWC カードへ変換
            ObjectMetricsOverviewItemWrapper metricItem = new ObjectMetricsOverviewItemWrapper(definition, metricValue);
            // カタログ順の画面表示項目へ追加
            metricItems.add(metricItem);
        }
        // 全カードを含む画面表示用サマリを返却
        ObjectMetricsOverviewSummaryWrapper summary = new ObjectMetricsOverviewSummaryWrapper(metricItems);
        // カタログ順の画面表示用サマリを返却
        return summary;
    }

    /**
     * データボード画面
     */
    public class CountQuery {
        /**
         * カードの表示キー
         */
        public String metricKey { get; private set; }

        /**
         * 利用者権限で実行する件数 SOQL
         */
        public String query { get; private set; }

        /**
         * 件数照会の条件
         * @param metricKey 対象の指標キー
         * @param query 実行対象のクエリ
         */
        private CountQuery(String metricKey, String query) {
            // 未加工結果を集計先へ対応付けるキーを保持
            this.metricKey = metricKey ?? '';
            // 許可リストと権限を検証済みの件数 SOQL を保持
            this.query = query ?? '';
        }
    }

    /**
     * データボード画面
     */
    public class ObjectMetricCount {
        // 件数の取得に成功したか
        public Boolean available = false;

        /**
         * 表示上限を適用した件数
         */
        public Integer value { get; private set; }

        /**
         * 表示上限への到達判定
         */
        public Boolean capped { get; private set; }

        /**
         * 未取得時の件数の初期値
         */
        public ObjectMetricCount() {
            // 未取得の状態を明示
            this.available = false;
            // 数値の未設定値を自然な初期値へ揃える
            this.value = 0;
            // 取得していない件数を上限到達として扱わない
            this.capped = false;
        }

        /**
         * 取得件数への表示上限の適用
         * @param value 取得した件数、nullはゼロへ正規化
         */
        public ObjectMetricCount(Integer value) {
            // 正常なゼロ件も取得済みとして記録
            this.available = true;
            // 件数の未設定値をゼロへ正規化
            Integer safeValue = value ?? 0;
            // 上限到達状態を同じ件数から算出
            this.capped = safeValue >= MAX_DISPLAY_COUNT;
            // 表示値と上限到達状態を一致させる
            this.value = Math.min(safeValue, MAX_DISPLAY_COUNT);
        }
    }
}