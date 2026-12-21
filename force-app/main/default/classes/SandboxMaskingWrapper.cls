/**
 * Sandboxマスキング画面
 */
public with sharing class SandboxMaskingWrapper {
    // 表示ラベル
    @AuraEnabled
    public String label { get; set; }
    // API 名
    @AuraEnabled
    public String value { get; set; }
    // セクション表示に使う項目の Salesforce データ型
    @AuraEnabled
    public String dataType { get; set; }
    // 使用可能な置換方法
    @AuraEnabled
    public List<String> methods { get; set; }

    /**
     * マスキング対象項目の表示データ
     * @param label 表示ラベル
     * @param value API 名
     * @param methods 使用可能な置換方法
     */
    public SandboxMaskingWrapper(String label, String value, List<String> methods) {
        this.label = label;
        this.value = value;
        this.methods = methods;
    }
}