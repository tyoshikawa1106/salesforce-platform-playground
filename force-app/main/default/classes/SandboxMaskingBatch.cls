/**
 * Sandboxマスキングバッチ
 */
public with sharing class SandboxMaskingBatch implements Database.Batchable<SObject>, Database.Stateful {
    private static SandboxMaskingSelector accessSelector = new SandboxMaskingSelector();
    private static SandboxMaskingObjectService objects = new SandboxMaskingObjectService(accessSelector);
    private static SandboxMaskingSelector.MaskingJobs maskingJobs = new SandboxMaskingSelector.MaskingJobs();
    private SandboxMaskingService definition;
    private SandboxMaskingBatchService service = new SandboxMaskingBatchService();
    private SandboxMaskingBatchSelector selector = new SandboxMaskingBatchSelector();
    private SandboxMaskingBatchWrapper wrapper = new SandboxMaskingBatchWrapper();

    private String objectName;
    private Integer nextSequence;
    private Map<String, List<String>> manualFields;
    private Map<String, SandboxMaskingBatchWrapper> results;

    /**
     * 初回ジョブの重複受付防止。後続ジョブはfinishから直接登録
     * @param selection 検証済みの手動指定項目
     * @param size 取引先の処理単位
     * @return 初回ジョブID
     */
    public static Id enqueue(Map<String, List<String>> selection, Integer size) {
        SandboxMaskingBatch batch = new SandboxMaskingBatch(selection);
        // 実行時点の実効権限と組織区分を確認
        List<UserPermissionAccess> permissions = accessSelector.selectPermissions();
        // 権限と実行環境を検証してから処理を開始
        batch.definition.requireAccess(permissions);
        try {
            // 後続処理を含む実行中のジョブを照会
            Boolean running = maskingJobs.hasActiveJob();
            // 二重実行を拒否
            if (running) {
                throw new SandboxMaskingService.MaskingException('Sandboxマスキングがすでに実行中です。');
            }
        } catch (QueryException e) {
            throw new SandboxMaskingService.MaskingException(
                '受付状況を確認できません。Apexジョブを確認してください。'
            );
        }
        return Database.executeBatch(batch, size);
    }

    /**
     * 今回の手動設定を持つ取引先バッチの作成
     * @param selection オブジェクト別の検証済み項目
     */
    @TestVisible
    private SandboxMaskingBatch(Map<String, List<String>> selection) {
        // 取引先を先頭に選択済みの対象を処理
        this('Account', selection);
    }

    /**
     * 新しい一括実行の初期化
     * @param objectName 最初の対象オブジェクトのAPI名
     * @param selection オブジェクト別の手動項目API名
     */
    @TestVisible
    private SandboxMaskingBatch(String objectName, Map<String, List<String>> selection) {
        // 対象の定義を解決するための参照先を設定
        this.definition = new SandboxMaskingService(objects);
        // 今回のバッチが処理する対象を記録
        this.objectName = objectName;
        this.manualFields = selection.clone();
        // 対象別に成功と失敗を集計する領域を初期化
        this.results = new Map<String, SandboxMaskingBatchWrapper>();
        // 電話とFAXで共用する連番の開始値を設定
        this.nextSequence = 5111222;
    }

    /**
     * 後続バッチの作成
     * @param objectName 次の対象オブジェクトのAPI名
     * @param previous 直前のバッチ。集計結果と次の連番を引き継ぐ
     */
    @TestVisible
    private SandboxMaskingBatch(String objectName, SandboxMaskingBatch previous) {
        // 前のジョブで確定した対象定義を継承
        this.definition = previous.definition;
        this.objectName = objectName;
        // 手動で選択した項目を次の対象へ引き継ぎ
        this.manualFields = previous.manualFields;
        // 完了済み対象の集計を次のジョブ用に複製
        this.results = previous.results.clone();
        // 前のジョブで未使用の先頭番号から再開
        this.nextSequence = previous.nextSequence;
    }

    /**
     * 開始時の実行環境と権限確認
     * @param context 実行中のバッチコンテキスト
     * @return 対象レコードのカーソル
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        // 実行時点の実効権限と組織区分を確認
        List<UserPermissionAccess> permissions = accessSelector.selectPermissions();
        // 権限と実行環境を検証してから処理を開始
        this.definition.requireAccess(permissions);
        Schema.DescribeSObjectResult info = objects.describeTarget(this.objectName);
        // 手動指定と自動判定を合わせた置換対象を抽出
        Map<String, String> rules = this.definition.getRulesFor(info, this.manualFields.get(this.objectName));
        // 置換方法の定義を保持したまま照会項目を拡張
        Set<String> columns = rules.keySet().clone();
        // レコード種別による置換判定に必要な列を追加
        columns.addAll(getContextColumns(info.getSObjectType(), info.fields.getMap()));
        // 対象オブジェクトに適用する抽出条件を確定
        String filter = this.definition.getRecordFilter(this.objectName);
        // マスキング対象のレコード範囲を固定
        Database.QueryLocator records = this.selector.selectRecords(
            this.objectName,
            filter,
            String.join(new List<String>(columns), ',')
        );
        // 実行スコープを組み立てるカーソルを返却
        return records;
    }

    /**
     * マスキング対象に加えて照会する識別項目
     * @param objectType 対象の型
     * @param fields 対象の項目定義
     * @return 更新ルールの判定に必要な項目名
     */
    @TestVisible
    private static Set<String> getContextColumns(
        Schema.SObjectType objectType,
        Map<String, Schema.SObjectField> fields
    ) {
        Set<String> columns = new Set<String>{ 'Id' };
        if (objectType == Account.SObjectType && fields.containsKey('IsPersonAccount')) {
            columns.add('IsPersonAccount');
        }
        return columns;
    }

    /**
     * 更新直前の実行環境と権限確認
     * @param context 実行中のバッチコンテキスト
     * @param scope 今回の処理対象レコード
     */
    public void execute(Database.BatchableContext context, List<SObject> scope) {
        // 実行時点の実効権限と組織区分を確認
        List<UserPermissionAccess> permissions = accessSelector.selectPermissions();
        // 権限と実行環境を検証してから処理を開始
        this.definition.requireAccess(permissions);
        Schema.DescribeSObjectResult info = objects.describeTarget(this.objectName);
        // 対象オブジェクトの各項目に適用する置換方式を確定
        Map<String, String> rules = this.definition.getRulesFor(info, this.manualFields.get(this.objectName));
        // 今回処理するレコードと開始番号をまとめる
        SandboxMaskingBatchWrapper.ScopeInput input = new SandboxMaskingBatchWrapper.ScopeInput(
            scope,
            this.nextSequence
        );
        // 置換対象だけで更新用レコードを構成
        SandboxMaskingBatchService.ScopeUpdates updates = this.service.buildUpdates(
            input,
            rules,
            info.getSObjectType()
        );
        // 置換前後の値が同じ場合も割り当て済みの番号は再使用しない
        this.nextSequence = updates.nextSequence;
        // 変更がないスコープでは更新を省略
        if (updates.records.isEmpty()) {
            return;
        }
        try {
            // 行ごとに更新結果を取得して部分失敗を識別
            List<Database.SaveResult> saved = Database.update(updates.records, false, AccessLevel.SYSTEM_MODE);
            this.wrapper = this.service.summarize(this.wrapper, saved);
        } catch (DmlException e) {
            String reasons = SandboxMaskingBatchService.describeFailure(e);
            throw new AsyncException('マスキング対象の更新：' + reasons, e);
        }
    }

    /**
     * マスキング結果の通知
     * @param context 実行中のバッチコンテキスト
     */
    public void finish(Database.BatchableContext context) {
        // 対象外の組織や権限喪失時は後続登録と結果投稿を行わない
        List<UserPermissionAccess> permissions = accessSelector.selectPermissions();
        this.definition.requireAccess(permissions);
        // 実行中のジョブだけを照会
        List<AsyncApexJob> jobs = this.selector.selectJobs(context.getJobId());
        // 実行者を確認できたジョブに限り後続処理へ進む
        AsyncApexJob job = this.service.requireJob(jobs);
        // スコープ単位の失敗を対象別の集計に反映
        this.wrapper.scopeErrors = job.NumberOfErrors;
        this.results.put(this.objectName, this.wrapper);
        // 処理済みの対象に続くオブジェクトを特定
        List<String> order = SandboxMaskingService.getRunOrder(this.manualFields.keySet());
        Integer next = order.indexOf(this.objectName) + 1;
        String warning = '';
        if (next < order.size()) {
            try {
                // 次の対象に集計結果と連番を引き継ぎ
                SandboxMaskingBatch nextBatch = new SandboxMaskingBatch(order[next], this);
                // 後続の対象項目の宣言長に応じて処理単位を調整
                Integer scopeSize = this.definition.calculateScopeSize(order[next], this.manualFields.get(order[next]));
                // 次のオブジェクトのマスキングを登録
                Database.executeBatch(nextBatch, scopeSize);
                return;
            } catch (Exception e) {
                warning = '\n後続バッチを登録できませんでした。未実行の対象は集計外です。';
            }
        }
        String summary = this.service.describeRun(this.results);
        notifyUser(job.CreatedById, summary + warning);
    }

    /**
     * 実行者へのマスキング結果通知
     * @param userId ジョブを登録したユーザー
     * @param summary オブジェクト別の結果
     */
    @TestVisible
    private static void notifyUser(Id userId, String summary) {
        try {
            // 実行者のフィードへ確定した件数とエラーコードだけを投稿
            insert as user new FeedItem(ParentId = userId, Body = 'Sandboxマスキング 実行結果\n' + summary);
        } catch (DmlException e) {
            throw new SandboxMaskingService.MaskingException(
                'マスキング結果のChatter投稿に失敗しました。Apexジョブを確認してください。'
            );
        }
    }
}