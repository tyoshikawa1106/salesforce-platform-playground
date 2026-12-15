/**
 * 取引先一括削除画面
 */
public with sharing class AccountDeleteService {

    /**
     * 削除を開始できない理由
     * @return 実行可能なら空文字、それ以外は公開可能な理由
     */
    public String getBlockMessage() {
        // 公開入口では現在の環境と実効権限を取得
        Boolean developmentEnvironment = OrgEnvironment.isDevelopmentEnvironment();
        // カスタム権限はユーザーの割当から判定
        Boolean canUseFeature = FeatureManagement.checkPermission('RunAccountDelete');
        // 参照と削除の両方の権限を必須にする
        Schema.DescribeSObjectResult info = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);
        // 共通判定へ実際の条件を渡す
        return getBlockMessageForConditions(developmentEnvironment, canUseFeature, info.isAccessible() && info.isDeletable());
    }

    /**
     * 環境・権限による開始判定
     * @param developmentEnvironment 開発環境か
     * @param canUseFeature 機能利用権限があるか
     * @param canReadAndDelete 取引先の参照と削除の両方が許可されているか
     * @return 許可時は空文字、それ以外は拒否理由
     */
    @TestVisible
    private String getBlockMessageForConditions(Boolean developmentEnvironment, Boolean canUseFeature, Boolean canReadAndDelete) {
        // 本番と不明な環境で削除を開始しない
        if (developmentEnvironment != true) {
            return 'Scratch Org・Developer Edition・Sandboxでのみ実行できます。';
        }
        // 機能利用権限の不足をCRUDより優先
        if (canUseFeature != true) {
            return '取引先一括削除の利用権限が必要です。システム管理者にお問い合わせください。';
        }
        // 参照か削除のいずれかがなければ拒否
        if (canReadAndDelete != true) {
            return '取引先の参照・削除権限が必要です。システム管理者にお問い合わせください。';
        }
        // すべての条件を満たす要求だけ許可
        return '';
    }

    /**
     * 実行ユーザーの削除状況
     * @param jobs 実行ユーザーの最新の削除ジョブ。履歴がなければ空リスト
     * @return 実行可能なら最新ジョブ（履歴がある場合）、実行できなければその理由
     */
    public AccountDeleteWrapper createView(List<AsyncApexJob> jobs) {
        AccountDeleteWrapper response = new AccountDeleteWrapper();
        response.blockMessage = getBlockMessage();
        if (String.isBlank(response.blockMessage) && !jobs.isEmpty()) {
            response.latestJob = jobs[0];
        }
        return response;
    }

    /**
     * 削除要求の受付可否
     * @param activeJobs 実行中の同機能ジョブ
     * @return 開始を妨げる権限・実行環境・重複ジョブの理由を含む受付判定
     */
    public AccountDeleteWrapper createStartView(List<AsyncApexJob> activeJobs) {
        // 起動直前の実行条件を応答へ反映
        AccountDeleteWrapper response = createView(new List<AsyncApexJob>());
        // 権限の拒否理由を優先し、受付済みジョブの重複も防ぐ
        if (String.isBlank(response.blockMessage) && !activeJobs.isEmpty()) {
            response.blockMessage = '実行中の取引先削除があります。完了するまでお待ちください。';
        }
        return response;
    }

    /**
     * 登録済みジョブの受付結果
     * @param jobId 登録されたジョブID
     * @return 受け付けたバッチのジョブ ID と受付メッセージ
     */
    public AccountDeleteWrapper createAcceptedView(Id jobId) {
        // 登録済みのジョブを受付結果として返す
        AccountDeleteWrapper response = new AccountDeleteWrapper();
        response.jobId = String.valueOf(jobId);
        response.message = 'バッチを受け付けました。処理結果をメールで通知します。';
        return response;
    }
}