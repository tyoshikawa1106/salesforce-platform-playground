// 公開用のApex例外は案内文を使い、未処理例外は操作ごとの案内へ置き換える
export function getApexMessage(error, fallbackMessage) {
    const body = error?.body;
    // 未処理例外には例外型またはサーバー側のスタックが含まれる
    if (isUnhandledApexError(body)) {
        return fallbackMessage;
    }
    return body?.message || fallbackMessage;
}

// 公開用の例外型と、未処理例外に付与される情報を区別
function isUnhandledApexError(body) {
    return body?.stackTrace || (body?.exceptionType && !['AuraHandledException', 'System.AuraHandledException'].includes(body.exceptionType));
}

// Salesforceエラーから画面表示用メッセージ一覧を抽出
export function getErrorMessages(errors, fallbackMessage) {
    // 単一エラーと複数エラーを同じ反復処理へ統一
    const normalizedErrors = Array.isArray(errors) ? errors : [errors];
    // 抽出したメッセージを入力順に保持
    const messages = [];

    // エラー形式ごとに利用可能なメッセージを収集
    for (const error of normalizedErrors) {
        // 空のエラー要素は表示対象から除外
        if (!error) {
            // 後続の形式判定を行わず次のエラーへ進む
            continue;
        }

        // UI APIの複数エラーは1つの表示メッセージへまとめる
        if (Array.isArray(error.body)) {
            // 各bodyのメッセージを入力順に連結
            messages.push(
                error.body.map((bodyError) => bodyError.message).join(', ')
            );
            // 配列形式を単一エラーとして重複処理せず次へ進む
            continue;
        }

        // Apex、JavaScript、代替文言の優先順で表示内容を確定
        messages.push(isUnhandledApexError(error.body) ? fallbackMessage : error.body?.message ?? error.message ?? fallbackMessage);
    }

    // 呼び出し側が用途に応じて整形できる配列を返却
    return messages;
}

// Salesforceエラーを1行の画面表示用文字列へ変換
export function reduceErrors(errors, fallbackMessage) {
    // 複数メッセージを区切り付きで連結
    return getErrorMessages(errors, fallbackMessage).join('; ');
}
// CSVモーダルと呼び出し元で取り消し状態を共有する。
export function createExportCancellation() {
    let cancelled = false;
    const listeners = new Set();
    return {
        signal: {
            get aborted() { return cancelled; },
            addEventListener(type, listener) {
                if (type === 'abort') listeners.add(listener);
            },
            removeEventListener(type, listener) {
                if (type === 'abort') listeners.delete(listener);
            }
        },
        abort() {
            if (cancelled) return;
            cancelled = true;
            listeners.forEach(listener => listener());
            listeners.clear();
        }
    };
}
