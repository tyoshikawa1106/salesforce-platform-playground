/**
 * 取引先一括削除画面
 */
public with sharing class AccountDeleteService {

    /**
     * 削除を開始できない理由
     * @param permissions 実行者の実効権限
     * @return 実行可能なら空文字、それ以外は公開可能な理由
     */
    public String getBlockMessage(List<UserPermissionAccess> permissions) {
        // 公開入口では現在の環境と実効権限を取得
        Boolean developmentEnvironment = OrgEnvironment.isDevelopmentEnvironment();
        // 参照と削除の両方の権限を必須にする
        Schema.DescribeSObjectResult info = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);
        // 実効権限が取得できない場合も許可しない
        UserPermissionAccess access = permissions == null || permissions.isEmpty() ? null : permissions[0];
        // 許可された環境で全データ編集と取引先の参照・削除が可能か判定
        return getBlockMessageForConditions(developmentEnvironment, access?.PermissionsModifyAllData, info.isAccessible() && info.isDeletable());
    }

    /**
     * 環境・権限による開始判定
     * @param developmentEnvironment 開発環境か
     * @param canModifyAllData すべてのデータの編集権限
     * @param canReadAndDelete 取引先の参照と削除の両方が許可されているか
     * @return 許可時は空文字、それ以外は拒否理由
     */
    @TestVisible
    private String getBlockMessageForConditions(Boolean developmentEnvironment, Boolean canModifyAllData, Boolean canReadAndDelete) {
        // 本番と不明な環境で削除を開始しない
        if (developmentEnvironment != true) {
            return 'Scratch Org・Developer Edition・Sandboxでのみ実行できます。';
        }
        if (canModifyAllData != true) {
            return '「すべてのデータの編集」権限が必要です。システム管理者にお問い合わせください。';
        }
        if (canReadAndDelete != true) {
            return '取引先の参照・削除権限が必要です。システム管理者にお問い合わせください。';
        }
        // すべての条件を満たす要求だけ許可
        return '';
    }

    /**
     * 実行ユーザーの削除状況
     * @param blockMessage 検索前に確定した拒否理由
     * @param jobs 実行ユーザーの最新の削除ジョブ。履歴がなければ空リスト
     * @return 実行可能なら最新ジョブ（履歴がある場合）、実行できなければその理由
     */
    public AccountDeleteWrapper createView(String blockMessage, List<AsyncApexJob> jobs) {
        AccountDeleteWrapper wrapper = new AccountDeleteWrapper();
        wrapper.blockMessage = blockMessage;
        if (String.isBlank(wrapper.blockMessage) && !jobs.isEmpty()) {
            wrapper.latestJob = jobs[0];
        }
        return wrapper;
    }

    /**
     * 削除要求の受付可否
     * @param permissions ロック取得後の実効権限
     * @param activeJobs 実行中の同機能ジョブ
     * @return 開始を妨げる権限・実行環境・重複ジョブの理由を含む受付判定
     */
    public AccountDeleteWrapper createStartView(List<UserPermissionAccess> permissions, List<AsyncApexJob> activeJobs) {
        // 起動直前の実行条件を応答へ反映
        AccountDeleteWrapper wrapper = new AccountDeleteWrapper();
        wrapper.blockMessage = getBlockMessage(permissions);
        // 権限の拒否理由を優先し、受付済みジョブの重複も防ぐ
        if (String.isBlank(wrapper.blockMessage) && !activeJobs.isEmpty()) {
            wrapper.blockMessage = '実行中の取引先削除があります。完了するまでお待ちください。';
        }
        return wrapper;
    }

    /**
     * 登録済みジョブの受付結果
     * @param jobId 登録されたジョブID
     * @return 受け付けたバッチのジョブ ID と受付メッセージ
     */
    public AccountDeleteWrapper createAcceptedView(Id jobId) {
        // 登録済みのジョブを受付結果として返す
        AccountDeleteWrapper wrapper = new AccountDeleteWrapper();
        wrapper.jobId = String.valueOf(jobId);
        wrapper.message = 'バッチを受け付けました。処理結果をメールで通知します。';
        return wrapper;
    }
}