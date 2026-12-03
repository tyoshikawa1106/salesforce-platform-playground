/**
 * マスキング対象の件数照会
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
            WITH USER_MODE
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
            recordFilter, new Map<String, Object>(), AccessLevel.USER_MODE);
    }
}