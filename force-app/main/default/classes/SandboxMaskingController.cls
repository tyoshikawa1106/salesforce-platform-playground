/**
 * Sandbox マスキングの対象選択と受付
 */
public with sharing class SandboxMaskingController {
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
            for (String name : SandboxMaskingService.runOrder()) {
                Schema.DescribeSObjectResult info = service.getObject(name);
                List<SandboxMaskingWrapper> fields = service.getFields(info);
                String filter = service.recordFilter(name);
                Integer recordCount = selector.countRecords(name, filter);
                targets.put(name, new SandboxMaskingPreviewWrapper(recordCount, fields));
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
        try {
            service.requireAccess();
            for (String name : SandboxMaskingService.runOrder()) {
                Schema.DescribeSObjectResult info = service.getObject(name);
                service.rulesFor(info);
            }
            return Database.executeBatch(new SandboxMaskingBatch(), 200);
        } catch (SandboxMaskingService.MaskingException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
}