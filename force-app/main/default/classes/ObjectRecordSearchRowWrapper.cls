/**
 * 汎用レコード検索画面
 */
public with sharing class ObjectRecordSearchRowWrapper {
    // レコード ID
    @AuraEnabled
    public Id id { get; private set; }

    // Name 相当項目の表示値
    @AuraEnabled
    public String name { get; private set; }

    // Salesforce 標準詳細ページの相対 URL
    @AuraEnabled
    public String recordUrl { get; private set; }

    // 固定表示項目の値
    @AuraEnabled
    public Map<String, Object> fieldValues { get; private set; }

    // 個人取引先またはそれに連動する取引先責任者
    @AuraEnabled
    public Boolean isPersonAccount { get; private set; }

    // 編集レイアウトを選ぶための参照可能なレコードタイプ
    @AuraEnabled
    public Id recordTypeId { get; private set; }

    /**
     * 検索レコードの表示行
     *
     * @param record 検索結果 SObject
     * @param nameFieldApiName Name 相当項目 API 参照名
     * @param displayFields 一覧に追加表示する固定項目
     */
    public ObjectRecordSearchRowWrapper(
        SObject record,
        String nameFieldApiName,
        List<ObjectRecordSearchFieldWrapper> displayFields
    ) {
        // 行操作と詳細遷移に使うレコード ID を保持
        this.id = (Id) record.get('Id');
        // 未対応または参照不可のオブジェクトでは値なしを維持
        Map<String, Object> populated = record.getPopulatedFieldsAsMap();
        this.recordTypeId = (Id) populated.get('RecordTypeId');
        this.isPersonAccount = (Boolean) populated.get('IsPersonAccount') == true;
        // Name が空の場合でも行リンクを識別できる表示名を確保
        Object rawName = record.get(nameFieldApiName);
        this.name = rawName == null ? String.valueOf(this.id) : String.valueOf(rawName);
        // 標準レコード詳細へ遷移できる相対 URL を作成
        this.recordUrl =
            '/lightning/r/' + record.getSObjectType().getDescribe().getName() + '/' + String.valueOf(this.id) + '/view';
        // Boolean・数値・日付・日時・nullを元の型のまま返却
        this.fieldValues = createFieldValues(record, displayFields ?? new List<ObjectRecordSearchFieldWrapper>());
    }

    /**
     * 行に表示する項目値の組み立て
     * @param record 項目値を読み取るレコード
     * @param displayFields 表示対象の項目
     * @return 行に表示する項目値
     */
    private Map<String, Object> createFieldValues(SObject record, List<ObjectRecordSearchFieldWrapper> displayFields) {
        // 項目 API 参照名をキーにして追加列の表示値を保持
        Map<String, Object> valuesByField = new Map<String, Object>();
        for (ObjectRecordSearchFieldWrapper displayField : displayFields) {
            Object fieldValue = record.get(displayField.apiName);
            valuesByField.put(displayField.apiName, fieldValue);
        }
        return valuesByField;
    }
}