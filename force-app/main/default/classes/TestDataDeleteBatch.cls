/**
 * テストデータ削除バッチ
 */
public with sharing class TestDataDeleteBatch implements Database.Batchable<SObject>, Database.Stateful {
    private TestDataDeleteService definitionService = new TestDataDeleteService();
    private TestDataDeleteBatchService service = new TestDataDeleteBatchService();
    private TestDataDeleteBatchSelector selector = new TestDataDeleteBatchSelector();
    private TestDataDeleteBatchWrapper wrapper;

    /**
     * 削除バッチの初期状態
     * @param current 固定の削除計画と現在位置
     */
    public TestDataDeleteBatch(TestDataDeleteBatchWrapper current) {
        // 外部からの変更が保持状態へ影響しないよう複製
        this.wrapper = new TestDataDeleteBatchWrapper(current);
    }

    /**
     * 権限・重複確認と削除対象の取得
     * @param context 現在の標準ジョブ
     * @return 検証済みオブジェクトのカーソル
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        // 受付後の権限変更も検知
        this.wrapper = checkCurrentAccess();
        if (String.isNotEmpty(this.wrapper.errorMessage)) {
            throw new DeleteRunException(this.wrapper.errorMessage);
        }
        // 二つの受付が競合した場合は削除を行わず失敗させる
        Id jobId = context.getJobId();
        List<AsyncApexJob> jobs = this.selector.getOtherActiveJobs(jobId);
        if (!jobs.isEmpty()) {
            throw new DeleteRunException('別の削除ジョブがあるため開始を停止しました。');
        }
        // 組織に存在しないoptional objectでは空のカーソルを使用
        String objectName = this.wrapper.objectNames[this.wrapper.position];
        if (!this.wrapper.targetObjectExists) {
            // 対象が導入されていない段階でも後続処理へ進めるよう空の検索結果を用意
            Database.QueryLocator emptyRecords = this.selector.getEmptyRecords();
            // 削除処理を呼び出さずにこの段階を終了
            return emptyRecords;
        }
        // 連動削除と価格の依存順序に対応する抽出条件を使用
        String recordFilter = this.service.getStageRecordFilter(this.wrapper);
        // 現在のオブジェクトに段階別の抽出条件を適用
        Database.QueryLocator records = this.selector.getRecords(objectName, recordFilter);
        // 依存先を先に処理できる対象範囲をバッチに渡す
        return records;
    }

    /**
     * スコープ単位の権限確認と部分削除
     * @param context 現在の標準ジョブ
     * @param scope 削除対象
     */
    public void execute(Database.BatchableContext context, List<SObject> scope) {
        // 権限喪失後は新しいスコープの削除を行わない
        this.wrapper = checkCurrentAccess();
        if (String.isNotEmpty(this.wrapper.errorMessage)) {
            return;
        }
        // 直接呼び出しの対象も開始時の削除計画と照合
        validateScope(scope);
        // DMLはバッチ入口に置き実行ユーザーの権限を適用
        try {
            List<Database.DeleteResult> results = Database.delete(scope, false, AccessLevel.USER_MODE);
            this.wrapper = this.service.aggregateResults(this.wrapper, results);
        } catch (DmlException e) {
            String reasons = TestDataDeleteBatchService.describeFailure(e);
            throw new AsyncException('テストデータの削除：' + reasons, e);
        }
    }

    /**
     * 削除対象の型と現在の段階の照合
     * @param scope 削除要求を受けたレコード
     */
    private void validateScope(List<SObject> scope) {
        String objectName = this.wrapper.objectNames[this.wrapper.position];
        Schema.SObjectType expected = Schema.getGlobalDescribe().get(objectName);
        Set<Id> ids = new Set<Id>();
        // 一件でも計画外なら処理単位全体を拒否
        for (SObject record : scope) {
            Id recordId = record?.Id;
            if (recordId == null || record.getSObjectType() != expected || recordId.getSObjectType() != expected) {
                throw new DeleteRunException('削除対象が現在の計画と一致しません。');
            }
            ids.add(recordId);
        }
        // 型の確認を終えた対象だけを段階別に照合
        validateStage(objectName, ids);
    }

    /**
     * 取引先責任者の連動削除と価格の削除順序の保護
     * @param objectName 固定計画の対象名
     * @param ids 型を照合済みの対象ID
     */
    private void validateStage(String objectName, Set<Id> ids) {
        if (!ids.isEmpty() && (objectName == 'Contact' || objectName == 'PricebookEntry')) {
            String filter = this.service.getStageRecordFilter(this.wrapper);
            Integer matched = this.selector.countStageRecords(objectName, filter, ids);
            if (matched != ids.size()) {
                throw new DeleteRunException('削除対象が現在の段階と一致しません。');
            }
        }
    }

    /**
     * 全件成功時の次オブジェクトへの移行
     * @param context 現在の標準ジョブ
     */
    public void finish(Database.BatchableContext context) {
        // 権限喪失時は対象レコードを再照会せず停止結果を通知
        this.wrapper = checkCurrentAccess();
        if (String.isNotEmpty(this.wrapper.errorMessage)) {
            sendResult('途中停止', this.wrapper.errorMessage);
            return;
        }
        // 標準ジョブと残存件数の両方で親への継続を判定
        Id jobId = context.getJobId();
        List<AsyncApexJob> jobs = this.selector.getJob(jobId);
        String objectName = this.wrapper.objectNames[this.wrapper.position];
        String recordFilter = this.service.getStageRecordFilter(this.wrapper);
        Integer remaining = 0;
        if (this.wrapper.targetObjectExists) {
            remaining = this.selector.getRemaining(objectName, recordFilter);
        }
        String stopReason = this.service.getStopReason(this.wrapper, jobs, remaining);
        if (String.isNotEmpty(stopReason)) {
            // 送信後に例外を投げず、メールの受付を確定させて連鎖を終了
            sendResult('途中停止', objectName + ': ' + stopReason + ' 現在段階の残件数: ' + remaining + '件。');
            return;
        }
        // 最後の対象だけが全体の正常終了を通知
        this.wrapper = this.service.createNext(this.wrapper);
        if (this.wrapper.position >= this.wrapper.objectNames.size()) {
            sendResult('完了', '最後の対象まで処理を終了しました。');
            return;
        }
        // 途中段階ではメールを送らず次の段階だけを起動
        Database.executeBatch(new TestDataDeleteBatch(this.wrapper), 200);
    }

    /**
     * 結果通知メールの送信と受付確認
     * @param outcome 完了または途中停止
     * @param detail 終了結果の説明
     */
    private void sendResult(String outcome, String detail) {
        // Serviceが組み立てた全体結果を一度だけ送信
        Messaging.SingleEmailMessage mail = this.service.buildResultMail(this.wrapper, outcome, detail);
        List<Messaging.SendEmailResult> results = Messaging.sendEmail(
            new List<Messaging.SingleEmailMessage>{ mail },
            false
        );
        if (!results[0].isSuccess()) {
            throw new EmailException('削除結果メールを送信できませんでした。');
        }
    }

    /**
     * トランザクションごとの実効権限確認
     * @return 実行条件を確認した集計値
     */
    private TestDataDeleteBatchWrapper checkCurrentAccess() {
        // 同期受付時の判定を非同期トランザクションへ持ち越さない
        List<UserPermissionAccess> permissions = this.selector.getPermissions();
        // 各トランザクションで実行先を再確認
        TestDataDeleteService.Environment environment = this.definitionService.getEnvironment();
        // 判定の戻り値を入口でバッチ状態へ反映
        TestDataDeleteBatchWrapper result = this.service.checkExecution(this.wrapper, permissions, environment);
        return result;
    }

    /**
     * テストデータ削除バッチ
     */
    public class DeleteRunException extends Exception {
    }
}
