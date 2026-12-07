/**
 * マスキング対象オブジェクトの列挙と実行権限の照合
 */
public with sharing class SandboxMaskingObjectService {
    private static Set<String> standardRecordNames;
    private SandboxMaskingSelector selector = new SandboxMaskingSelector();
    private static Map<String, Schema.SObjectType> schemaTypes;
    private static final Map<String, Schema.SObjectType> OBJECT_TYPES = new Map<String, Schema.SObjectType>{
        'Account' => Account.SObjectType, 'Contact' => Contact.SObjectType, 'Lead' => Lead.SObjectType,
        'Task' => Task.SObjectType, 'Event' => Event.SObjectType
    };

    /**
     * 更新可能なオブジェクト候補
     * @return 更新可能なオブジェクト一覧
     */
    public List<SandboxMaskingWrapper> listDefault() {
        List<SandboxMaskingWrapper> objects = new List<SandboxMaskingWrapper>();
        for (Schema.SObjectType objectType : OBJECT_TYPES.values()) {
            Schema.DescribeSObjectResult info = objectType.getDescribe(SObjectDescribeOptions.DEFERRED);
            if (isSupported(info)) {
                objects.add(new SandboxMaskingWrapper(info.getLabel(), info.getName(), new List<String>()));
            }
        }
        return objects;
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
    private Map<String, Schema.SObjectType> objectSchema() {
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
            for (EntityDefinition objectInfo : selector.recordObjectDefinitions()) {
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
        Map<String, Schema.SObjectType> types = objectSchema();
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
            objectType = objectSchema().get(objectName);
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
    public Set<String> writableFields(Schema.DescribeSObjectResult info, Set<String> names) {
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
        List<EntityParticle> definitions = selector.writableFields(info.getName(), unresolved);
        for (EntityParticle definition : definitions) {
            writable.add(definition.QualifiedApiName);
        }
        return writable;
    }
}