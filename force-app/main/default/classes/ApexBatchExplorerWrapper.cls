/**
 * Apexバッチエクスプローラー画面
 */
public with sharing class ApexBatchExplorerWrapper {
    // 選択したタブに表示する明細行
    @AuraEnabled
    public List<Map<String, Object>> rows { get; set; }
    // 画面とCSVで共有する列の順序と見出し
    @AuraEnabled
    public List<Map<String, String>> columns { get; set; }
    // 先頭ページで確定した検索該当件数
    @AuraEnabled
    public Integer totalCount { get; set; }
    // 次のページを取得するための境界値
    @AuraEnabled
    public String nextCursor { get; set; }
    // 一覧の取得範囲を固定する基準日時
    @AuraEnabled
    public Datetime cutoff { get; set; }

    /** 先頭ページと後続ページで共用する空の結果。 */
    public ApexBatchExplorerWrapper() {
        this.rows = new List<Map<String, Object>>();
        this.nextCursor = '';
    }
}