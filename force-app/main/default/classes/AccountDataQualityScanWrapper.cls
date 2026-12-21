/**
 * 取引先データ品質スキャン画面
 */
public with sharing class AccountDataQualityScanWrapper {
    // オブジェクト参照権限不足の案内。通常応答では空文字列
    @AuraEnabled
    public String accessErrorMessage { get; private set; }
    // スキャン管理レコードのID
    @AuraEnabled
    public Id scanId { get; private set; }
    // スキャンの状態値
    @AuraEnabled
    public String status { get; private set; }
    // 対象取引先の総件数
    @AuraEnabled
    public Integer totalCount { get; private set; }
    // Cursor上で処理済みの件数
    @AuraEnabled
    public Integer processedCount { get; private set; }
    // 進捗率
    @AuraEnabled
    public Decimal progressPercent { get; private set; }
    // 電話番号がない取引先件数
    @AuraEnabled
    public Integer missingPhoneCount { get; private set; }
    // 業種がない取引先件数
    @AuraEnabled
    public Integer missingIndustryCount { get; private set; }
    // 請求先住所が不足する取引先件数
    @AuraEnabled
    public Integer missingAddressCount { get; private set; }
    // Webサイトがない取引先件数
    @AuraEnabled
    public Integer missingWebsiteCount { get; private set; }
    // 取引先番号がない取引先件数
    @AuraEnabled
    public Integer missingAccountNumberCount { get; private set; }
    // スキャン開始日時
    @AuraEnabled
    public Datetime startedAt { get; private set; }
    // スキャン終了日時
    @AuraEnabled
    public Datetime completedAt { get; private set; }
    // 利用者へ表示できる最終エラー
    @AuraEnabled
    public String errorMessage { get; private set; }

    /**
     * スキャン管理レコードの表示値
     *
     * @param scanRecord 表示対象のスキャン管理レコード
     * @param progressPercent 算出済みの進捗率
     */
    public AccountDataQualityScanWrapper(DataQualityScan__c scanRecord, Decimal progressPercent) {
        this.accessErrorMessage = '';
        this.scanId = scanRecord.Id;
        this.status = scanRecord.Status__c ?? '';
        this.totalCount = toInteger(scanRecord.TotalCount__c);
        this.processedCount = toInteger(scanRecord.ProcessedCount__c);
        this.progressPercent = progressPercent ?? 0;
        this.missingPhoneCount = toInteger(scanRecord.MissingPhoneCount__c);
        this.missingIndustryCount = toInteger(scanRecord.MissingIndustryCount__c);
        this.missingAddressCount = toInteger(scanRecord.MissingAddressCount__c);
        this.missingWebsiteCount = toInteger(scanRecord.MissingWebsiteCount__c);
        this.missingAccountNumberCount = toInteger(scanRecord.MissingAccountNumberCount__c);
        this.startedAt = scanRecord.StartedAt__c;
        this.completedAt = scanRecord.CompletedAt__c;
        this.errorMessage = scanRecord.ErrorMessage__c ?? '';
    }

    /**
     * 参照権限不足時の応答
     *
     * @param accessErrorMessage 利用者へ表示する権限不足の案内
     */
    public AccountDataQualityScanWrapper(String accessErrorMessage) {
        this(new DataQualityScan__c(), 0);
        this.accessErrorMessage = accessErrorMessage ?? '';
    }

    /**
     * 件数の整数への変換
     * @param value 判定または変換する値
     * @return 件数の整数への変換
     */
    private static Integer toInteger(Decimal value) {
        return value == null ? 0 : value.intValue();
    }

    /**
     * Salesforce の本文と参照可能な対象項目の表示
     * @param names Salesforce が返した項目名
     * @param message Salesforce のエラー本文
     * @param code 保存拒否のステータスコード
     * @return 本文、対象項目、ステータスコード
     */
    private static String describeScanSaveReason(List<String> names, String message, StatusCode code) {
        List<String> labels = new List<String>();
        if (names != null) {
            Map<String, Schema.SObjectField> fields = DataQualityScan__c.SObjectType.getDescribe(
                SObjectDescribeOptions.DEFERRED
            ).fields.getMap();
            for (String name : names) {
                Schema.DescribeFieldResult field = fields.get(name)?.getDescribe();
                if (field?.isAccessible() == true) {
                    labels.add(field.getLabel());
                }
            }
        }
        String prefix = labels.isEmpty() ? '' : '「' + String.join(labels, '」「') + '」：';
        return prefix + (message ?? '') + '（' + String.valueOf(code) + '）';
    }

    /**
     * スキャン結果の保存の失敗理由の集約
     * @param errors 行別の拒否理由
     * @return 重複を除いた表示用の理由
     */
    public static String describeScanSave(List<Database.Error> errors) {
        // Salesforce が返した順序で重複を除く。
        List<String> reasons = new List<String>();
        for (Database.Error failure : errors) {
            String reason = describeScanSaveReason(failure.getFields(), failure.getMessage(), failure.getStatusCode());
            if (!reasons.contains(reason)) {
                reasons.add(reason);
            }
        }
        return reasons.isEmpty()
            ? 'スキャンの受付情報を保存できませんでした。スキャン結果の作成権限と入力規則を確認してください。'
            : String.join(reasons, '\n');
    }

    /**
     * スキャン結果の保存の失敗理由の集約
     * @param e 操作全体が失敗したときの例外
     * @return 重複を除いた表示用の理由
     */
    public static String describeScanSave(DmlException e) {
        // Salesforce が返した順序で重複を除く。
        List<String> reasons = new List<String>();
        for (Integer i = 0; i < e.getNumDml(); i++) {
            String reason = describeScanSaveReason(e.getDmlFieldNames(i), e.getDmlMessage(i), e.getDmlType(i));
            if (!reasons.contains(reason)) {
                reasons.add(reason);
            }
        }
        return reasons.isEmpty() ? e.getMessage() : String.join(reasons, '\n');
    }
}