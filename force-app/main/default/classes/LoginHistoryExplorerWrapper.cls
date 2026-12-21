/**
 * ログイン履歴エクスプローラー画面
 */
public with sharing class LoginHistoryExplorerWrapper {
    // Salesforce の保持期間内で読み取れた明細
    @AuraEnabled
    public List<LoginHistory> records { get; set; }
    // 閲覧可能なユーザーだけログイン名を表示
    @AuraEnabled
    public Map<Id, String> usernames { get; set; }
    // ユーザールックアップの主表示に使う氏名
    @AuraEnabled
    public Map<Id, String> displayNames { get; set; }
    // 項目 API 名と実行ユーザーの表示言語のラベル
    @AuraEnabled
    public Map<String, String> labels { get; set; }
    // 次ページがある場合だけ境界 ID を返す
    @AuraEnabled
    public Id nextId { get; set; }
    // 同一時刻の履歴は ID で順序を確定
    @AuraEnabled
    public Datetime nextTime { get; set; }
    // すべてのページで同じ上限を使う
    @AuraEnabled
    public Datetime cutoff { get; set; }

    /**
     * 空の履歴ページ
     */
    public LoginHistoryExplorerWrapper() {
        this.records = new List<LoginHistory>();
        this.displayNames = new Map<Id, String>();
        this.usernames = new Map<Id, String>();
        this.labels = new Map<String, String>();
    }
}