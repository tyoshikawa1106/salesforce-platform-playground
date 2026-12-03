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
            Schema.DescribeSObjectResult info = service.getObject(objectName);
            String name = info.getName();
            if (SandboxMaskingService.runOrder().contains(name)) {
                throw new SandboxMaskingService.MaskingException('既定の対象です。');
            }
            return selector.countRecords(name, '');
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
                List<SandboxMaskingWrapper> fields = service.getFields(info);
                String filter = service.recordFilter(name);
                Integer recordCount = selector.countRecords(name, filter);
                SandboxMaskingPreviewWrapper target = new SandboxMaskingPreviewWrapper(recordCount, fields);
                target.objectLabel = info.getLabel();
                target.initialFieldNames = INITIAL_MANUAL_FIELDS.get(name) ?? new List<String>();
                targets.put(info.getName(), target);
            }
            return targets;
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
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