/**
 * Sandboxマスキングバッチ
 */
public with sharing class SandboxMaskingBatchWrapper {

    public Integer succeeded = 0;
    public Integer scopeErrors = 0;
    public Integer failed = 0;
    public Map<String, Integer> errorCounts = new Map<String, Integer>();

    /**
     * エラーコード別件数の加算
     * @param code Salesforce のエラーコード
     */
    public void countError(String code) {
        Integer previous = this.errorCounts.get(code);
        this.errorCounts.put(code, (previous ?? 0) + 1);
    }

    /**
     * 1スコープの更新元レコードと開始番号
     */
    public class ScopeInput {

        public List<SObject> records { get; private set; }
        public Integer firstSequence { get; private set; }

        /**
         * マスキング対象の受け渡し
         * @param records 今回の処理対象レコード
         * @param firstSequence 電話・FAXの開始番号
         */
        public ScopeInput(List<SObject> records, Integer firstSequence) {
            // 今回のスコープで置換する行を保持
            this.records = records;
            // 最初に使用できる連番を置換処理へ渡す
            this.firstSequence = firstSequence;
        }
    }
}