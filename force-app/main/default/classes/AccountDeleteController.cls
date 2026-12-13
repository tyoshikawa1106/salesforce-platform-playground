/**
 * 取引先一括削除画面
 */
public with sharing class AccountDeleteController {

    private static AccountDeleteService service = new AccountDeleteService();
    private static AccountDeleteSelector selector = new AccountDeleteSelector();

    /**
     * 現在の権限と削除ジョブの取得
     * @param jobId 追跡対象のジョブID、未指定時は自身の最新ジョブ
     * @return 画面表示用の実行可否とジョブ
     */
    @AuraEnabled
    public static AccountDeleteWrapper getView(Id jobId) {
        // 参照権限のないユーザーへジョブを検索しない
        try {
            // 検索前に実行条件の判定結果を取得
            List<AsyncApexJob> jobs = new List<AsyncApexJob>();
            AccountDeleteWrapper wrapper = service.createView(jobs);
            // 開始できない場合は理由を返す
            if (String.isNotEmpty(wrapper.blockMessage)) {
                return wrapper;
            }
            // 実行者のジョブ情報を取得
            jobs = selector.getJobs(jobId);
            // 取得した情報から画面の応答を生成
            wrapper = service.createView(jobs);
            return wrapper;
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
            List<AsyncApexJob> jobs = new List<AsyncApexJob>();
            AccountDeleteWrapper wrapper = service.createView(jobs);
            // 開始できない場合は理由を返す
            if (String.isNotEmpty(wrapper.blockMessage)) {
                return wrapper;
            }
            // 同時受付を直列化し、先行要求の確定後に重複を確認
            AccountDeleteSelector.AcceptanceLock acceptance = new AccountDeleteSelector.AcceptanceLock();
            if (!acceptance.acquire()) {
                wrapper.blockMessage = '受付対象の取引先が見つかりません。実行状況を確認してください。';
                return wrapper;
            }
            jobs = selector.getActiveJobs();
            // 重複起動の可否を判定
            wrapper = service.createStartView(jobs);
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