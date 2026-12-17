/**
 * Sandboxマスキング画面
 */
public with sharing class SandboxMaskingService {

    private SandboxMaskingObjectService objects;
    private SandboxMaskingManualFieldService manual;
    private SandboxMaskingStandardRules standard;

    private static final List<String> STANDARD_ORDER = new List<String>{'Account', 'Contact', 'Lead', 'Task', 'Event'};
    @TestVisible
    private static OrganizationContext currentOrganization = new OrganizationContext();
    // 画面は現在の判定元を使い、バッチは受付時の判定元を次のトランザクションへ渡す
    private OrganizationContext organization;

    /** 組織判定の有効期間を決める実行経路 */
    public enum Execution { SCREEN, BATCH }

    /**
     * マスキング対象の判定処理を設定
     * @param objects オブジェクトと項目の判定処理
     */
    public SandboxMaskingService(SandboxMaskingObjectService objects) {
        this(objects, Execution.BATCH);
    }

    /**
     * 画面と非同期処理で対象定義を共用し、組織の判定結果自体は保存しない
     * @param objects 対象のオブジェクトと項目定義の取得元
     * @param mode 受付後も判定元を引き継ぐかを決める実行経路
     */
    public SandboxMaskingService(SandboxMaskingObjectService objects, Execution mode) {
        // バッチは判定元だけを引き継ぎ、実行者の権限は毎回確認
        this.organization = mode == Execution.BATCH ? currentOrganization : null;
        // 対象の定義を各置換規則で共有
        this.objects = objects;
        // 組織の項目定義に基づく標準規則を設定
        this.standard = new SandboxMaskingStandardRules(objects);
        // 手動選択でも同じ定義と標準規則を参照
        this.manual = new SandboxMaskingManualFieldService(objects, this.standard);
    }

    /**
     * オブジェクトの処理順
     * @return 処理順のオブジェクト API 名
     */
    public static List<String> getRunOrder() {
        return STANDARD_ORDER.clone();
    }

    /**
     * 既定対象に追加指定を API 名順で続ける共通の実行・通知順
     * @param selected 検証済みの項目指定または集計があるオブジェクト名
     * @return 重複のない実行順
     */
    public static List<String> getRunOrder(Set<String> selected) {
        List<String> order = STANDARD_ORDER.clone();
        Set<String> extra = selected.clone();
        extra.removeAll(order);
        List<String> sorted = new List<String>(extra);
        sorted.sort();
        order.addAll(sorted);
        return order;
    }

    /**
     * Sandboxマスキング画面
     */
    public class MaskingException extends Exception {}

    /**
     * 実行環境と実行者の更新権限の確認
     * @param permissions 実行者の実効権限、未取得時は実行を拒否
     */
    public void requireAccess(List<UserPermissionAccess> permissions) {
        // 画面と判定元を保持していない旧ジョブでは実行時点の判定元を使う
        OrganizationContext context = this.organization ?? currentOrganization;
        // 権限を一意に確認できる場合にだけ全件更新を許可
        Boolean allowed = permissions != null && permissions.size() == 1 && permissions[0]?.PermissionsModifyAllData == true;
        // 実行先と更新権限の両方を検証
        checkAccess(context.isSandbox(), allowed);
    }

    /**
     * Sandboxマスキング画面
     */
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
     * @param canModifyAllData すべてのデータの編集権限
     */
    @TestVisible
    private void checkAccess(Boolean sandbox, Boolean canModifyAllData) {
        if (sandbox != true) {
            throw new MaskingException('スクラッチ組織または Sandbox でのみ実行できます。');
        }
        if (canModifyAllData != true) {
            throw new MaskingException('「すべてのデータの編集」権限が必要です。システム管理者にお問い合わせください。');
        }
    }

    /**
     * 手動で追加できるオブジェクトの一覧
     * @return 追加候補
     */
    public List<SandboxMaskingWrapper> listAdditionalObjects() {
        // 手動設定で追加できるオブジェクトだけを返却
        return this.objects.listAdditional();
    }

    /**
     * 更新可能な対象オブジェクトの定義
     * @param objectName 対象 API 名
     * @return 検証済みの定義
     */
    public Schema.DescribeSObjectResult getObject(String objectName) {
        // スキーマと権限を確認した対象の定義を返却
        return this.objects.describeTarget(objectName);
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
    public Map<String, String> getRulesFor(Schema.DescribeSObjectResult info) {
        // 自動で適用できる項目別の置換方式を返却
        return this.standard.getFixedRules(info);
    }

    /**
     * 一括実行の手動設定を正式な項目名へ変換
     * @param inputs オブジェクト別の入力
     * @return 対象別の検証済み項目名
     */
    public Map<String, List<String>> resolveManualFields(Map<String, String> inputs) {
        // 画面入力を検証済みの対象別項目一覧に変換
        return this.manual.parseSelection(inputs);
    }

    /**
     * 実行時点の固定・手動マスキングルール
     * @param info 対象オブジェクト
     * @param manualNames この実行で指定した項目名、未指定は null
     * @return 読み取り・更新可能な項目名と置換方法
     */
    public Map<String, String> getRulesFor(Schema.DescribeSObjectResult info, List<String> manualNames) {
        // 自動対象を手動指定と統合する基準に設定
        Map<String, String> rules = this.standard.getFixedRules(info);
        if (manualNames == null || manualNames.isEmpty()) {
            return rules;
        }
        // 画面に表示した自動置換を優先し、追加分だけを手動置換にする
        List<String> names = this.manual.getValidatedNames(info, manualNames);
        for (String name : names) {
            if (!rules.containsKey(name)) {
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
    public Integer calculateScopeSize(String objectName, List<String> names) {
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
        // 画面の項目ごとに表示する自動置換方式を取得
        Map<String, String> rules = getRulesFor(info);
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
    public String getRecordFilter(String objectName) {
        return objectName == 'Contact' && hasPersonAccounts() ? ' WHERE' +
            ' IsPersonAccount = false' : '';
    }

    /**
     * 既定対象を除く追加対象の検証
     * @param name 選択したAPI名
     * @return 現在の実行者が参照・更新できる追加対象
     */
    public Schema.DescribeSObjectResult getAdditionalObject(String name) {
        // 選択対象のスキーマと利用条件を検証
        Schema.DescribeSObjectResult info = getObject(name);
        // 既定の対象を重複して選択させない
        List<String> defaults = SandboxMaskingService.getRunOrder();
        // 追加対象として指定された既定オブジェクトを拒否
        if (defaults.contains(info.getName())) {
            // 既定と追加で二重に処理することを防止
            throw new SandboxMaskingService.MaskingException('既定の対象です。');
        }
        // 検証済みの追加対象を返却
        return info;
    }

    /**
     * 検証済みの対象と実行条件に一致する件数
     */
    public class TargetCount {

        public Schema.DescribeSObjectResult info;
        public Integer recordCount;

        /**
         * 対象別の件数の記録
         * @param info 対象オブジェクト定義
         * @param recordCount 実行者が参照できる件数
         */
        public TargetCount(Schema.DescribeSObjectResult info, Integer recordCount) {
            // 表示名と項目を解決するため対象の定義を保持
            this.info = info;
            // 対象ごとのプレビュー件数を保持
            this.recordCount = recordCount;
        }
    }

    /** 既定の表示対象と、自動マスキングできる追加候補の区分 */
    public enum PreviewMode { CONFIGURED, AUTOMATIC_ONLY }

    /**
     * マスキング確認画面の入力検証と表示内容の組み立て
     */
    public class PreviewBuilder {

        private SandboxMaskingService service;

        /**
         * 項目判定処理の設定
         * @param service 今回の要求で権限を確認したサービス
         */
        public PreviewBuilder(SandboxMaskingService service) {
            // 候補と実行対象に同じ選択規則を適用
            this.service = service;
        }

        /**
         * 追加候補の照会件数の検証
         * @param objectNames 画面で指定された候補のAPI名
         * @return 重複を除いた照会対象
         */
        public Set<String> validatePreviewNames(List<String> objectNames) {
            // 重複を除く前の入力件数で同期照会の上限を判定
            if (objectNames == null || objectNames.size() > 20) {
                // 一度に照会可能な追加候補数の超過を通知
                throw new MaskingException('初期表示の追加候補は1回につき20件まで指定してください。');
            }
            // 重複する候補の件数照会を回避
            return new Set<String>(objectNames);
        }

        /**
         * 初期表示対象の選定と確認画面の組み立て
         * @param rows 対象別の件数とオブジェクト定義
         * @param initialFields オブジェクトAPI名別の手動項目API名
         * @param mode 設定済み対象または自動項目がある追加候補の表示区分
         * @return 正規API名別のプレビュー
         */
        public Map<String, SandboxMaskingPreviewWrapper> buildPreview(
            List<TargetCount> rows, Map<String, List<String>> initialFields, PreviewMode mode
        ) {
            // 自動選択のみを表示するか判定
            Boolean automaticOnly = mode == PreviewMode.AUTOMATIC_ONLY;
            Map<String, SandboxMaskingPreviewWrapper> targets = new Map<String, SandboxMaskingPreviewWrapper>();
            // 対象ごとに件数と置換項目を組み合わせる
            for (TargetCount row : rows) {
                // データのない追加候補は項目の走査を省略
                if (automaticOnly && row.recordCount == 0) {
                    continue;
                }
                // 対象の定義から置換可能な項目を抽出
                List<SandboxMaskingWrapper> fields = this.service.getFields(row.info);
                // 自動選択できる項目がない追加候補を除外
                if (automaticOnly && fields.isEmpty()) {
                    continue;
                }
                // 既定対象は自動項目がなくても手動設定を表示
                String name = row.info.getName();
                // 対象ごとに独立したプレビュー行を生成
                SandboxMaskingPreviewWrapper target = new SandboxMaskingPreviewWrapper(row.recordCount, fields);
                // 実行ユーザーの言語で対象名を表示
                target.objectLabel = row.info.getLabel();
                // 初期指定がない場合は未選択として表示
                target.initialFieldNames = initialFields.get(name) ?? new List<String>();
                // 正式なオブジェクト名からプレビューを参照可能に設定
                targets.put(name, target);
            }
            // 対象別の件数と項目選択をまとめて返却
            return targets;
        }
    }
}
