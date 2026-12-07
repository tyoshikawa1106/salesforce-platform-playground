/**
 * 共通クラス: データボードの対象オブジェクト定義
 */
public with sharing class ObjectMetricCatalog {

    // データボードのカード表示順を固定
    private static final List<MetricDefinition> ORDERED_DEFINITIONS = createOrderedDefinitions();
    // LWC から受け取る表示キーで定義を解決
    private static final Map<String, MetricDefinition> DEFINITIONS_BY_KEY = createDefinitionsByKey();
    // 動的 SOQL で参照できるオブジェクトを制限
    private static final Set<String> OBJECT_API_NAMES = createObjectApiNames();

    /**
     * 表示キー順のカード定義
     *
     * @return データボード表示順のオブジェクト定義
     */
    public static List<MetricDefinition> getDefinitions() {
        return new List<MetricDefinition>(ORDERED_DEFINITIONS);
    }

    /**
     * 表示キーに対応するカード定義
     * @param metricKey LWC から渡される表示キー
     * @return 表示キーに対応する定義、未定義または空白の場合は null
     */
    public static MetricDefinition getDefinition(String metricKey) {
        // 空白キーは未定義として扱い後続の Map 参照を避ける
        Boolean hasMetricKey = String.isNotBlank(metricKey);
        if (!hasMetricKey) {
            return null;
        }

        return DEFINITIONS_BY_KEY.get(metricKey);
    }

    /**
     * 表示キーの登録判定
     * @param metricKey LWC から渡される表示キー
     * @return 対応定義が存在する場合 true
     */
    public static Boolean hasDefinition(String metricKey) {
        MetricDefinition definition = getDefinition(metricKey);
        return definition != null;
    }

    /**
     * 対象オブジェクトの登録判定
     * @param objectApiName 対象オブジェクト API 参照名
     * @return 定義済みオブジェクトの場合 true
     */
    public static Boolean hasObjectApiName(String objectApiName) {
        // 動的 SOQL で許可するオブジェクトをカタログ定義に限定
        Boolean hasObjectApiName = String.isNotBlank(objectApiName);
        Boolean isCatalogObject = hasObjectApiName &&
            OBJECT_API_NAMES.contains(objectApiName);
        return isCatalogObject;
    }

    /**
     * 指標キーごとの定義一覧
     * @return 指標キーごとの定義一覧
     */
    private static Map<String, MetricDefinition> createDefinitionsByKey() {
        // LWC の表示キーから対象オブジェクト定義を引ける Map を作成
        Map<String, MetricDefinition> definitionsByKey = new Map<String, MetricDefinition>();

        for (MetricDefinition definition : ORDERED_DEFINITIONS) {
            definitionsByKey.put(definition.key, definition);
        }

        return definitionsByKey;
    }

    /**
     * 指標から対象オブジェクト名を収集
     * @return 指標から対象オブジェクト名を収集
     */
    private static Set<String> createObjectApiNames() {
        // 動的 SOQL の許可リストとして使うオブジェクト API 参照名を抽出
        Set<String> objectApiNames = new Set<String>();

        for (MetricDefinition definition : ORDERED_DEFINITIONS) {
            objectApiNames.add(definition.objectApiName);
        }

        return objectApiNames;
    }

    /**
     * 表示順に従った指標定義の組み立て
     * @return 表示順に従った指標定義
     */
    private static List<MetricDefinition> createOrderedDefinitions() {
        return new List<MetricDefinition>{
            new MetricDefinition('accounts', 'Account', present('取引先', 'standard:account')),
            new MetricDefinition(
                'contacts',
                'Contact',
                present('取引先責任者', 'standard:contact')
            ),
            new MetricDefinition('leads', 'Lead', present('リード', 'standard:lead')),
            new MetricDefinition(
                'opportunities',
                'Opportunity',
                present('商談', 'standard:opportunity')
            ),
            new MetricDefinition(
                'opportunityLineItems',
                'OpportunityLineItem',
                present('商談商品', 'standard:product_consumed')
            ),
            new MetricDefinition('products', 'Product2', present('商品', 'standard:product')),
            new MetricDefinition(
                'pricebooks',
                'Pricebook2',
                present('価格表', 'standard:pricebook')
            ),
            new MetricDefinition(
                'pricebookEntries',
                'PricebookEntry',
                present('価格表エントリ', 'standard:price_book_entries')
            ),
            new MetricDefinition('assets', 'Asset', present('納入商品', 'standard:asset_object')),
            new MetricDefinition(
                'campaigns',
                'Campaign',
                present('キャンペーン', 'standard:campaign')
            ),
            new MetricDefinition('cases', 'Case', present('ケース', 'standard:case')),
            new MetricDefinition(
                'contracts',
                'Contract',
                present('契約', 'standard:contract')
            ),
            new MetricDefinition('orders', 'Order', present('注文', 'standard:order_item')),
            new MetricDefinition(
                'orderItems',
                'OrderItem',
                present('注文商品', 'standard:order_item')
            ),
            new MetricDefinition(
                'entitlements',
                'Entitlement',
                present('エンタイトルメント', 'standard:entitlement')
            ),
            new MetricDefinition(
                'serviceContracts',
                'ServiceContract',
                present('サービス契約', 'standard:service_contract')
            ),
            new MetricDefinition(
                'workOrders',
                'WorkOrder',
                present('作業指示', 'standard:work_order')
            ),
            new MetricDefinition(
                'workOrderLineItems',
                'WorkOrderLineItem',
                present('作業指示品目', 'standard:work_order_item')
            ),
            new MetricDefinition(
                'knowledgeArticles',
                'KnowledgeArticleVersion',
                present('ナレッジ', 'utility:knowledge_base')
            ),
            new MetricDefinition('events', 'Event', present('行動', 'standard:event')),
            new MetricDefinition('tasks', 'Task', present('ToDo', 'standard:task')),
            new MetricDefinition(
                'emailMessages',
                'EmailMessage',
                present('メールメッセージ', 'standard:email')
            ),
            new MetricDefinition(
                'emailTemplates',
                'EmailTemplate',
                present('メールテンプレート', 'utility:insert_template')
            ),
            new MetricDefinition(
                'reports',
                'Report',
                present('レポート', 'standard:report')
            ),
            new MetricDefinition(
                'dashboards',
                'Dashboard',
                present('ダッシュボード', 'standard:dashboard')
            ),
            new MetricDefinition(
                'files',
                'ContentDocument',
                present('ファイル', 'standard:file')
            ),
            new MetricDefinition('users', 'User', present('ユーザー', 'standard:user'))
        };
    }

    /**
     * 指標の表示名とアイコンの組み立て
     * @param label 表示ラベル
     * @param iconName 表示に使うアイコン名
     * @return 指標の表示名とアイコン
     */
    private static MetricPresentation present(String label, String iconName) {
        return new MetricPresentation(label, iconName);
    }

    /**
     * 共通クラス: データボードの対象オブジェクト定義
     */
    private class MetricPresentation {

        // カード見出しとして LWC に渡す表示名
        private String label;
        // カードに表示する Lightning icon 名
        private String iconName;

        /**
         * カードの表示情報の初期化
         *
         * @param label カード見出しとして LWC に渡す表示名
         * @param iconName カードに表示する Lightning icon 名
         */
        private MetricPresentation(String label, String iconName) {
            // カタログ定義から表示情報だけを分離して保持
            this.label = label;
            this.iconName = iconName;
        }
    }

    /**
     * 共通クラス: データボードの対象オブジェクト定義
     */
    public class MetricDefinition {

        /**
         * カードの表示キー
         */
        @AuraEnabled
        public String key { get; private set; }

        /**
         * 対象オブジェクトの API 名
         */
        @AuraEnabled
        public String objectApiName { get; private set; }

        /**
         * 画面表示ラベル
         */
        @AuraEnabled
        public String label { get; private set; }

        /**
         * 件数カードの Lightning アイコン名
         */
        @AuraEnabled
        public String iconName { get; private set; }

        /**
         * カード定義の初期化
         *
         * @param key LWC 側のカードキー
         * @param objectApiName 対象オブジェクト API 参照名
         * @param presentation カード表示情報
         */
        private MetricDefinition(
            String key,
            String objectApiName,
            MetricPresentation presentation
        ) {
            this.key = key;
            this.objectApiName = objectApiName;
            this.label = presentation.label;
            this.iconName = presentation.iconName;
        }
    }
}