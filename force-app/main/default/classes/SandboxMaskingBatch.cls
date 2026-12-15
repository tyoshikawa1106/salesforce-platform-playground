/**
 * Sandboxマスキングバッチ
 */
public with sharing class SandboxMaskingBatch implements Database.Batchable<SObject>, Database.Stateful {
    private SandboxMaskingService definition;
    private SandboxMaskingBatchService service = new SandboxMaskingBatchService();
    private SandboxMaskingBatchSelector selector = new SandboxMaskingBatchSelector();
    private SandboxMaskingBatchWrapper wrapper = new SandboxMaskingBatchWrapper();
    private String objectName;
    private Map<String, List<String>> manualFields = new Map<String, List<String>>();
    private Map<String, SandboxMaskingBatchWrapper> results = new Map<String, SandboxMaskingBatchWrapper>();

    /**
     * 初回ジョブの重複受付防止。後続ジョブはfinishから直接登録
     * @param selection 検証済みの手動指定項目
     * @param size 取引先の処理単位
     * @return 初回ジョブID
     */
    public static Id enqueue(Map<String, List<String>> selection, Integer size) {
        SandboxMaskingBatch batch = new SandboxMaskingBatch(selection);
        batch.definition.requireAccess();
        SandboxMaskingSelector.MaskingJobs jobs = new SandboxMaskingSelector.MaskingJobs();
        try {
            if (jobs.hasActiveJob()) {
                throw new SandboxMaskingService.MaskingException('Sandboxマスキングがすでに実行中です。');
            }
        } catch (QueryException e) {
            throw new SandboxMaskingService.MaskingException('受付状況を確認できません。Apexジョブを確認してください。');
        }
        return Database.executeBatch(batch, size);
    }

    /**
     * 取引先からのマスキング開始
     */
    private SandboxMaskingBatch() {
        this('Account', new Map<String, SandboxMaskingBatchWrapper>(), new SandboxMaskingService());
    }

    /**
     * 今回の手動設定を持つ取引先バッチの作成
     * @param selection オブジェクト別の検証済み項目
     */
    @TestVisible
    private SandboxMaskingBatch(Map<String, List<String>> selection) {
        this();
        this.manualFields = selection.clone();
    }

    /**
     * 次のオブジェクトへの結果引き継ぎ
     * テストでは組織区分を指定し、通常の権限確認と更新を検証する。
     * @param objectName 次の対象
     * @param results 既に終了した対象別集計
     * @param definition 各段階で実行条件と対象項目を判定するサービス
     */
    @TestVisible
    private SandboxMaskingBatch(String objectName, Map<String, SandboxMaskingBatchWrapper> results, SandboxMaskingService definition) {
        this.definition = definition;
        this.objectName = objectName;
        this.results = results.clone();
    }

    /**
     * 開始時の実行環境と権限確認
     * @param context 実行中のバッチコンテキスト
     * @return 対象レコードのカーソル
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        this.definition.requireAccess();
        Schema.DescribeSObjectResult info = this.definition.getObject(this.objectName);
        Set<String> columns = this.definition.rulesFor(info, this.manualFields.get(this.objectName)).keySet().clone();
        columns.addAll(contextColumns(info.getSObjectType(), info.fields.getMap()));
        String filter = this.definition.recordFilter(this.objectName);
        return this.selector.records(this.objectName, filter, String.join(new List<String>(columns), ','));
    }

    /**
     * マスキング対象に加えて照会する識別項目。テストでは個人取引先の項目構成を指定する。
     * @param objectType 対象の型
     * @param fields 対象の項目定義
     * @return 更新ルールの判定に必要な項目名
     */
    @TestVisible
    private static Set<String> contextColumns(Schema.SObjectType objectType, Map<String, Schema.SObjectField> fields) {
        Set<String> columns = new Set<String>{'Id'};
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
        this.definition.requireAccess();
        Schema.DescribeSObjectResult info = this.definition.getObject(this.objectName);
        Map<String, String> rules = this.definition.rulesFor(info, this.manualFields.get(this.objectName));
        List<SObject> updates = this.service.buildUpdates(scope, rules, info.getSObjectType());
        if (updates.isEmpty()) {
            return;
        }
        try {
            List<Database.SaveResult> saved = Database.update(updates, false, AccessLevel.SYSTEM_MODE);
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
        AsyncApexJob job = this.selector.getJob(context.getJobId());
        this.wrapper.scopeErrors = job.NumberOfErrors;
        this.results.put(this.objectName, this.wrapper);
        List<String> order = SandboxMaskingService.runOrder(this.manualFields.keySet());
        Integer next = order.indexOf(this.objectName) + 1;
        String warning = '';
        if (next < order.size()) {
            try {
                SandboxMaskingBatch nextBatch = new SandboxMaskingBatch(order[next], this.results, this.definition);
                // 同じ一括実行ではオブジェクトをまたいで電話・FAXの連番を共有
                nextBatch.service = this.service;
                nextBatch.manualFields = this.manualFields;
                Integer scopeSize = this.definition.scopeSize(order[next], this.manualFields.get(order[next]));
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
            throw new SandboxMaskingService.MaskingException('マスキング結果のChatter投稿に失敗しました。Apexジョブを確認してください。');
        }
    }
}