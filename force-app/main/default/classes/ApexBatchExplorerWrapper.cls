/** Apex バッチ エクスプローラーの取得ページ。 */
public with sharing class ApexBatchExplorerWrapper {
    @AuraEnabled public List<Map<String, Object>> rows { get; set; }
    @AuraEnabled public List<Map<String,String>> columns { get; set; }
    @AuraEnabled public String nextCursor { get; set; }
    @AuraEnabled public Datetime cutoff { get; set; }

    /** 先頭ページと後続ページで共用する空の結果。 */
    public ApexBatchExplorerWrapper() {
        this.rows = new List<Map<String, Object>>();
        this.nextCursor = '';
    }
}
