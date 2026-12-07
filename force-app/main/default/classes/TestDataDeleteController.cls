/**
 * テストデータ一括削除画面
 */
public with sharing class TestDataDeleteController {
    private static TestDataDeleteService service = new TestDataDeleteService();
    private static TestDataDeleteSelector selector = new TestDataDeleteSelector();

    /**
     * 削除条件と受付ジョブの取得
     * @param jobId 受付したジョブID、未受付ならnull
     * @return 対象一覧と実行状態
     */
    @AuraEnabled
    public static TestDataDeleteWrapper getView(Id jobId) {
        try {
            // 権限判定をデータ検索より先に実施
            List<UserPermissionAccess> permissions = selector.getPermissions();
            List<Organization> organizations = selector.getOrganizations();
            // 一般Sandboxを許可しない削除専用の環境判定
            TestDataDeleteService.Environment environment = service.getEnvironment(
                organizations
            );
            // 実際の環境と権限を同じ処理経路へ渡す
            return getViewForConditions(jobId, permissions, environment);
        } catch (Exception e) {
            // SOQLや内部識別子を表示しない
            throw new AuraHandledException('実行状態を取得できませんでした。権限を確認してください。');
        }
    }

    /**
     * 対象オブジェクトの残件数
     * @param objectName 対象オブジェクト
     * @return 残件数または取得できない理由
     */
    @AuraEnabled
    public static TestDataDeleteWrapper getRemaining(String objectName) {
        try {
            // 画面を経由しない照会にも権限と対象の制限を適用
            List<UserPermissionAccess> permissions = selector.getPermissions();
            List<Organization> organizations = selector.getOrganizations();
            // 一般Sandboxを許可しない削除専用の環境判定
            TestDataDeleteService.Environment environment = service.getEnvironment(
                organizations
            );
            // 実際の環境と権限を同じ処理経路へ渡す
            return getRemainingForConditions(objectName, permissions, environment);
        } catch (Exception e) {
            throw new AuraHandledException('残件数を取得できませんでした。対象の参照権限を確認してください。');
        }
    }

    /**
     * 確認後の削除バッチ登録
     * @param confirmation 全件削除の確認文字列
     * @return 受付したジョブIDまたは拒否理由
     */
    @AuraEnabled
    public static TestDataDeleteWrapper startRun(String confirmation) {
        try {
            // ボタンの表示状態に依存せず実効権限を確認
            List<UserPermissionAccess> permissions = selector.getPermissions();
            List<Organization> organizations = selector.getOrganizations();
            // 一般Sandboxを許可しない削除専用の環境判定
            TestDataDeleteService.Environment environment = service.getEnvironment(
                organizations
            );
            // 実際の環境と権限を同じ処理経路へ渡す
            return startRunForConditions(confirmation, permissions, environment);
        } catch (Exception e) {
            throw new AuraHandledException('削除を開始できませんでした。実行条件とApexジョブを確認してください。');
        }
    }

    /**
     * 環境・権限に応じた実行状態の取得
     * @param jobId 追跡する削除ジョブの ID、未受付時は null
     * @param permissions 実行ユーザーの実効権限
     * @param environment 削除専用の環境判定
     * @return 削除の実行状態・追跡中のジョブ、または参照できない理由
     */
    @TestVisible
    private static TestDataDeleteWrapper getViewForConditions(Id jobId, List<UserPermissionAccess> permissions, TestDataDeleteService.Environment environment) {
        // 判定が拒否の場合は対象データへアクセスしない
        TestDataDeleteWrapper wrapper = service.createView(permissions, environment);
        if (String.isNotEmpty(wrapper.errorMessage)) {
            return wrapper;
        }
        // 重複判定と追跡IDの照会を分離
        List<AsyncApexJob> activeJobs = selector.getActiveJobs();
        wrapper.executionState = activeJobs.isEmpty() ? 'IDLE' : 'RUNNING';
        wrapper.jobs = selector.getJobs(jobId);
        return wrapper;
    }

    /**
     * 環境・権限に応じた残件数の取得
     * @param objectName 残件数を照会するオブジェクトの API 名
     * @param permissions 実行ユーザーの実効権限
     * @param environment 削除専用の環境判定
     * @return 対象の残件数、または照会できない理由
     */
    @TestVisible
    private static TestDataDeleteWrapper getRemainingForConditions(String objectName, List<UserPermissionAccess> permissions, TestDataDeleteService.Environment environment) {
        // 判定が拒否の場合は対象データへアクセスしない
        TestDataDeleteWrapper wrapper = service.createView(permissions, environment);
        if (String.isNotEmpty(wrapper.errorMessage)) {
            return wrapper;
        }
        wrapper = service.checkObject(wrapper, objectName);
        if (String.isNotEmpty(wrapper.errorMessage)) {
            return wrapper;
        }
        // 件数クエリをループ内で実行しない
        wrapper.remaining = selector.getRemaining(objectName);
        return wrapper;
    }

    /**
     * 環境・権限に応じた削除開始
     * @param confirmation 画面で入力した全件削除の確認文字列
     * @param permissions 実行ユーザーの実効権限
     * @param environment 削除専用の環境判定
     * @return 受け付けたジョブの ID、または開始できない理由
     */
    @TestVisible
    private static TestDataDeleteWrapper startRunForConditions(String confirmation, List<UserPermissionAccess> permissions, TestDataDeleteService.Environment environment) {
        // 判定が拒否の場合は対象データへアクセスしない
        TestDataDeleteWrapper wrapper = service.createView(permissions, environment);
        if (String.isNotEmpty(wrapper.errorMessage)) {
            return wrapper;
        }
        // 二重起動の受付を抑止し非同期startでも再判定
        List<AsyncApexJob> activeJobs = selector.getActiveJobs();
        wrapper = service.checkStart(wrapper, activeJobs, confirmation);
        if (String.isNotEmpty(wrapper.errorMessage)) {
            return wrapper;
        }
        // 先頭の削除バッチを登録し、受付したジョブ ID を画面に返す
        TestDataDeleteBatchWrapper plan = new TestDataDeleteBatchWrapper();
        Id jobId = Database.executeBatch(new TestDataDeleteBatch(plan), 200);
        wrapper.jobId = String.valueOf(jobId);
        wrapper.executionState = 'RUNNING';
        return wrapper;
    }
}