/**
 * 取引先データ品質スキャン画面
 */
public with sharing class AccountDataQualityScanController {
    private static final String ACTIVE_SCAN_MESSAGE = '実行中のスキャンがあります。完了後にもう一度お試しください。';

    // 参照権限不足では結果や履歴なし表示に進めず権限確認を案内
    private static final String READ_ACCESS_MESSAGE =
        '取引先またはスキャン結果の参照権限が必要です。システム管理者にお問い合わせください。';

    private static AccountDataQualityScanService service = new AccountDataQualityScanService();
    private static AccountDataQualityScanSelector selector = new AccountDataQualityScanSelector();

    /**
     * 最新のスキャン結果
     *
     * 読み取り専用であり、開始操作後はLWCから再取得が必要
     *
     * @return 最新スキャンの進捗と結果。履歴がなければ null、必要な権限がなければ権限エラー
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
     * @return 最新スキャンの進捗と結果。履歴がなければ null、必要な権限がなければ権限エラー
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
     * @return 受付直後の待機中スキャン。必要な権限がなければ権限エラー
     */
    @AuraEnabled
    public static AccountDataQualityScanWrapper startScan() {
        // 画面表示後に権限が変わった場合も保存や非同期登録の前に拒否
        Boolean canReadScan = service.canReadScan();
        // 公開入口と引数による検証で同じ権限判定を使用
        return startScanForAccess(canReadScan, canReadScan && canWriteScan());
    }

    /**
     * 非同期処理が進捗と終了状態を保存できるかを受付前に確認
     * @return 管理レコードを作成し、集計結果と実行中キーを更新できる場合は true
     */
    private static Boolean canWriteScan() {
        Schema.DescribeSObjectResult scanType = DataQualityScan__c.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        );
        if (!scanType.isCreateable() || !scanType.isUpdateable()) {
            return false;
        }
        // 完了時と失敗時にのみ書き込む項目も含める
        List<Schema.SObjectField> progressFields = new List<Schema.SObjectField>{
            DataQualityScan__c.Status__c,
            DataQualityScan__c.ActiveKey__c,
            DataQualityScan__c.ProcessedCount__c,
            DataQualityScan__c.MissingPhoneCount__c,
            DataQualityScan__c.MissingIndustryCount__c,
            DataQualityScan__c.MissingAddressCount__c,
            DataQualityScan__c.MissingWebsiteCount__c,
            DataQualityScan__c.MissingAccountNumberCount__c,
            DataQualityScan__c.CompletedAt__c,
            DataQualityScan__c.ErrorMessage__c
        };
        for (Schema.SObjectField progressField : progressFields) {
            if (!progressField.getDescribe().isUpdateable()) {
                return false;
            }
        }
        return true;
    }

    /**
     * 参照・作成・編集権限に応じたスキャンの受付
     * @param canReadScan 取引先とスキャン管理レコードの両方を参照できるか
     * @param canWriteScan 管理レコードを作成して進捗を更新できるか
     * @return 受付直後の待機中スキャン。必要な権限がなければ権限エラー
     */
    @TestVisible
    private static AccountDataQualityScanWrapper startScanForAccess(Boolean canReadScan, Boolean canWriteScan) {
        // 参照可否を確定してから後続処理へ進む
        if (!canReadScan) {
            return new AccountDataQualityScanWrapper(READ_ACCESS_MESSAGE);
        }
        // 実行中キーを解除できない利用者の受付を防止
        if (!canWriteScan) {
            return new AccountDataQualityScanWrapper(
                'スキャン結果の作成・編集権限が必要です。システム管理者にお問い合わせください。'
            );
        }
        assertCanStartScan();
        try {
            // 利用者が参照できる取引先を固定する Cursor を作成
            Database.Cursor accountCursor = selector.createAccountCursor();
            // Cursor 件数を初期値にした待機中スキャンを作成
            DataQualityScan__c scanRecord = service.createPendingScan(
                accountCursor.getNumRecords(),
                UserInfo.getUserId()
            );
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
        try {
            Database.SaveResult result = Database.insert(scanRecord, false, AccessLevel.USER_MODE);
            if (!result.isSuccess()) {
                throw createAuraHandledException(AccountDataQualityScanWrapper.describeScanSave(result.getErrors()));
            }
        } catch (DmlException e) {
            throw createAuraHandledException(AccountDataQualityScanWrapper.describeScanSave(e));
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