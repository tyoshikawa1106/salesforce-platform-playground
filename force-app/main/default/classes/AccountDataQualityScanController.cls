/**
 * 取引先データ品質スキャン
 */
public with sharing class AccountDataQualityScanController {

    private static final String ACTIVE_SCAN_MESSAGE =
        '実行中のスキャンがあります。完了後にもう一度お試しください。';

    // 参照権限不足では結果や履歴なし表示に進めず権限確認を案内
    private static final String READ_ACCESS_MESSAGE =
        '取引先またはスキャン結果の参照権限がありません。管理者に権限を確認してください。';

    private static AccountDataQualityScanService service = new AccountDataQualityScanService();
    private static AccountDataQualityScanSelector selector = new AccountDataQualityScanSelector();

    /**
     * 最新のスキャン結果
     *
     * 読み取り専用であり、開始操作後はLWCから再取得が必要
     *
     * @return 最新スキャンの進捗と結果。履歴がなければ null、参照権限がなければ権限エラー
     */
    @AuraEnabled(cacheable=true)
    public static AccountDataQualityScanWrapper getLatestScan() {
        // 結果の取得前に両オブジェクトの参照権限を確認
        Boolean canReadScan = service.canReadScan();
        // 公開入口と引数による検証で同じ権限判定を使用
        return getLatestScanForAccess(canReadScan);
    }

    /**
     * 参照権限に応じたスキャン結果の取得
     * @param canReadScan 取引先とスキャン管理レコードの両方を参照できるか
     * @return 最新スキャンの進捗と結果。履歴がなければ null、参照権限がなければ権限エラー
     */
    @TestVisible
    private static AccountDataQualityScanWrapper getLatestScanForAccess(Boolean canReadScan) {
        // 参照可否を確定してから後続処理へ進む
        if (!canReadScan) {
            return new AccountDataQualityScanWrapper(READ_ACCESS_MESSAGE);
        }
        try {
            // 直近スキャンの未加工検索結果を取得
            List<DataQualityScan__c> latestScans = selector.getLatestScans();
            // 照会結果から対象のスキャンを特定
            DataQualityScan__c latestScan = service.getFirstScan(latestScans);
            // 取得したスキャンを画面表示値へ変換
            AccountDataQualityScanWrapper wrapper = service.createViewModel(latestScan);
            // 最新スキャンの進捗と結果を返す
            return wrapper;
        } catch (Exception e) {
            throw createAuraHandledException('スキャン状態を取得できませんでした。権限設定を確認してください。');
        }
    }

    /**
     * スキャンの開始
     *
     * @return 受付直後の待機中スキャン。参照権限がなければ権限エラー
     */
    @AuraEnabled
    public static AccountDataQualityScanWrapper startScan() {
        // 画面表示後に権限が変わった場合も保存や非同期登録の前に拒否
        Boolean canReadScan = service.canReadScan();
        // 公開入口と引数による検証で同じ権限判定を使用
        return startScanForAccess(canReadScan);
    }

    /**
     * 参照権限に応じたスキャンの受付
     * @param canReadScan 取引先とスキャン管理レコードの両方を参照できるか
     * @return 受付直後の待機中スキャン。参照権限がなければ権限エラー
     */
    @TestVisible
    private static AccountDataQualityScanWrapper startScanForAccess(Boolean canReadScan) {
        // 参照可否を確定してから後続処理へ進む
        if (!canReadScan) {
            return new AccountDataQualityScanWrapper(READ_ACCESS_MESSAGE);
        }
        assertCanStartScan();
        try {
            // 利用者が参照できる取引先を固定する Cursor を作成
            Database.Cursor accountCursor = selector.createAccountCursor();
            // Cursor 件数を初期値にした待機中スキャンを作成
            DataQualityScan__c scanRecord = service.createPendingScan(accountCursor.getNumRecords(), UserInfo.getUserId());
            // 待機中スキャンを利用者権限で保存
            insertScanRecord(scanRecord);
            // Cursor 分割処理を非同期キューへ登録
            new AccountDataQualityScanQueueable(accountCursor, 0, scanRecord.Id).enqueueInitialJob();
            // 非同期登録直後の待機状態を画面へ返却
            AccountDataQualityScanWrapper wrapper = service.createViewModel(scanRecord);
            // 受付した同じスキャンを返却
            return wrapper;
        } catch (AuraHandledException e) {
            // 受付時の保存拒否を画面にそのまま返す
            throw e;
        } catch (AccountDataQualityScanService.ScanException e) {
            throw createAuraHandledException(e.getMessage());
        } catch (Exception e) {
            throw createAuraHandledException('スキャンを開始できませんでした。権限を確認してもう一度お試しください。');
        }
    }

    /**
     * スキャン開始要求の重複防止
     * @param scanRecord 新規に受け付けるスキャン
     */
    @TestVisible
    private static void insertScanRecord(DataQualityScan__c scanRecord) {
        UserCreateAssistantSaveErrors.RecordErrors issues = new UserCreateAssistantSaveErrors.RecordErrors(DataQualityScan__c.SObjectType, 'スキャンの受付情報を保存できませんでした。スキャン結果の作成権限と入力規則を確認してください。');
        // 実行中キーの重複は先行スキャンの完了後に再実行できる
        issues.guidance.put(StatusCode.DUPLICATE_VALUE, '受付情報が重複しています。実行中のスキャンを確認し、完了後にもう一度お試しください。');
        try {
            Database.SaveResult result = Database.insert(scanRecord, false, AccessLevel.USER_MODE);
            if (!result.isSuccess()) {
                throw createAuraHandledException(issues.describe(result.getErrors()));
            }
        } catch (DmlException e) {
            throw createAuraHandledException(issues.describe(e));
        }
    }

    /**
     * 品質チェックを開始できる条件の検証
     */
    private static void assertCanStartScan() {
        DataQualityScan__c activeScan;
        try {
            // 実行中スキャンの未加工検索結果を取得
            List<DataQualityScan__c> activeScans = selector.getActiveScans();
            // 照会結果から対象のスキャンを特定
            activeScan = service.getFirstScan(activeScans);
        } catch (Exception e) {
            throw createAuraHandledException('スキャンを開始できませんでした。権限を確認してもう一度お試しください。');
        }
        // 保存済みの実行中スキャンがある場合は利用者向けエラーへ変換
        Boolean canStart = service.canStartScan(activeScan);
        // 取得済みの実行中状態から開始を拒否
        if (!canStart) {
            throw createAuraHandledException(ACTIVE_SCAN_MESSAGE);
        }
    }

    /**
     * 画面に返す例外の生成
     * @param message 利用者に伝えるメッセージ
     * @return 画面に返す例外
     */
    private static AuraHandledException createAuraHandledException(String message) {
        AuraHandledException exceptionRecord = new AuraHandledException(message);
        exceptionRecord.setMessage(message);
        return exceptionRecord;
    }
}