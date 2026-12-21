/**
 * Sandboxマスキング画面
 */
public with sharing class SandboxMaskingPreviewWrapper {
    // 追加オブジェクトの見出しに表示する組織のラベル
    @AuraEnabled
    public String objectLabel { get; set; }
    // 初期表示時に手動設定欄へ記入する項目 API 名
    @AuraEnabled
    public List<String> initialFieldNames { get; set; }
    // 実行ユーザーが参照できる対象レコード数
    @AuraEnabled
    public Integer recordCount { get; set; }
    // 同じ対象に適用する項目と置換方法
    @AuraEnabled
    public List<SandboxMaskingWrapper> fields { get; set; }

    /**
     * オブジェクト別の確認内容
     * @param recordCount 対象レコード数
     * @param fields 権限検証済みの対象項目と置換方法
     */
    public SandboxMaskingPreviewWrapper(Integer recordCount, List<SandboxMaskingWrapper> fields) {
        this.recordCount = recordCount;
        this.fields = fields;
    }
}