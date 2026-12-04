/**
 * マスキングの実行条件と項目別ルール
 */
public with sharing class SandboxMaskingService {
    private static final List<String> STANDARD_ORDER = new List<String>{'Account', 'Contact', 'Lead', 'Task', 'Event'};
    public static final String PERSON_STATE_FIELD = 'PersonMailingState';
    private static final Map<Schema.SObjectType, String> STATE_FIELDS = new Map<Schema.SObjectType, String>{
        Account.SObjectType => 'BillingState', Contact.SObjectType => 'MailingState', Lead.SObjectType => 'State'
    };
    // テストでは取得元を指定し、画面受付と後続バッチに同じ組織条件を適用する。
    @TestVisible
    private static OrganizationContext currentOrganization = new OrganizationContext();
    private OrganizationContext organization = currentOrganization;
    private SandboxMaskingObjectService objects = new SandboxMaskingObjectService();
    private SandboxMaskingManualFieldService manual = new SandboxMaskingManualFieldService();
    private SandboxMaskingStandardRules standard = new SandboxMaskingStandardRules();

    /**
     * オブジェクトの処理順
     * @return 処理順のオブジェクト API 名
     */
    public static List<String> runOrder() {
        return STANDARD_ORDER.clone();
    }

    /**
     * 既定対象に追加指定を API 名順で続ける共通の実行・通知順
     * @param selected 検証済みの項目指定または集計があるオブジェクト名
     * @return 重複のない実行順
     */
    public static List<String> runOrder(Set<String> selected) {
        List<String> order = STANDARD_ORDER.clone();
        Set<String> extra = selected.clone();
        extra.removeAll(order);
        List<String> sorted = new List<String>(extra);
        sorted.sort();
        order.addAll(sorted);
        return order;
    }

    /**
     * 電話・FAX の局番に使う都道府県
     * @param objectType マスキング対象の型。
     * @return 読み取り専用で照会する標準項目名。
     */
    public static String phoneStateField(Schema.SObjectType objectType) {
        return STATE_FIELDS.get(objectType);
    }

    /**
     * 画面に返す検証結果
     */
    public class MaskingException extends Exception {}

    /**
     * 組織種別と実行権限の確認
     */
    public void requireAccess() {
        // 変更前に受付済みのジョブには現在の組織判定を適用する。
        OrganizationContext context = this.organization ?? currentOrganization;
        checkAccess(context.isSandbox(), FeatureManagement.checkPermission('RunSandboxMasking'));
    }

    /** 非同期ジョブにも引き継ぐ組織区分の取得元。 */
    @TestVisible
    private virtual class OrganizationContext {
        /**
         * 実行時点の組織区分の取得
         * @return 実行トランザクションの組織が Sandbox の場合 true
         */
        public virtual Boolean isSandbox() {
            return OrgEnvironment.isSandbox();
        }
    }

    /**
     * マスキング実行条件の検証
     * @param sandbox Sandboxとして扱うか
     * @param permitted 必要な権限を満たすか
     */
    @TestVisible
    private void checkAccess(Boolean sandbox, Boolean permitted) {
        if (sandbox != true) {
            throw new MaskingException('スクラッチ組織または Sandbox でのみ実行できます。');
        }
        if (permitted != true) {
            throw new MaskingException('Sandboxマスキングの実行権限が必要です。');
        }
    }

    /**
     * 更新可能な既定オブジェクトの一覧
     * @return 対象候補
     */
    public List<SandboxMaskingWrapper> getObjects() {
        return objects.listDefault();
    }

    /**
     * 手動で追加できるオブジェクトの一覧
     * @return 追加候補
     */
    public List<SandboxMaskingWrapper> additionalObjects() {
        return objects.listAdditional();
    }

    /**
     * 更新可能な対象オブジェクトの定義
     * @param objectName 対象 API 名
     * @return 検証済みの定義
     */
    public Schema.DescribeSObjectResult getObject(String objectName) {
        return objects.describeTarget(objectName);
    }

    /**
     * 個人取引先の利用判定
     * @return 個人取引先の種別項目が存在する場合 true
     */
    public Boolean hasPersonAccounts() {
        return SandboxMaskingStandardRules.usesPersonAccounts();
    }

    /**
     * オブジェクト別のマスキングルール
     * @param info 対象オブジェクト定義
     * @return 項目 API 名と固定の置換方法
     */
    public Map<String, String> rulesFor(Schema.DescribeSObjectResult info) {
        return standard.fixedRules(info);
    }

    /**
     * 一括実行の手動設定を正式な項目名へ変換
     * @param inputs オブジェクト別の入力
     * @return 対象別の検証済み項目名
     */
    public Map<String, List<String>> resolveManualFields(Map<String, String> inputs) {
        return manual.parseSelection(inputs);
    }

    /**
     * 実行時点の固定・手動マスキングルール
     * @param info 対象オブジェクト
     * @param manualNames この実行で指定した項目名、未指定は null
     * @return 読み取り・更新可能な項目名と置換方法
     */
    public Map<String, String> rulesFor(Schema.DescribeSObjectResult info, List<String> manualNames) {
        Map<String, String> rules = standard.fixedRules(info);
        if (manualNames != null) {
            List<String> names = manual.validatedNames(info, manualNames);
            for (String name : names) {
                rules.put(name, 'MANUAL');
            }
        }
        return rules;
    }

    /**
     * 手動設定による長文の読み込みを考慮したバッチサイズ
     * @param objectName 処理するオブジェクト
     * @param names 検証済みの手動項目、未指定は null
     * @return 1スコープの最大レコード件数
     */
    public Integer scopeSize(String objectName, List<String> names) {
        Integer standardSize = objectName == 'Task' || objectName == 'Event' ? 50 : 200;
        if (names == null || names.isEmpty()) {
            return standardSize;
        }
        Map<String, Schema.SObjectField> fields = getObject(objectName).fields.getMap();
        Integer characters = 0;
        for (String name : names) {
            characters += fields.get(name).getDescribe().getLength();
        }
        // 追加項目の宣言長の合計を使い、1スコープで読む追加文字数を抑える
        return Math.min(standardSize, Math.max(1, 500000 / characters));
    }

    /**
     * 確認画面の対象項目
     * @param info 対象オブジェクト定義
     * @return 実際に適用する項目と方法
     */
    public List<SandboxMaskingWrapper> getFields(Schema.DescribeSObjectResult info) {
        Map<String, String> rules = standard.fixedRules(info);
        Map<String, Schema.SObjectField> available = info.fields.getMap();
        List<SandboxMaskingWrapper> fields = new List<SandboxMaskingWrapper>();
        for (String name : rules.keySet()) {
            Schema.DescribeFieldResult field = available.get(name).getDescribe();
            SandboxMaskingWrapper option = new SandboxMaskingWrapper(field.getLabel(), name, new List<String>{rules.get(name)});
            option.dataType = String.valueOf(field.getType()).toUpperCase();
            fields.add(option);
        }
        return fields;
    }

    /**
     * 件数・カーソル共通の抽出条件
     * @param objectName 検証済みの対象オブジェクト
     * @return 個人取引先に対応する Contact を除く条件
     */
    public String recordFilter(String objectName) {
        return objectName == 'Contact' && hasPersonAccounts() ? ' WHERE' +
            ' IsPersonAccount = false' : '';
    }
}