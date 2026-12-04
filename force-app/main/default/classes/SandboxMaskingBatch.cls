/**
 * Sandbox・スクラッチ組織のマスキングバッチ
 */
public with sharing class SandboxMaskingBatch implements Database.Batchable<SObject>, Database.Stateful {
    private SandboxMaskingService definition = new SandboxMaskingService();
    private SandboxMaskingBatchService service = new SandboxMaskingBatchService();
    private SandboxMaskingBatchSelector selector = new SandboxMaskingBatchSelector();
    private SandboxMaskingBatchWrapper wrapper = new SandboxMaskingBatchWrapper();
    private String objectName;
    private Map<String, List<String>> manualFields = new Map<String, List<String>>();
    private Map<String, SandboxMaskingBatchWrapper> results = new Map<String, SandboxMaskingBatchWrapper>();

    /**
     * 取引先からのマスキング開始
     */
    public SandboxMaskingBatch() {
        this.objectName = 'Account';
    }

    /**
     * 今回の手動設定を持つ取引先バッチの作成
     * @param selection オブジェクト別の検証済み項目
     */
    public SandboxMaskingBatch(Map<String, List<String>> selection) {
        this();
        this.manualFields = selection.clone();
    }

    /**
     * 次のオブジェクトへの結果引き継ぎ
     * @param objectName 次の対象
     * @param results 既に終了した対象別集計
     */
    @TestVisible
    private SandboxMaskingBatch(String objectName, Map<String, SandboxMaskingBatchWrapper> results) {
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
        columns.add('Id');
        String stateField = SandboxMaskingService.phoneStateField(info.getSObjectType());
        Map<String, Schema.SObjectField> fields = info.fields.getMap();
        if (stateField != null && fields.containsKey(stateField)) {
            columns.add(stateField);
        }
        String filter = this.definition.recordFilter(this.objectName);
        if (this.objectName == 'Account' && this.definition.hasPersonAccounts()) {
            columns.add('IsPersonAccount');
            if (fields.containsKey(SandboxMaskingService.PERSON_STATE_FIELD)) {
                columns.add(SandboxMaskingService.PERSON_STATE_FIELD);
            }
        }
        return this.selector.records(this.objectName, filter, String.join(new List<String>(columns), ','));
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
            List<Database.SaveResult> saved = Database.update(updates, false, AccessLevel.USER_MODE);
            this.wrapper = this.service.summarize(this.wrapper, saved);
        } catch (DmlException e) {
            throw UserCreateAssistantSaveErrors.jobFailure('マスキング対象の更新', e);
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
        if (next < order.size()) {
            try {
                SandboxMaskingBatch nextBatch = new SandboxMaskingBatch(order[next], this.results);
                // 同じ一括実行ではオブジェクトをまたいで電話・FAXの連番を共有
                nextBatch.service = this.service;
                nextBatch.manualFields = this.manualFields;
                Integer scopeSize = this.definition.scopeSize(order[next], this.manualFields.get(order[next]));
                Database.executeBatch(nextBatch, scopeSize);
                return;
            } catch (Exception e) {
                String partial = this.service.describeRun(this.results);
                this.service.notifyUser(partial + '\n後続バッチを登録できませんでした。未実行の対象は集計外です。');
                return;
            }
        }
        String summary = this.service.describeRun(this.results);
        this.service.notifyUser(summary);
    }
}