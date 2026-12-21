/**
 * 取引先データ品質スキャン画面
 */
public with sharing class AccountDataQualityScanQueueable implements Queueable, Finalizer {
    // 1トランザクションで品質判定する既定件数
    private static final Integer DEFAULT_FETCH_SIZE = 500;

    private Database.Cursor accountCursor;
    private Integer position;
    private Id scanId;
    private Integer fetchSize;
    private AccountDataQualityScanService service = new AccountDataQualityScanService();
    private AccountDataQualityScanSelector selector = new AccountDataQualityScanSelector();

    /**
     * スキャン再開位置の初期化
     *
     * @param accountCursor Queueable間で引き継ぐ取引先Cursor
     * @param position 次に読み取る取引先の位置（先頭は 0）
     * @param scanId 更新対象のスキャン管理レコードID
     */
    public AccountDataQualityScanQueueable(Database.Cursor accountCursor, Integer position, Id scanId) {
        this(accountCursor, scanId, DEFAULT_FETCH_SIZE);
        this.position = Math.max(position ?? 0, 0);
    }

    /**
     * 後続ジョブでも同じ取得単位で再開
     * 少量データで連鎖の境界を検証できるよう内部コンストラクタを公開
     * @param accountCursor 引き継ぐ取引先Cursor
     * @param scanId スキャン管理レコードID
     * @param fetchSize 1区間の取得件数
     */
    @TestVisible
    private AccountDataQualityScanQueueable(Database.Cursor accountCursor, Id scanId, Integer fetchSize) {
        this.accountCursor = accountCursor;
        this.position = 0;
        this.scanId = scanId;
        this.fetchSize = fetchSize == null || fetchSize <= 0 ? DEFAULT_FETCH_SIZE : fetchSize;
    }

    /**
     * 初回スキャンジョブの登録
     *
     * @return 登録した非同期ジョブID
     * @throws AccountDataQualityScanService.ScanException Cursorまたは保存済みスキャンがない場合
     */
    public Id enqueueInitialJob() {
        // 分割処理に必要な初期状態がないジョブは登録しない
        if (this.accountCursor == null || this.scanId == null) {
            throw new AccountDataQualityScanService.ScanException('スキャンを開始するための状態がありません。');
        }
        // Cursor の残件数から、端数区間を含む必要な連鎖段数を算出
        Integer remainingCount = Math.max(this.accountCursor.getNumRecords() - this.position, 0);
        AsyncOptions options = new AsyncOptions();
        // 対象0件でも完了状態を保存するジョブを1回実行
        options.MaximumQueueableStackDepth = Math.max(1, (remainingCount + this.fetchSize - 1) / this.fetchSize);
        return System.enqueueJob(this, options);
    }

    /**
     * スキャン区間の集計と次回ジョブの登録
     *
     * @param context 現在のQueueable実行コンテキスト
     */
    public void execute(QueueableContext context) {
        System.attachFinalizer(this);
        // 更新対象スキャンの未加工検索結果を取得
        List<DataQualityScan__c> scans = this.selector.getScansById(this.scanId);
        // 照会結果から対象のスキャンを特定
        DataQualityScan__c scanRecord = this.service.getFirstScan(scans);
        // 継続処理に必要な保存済みスキャンと Cursor の欠落を拒否
        if (scanRecord.Id == null || this.accountCursor == null) {
            throw new AccountDataQualityScanService.ScanException('スキャンを継続するための状態がありません。');
        }

        // 受付時のカーソルから対象の総件数を取得
        Integer totalCount = this.accountCursor.getNumRecords();
        // 保存済みの進捗と今回の取得範囲を照合して二重集計や読み飛ばしを防止
        this.service.validateScanPosition(scanRecord, this.position, totalCount);
        List<Account> accounts = this.selector.fetchAccounts(this.accountCursor, this.position, this.fetchSize);
        // 末尾の区間では総件数を次の位置とする
        Integer nextPosition = Math.min(this.position + this.fetchSize, totalCount);
        DataQualityScan__c updatedScan = this.service.applyChunk(scanRecord, accounts, nextPosition);
        // 区間処理後の進捗と集計値を利用者権限で保存
        try {
            update as user updatedScan;
        } catch (DmlException e) {
            // 保存対象と行ごとの失敗理由を含むジョブ例外を作成
            AsyncException saveFailure = AccountDataQualityScanService.createJobFailure('スキャン進捗の保存', e);
            // 保存できない区間から次のジョブを起動しない
            throw saveFailure;
        }

        Boolean completed = this.service.isCompleted(updatedScan);
        if (!completed) {
            AccountDataQualityScanQueueable nextJob = new AccountDataQualityScanQueueable(
                this.accountCursor,
                this.scanId,
                this.fetchSize
            );
            nextJob.position = nextPosition;
            System.enqueueJob(nextJob);
        }
    }

    /**
     * 未処理例外によるスキャン失敗の記録
     *
     * @param context 親Queueableの実行結果
     */
    public void execute(FinalizerContext context) {
        if (context.getResult() == ParentJobResult.SUCCESS) {
            return;
        }
        // 失敗記録対象スキャンの未加工検索結果を取得
        List<DataQualityScan__c> scans = this.selector.getScansById(this.scanId);
        // 照会結果から対象のスキャンを特定
        DataQualityScan__c scanRecord = this.service.getFirstScan(scans);
        // 親ジョブの DML 失敗は行別の本文、その他の障害はスキャン用の案内を保存
        Exception failure = context.getException();
        Exception cause = failure instanceof AsyncException ? failure.getCause() : failure;
        String reason = AccountDataQualityScanService.SAFE_FAILURE_MESSAGE;
        if (cause instanceof DmlException) {
            reason = AccountDataQualityScanWrapper.describeScanSave((DmlException) cause);
        }
        DataQualityScan__c failedScan = this.service.markFailed(scanRecord, reason);
        // 保存済みスキャンがある場合だけ失敗状態を永続化
        if (failedScan.Id != null) {
            try {
                update as user failedScan;
            } catch (DmlException e) {
                // 失敗状態自体を保存できなかった箇所をジョブ例外に記録
                AsyncException saveFailure = AccountDataQualityScanService.createJobFailure(
                    'スキャン失敗状態の保存',
                    e
                );
                // 管理レコードで通知できない失敗を非同期ジョブへ伝達
                throw saveFailure;
            }
        }
    }
}