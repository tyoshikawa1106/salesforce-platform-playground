/**
 * テストデータ削除バッチ
 */
public with sharing class TestDataDeleteBatchWrapper {

    private static TestDataDeleteService service = new TestDataDeleteService();

    public List<String> objectNames;
    public Integer position;
    // カスタム価格の削除後だけ標準価格の段階へ進む
    public Boolean standardPricePhase;
    public Integer totalSuccessCount;
    public Integer totalFailureCount;
    public Integer successCount;
    public Integer failureCount;
    public List<String> errorCodes;
    public String errorMessage;
    // 現在のトランザクションで検証した対象の存在を示す。
    public transient Boolean targetObjectExists;

    /**
     * 子から親への削除計画の初期化
     */
    public TestDataDeleteBatchWrapper() {
        // ファイルは全バージョンを含むContentDocument単位で削除
        this.objectNames = service.getObjectNames();
        // 状態は独自レコードに保存せずバッチインスタンスで保持
        this.position = 0;
        this.standardPricePhase = false;
        this.totalSuccessCount = 0;
        this.totalFailureCount = 0;
        this.successCount = 0;
        this.failureCount = 0;
        this.errorCodes = new List<String>();
        this.errorMessage = '';
    }

    /**
     * 次のバッチに渡す集計値のコピー
     * @param current 複製元
     */
    public TestDataDeleteBatchWrapper(TestDataDeleteBatchWrapper current) {
        // コレクションも複製しServiceから呼び出し元への副作用を防止
        this.objectNames = current.objectNames.clone();
        this.position = current.position;
        this.standardPricePhase = current.standardPricePhase;
        this.totalSuccessCount = current.totalSuccessCount;
        this.totalFailureCount = current.totalFailureCount;
        this.successCount = current.successCount;
        this.failureCount = current.failureCount;
        this.errorCodes = current.errorCodes.clone();
        this.errorMessage = current.errorMessage;
    }
}