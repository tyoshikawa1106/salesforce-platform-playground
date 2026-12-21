/**
 * 取引先一括削除バッチ
 */
public with sharing class AccountDeleteBatchService {
    /**
     * 削除を開始できない理由
     * @param permissions 実行者の実効権限
     * @return 実行可能なら空文字、それ以外は公開可能な理由
     */
    @TestVisible
    private String getBlockMessage(List<UserPermissionAccess> permissions) {
        // 公開入口では必ず実際の組織環境と実行ユーザーの権限を取得
        Boolean sandbox = OrgEnvironment.isSandbox();
        // 取引先オブジェクトの権限定義を取得
        Schema.DescribeSObjectResult accountDescribe = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);
        // 参照と削除の両方が許可されているか確認
        Boolean canReadAndDelete = accountDescribe.isAccessible() && accountDescribe.isDeletable();
        // 実効権限が取得できない場合も許可しない
        UserPermissionAccess access = permissions == null || permissions.isEmpty() ? null : permissions[0];
        // 組織区分と全データ編集権限、取引先の操作権限から中止理由を決定
        return getBlockMessageForConditions(sandbox, access?.PermissionsModifyAllData, canReadAndDelete);
    }

    /**
     * 環境・権限による開始拒否理由の判定
     * @param sandbox Sandbox区分ならtrue、falseまたはnullの場合は実行不可
     * @param canModifyAllData すべてのデータの編集権限
     * @param canReadAndDelete 取引先の参照・削除権限の両方があるか
     * @return 実行可能なら空文字、それ以外は公開可能な拒否理由
     */
    @TestVisible
    private String getBlockMessageForConditions(Boolean sandbox, Boolean canModifyAllData, Boolean canReadAndDelete) {
        // 本番と判定不能な組織で削除を拒否
        if (sandbox != true) {
            // 環境判定に失敗しても許可側へ倒さない
            return 'Scratch Org・Sandboxでのみ実行できます。';
        }
        if (canModifyAllData != true) {
            return '「すべてのデータの編集」権限が必要です。システム管理者にお問い合わせください。';
        }
        if (canReadAndDelete != true) {
            // 共有レコードの削除可否は後続のユーザーモードDMLで判定
            return '取引先の参照・削除権限が必要です。システム管理者にお問い合わせください。';
        }
        // 許可済みの要求だけを開始処理へ渡す
        return '';
    }

    /**
     * 削除開始時の条件確認
     * @param current これまでの集計結果
     * @param others 自身を除く実行中の取引先削除ジョブ
     * @param permissions この処理単位での実効権限
     * @return 開始可否と拒否理由を設定した新しいWrapper
     */
    public AccountDeleteBatchWrapper checkStartConditions(
        AccountDeleteBatchWrapper current,
        List<AsyncApexJob> others,
        List<UserPermissionAccess> permissions
    ) {
        // 開始時の実環境と権限による判定結果を反映
        String reason = getBlockMessage(permissions);
        // 環境・権限が許可されていても他の削除が進行中なら対象を取得しない
        if (String.isEmpty(reason) && !others.isEmpty()) {
            reason = '実行中の取引先削除があります。';
        }
        return applyStartConditions(current, reason);
    }

    /**
     * 開始判定の集計結果への反映
     * @param current これまでの集計結果
     * @param blockMessage 実行可能なら空文字、それ以外は拒否理由
     * @return 開始可否と拒否理由を設定した新しいWrapper
     */
    @TestVisible
    private AccountDeleteBatchWrapper applyStartConditions(AccountDeleteBatchWrapper current, String blockMessage) {
        // 入力の状態を変更せず実行可否を反映
        AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper(current);
        // 毎回の判定結果で前回のエラーメッセージを置き換える
        wrapper.errorMessage = blockMessage;
        if (String.isNotEmpty(wrapper.errorMessage)) {
            // 対象取得前のため件数を推測せず拒否理由だけを保持
            wrapper.errorCounts.put('START_BLOCKED', 0);
        }
        // メインクラスへ開始可否を返す
        return wrapper;
    }

    /**
     * 削除直前の条件確認と中止件数の集計
     * @param current これまでの集計結果
     * @param accounts 今回の削除対象
     * @param permissions この処理単位での実効権限
     * @return 実行可否と集計結果を設定した新しいWrapper
     */
    public AccountDeleteBatchWrapper checkExecutionConditions(
        AccountDeleteBatchWrapper current,
        List<Account> accounts,
        List<UserPermissionAccess> permissions
    ) {
        // 削除直前に実環境と権限を再確認して反映
        String blockMessage = getBlockMessage(permissions);
        // 拒否理由と今回の対象をもとに累計を反映した結果を返す
        return applyExecutionConditions(current, accounts, blockMessage);
    }

    /**
     * 実行拒否時の件数集計
     * @param current これまでの集計結果
     * @param accounts 今回の削除対象
     * @param blockMessage 実行可能なら空文字、それ以外は拒否理由
     * @return 実行可否と集計結果を設定した新しいWrapper
     */
    @TestVisible
    private AccountDeleteBatchWrapper applyExecutionConditions(
        AccountDeleteBatchWrapper current,
        List<Account> accounts,
        String blockMessage
    ) {
        // 入力の状態を変更せず実行可否を反映
        AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper(current);
        // 前のスコープの判定に依存せず今回の判定結果で置き換える
        wrapper.errorMessage = blockMessage;
        if (String.isNotEmpty(wrapper.errorMessage)) {
            // 今回の対象を削除できないため全件を失敗に加算
            wrapper.failureCount += accounts.size();
            wrapper.errorCounts.put(
                'EXECUTION_BLOCKED',
                (wrapper.errorCounts.get('EXECUTION_BLOCKED') ?? 0) + accounts.size()
            );
        }
        // メインクラスへ実行可否と集計値を返す
        return wrapper;
    }

    /**
     * レコード別の削除結果集計
     * @param results メイン処理で実行したDMLの結果
     * @param current これまでの集計結果
     * @return 今回の結果を加算した新しい集計結果
     */
    public AccountDeleteBatchWrapper aggregateDeleteResults(
        List<Database.DeleteResult> results,
        AccountDeleteBatchWrapper current
    ) {
        AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper(current);
        // 削除結果ごとに成否を判定し、失敗した取引先の情報は保持しない
        for (Database.DeleteResult result : results) {
            if (result.isSuccess()) {
                wrapper.successCount++;
                continue;
            }
            wrapper.failureCount++;
            // 同一レコードで同じコードが複数回返っても一件として数える
            Set<String> codes = new Set<String>();
            for (Database.Error error : result.getErrors()) {
                codes.add(String.valueOf(error.getStatusCode()));
            }
            for (String code : codes) {
                wrapper.errorCounts.put(code, (wrapper.errorCounts.get(code) ?? 0) + 1);
            }
        }
        return wrapper;
    }

    /**
     * 削除結果の通知
     * @param jobs 検索したバッチジョブ、nullまたは空の場合は通知不可
     * @param wrapper バッチが保持する集計結果
     * @return ジョブが取得でき、メール送信が受け付けられた場合true
     */
    public Boolean finishRun(List<AsyncApexJob> jobs, AccountDeleteBatchWrapper wrapper) {
        // ジョブ情報がない場合は先頭要素を参照せず通知不可を返す
        if (jobs?.isEmpty() != false) {
            return false;
        }
        // 検索結果が存在することを確認して通知対象を取得
        AsyncApexJob job = jobs[0];
        // Batchから渡された集計値とジョブ情報から通知を生成
        String body = buildBody(job, wrapper);
        // 送信結果を返し、失敗時の扱いはバッチの入口で決定
        return sendMessage('取引先一括削除の処理結果', body);
    }

    /**
     * 削除結果メールの本文
     * @param job 現在のバッチジョブ
     * @param current バッチが保持する集計結果
     * @return 件数、失敗理由、実行条件を含む通知本文
     */
    public String buildBody(AsyncApexJob job, AccountDeleteBatchWrapper current) {
        // 通知用の追加情報でバッチの状態を変更しない
        AccountDeleteBatchWrapper wrapper = new AccountDeleteBatchWrapper(current);
        // finish中のProcessingを失敗扱いせず、未処理例外を確認
        if (job.NumberOfErrors > 0) {
            // 失敗したスコープのレコード件数は推測しない
            wrapper.errorCounts.put('JOB_NOT_FULLY_PROCESSED', 0);
        }
        // 処理中止時は対象件数を推測せずコードだけを通知
        List<String> codes = new List<String>(wrapper.errorCounts.keySet());
        codes.sort();
        List<String> details = new List<String>();
        for (String code : codes) {
            Integer count = wrapper.errorCounts.get(code);
            details.add(count > 0 ? code + ': ' + count + '件' : code);
        }
        String errorText = details.isEmpty() ? 'なし' : String.join(details, '\n');
        return (
            '【集計結果】\n削除成功件数（確定済み）: ' +
            wrapper.successCount +
            '\n削除失敗件数（確定済み）: ' +
            wrapper.failureCount +
            '\nジョブID: ' +
            job.Id +
            '\n件数は個人取引先を含むAccount単位です。連動削除された関連レコードは含みません。' +
            '\n\n【実行条件】' +
            '\n・実行可能な環境: Scratch Org・Sandbox' +
            '\n・必要な権限: すべてのデータの編集、取引先の参照・削除権限' +
            '\n・削除対象: バッチ開始時に実行ユーザーが参照できる取引先全件（法人・個人取引先を含む）' +
            '\n・削除時の権限: 実行ユーザーのレコード削除権限を適用' +
            '\n・削除方式: 通常削除（ごみ箱の完全削除は行わない）' +
            '\n\n【エラーコード別の件数】\n' +
            errorText
        );
    }

    /**
     * バッチ結果のメール送信
     * @param subject 対象の件名
     * @param body メール本文
     * @return バッチ結果のメール送信
     */
    private Boolean sendMessage(String subject, String body) {
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setTargetObjectId(UserInfo.getUserId());
        mail.setSaveAsActivity(false);
        mail.setUseSignature(false);
        mail.setSubject(subject);
        mail.setPlainTextBody(body);
        // 想定外の送信例外は捕捉・変換せず呼び出し元へ伝播
        return Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail }, false)[0].isSuccess();
    }

    /**
     * 取引先の削除で拒否された行の集計
     * @param e 処理対象の DML 例外
     * @return 標準ジョブに記録する重複のない理由
     */
    public static String describeFailure(DmlException e) {
        // Salesforce が返した行別の本文とステータスを重複なく記録する。
        Set<String> reasons = new Set<String>();
        for (Integer row = 0; row < e.getNumDml(); row++) {
            reasons.add((e.getDmlMessage(row) ?? '') + '（' + e.getDmlType(row) + '）');
        }
        return reasons.isEmpty() ? e.getMessage() : String.join(reasons, '\n');
    }
}