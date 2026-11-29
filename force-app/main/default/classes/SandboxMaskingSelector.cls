/** マスキング実行前の対象件数を取得 */
public with sharing class SandboxMaskingSelector {
    /** 検証済みオブジェクトを実行者の参照範囲で集計
     * @param objectName 検証済み API 名
     * @param recordFilter 固定ルールの抽出条件
     * @return 対象レコード数
     */
    public Integer countRecords(String objectName, String recordFilter) {
        return Database.countQueryWithBinds('SELECT COUNT() FROM ' + objectName + recordFilter, new Map<String, Object>(), AccessLevel.USER_MODE);
    }
}
