/** 実行結果の件数をトランザクション間で保持 */
public with sharing class SandboxMaskingBatchWrapper {
    public Integer succeeded = 0;
    public Integer scopeErrors = 0;
    public Integer failed = 0;
    public Map<String, Integer> errorCounts = new Map<String, Integer>();

    /** 同じコードの発生レコード数を加算
     * @param code Salesforce のエラーコード
     */
    public void countError(String code) {
        Integer previous = this.errorCounts.get(code);
        this.errorCounts.put(code, (previous ?? 0) + 1);
    }
}
