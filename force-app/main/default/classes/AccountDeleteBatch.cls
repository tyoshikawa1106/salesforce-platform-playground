/**
 * 取引先一括削除バッチ
 */
public with sharing class AccountDeleteBatch implements Database.Batchable<SObject>, Database.Stateful {

    private AccountDeleteBatchService service = new AccountDeleteBatchService();
    private AccountDeleteBatchSelector selector = new AccountDeleteBatchSelector();
    private AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper();

    /**
     * 実行環境・権限の確認と削除対象の取得
     * @param context バッチ実行情報
     * @return バッチが順に削除する取引先の QueryLocator
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        // 自身以外の実行中ジョブを取得して開始条件を再確認
        List<AsyncApexJob> others = this.selector.getOtherActiveJobs(context.getJobId());
        // 受付後の権限変更を反映するため開始時点で再取得
        List<UserPermissionAccess> permissions = this.selector.getPermissions();
        // 先行ジョブと実効権限から開始可否を確定
        this.wrapper = this.service.checkStartConditions(this.wrapper, others, permissions);
        // 判定済みの理由に従って対象を選択
        return createStartQuery(this.wrapper.errorMessage);
    }

    /**
     * 開始判定に応じた削除対象の取得
     * @param blockMessage 実行可能なら空文字、それ以外は拒否理由
     * @return 削除対象の QueryLocator。開始できない場合は対象 0 件
     */
    @TestVisible
    private Database.QueryLocator createStartQuery(String blockMessage) {
        // 実行条件を満たさない場合は削除対象を空にする
        if (String.isNotEmpty(blockMessage)) {
            // 開始拒否時の空の対象を取得
            Database.QueryLocator noAccounts = this.selector.getNoAccounts();
            return noAccounts;
        }
        // 削除対象を取得
        Database.QueryLocator accounts = this.selector.getAccounts();
        return accounts;
    }

    /**
     * 利用者権限での分割削除
     * @param context バッチ実行情報
     * @param scope このバッチの実行単位に含まれる取引先
     */
    public void execute(Database.BatchableContext context, List<SObject> scope) {
        // DML結果と照合する削除対象を保持
        List<Account> accounts = (List<Account>) scope;
        // スコープを処理する時点の権限を確認
        List<UserPermissionAccess> permissions = this.selector.getPermissions();
        // 実行できない場合は今回の対象を失敗件数に反映
        this.wrapper = this.service.checkExecutionConditions(this.wrapper, accounts, permissions);
        // エラーがあれば今回の削除を終了
        if (String.isNotEmpty(this.wrapper.errorMessage)) {
            return;
        }
        // DMLはバッチのメイン処理で実行し、個別の削除権限を適用
        try {
            List<Database.DeleteResult> results = Database.delete(accounts, false, AccessLevel.USER_MODE);
            // 今回の削除結果を加算した戻り値を次のスコープへ引き継ぐ
            this.wrapper = this.service.aggregateDeleteResults(results, this.wrapper);
        } catch (DmlException e) {
            String reasons = AccountDeleteBatchService.describeFailure(e);
            throw new AsyncException('取引先の削除：' + reasons, e);
        }
    }

    /**
     * 実行ユーザーへの削除件数の通知
     * @param context バッチ実行情報
     */
    public void finish(Database.BatchableContext context) {
        // 現在のジョブ情報を集計値とともに通知へ渡す
        Id jobId = context.getJobId();
        List<AsyncApexJob> jobs = this.selector.getJobs(jobId);
        // 通知に必要な状態はバッチから引数で渡す
        Boolean sent = this.service.finishRun(jobs, this.wrapper);
        // 通知に失敗した場合はジョブをエラーにする
        if (!sent) {
            throw new EmailException('削除結果メールを送信できませんでした。');
        }
    }
}