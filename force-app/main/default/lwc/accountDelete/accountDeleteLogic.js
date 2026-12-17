import { createLogDetails } from 'c/lwcLoggerUtils';
// ジョブ状態を画面の日本語表示へ対応付け
const STATUS_LABELS = {
    Holding: '保留中',
    Queued: '待機中',
    Preparing: '準備中',
    Processing: '進行中',
    Completed: '完了',
    PartialFailure: '一部失敗',
    Failed: '異常終了',
    Aborted: '中断',
    Rejected: '開始拒否'
};
// 確定結果を持つ状態だけを再実行可能とする
const TERMINAL_STATUSES = new Set(['Completed', 'PartialFailure', 'Failed', 'Aborted', 'Rejected']);

/**
 * 削除状況の表示データ作成
 */
export function createDeleteView(response, isBusy, acceptedJobId, acceptanceUnknown = false) {
    // ID があるジョブだけを表示対象にする
    const run = response?.latestJob?.Id ? response.latestJob : undefined;
    // 権限不足の応答から過去の結果を表示しない
    const blockMessage = response?.blockMessage || '';
    // 確定した終端状態だけを完了とする
    const completed = Boolean(run && TERMINAL_STATUSES.has(run.Status));
    // 受付直後は同じジョブの終端確認まで新規開始を抑止
    const acceptedJobCompleted = Boolean(acceptedJobId && run?.Id === acceptedJobId && completed);
    // 受付したジョブと異なる履歴を今回の処理状態として表示しない
    const belongsToCurrentView = acceptedJobId ? run?.Id === acceptedJobId : !completed;
    // 表示対象と異なるジョブの結果を除外
    const displayedRun = belongsToCurrentView ? run : undefined;
    // 受付応答では待機中と表示し、取得失敗では状態を断定しない
    const acceptedStatus = response?.jobId === acceptedJobId && acceptedJobId ? '待機中' : '状態未確認';
    // 処理・通知結果を読みやすい表示へ整形
    return {
        blockMessage,
        canStart: Boolean(
            response && !acceptanceUnknown && !isBusy && !blockMessage && (!run || completed) && (!acceptedJobId || acceptedJobCompleted)
        ),
        acceptedJobCompleted,
        hasRun: Boolean((displayedRun || acceptedJobId) && !blockMessage),
        status: STATUS_LABELS[displayedRun?.Status] || acceptedStatus,
        jobId: blockMessage ? '' : acceptedJobId || displayedRun?.Id || '',
        message: response?.message || ''
    };
}
/**
 * 画面エラーの診断情報
 */
export function clientErrorDetails(error, operation, phase) {
    // 例外名がなければ Salesforce の応答形式から種類を判定
    const errorType = typeof error?.name === 'string' && /^(?:Error|[A-Za-z]+Error)$/.test(error.name)
        ? error.name : (error?.body ? 'SalesforceError' : 'Error');
    // 処理名・発生箇所・エラー種別から診断情報を作成
    return createLogDetails({ source: 'accountDelete.js', operation, phase, errorType, stack: error?.stack });
}