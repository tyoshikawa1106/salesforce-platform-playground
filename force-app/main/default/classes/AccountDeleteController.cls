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
        // ジョブの内部情報を照会失敗時の案内に含めない
        try {
            // 現在の実行者に適用される権限を取得
            List<UserPermissionAccess> permissions = selector.getPermissions();
            // 組織と権限から画面に示す拒否理由を確定
            String blockMessage = service.getBlockMessage(permissions);
            // 照会を許可しない場合はジョブなしとして扱う
            List<AsyncApexJob> jobs = new List<AsyncApexJob>();
            // 利用条件を満たす実行者だけを照会対象とする
            if (String.isBlank(blockMessage)) {
                // 指定されたジョブまたは本人の最新状況を取得
                jobs = selector.getJobs(jobId);
            }
            // 拒否理由と取得できたジョブから画面の初期状態を構成
            AccountDeleteWrapper wrapper = service.createView(blockMessage, jobs);
            // 実行ボタンの可否と追跡対象を画面へ返す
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
            // 受付結果と拒否理由を返すための応答を初期化
            AccountDeleteWrapper wrapper = new AccountDeleteWrapper();
            // ロックを取る前に実行者の権限を照会
            List<UserPermissionAccess> permissions = selector.getPermissions();
            // 受付を拒否する理由を画面の応答に反映
            wrapper.blockMessage = service.getBlockMessage(permissions);
            // 実行条件を満たさない要求を判別
            if (String.isNotEmpty(wrapper.blockMessage)) {
                // 拒否した要求では取引先をロックしない
                return wrapper;
            }
            // 受付対象がロックの直前に消失した場合は別の行で続行しない
            Boolean acquired = acceptance.acquire();
            // ロック対象の消失により排他できなかったか確認
            if (!acquired) {
                // 再実行前に状況確認が必要であることを案内
                wrapper.blockMessage = '受付対象の取引先が見つかりません。実行状況を確認してください。';
                // 別のレコードを使った再受付を防止
                return wrapper;
            }
            // ロック待機中に変更された可能性のある実効権限を再取得
            permissions = selector.getPermissions();
            // 待機中に確定した先行ジョブも含めて照会
            List<AsyncApexJob> activeJobs = selector.getActiveJobs();
            // 最新の権限と実行状況から受付可否を再判定
            wrapper = service.createStartView(permissions, activeJobs);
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