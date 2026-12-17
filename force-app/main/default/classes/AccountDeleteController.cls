/**
 * 取引先一括削除画面
 */
public with sharing class AccountDeleteController {

    private static AccountDeleteService service = new AccountDeleteService();
    private static AccountDeleteSelector selector = new AccountDeleteSelector();
    private static AccountDeleteSelector.AcceptanceLock acceptance = new AccountDeleteSelector.AcceptanceLock();

    /**
     * 現在の権限と削除ジョブの取得
     * @param jobId 追跡対象のジョブID、未指定時は自身の最新ジョブ
     * @return 画面表示用の実行可否とジョブ
     */
    @AuraEnabled
    public static AccountDeleteWrapper getView(Id jobId) {
        // 参照権限のないユーザーへジョブを検索しない
        try {
            // 権限不足の場合はジョブ情報を参照しない
            String blockMessage = service.getBlockMessage(selector.getPermissions());
            List<AsyncApexJob> jobs = String.isBlank(blockMessage) ? selector.getJobs(jobId) : new List<AsyncApexJob>();
            return service.createView(blockMessage, jobs);
        } catch (Exception e) {
            // 内部の検索エラーを利用者へ公開しない
            throw new AuraHandledException('実行状態を取得できませんでした。ジョブの参照権限を確認してください。');
        }
    }

    /**
     * 取引先削除の受付
     * @return ジョブIDまたは安全な拒否理由
     */
    @AuraEnabled
    public static AccountDeleteWrapper startRun() {
        // 組織判定の予期しない失敗も画面用の安全な例外へ変換
        try {
            // 検索前に実行条件の判定結果を取得
            AccountDeleteWrapper wrapper = new AccountDeleteWrapper();
            wrapper.blockMessage = service.getBlockMessage(selector.getPermissions());
            // 受付可能な要求だけを直列化し、待機後の権限と先行ジョブを再確認
            if (String.isBlank(wrapper.blockMessage)) {
                if (acceptance.acquire()) {
                    wrapper = service.createStartView(selector.getPermissions(), selector.getActiveJobs());
                } else {
                    wrapper.blockMessage = '受付対象の取引先が見つかりません。実行状況を確認してください。';
                }
            }
            // 開始できない場合は理由を返す
            if (String.isNotEmpty(wrapper.blockMessage)) {
                return wrapper;
            }
            // 画面の入口からバッチを直接登録
            Id jobId = Database.executeBatch(new AccountDeleteBatch(), 2000);
            // 受付結果を生成
            wrapper = service.createAcceptedView(jobId);
            return wrapper;
        } catch (Exception e) {
            // 内部情報を画面へ公開しない
            throw new AuraHandledException('バッチを開始できませんでした。実行環境と権限を確認してください。');
        }
    }
}