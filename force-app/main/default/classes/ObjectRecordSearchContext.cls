/**
 * レコード検索の設定と参照権限
 */
public with sharing class ObjectRecordSearchContext {

    /**
     * 検索画面の設定
     */
    public ObjectRecordSearchConfigWrapper config { get; private set; }

    private Map<String, Schema.DescribeFieldResult> allowedFieldDescribesByApiName;
    private Boolean recordTypeReadable = false;

    /**
     * 検索状態の初期化
     *
     * @param config LWC に返す検索画面設定
     * @param nameFieldDescribe Name 相当項目の describe 結果
     * @param objectDescribe 対象オブジェクトの describe 結果
     */
    public ObjectRecordSearchContext(ObjectRecordSearchConfigWrapper config, Schema.DescribeFieldResult nameFieldDescribe, Schema.DescribeSObjectResult objectDescribe) {
        this.config = config;
        // 編集対象のレコードタイプを権限がある場合だけ取得
        Schema.SObjectField recordTypeField = objectDescribe.fields.getMap().get('RecordTypeId');
        this.recordTypeReadable = recordTypeField?.getDescribe().isAccessible() == true;
        // Name 相当項目は検索・表示・ソートで常に許可
        allowedFieldDescribesByApiName = new Map<String, Schema.DescribeFieldResult>{
            config.nameFieldApiName => nameFieldDescribe
        };
        // 固定表示項目も検索 SELECT とソート許可項目に加える
        addDisplayFieldDescribes(config.displayFields, objectDescribe);
    }

    /**
     * 検索結果に含める項目 API 名
     * @return Name 相当項目と追加表示項目の API 参照名
     */
    public List<String> getQueryFieldApiNames() {
        // 動的 SOQL の SELECT 対象を許可済み項目だけに限定
        Set<String> allowedFieldApiNames = getAllowedFieldApiNames();
        // レコードタイプは表示・ソート項目とは分けてフォームに使用
        if (this.recordTypeReadable) {
            allowedFieldApiNames.add('RecordTypeId');
        }
        return new List<String>(allowedFieldApiNames);
    }

    /**
     * ソート可能な項目 API 名
     *
     * @return Name 相当項目と追加表示項目の API 参照名
     */
    public Set<String> getAllowedFieldApiNames() {
        // 呼び出し元が内部 Map を変更できないようコピーを返す
        Set<String> allowedFieldApiNames = allowedFieldDescribesByApiName.keySet();
        return new Set<String>(allowedFieldApiNames);
    }

    /**
     * 検索・ソート項目の定義
     * @param fieldApiName 項目 API 参照名
     * @return 許可済み項目の describe 結果、対象外の項目は null
     */
    public Schema.DescribeFieldResult getAllowedFieldDescribe(String fieldApiName) {
        return allowedFieldDescribesByApiName.get(fieldApiName);
    }

    /**
     * 表示項目のメタデータを検索条件に追加
     * @param displayFields 表示対象の項目
     * @param objectDescribe 対象オブジェクトのメタデータ
     */
    private void addDisplayFieldDescribes(List<ObjectRecordSearchFieldWrapper> displayFields, Schema.DescribeSObjectResult objectDescribe) {
        // 表示設定に残った項目だけを検索・ソート許可 Map に追加
        Map<String, Schema.SObjectField> fieldsByApiName = objectDescribe.fields.getMap();
        for (ObjectRecordSearchFieldWrapper displayField : displayFields) {
            Boolean hasDisplayField = fieldsByApiName.containsKey(
                displayField.apiName
            );
            if (!hasDisplayField) {
                continue;
            }
            Schema.SObjectField fieldToken = fieldsByApiName.get(
                displayField.apiName
            );
            Schema.DescribeFieldResult fieldDescribe = fieldToken.getDescribe();
            allowedFieldDescribesByApiName.put(
                displayField.apiName,
                fieldDescribe
            );
        }
    }
}