/**
 * Sandboxマスキング画面
 */
public with sharing class SandboxMaskingObjectService {

    private MetadataProvider provider;

    private static Set<String> standardRecordNames;
    private static Map<String, Schema.SObjectType> schemaTypes;
    private static final Map<String, Schema.SObjectType> OBJECT_TYPES = new Map<String, Schema.SObjectType>{
        'Account' => Account.SObjectType, 'Contact' => Contact.SObjectType, 'Lead' => Lead.SObjectType,
        'Task' => Task.SObjectType, 'Event' => Event.SObjectType
    };

    /**
     * 対象判定に必要なメタデータの取得元
     */
    public interface MetadataProvider {

        /**
         * 対象オブジェクト定義の取得
         * @return レコードを保持するオブジェクト定義
         */
        List<EntityDefinition> getRecordObjectDefinitions();

        /**
         * 更新可能な項目定義の取得
         * @param objectName 対象オブジェクトのAPI名
         * @param names 確認する項目のAPI名
         * @return 候補のうち更新可能な項目定義
         */
        List<EntityParticle> getWritableFields(String objectName, Set<String> names);
    }

    /**
     * 対象判定の初期化
     * @param provider オブジェクトと項目の定義の取得元
     */
    public SandboxMaskingObjectService(MetadataProvider provider) {
        // 対象オブジェクトの定義を取得する参照先を保持
        this.provider = provider;
    }

    /**
     * マスキング対象オブジェクトの判定
     * @param info オブジェクトのメタデータ
     * @return マスキング対象オブジェクトの判定結果
     */
    private Boolean isSupported(Schema.DescribeSObjectResult info) {
        return info.isQueryable();
    }

    /**
     * 追加候補を名前で絞り込むための組織スキーマ
     * @return トランザクション内で共有する型一覧
     */
    private Map<String, Schema.SObjectType> getObjectSchema() {
        if (schemaTypes == null) {
            schemaTypes = Schema.getGlobalDescribe();
        }
        return schemaTypes;
    }

    /**
     * 通常のカスタムオブジェクトまたは追加対象の標準オブジェクトの名前判定
     * @param name オブジェクト API 名
     * @return 項目・権限の照合に進む候補か
     */
    private Boolean isAdditionalName(String name) {
        String lower = (name ?? '').toLowerCase();
        if (lower.endsWith('__c')) {
            return true;
        }
        if (lower == 'user' || lower.contains('__')) {
            return false;
        }
        if (standardRecordNames == null) {
            standardRecordNames = new Set<String>();
            // レコードを保持するオブジェクト定義から追加候補を抽出
            List<EntityDefinition> definitions = this.provider.getRecordObjectDefinitions();
            // 標準オブジェクトのAPI参照名を収集
            for (EntityDefinition objectInfo : definitions) {
                standardRecordNames.add(objectInfo.QualifiedApiName.toLowerCase());
            }
        }
        return standardRecordNames.contains(lower);
    }

    /**
     * マスキングで選択できる追加候補
     * @return オブジェクトのラベルと正式な API 名
     */
    public List<SandboxMaskingWrapper> listAdditional() {
        List<SandboxMaskingWrapper> options = new List<SandboxMaskingWrapper>();
        // 追加候補を照合する組織のスキーマを取得
        Map<String, Schema.SObjectType> types = getObjectSchema();
        for (String name : types.keySet()) {
            if (isAdditionalName(name)) {
                Schema.DescribeSObjectResult info = types.get(name).getDescribe(SObjectDescribeOptions.DEFERRED);
                if (!OBJECT_TYPES.containsKey(info.getName()) && !info.isCustomSetting() && isSupported(info)) {
                    options.add(new SandboxMaskingWrapper(info.getLabel(), info.getName(), new List<String>()));
                }
            }
        }
        return options;
    }

    /**
     * 選択オブジェクトの検証
     * @param objectName 対象オブジェクト API 名
     * @return 検証したオブジェクト定義
     */
    public Schema.DescribeSObjectResult describeTarget(String objectName) {
        Schema.SObjectType objectType = OBJECT_TYPES.get(objectName);
        if (objectType == null && isAdditionalName(objectName)) {
            // 選択名と組織のオブジェクト型を照合
            objectType = getObjectSchema().get(objectName);
        }
        if (objectType != null) {
            Schema.DescribeSObjectResult info = objectType.getDescribe(SObjectDescribeOptions.DEFERRED);
            if (!info.isCustomSetting() && isSupported(info)) {
                return info;
            }
        }
        throw new SandboxMaskingService.MaskingException('選択したオブジェクトを更新できません。');
    }

    /**
     * システム上更新できる項目の抽出
     * @param info 対象オブジェクト
     * @param names 置換候補の項目名
     * @return 更新可能な候補の正式な項目名
     */
    public Set<String> getWritableFieldNames(Schema.DescribeSObjectResult info, Set<String> names) {
        Map<String, Schema.SObjectField> fields = info.fields.getMap();
        Set<String> writable = new Set<String>();
        Set<String> unresolved = new Set<String>();
        for (String name : names) {
            Schema.SObjectField token = fields.get(name);
            if (token == null) {
                continue;
            }
            Schema.DescribeFieldResult field = token.getDescribe();
            if (field.isCalculated() || field.isAutoNumber()) {
                continue;
            }
            if (field.isUpdateable()) {
                writable.add(field.getName());
            } else {
                // FLSを含むDescribeで判定できない項目は組織の項目定義で確認
                unresolved.add(field.getName());
            }
        }
        // Describeで確定しない候補をまとめて照合
        String objectName = info.getName();
        // Describeだけでは判定できなかった項目の更新可否を取得
        List<EntityParticle> definitions = this.provider.getWritableFields(objectName, unresolved);
        for (EntityParticle definition : definitions) {
            writable.add(definition.QualifiedApiName);
        }
        return writable;
    }
}