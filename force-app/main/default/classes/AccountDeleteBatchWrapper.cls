/**
 * 取引先一括削除バッチ
 */
public with sharing class AccountDeleteBatchWrapper {

    public Integer successCount { get; set; }
    public Integer failureCount { get; set; }
    public Map<String, Integer> errorCounts { get; set; }
    public String errorMessage { get; set; }

    /**
     * 削除件数の初期化
     */
    public AccountDeleteBatchWrapper() {
        // 成功・失敗件数を累積できる初期値にする
        this.successCount = 0;
        this.failureCount = 0;
        // コード別の失敗件数を初期化
        this.errorCounts = new Map<String, Integer>();
        // エラーがない状態を空文字で表す
        this.errorMessage = '';
    }

    /**
     * 削除集計のコピー
     * @param source コピー元の集計結果
     */
    public AccountDeleteBatchWrapper(AccountDeleteBatchWrapper source) {
        // 確定した件数を引き継ぐ
        this.successCount = source.successCount;
        this.failureCount = source.failureCount;
        // コピー先の変更が元の集計結果へ影響しないようにする
        this.errorCounts = source.errorCounts == null ? new Map<String, Integer>() : source.errorCounts.clone();
        // 呼び出し元の判定結果を引き継ぐ
        this.errorMessage = source.errorMessage;
    }
}
