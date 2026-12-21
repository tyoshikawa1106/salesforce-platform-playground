/**
 * 取引先一括更新画面
 */
public with sharing class AccountMassUpdateWrapper {
    // 利用者へ返す拒否理由
    @AuraEnabled
    public String errorMessage { get; set; }
    // 現在のページまたは更新成功後のレコード
    @AuraEnabled
    public List<Account> records { get; set; }
    // 行ごとの保存失敗理由
    @AuraEnabled
    public Map<Id, String> errors { get; set; }
    // 保存に成功した行
    @AuraEnabled
    public List<Id> successIds { get; set; }
    // 後続ページの有無
    @AuraEnabled
    public Boolean hasNext;
    // 更新可能な項目名
    @AuraEnabled
    public List<String> editableFields { get; set; }
    // 作成日の開始日
    @AuraEnabled
    public Date startDate { get; set; }
    // 作成日の終了日
    @AuraEnabled
    public Date endDate { get; set; }
    // 保存後に再取得する表示中の取引先ID
    @AuraEnabled
    public List<Id> pageIds { get; set; }
    public Set<Id> recordIds { get; set; }
    // 取引先名の部分一致条件
    @AuraEnabled
    public String searchTerm { get; set; }
    public Datetime startAt { get; set; }
    public Datetime endBefore { get; set; }
    // 前ページ末尾の作成日時
    @AuraEnabled
    public Datetime afterCreated { get; set; }
    // 前ページ末尾の取引先ID
    @AuraEnabled
    public Id afterId { get; set; }
    public Boolean personAccountsEnabled;
    public Boolean recordTypesEnabled;

    /**
     * 検索結果と保存結果の初期化
     */
    public AccountMassUpdateWrapper() {
        // 未実行の応答をエラーなしで開始
        this.errorMessage = '';
        // 検索・更新対象の空の一覧を用意
        this.records = new List<Account>();
        // 行別の拒否理由を格納する領域を用意
        this.errors = new Map<Id, String>();
        // 保存済みの行がない状態で開始
        this.successIds = new List<Id>();
        // 未検索時は後続ページなしとして扱う
        this.hasNext = false;
        // 権限確認前は編集項目を許可しない
        this.editableFields = new List<String>();
        // 検証済みの取得対象IDを格納する領域を用意
        this.recordIds = new Set<Id>();
        // 通常検索では対象IDを指定しない
        this.pageIds = null;
        // 未入力の名前条件を空文字として保持
        this.searchTerm = '';
        // 組織機能の判定前は個人取引先条件を無効にする
        this.personAccountsEnabled = false;
        // 組織にレコードタイプ項目がある場合だけ取得
        this.recordTypesEnabled = false;
    }

    /**
     * 取引先一括更新の行別結果と対象項目
     */
    public class AccountSaveResult {
        private final Map<String, Schema.SObjectField> fields = Account.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        ).fields.getMap();

        /**
         * Salesforce の本文と参照可能な対象項目の表示
         * @param names Salesforce が返した項目名
         * @param message Salesforce のエラー本文
         * @param code 保存拒否のステータスコード
         * @return 本文、対象項目、ステータスコード
         */
        private String describeAccountSaveReason(List<String> names, String message, StatusCode code) {
            // 行の項目名を参照可能な取引先項目のラベルに置き換える。
            List<String> parts = new List<String>();
            for (String name : names ?? new List<String>()) {
                Schema.DescribeFieldResult field = fields.get(name)?.getDescribe();
                if (field?.isAccessible() == true) {
                    parts.add('「' + field.getLabel() + '」');
                }
            }
            String detail = (message ?? '') + '（' + code + '）';
            return parts.isEmpty() ? detail : String.join(parts, '') + '：' + detail;
        }

        /**
         * 取引先の一括更新の失敗理由の集約
         * @param errors 行別の拒否理由
         * @return 重複を除いた表示用の理由
         */
        public String describeAccountSave(List<Database.Error> errors) {
            // Salesforce が返した順序で重複を除く。
            List<String> reasons = new List<String>();
            for (Database.Error failure : errors ?? new List<Database.Error>()) {
                String reason = describeAccountSaveReason(
                    failure.getFields(),
                    failure.getMessage(),
                    failure.getStatusCode()
                );
                if (!reasons.contains(reason)) {
                    reasons.add(reason);
                }
            }
            return reasons.isEmpty()
                ? '入力値、入力規則、所有者変更権限を確認してください。'
                : String.join(reasons, '\n');
        }

        /**
         * 取引先の一括更新の失敗理由の集約
         * @param e 操作全体が失敗したときの例外
         * @return 重複を除いた表示用の理由
         */
        public String describeAccountSave(DmlException e) {
            // Salesforce が返した順序で重複を除く。
            List<String> reasons = new List<String>();
            for (Integer i = 0; i < e.getNumDml(); i++) {
                String reason = describeAccountSaveReason(e.getDmlFieldNames(i), e.getDmlMessage(i), e.getDmlType(i));
                if (!reasons.contains(reason)) {
                    reasons.add(reason);
                }
            }
            return reasons.isEmpty() ? e.getMessage() : String.join(reasons, '\n');
        }
    }
}