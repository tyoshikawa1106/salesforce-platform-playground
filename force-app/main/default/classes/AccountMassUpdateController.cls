/**
 * 法人取引先の検索と一括更新
 */
public with sharing class AccountMassUpdateController {

    private static AccountMassUpdateService service = new AccountMassUpdateService();
    private static AccountMassUpdateSelector selector = new AccountMassUpdateSelector();

    /**
     * 法人取引先の検索
     * @param request 名前・作成日・ページ境界を持つ検索条件
     * @return 最大200件の検索結果
     */
    @AuraEnabled
    public static AccountMassUpdateWrapper searchAccounts(AccountMassUpdateWrapper request) {
        // 検索例外から内部情報が画面へ漏れないよう変換
        try {
            // データ取得前に条件と権限を検証
            AccountMassUpdateWrapper wrapper = service.prepareSearch(request);
            // 拒否時はクエリを実行しない
            if (String.isNotEmpty(wrapper.errorMessage)) {
                // 検索できない理由を返す
                return wrapper;
            }
            // 現在ページに必要な件数のみ問い合わせ
            List<Account> records = selector.searchAccounts(wrapper);
            // 表示件数と後続ページの有無を組み立て
            wrapper = service.createPage(records, wrapper.editableFields);
            // 取引先の検索結果を返す
            return wrapper;
        } catch (Exception e) {
            // 詳細を伏せた検索エラーを返す
            throw new AuraHandledException('検索できませんでした。日付と参照権限を確認してください。');
        }
    }

    /**
     * 変更項目の部分成功保存
     * @param changes 取引先 ID と画面で変更した項目を含む更新行
     * @param versions 取引先 ID ごとの、画面で読み込んだ時点の LastModifiedDate
     * @return 保存済みIDと行単位エラー、保存後は再検索が必要
     */
    @AuraEnabled
    public static AccountMassUpdateWrapper saveAccounts(List<Account> changes, Map<Id, Datetime> versions) {
        // 想定外のエラー後も部分的な更新を残さない
        Savepoint savepoint;
        // 読取から更新まで同じトランザクションで実行
        try {
            savepoint = Database.setSavepoint();
            // 件数と更新可能な項目を検証
            AccountMassUpdateWrapper wrapper = service.prepareSave(changes, versions);
            // 不正な要求は検索前に終了
            if (String.isNotEmpty(wrapper.errorMessage)) {
                // 保存できない理由を返す
                return wrapper;
            }
            // ロックした現在値を取得
            List<Account> currentRecords = selector.lockAccounts(wrapper.recordIds, wrapper);
            // 同時編集を除外して差分だけを生成
            wrapper = service.buildUpdates(changes, versions, currentRecords);
            // 項目権限と所有者移転権限をプラットフォームで強制
            List<Database.SaveResult> results = Database.update(wrapper.records, false, AccessLevel.USER_MODE);
            // 行ごとの保存結果を一括で返却
            wrapper = service.createSaveResult(wrapper, results);
            // 保存した取引先 ID と行ごとのエラーを返す
            return wrapper;
        } catch (Exception e) {
            throw rollbackSave(savepoint, e);
        }
    }

    /**
     * 一括更新失敗時のロールバックとエラー通知
     * @param savepoint 保存前の状態
     * @param cause 保存結果の確定を妨げた例外
     * @return 表示用メッセージを持つ例外
     */
    @TestVisible
    private static AuraHandledException rollbackSave(Savepoint savepoint, Exception cause) {
        if (savepoint != null) {
            Database.rollback(savepoint);
        }
        String message = '保存できませんでした。時間をおいて再実行してください。';
        if (cause instanceof DmlException) {
            UserCreateAssistantSaveErrors.RecordErrors issues = new UserCreateAssistantSaveErrors.RecordErrors(
                Account.SObjectType, '保存できませんでした。入力内容と更新権限を確認してください。'
            );
            message = issues.describe((DmlException) cause);
        }
        AuraHandledException handled = new AuraHandledException(message);
        handled.setMessage(message);
        return handled;
    }
}