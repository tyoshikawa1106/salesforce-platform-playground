/**
 * Sandbox マスキングの対象選択と受付
 */
public with sharing class SandboxMaskingController {
    // 手動設定の初期値。キーはオブジェクトAPI名、値は画面に表示する項目API名。
    // 例：'Account' => new List<String>{'Description'}, 'Product2' => new List<String>{'Name'}
    @TestVisible
    private static final Map<String, List<String>> INITIAL_MANUAL_FIELDS = new Map<String, List<String>>{};

    private static SandboxMaskingService service = new SandboxMaskingService();
    private static SandboxMaskingSelector selector = new SandboxMaskingSelector();

    /**
     * 対象オブジェクト一覧
     * @return 選択可能なオブジェクト
     */
    @AuraEnabled
    public static List<SandboxMaskingWrapper> getObjects() {
        try {
            service.requireAccess();
            return service.getObjects();
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * 手動設定用に追加できるオブジェクトの一覧
     * @return 追加候補のラベルと API 名
     */
    @AuraEnabled
    public static List<SandboxMaskingWrapper> getAdditionalObjects() {
        try {
            service.requireAccess();
            return service.additionalObjects();
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * 追加するオブジェクトの対象件数
     * @param objectName 選択したオブジェクトの API 名
     * @return 実行者が参照できるレコード数
     */
    @AuraEnabled
    public static Integer getAdditionalCount(String objectName) {
        try {
            service.requireAccess();
            return selector.countRecords(getAdditionalObject(objectName).getName(), '');
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * 選択したオブジェクトの対応項目
     * @param objectName 対象オブジェクト API 名
     * @return 選択可能な項目と方法
     */
    @AuraEnabled
    public static List<SandboxMaskingWrapper> getFields(String objectName) {
        try {
            service.requireAccess();
            return service.getFields(service.getObject(objectName));
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * マスキング確認画面の一括取得
     * @return 対象オブジェクト API 名別の件数と適用項目
     */
    @AuraEnabled
    public static Map<String, SandboxMaskingPreviewWrapper> getPreview() {
        try {
            service.requireAccess();
            Map<String, SandboxMaskingPreviewWrapper> targets = new Map<String, SandboxMaskingPreviewWrapper>();
            List<String> displayOrder = SandboxMaskingService.runOrder(INITIAL_MANUAL_FIELDS.keySet());
            for (String name : displayOrder) {
                Schema.DescribeSObjectResult info = service.getObject(name);
                Integer recordCount = selector.countRecords(info.getName(), service.recordFilter(name));
                SandboxMaskingPreviewWrapper target = buildPreview(info, recordCount);
                targets.put(info.getName(), target);
            }
            return targets;
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * 参照できるレコードと自動マスキング項目がある追加候補の初期表示
     * @param objectNames 初期件数を照会する追加候補（1要求20件まで）
     * @return データのある候補の正規API名別プレビュー
     */
    @AuraEnabled
    public static Map<String, SandboxMaskingPreviewWrapper> getPopulatedPreview(List<String> objectNames) {
        try {
            // 初期プレビューと同じ組織・権限を要求
            service.requireAccess();
            // 異なるオブジェクトへの件数照会を同期SOQL枠内に制限
            if (objectNames == null || objectNames.size() > 20) {
                throw new SandboxMaskingService.MaskingException('初期表示の追加候補は1回につき20件まで指定してください。');
            }
            Map<String, SandboxMaskingPreviewWrapper> populated = new Map<String, SandboxMaskingPreviewWrapper>();
            for (String requested : new Set<String>(objectNames)) {
                // クライアントからの名前を既存の候補制限と実行者の権限で検証
                Schema.DescribeSObjectResult info = getAdditionalObject(requested);
                addAutomaticPreview(populated, info);
            }
            return populated;
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * データと自動マスキング対象項目がそろった追加候補を初期表示に含める
     * @param populated 初期表示する追加対象
     * @param info 検証済みの追加対象定義
     */
    private static void addAutomaticPreview(Map<String, SandboxMaskingPreviewWrapper> populated, Schema.DescribeSObjectResult info) {
        String name = info.getName();
        // データがない対象は項目定義の走査を省く
        Integer count = selector.countRecords(name, '');
        if (count == 0) {
            return;
        }
        // 追加対象のプレビューには参照・更新可能なメール型と電話型だけが入る
        SandboxMaskingPreviewWrapper target = buildPreview(info, count);
        if (!target.fields.isEmpty()) {
            populated.put(name, target);
        }
    }

    /**
     * 既定対象を除く追加対象の検証
     * @param name 選択したAPI名
     * @return 現在の実行者が参照・更新できる追加対象
     */
    private static Schema.DescribeSObjectResult getAdditionalObject(String name) {
        Schema.DescribeSObjectResult info = service.getObject(name);
        if (SandboxMaskingService.runOrder().contains(info.getName())) {
            throw new SandboxMaskingService.MaskingException('既定の対象です。');
        }
        return info;
    }

    /**
     * 件数と項目から初期フォームを構成
     * @param info 検証済みの対象定義
     * @param count 実行者が参照できる対象件数
     * @return 自動項目と手動入力の初期値を含むプレビュー
     */
    private static SandboxMaskingPreviewWrapper buildPreview(Schema.DescribeSObjectResult info, Integer count) {
        SandboxMaskingPreviewWrapper target = new SandboxMaskingPreviewWrapper(count, service.getFields(info));
        target.objectLabel = info.getLabel();
        target.initialFieldNames = INITIAL_MANUAL_FIELDS.get(info.getName()) ?? new List<String>();
        return target;
    }

    /**
     * 実行対象のレコード件数
     * @return オブジェクト別の対象件数
     */
    @AuraEnabled
    public static Map<String, Integer> preview() {
        try {
            service.requireAccess();
            Map<String, Integer> counts = new Map<String, Integer>();
            for (String name : SandboxMaskingService.runOrder()) {
                Schema.DescribeSObjectResult info = service.getObject(name);
                service.rulesFor(info);
                String filter = service.recordFilter(name);
                counts.put(name, selector.countRecords(name, filter));
            }
            return counts;
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * 権限確認とマスキングの開始
     * @return 最初のバッチジョブ ID
     */
    @AuraEnabled
    public static Id startRun() {
        return startRunWithFields(null);
    }

    /**
     * 手動指定を含む全対象の検証と一括受付
     * @param fieldsByObject この実行に追加する項目の入力
     * @return 最初のバッチジョブ ID
     */
    @AuraEnabled
    public static Id startRunWithFields(Map<String, String> fieldsByObject) {
        try {
            service.requireAccess();
            for (String name : SandboxMaskingService.runOrder()) {
                Schema.DescribeSObjectResult info = service.getObject(name);
                service.rulesFor(info);
            }
            Map<String, List<String>> selection = service.resolveManualFields(fieldsByObject);
            Integer size = service.scopeSize('Account', selection.get('Account'));
            return Database.executeBatch(new SandboxMaskingBatch(selection), size);
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
}