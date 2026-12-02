/**
 * 設定変更履歴の明細と集計結果
 */
public class SetupAuditTrailExplorerWrapper {
    @AuraEnabled public List<SetupAuditTrail> records { get; set; }
    @AuraEnabled public List<Bucket> buckets { get; set; }
    @AuraEnabled public Map<String, List<String>> options { get; set; }
    @AuraEnabled public Map<String, String> userOptions { get; set; }
    @AuraEnabled public Map<String, String> userNames { get; set; }
    // 履歴一覧に表示する代理ユーザーの氏名をログイン名で参照
    @AuraEnabled public Map<String, String> delegateNames { get; set; }
    @AuraEnabled public Id nextId { get; set; }
    @AuraEnabled public Datetime nextTime { get; set; }
    // 全期間CSVの各ページに共通する取得上限（この日時を含まない）。
    @AuraEnabled public Datetime cutoff { get; set; }

    /**
     * 履歴ページの初期化
     */
    public SetupAuditTrailExplorerWrapper() {
        records = new List<SetupAuditTrail>();
        buckets = new List<Bucket>();
    }

    /**
     * 日・ユーザー・操作・名前空間・代理ユーザー別の変更件数
     */
    public class Bucket {
        @AuraEnabled public String day { get; set; }
        @AuraEnabled public Id userId { get; set; }
        @AuraEnabled public String userName { get; set; }
        @AuraEnabled public String loginName { get; set; }
        @AuraEnabled public String action { get; set; }
        @AuraEnabled public String section { get; set; }
        @AuraEnabled public String namespacePrefix { get; set; }
        @AuraEnabled public String delegateUser { get; set; }
        @AuraEnabled public Integer count { get; set; }
    }
}