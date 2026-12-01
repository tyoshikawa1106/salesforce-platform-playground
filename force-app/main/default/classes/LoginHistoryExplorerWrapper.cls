/** 検索開始時刻と、その時刻に固定した履歴ページを返す。 */
public with sharing class LoginHistoryExplorerWrapper {
    // Salesforce の保持期間内で読み取れた明細。
    @AuraEnabled public List<LoginHistory> records { get; set; }
    // 閲覧可能なユーザーだけログイン名を表示する。
    @AuraEnabled public Map<Id, String> usernames { get; set; }
    // 項目 API 名と実行ユーザーの表示言語のラベル。
    @AuraEnabled public Map<String, String> labels { get; set; }
    // 次ページがある場合だけ境界 ID を返す。
    @AuraEnabled public Id nextId { get; set; }
    // 同一時刻の履歴は ID で順序を確定する。
    @AuraEnabled public Datetime nextTime { get; set; }
    // すべてのページで同じ上限を使う。
    @AuraEnabled public Datetime cutoff { get; set; }

    // 指定条件に一致した監査イベントの一覧。
    @AuraEnabled public List<SObject> events { get; set; }
    // 同時刻に発生したイベントの続きを識別する。
    @AuraEnabled public String eventIdentifier { get; set; }

    /** 空のページを作る。 */
    public LoginHistoryExplorerWrapper() {
        this.records = new List<LoginHistory>();
        this.usernames = new Map<Id, String>();
        this.labels = new Map<String, String>();
    }
}
