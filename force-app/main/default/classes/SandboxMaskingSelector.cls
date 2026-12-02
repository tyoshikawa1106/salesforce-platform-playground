/**
 * マスキング対象の件数照会
 */
public with sharing class SandboxMaskingSelector {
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