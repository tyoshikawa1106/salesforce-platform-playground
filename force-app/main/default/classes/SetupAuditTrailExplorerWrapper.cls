/**
 * 設定変更履歴エクスプローラー画面
 */
public with sharing class SetupAuditTrailExplorerWrapper {
    // 一覧またはCSVに表示する設定変更履歴
    @AuraEnabled
    public List<SetupAuditTrail> records { get; set; }
    // 分析画面で使用する条件別の集計結果
    @AuraEnabled
    public List<Bucket> buckets { get; set; }
    // 列ごとの絞り込み候補
    @AuraEnabled
    public Map<String, List<String>> options { get; set; }
    // 作成者IDに対応するログイン名
    @AuraEnabled
    public Map<String, String> userOptions { get; set; }
    // 作成者IDに対応する表示名
    @AuraEnabled
    public Map<String, String> userNames { get; set; }
    // 履歴一覧に表示する代理ユーザーの氏名をログイン名で参照
    @AuraEnabled
    public Map<String, String> delegateNames { get; set; }
    // 同一日時の履歴を区別する前ページ末尾のID
    @AuraEnabled
    public Id nextId { get; set; }
    // 次ページの検索に使用する作成日時
    @AuraEnabled
    public Datetime nextTime { get; set; }
    // 全期間CSVの各ページに共通する取得上限（この日時を含まない）
    @AuraEnabled
    public Datetime cutoff { get; set; }

    /**
     * 履歴ページの初期化
     */
    public SetupAuditTrailExplorerWrapper() {
        // 該当履歴がない場合も空の一覧を返せるように初期化
        this.records = new List<SetupAuditTrail>();
        // 集計対象がない場合のグラフ表示用に空の系列を用意
        this.buckets = new List<Bucket>();
    }

    /**
     * 設定変更履歴の分析に使用する集計単位
     */
    public class Bucket {
        // 変更を集計した日付
        @AuraEnabled
        public String day { get; set; }
        // 変更を記録したユーザーのID
        @AuraEnabled
        public Id userId { get; set; }
        // 変更を記録したユーザーの表示名
        @AuraEnabled
        public String userName { get; set; }
        // 変更を記録したユーザーのログイン名
        @AuraEnabled
        public String loginName { get; set; }
        // 設定変更の操作種別
        @AuraEnabled
        public String action { get; set; }
        // 変更対象の設定セクション
        @AuraEnabled
        public String section { get; set; }
        // 変更元の名前空間プレフィックス
        @AuraEnabled
        public String namespacePrefix { get; set; }
        // 代理操作を行ったユーザーのログイン名
        @AuraEnabled
        public String delegateUser { get; set; }
        // 同じ集計条件に該当する履歴件数
        @AuraEnabled
        public Integer count { get; set; }

        /**
         * 同一条件の履歴を0件から集計
         */
        public Bucket() {
            // 集計前の履歴件数をゼロに設定
            this.count = 0;
        }
    }
}