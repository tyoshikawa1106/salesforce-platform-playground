/**
 * Sandboxマスキング画面
 */
public with sharing class SandboxMaskingSelector {
    /**
     * 一般のレコード画面を持つ標準オブジェクト候補のメタデータ
     * @return カスタマイズ・照会・更新可能なオブジェクト定義
     */
    public List<EntityDefinition> recordObjectDefinitions() {
        return [
            SELECT QualifiedApiName
            FROM EntityDefinition
            WHERE IsCustomizable = true AND IsLayoutable = true AND IsQueryable = true
                AND IsEverUpdatable = true AND IsDeprecatedAndHidden = false AND IsCustomSetting = false
            WITH SYSTEM_MODE
        ];
    }

    /**
     * スキーマ上で更新可能な候補項目の取得
     * @param objectName 対象オブジェクトAPI名
     * @param names 定義を確認する候補項目名
     * @return 更新可能な項目定義
     */
    public List<EntityParticle> writableFields(String objectName, Set<String> names) {
        if (String.isBlank(objectName) || names == null || names.isEmpty()) {
            return new List<EntityParticle>();
        }
        return [
            SELECT QualifiedApiName
            FROM EntityParticle
            WHERE EntityDefinition.QualifiedApiName = :objectName AND QualifiedApiName IN :names AND IsUpdatable = true
            WITH SYSTEM_MODE
        ];
    }

    /**
     * 参照可能な対象レコードの件数
     * @param objectName 検証済み API 名
     * @param recordFilter 固定ルールの抽出条件
     * @return 対象レコード数
     */
    public Integer countRecords(String objectName, String recordFilter) {
        return Database.countQueryWithBinds('SELECT' +
            ' COUNT() ' +
            'FROM ' +
            objectName +
            recordFilter, new Map<String, Object>(), AccessLevel.SYSTEM_MODE);
    }
}