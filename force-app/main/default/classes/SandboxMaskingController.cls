/** Sandboxマスキング画面の選択・件数確認・実行受付 */
public with sharing class SandboxMaskingController {
    private static SandboxMaskingService service = new SandboxMaskingService();
    private static SandboxMaskingSelector selector = new SandboxMaskingSelector();

    /** 対象オブジェクト一覧を取得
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

    /** 指定オブジェクトの対応項目を取得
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

    /** 実行対象全体のレコード数を取得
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

    /** 全対象の権限を確認し取引先から一括処理を開始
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
