/**
 * 取引先データ品質スキャン画面
 */
public with sharing class AccountDataQualityScanService {
    // 新規スキャンが非同期実行を待つ状態
    public static final String STATUS_PENDING = 'Pending';
    // Cursorの分割処理が継続中の状態
    public static final String STATUS_RUNNING = 'Running';
    // Cursorの全取得位置を処理した状態
    public static final String STATUS_COMPLETED = 'Completed';
    // 非同期処理を継続できない状態
    public static final String STATUS_FAILED = 'Failed';
    // MVPで重複実行を防ぐ対象キー
    public static final String ACCOUNT_ACTIVE_KEY = 'Account';
    // 管理レコードへ固定する対象オブジェクト
    private static final String ACCOUNT_OBJECT = 'Account';
    // 内部情報を公開せず再実行を案内する失敗文言
    public static final String SAFE_FAILURE_MESSAGE = 'スキャン処理に失敗しました。時間をおいて再実行してください。';

    /**
     * スキャン対象の参照権限確認
     *
     * @return 取引先とスキャン管理レコードの両方を参照できる場合は true
     */
    public Boolean canReadScan() {
        // 参照権限だけを確認し、関連定義の一括読み込みを避ける
        return (
            Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible() &&
            DataQualityScan__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible()
        );
    }

    /**
     * スキャン管理レコードの初期化
     *
     * @param totalCount Cursor作成時の対象総件数
     * @param requestedById スキャンを開始した利用者ID
     * @return 未保存のスキャン管理レコード
     */
    public DataQualityScan__c createPendingScan(Integer totalCount, Id requestedById) {
        DataQualityScan__c scanRecord = new DataQualityScan__c();
        scanRecord.Status__c = STATUS_PENDING;
        scanRecord.TargetObject__c = ACCOUNT_OBJECT;
        scanRecord.TotalCount__c = totalCount ?? 0;
        scanRecord.ProcessedCount__c = 0;
        scanRecord.MissingPhoneCount__c = 0;
        scanRecord.MissingIndustryCount__c = 0;
        scanRecord.MissingAddressCount__c = 0;
        scanRecord.MissingWebsiteCount__c = 0;
        scanRecord.MissingAccountNumberCount__c = 0;
        scanRecord.StartedAt__c = System.now();
        scanRecord.RequestedBy__c = requestedById;
        scanRecord.ActiveKey__c = ACCOUNT_ACTIVE_KEY;
        return scanRecord;
    }

    /**
     * スキャン管理レコードの特定
     *
     * @param scans Selector が返したスキャン一覧
     * @return 先頭のスキャン、存在しない場合は空のスキャン管理レコード
     */
    public DataQualityScan__c getFirstScan(List<DataQualityScan__c> scans) {
        // null の検索結果を空の List として扱えるよう正規化
        List<DataQualityScan__c> safeScans = scans ?? new List<DataQualityScan__c>();
        // 取得結果がない場合も非 null のスキャン管理レコードを返却
        if (safeScans.isEmpty()) {
            return new DataQualityScan__c();
        }
        // 単一レコード用 SOQL の先頭結果を呼び出し元へ返却
        return safeScans[0];
    }

    /**
     * スキャンの開始可否
     *
     * @param activeScan 現在の実行中スキャン、存在しない場合は空のスキャン管理レコード
     * @return 保存済みの実行中スキャンがない場合は true
     */
    public Boolean canStartScan(DataQualityScan__c activeScan) {
        // 保存済みの実行中スキャンがない場合だけ新規開始を許可
        return activeScan?.Id == null;
    }

    /**
     * 受付済みの実行状態と保存された進捗の照合
     * @param scanRecord 現在の管理レコード
     * @param position 次の取得開始位置
     * @param totalCount Cursorの対象総件数
     * @throws ScanException 実行中キーや処理範囲が一致しない場合
     */
    public void validateScanPosition(DataQualityScan__c scanRecord, Integer position, Integer totalCount) {
        // 実行中キーを失ったジョブや別の区間の集計を引き継がない
        if (
            scanRecord?.ActiveKey__c != ACCOUNT_ACTIVE_KEY ||
            scanRecord.TotalCount__c != totalCount ||
            scanRecord.ProcessedCount__c != position
        ) {
            // 不一致のまま進捗を上書きせずジョブを中止
            throw new ScanException('スキャンの実行状態と保存された進捗が一致しません。');
        }
    }

    /**
     * 区間ごとの累積件数と進捗の更新
     *
     * @param scanRecord 更新対象のスキャン管理レコード
     * @param accounts 今回取得した取引先
     * @param nextPosition 次のQueueableが開始するCursor位置
     * @return 更新値を反映したスキャン管理レコード
     * @throws ScanException nullまたは終了済みのスキャンを渡した場合
     */
    public DataQualityScan__c applyChunk(DataQualityScan__c scanRecord, List<Account> accounts, Integer nextPosition) {
        validateProcessableScan(scanRecord);
        // 入力の管理レコードを保持して次区間の状態を生成
        DataQualityScan__c updatedScan = scanRecord.clone(true, false, false, false);
        List<Account> safeAccounts = accounts ?? new List<Account>();
        ChunkCounts chunkCounts = countMissingValues(safeAccounts);
        Integer safeNextPosition = Math.max(nextPosition ?? 0, 0);
        Integer totalCount = toInteger(scanRecord.TotalCount__c);

        updatedScan.Status__c = STATUS_RUNNING;
        updatedScan.ProcessedCount__c = Math.min(safeNextPosition, totalCount);
        updatedScan.MissingPhoneCount__c = toInteger(scanRecord.MissingPhoneCount__c) + chunkCounts.missingPhoneCount;
        updatedScan.MissingIndustryCount__c =
            toInteger(scanRecord.MissingIndustryCount__c) + chunkCounts.missingIndustryCount;
        updatedScan.MissingAddressCount__c =
            toInteger(scanRecord.MissingAddressCount__c) + chunkCounts.missingAddressCount;
        updatedScan.MissingWebsiteCount__c =
            toInteger(scanRecord.MissingWebsiteCount__c) + chunkCounts.missingWebsiteCount;
        updatedScan.MissingAccountNumberCount__c =
            toInteger(scanRecord.MissingAccountNumberCount__c) + chunkCounts.missingAccountNumberCount;

        if (safeNextPosition >= totalCount) {
            // 最終区間の集計と同時に次回受付を可能にする
            updatedScan.Status__c = STATUS_COMPLETED;
            updatedScan.CompletedAt__c = System.now();
            updatedScan.ErrorMessage__c = null;
            updatedScan.ActiveKey__c = null;
        }
        return updatedScan;
    }

    /**
     * スキャン失敗の記録
     *
     * @param scanRecord 更新対象のスキャン管理レコード
     * @param errorMessage 利用者へ表示できるエラー文言
     * @return 失敗状態を反映したスキャン管理レコード
     */
    public DataQualityScan__c markFailed(DataQualityScan__c scanRecord, String errorMessage) {
        // 更新対象がない場合も非 null のスキャン管理レコードを返却
        if (scanRecord == null) {
            return new DataQualityScan__c();
        }
        // 再実行可能な失敗状態へ遷移
        // 入力の状態を変更せず失敗後の保存対象を生成
        DataQualityScan__c failedScan = scanRecord.clone(true, false, false, false);
        failedScan.Status__c = STATUS_FAILED;
        // 失敗を確定した時刻を記録
        failedScan.CompletedAt__c = System.now();
        // 複数行の拒否理由が保存先の文字数を超えても失敗状態を記録
        failedScan.ErrorMessage__c = String.isBlank(errorMessage)
            ? SAFE_FAILURE_MESSAGE
            : errorMessage.left(DataQualityScan__c.ErrorMessage__c.getDescribe().getLength());
        // 後続の再実行を許可するため重複防止キーを解放
        failedScan.ActiveKey__c = null;
        // 失敗状態を反映したスキャン管理レコードを返却
        return failedScan;
    }

    /**
     * スキャン結果の表示データ
     *
     * @param scanRecord 表示対象のスキャン管理レコード
     * @return 進捗率を含む表示値、対象がない場合はnull
     */
    public AccountDataQualityScanWrapper createViewModel(DataQualityScan__c scanRecord) {
        // 保存済みスキャンがない場合は画面へ履歴なしを返却
        if (scanRecord?.Id == null) {
            return null;
        }
        Decimal progressPercent = calculateProgress(scanRecord);
        return new AccountDataQualityScanWrapper(scanRecord, progressPercent);
    }

    /**
     * スキャンの完了判定
     *
     * @param scanRecord 判定対象のスキャン管理レコード
     * @return 完了状態の場合はtrue
     */
    public Boolean isCompleted(DataQualityScan__c scanRecord) {
        return scanRecord != null && scanRecord.Status__c == STATUS_COMPLETED;
    }

    /**
     * 未入力項目の集計
     * @param accounts 対象の取引先一覧
     * @return 未入力項目の集計
     */
    private static ChunkCounts countMissingValues(List<Account> accounts) {
        ChunkCounts result = new ChunkCounts();
        for (Account accountRecord : accounts) {
            if (String.isBlank(accountRecord.Phone)) {
                result.missingPhoneCount++;
            }
            if (String.isBlank(accountRecord.Industry)) {
                result.missingIndustryCount++;
            }
            if (isBillingAddressIncomplete(accountRecord)) {
                result.missingAddressCount++;
            }
            if (String.isBlank(accountRecord.Website)) {
                result.missingWebsiteCount++;
            }
            if (String.isBlank(accountRecord.AccountNumber)) {
                result.missingAccountNumberCount++;
            }
        }
        return result;
    }

    /**
     * 請求先住所の不足判定
     * @param accountRecord 判定対象の取引先
     * @return 請求先住所の不足判定
     */
    private static Boolean isBillingAddressIncomplete(Account accountRecord) {
        return (
            String.isBlank(accountRecord.BillingStreet) ||
            String.isBlank(accountRecord.BillingCity) ||
            String.isBlank(accountRecord.BillingState) ||
            String.isBlank(accountRecord.BillingPostalCode) ||
            String.isBlank(accountRecord.BillingCountry)
        );
    }

    /**
     * 処理を継続できるスキャンの検証
     * @param scanRecord 進行状況を判定するスキャン
     */
    private static void validateProcessableScan(DataQualityScan__c scanRecord) {
        if (scanRecord == null) {
            throw new ScanException('スキャン管理レコードがありません。');
        }
        Boolean isProcessable = scanRecord.Status__c == STATUS_PENDING || scanRecord.Status__c == STATUS_RUNNING;
        if (!isProcessable) {
            throw new ScanException('終了済みのスキャンは更新できません。');
        }
    }

    /**
     * スキャンの進捗率の算出
     * @param scanRecord 進行状況を判定するスキャン
     * @return スキャンの進捗率
     */
    private static Decimal calculateProgress(DataQualityScan__c scanRecord) {
        Decimal totalCount = scanRecord.TotalCount__c ?? 0;
        Decimal processedCount = scanRecord.ProcessedCount__c ?? 0;
        if (totalCount <= 0) {
            return scanRecord.Status__c == STATUS_COMPLETED ? 100 : 0;
        }
        Decimal progressPercent = (processedCount * 100) / totalCount;
        return Math.min(progressPercent, 100).setScale(0);
    }

    /**
     * 件数の整数への変換
     * @param value 判定または変換する値
     * @return 件数の整数への変換
     */
    private static Integer toInteger(Decimal value) {
        return value == null ? 0 : value.intValue();
    }

    /**
     * 取引先データ品質スキャン画面
     */
    private class ChunkCounts {
        public Integer missingPhoneCount = 0;
        public Integer missingIndustryCount = 0;
        public Integer missingAddressCount = 0;
        public Integer missingWebsiteCount = 0;
        public Integer missingAccountNumberCount = 0;
    }

    /**
     * 取引先データ品質スキャン画面
     */
    public class ScanException extends Exception {}

    /**
     * スキャンの失敗理由を標準ジョブに記録する例外の作成
     * @param operation 失敗した処理名
     * @param e 保存または削除時の例外
     * @return 元の例外と行ごとの理由を保持した例外
     */
    public static AsyncException createJobFailure(String operation, DmlException e) {
        // 画面とジョブに共通の行別の失敗理由を取得
        String detail = AccountDataQualityScanWrapper.describeScanSave(e);
        // ジョブの失敗箇所と元の例外を後続の失敗処理へ引き継ぐ
        return new AsyncException(operation + '：' + detail, e);
    }
}