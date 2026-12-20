// 実行方法: GitHub Actionsの定期品質チェック結果報告jobから実行する。
// 用途: チェック失敗時のIssue作成・更新と、復旧時のIssueクローズを行う。

const { spawnSync } = require('node:child_process');

// workflowから受け付ける結果を、Issue更新が必要な状態だけに限定する。
const supportedResults = new Set(['failure', 'success']);

// GitHub CLIをshell経由なしで実行し、標準出力を呼び出し元へ返す。
function runGh(args, spawnCommand = spawnSync) {
    // shell展開を避け、受け取った引数をそのままGitHub CLIへ渡す。
    const result = spawnCommand('gh', args, { encoding: 'utf8' });

    // プロセス自体を開始できない場合はCLIの終了コードとは分けて報告する。
    if (result.error) {
        // 呼び出し元が原因を確認できるようspawnエラーの詳細を保持する。
        throw new Error(`GitHub CLIを開始できませんでした: ${result.error.message}`);
    }

    // GitHub CLIが返した詳細を、標準エラー出力を優先して残す。
    if (result.status !== 0) {
        // stderrが空の場合だけstdoutを診断情報として使用する。
        const detail = `${result.stderr || result.stdout || ''}`.trim();
        // 出力がある場合はGitHub CLIの失敗理由を共通エラーへ含める。
        throw new Error(`GitHub CLIが失敗しました${detail ? `: ${detail}` : '。'}`);
    }

    // 出力なしでも呼び出し元が文字列操作できるよう空文字へ揃える。
    return result.stdout || '';
}

// 日時をIssue本文で使用するJST表記へ変換する。
function formatJstTimestamp(date) {
    // 実行環境のlocaleやtimezoneに依存しない固定形式を使用する。
    const formatter = new Intl.DateTimeFormat('en-CA', {
        day: '2-digit',
        hour: '2-digit',
        hourCycle: 'h23',
        minute: '2-digit',
        month: '2-digit',
        second: '2-digit',
        timeZone: 'Asia/Tokyo',
        year: 'numeric'
    });
    // literalを除いた各日時要素を、名前で参照できるオブジェクトへ変換する。
    const parts = Object.fromEntries(
        formatter
            .formatToParts(date)
            .filter(({ type }) => type !== 'literal')
            .map(({ type, value }) => [type, value])
    );

    // Issue本文で比較しやすい年月日、時分秒、timezoneの順へ組み立てる。
    return `${parts.year}-${parts.month}-${parts.day} ${parts.hour}:${parts.minute}:${parts.second} JST`;
}

// open Issue一覧から、チェック名に対応するIssue番号を取得する。
function findOpenIssue(issueTitle, runGhCommand) {
    // 同名Issueの重複作成を避けるため、タイトル候補へ絞ったopen IssueをJSONで取得する。
    const output = runGhCommand([
        'issue',
        'list',
        '--state',
        'open',
        '--search',
        `"${issueTitle}" in:title`,
        '--limit',
        '1000',
        '--json',
        'number,title'
    ]);
    // JSON解析が完了するまで候補一覧を未確定として保持する。
    let issues;

    // GitHub CLIの応答形式が崩れた場合は更新処理を中断する。
    try {
        // 後続の型検証で不正な応答を見分けられるようJSONをそのまま解析する。
        issues = JSON.parse(output);
    } catch (error) {
        // 不正な応答を空一覧として扱わず、監視Issueの誤作成を防ぐ。
        throw new Error(`open Issue一覧のJSONを解析できませんでした: ${error.message}`);
    }

    // 後続の検索が安全に行える配列だけを受け付ける。
    if (!Array.isArray(issues)) {
        // 想定外のJSON構造では既存Issueの有無を判断しない。
        throw new Error('open Issue一覧が配列ではありません。');
    }

    // タイトルが完全一致する監視Issueだけを更新対象にする。
    const issue = issues.find(({ title }) => title === issueTitle);
    // 同名Issueがない場合だけ新規作成を許可する。
    if (!issue) return null;
    // 番号が壊れた応答では重複作成や誤更新を避ける。
    if (!Number.isSafeInteger(issue.number) || issue.number < 1) {
        throw new Error('同名の監視IssueのIssue番号が不正です。');
    }
    return issue.number;
}

// チェック結果をIssueへ記録し、成功時は既存の障害検知Issueをクローズする。
function reportCheck({ actor, checkName, now = () => new Date(), result, runGhCommand = runGh, runUrl, sha }) {
    // cancelledやskippedなど、障害または復旧を表さない結果は処理しない。
    if (!supportedResults.has(result)) {
        // 障害・復旧以外の結果では既存Issueへ触れない。
        return;
    }

    // チェック名から一意な監視Issueタイトルを組み立てる。
    const issueTitle = `CI: ${checkName}が失敗しています`;
    // 既存Issueがあればコメント更新、なければ新規作成へ分岐する。
    const issueNumber = findOpenIssue(issueTitle, runGhCommand);

    // failureでは障害検知Issueの作成または追記を行う。
    if (result === 'failure') {
        // 発生時点のコミットと実行ログを、再調査に必要な最小情報として記録する。
        const failureMessage = `${checkName}で失敗を検知しました。\n\n- 検知日時: ${formatJstTimestamp(now())}\n- 対象コミット: \`${sha}\`\n- 実行結果: ${result}\n- 実行ログ: ${runUrl}`;

        // 継続中の障害は同じIssueへ追記し、通知先を分散させない。
        if (issueNumber !== null) {
            // 最新の失敗情報を既存Issueの時系列へ追加する。
            runGhCommand(['issue', 'comment', String(issueNumber), '--body', failureMessage]);
            // 既存Issueへの追記だけで継続障害の報告を完結させる。
            return;
        }

        // 初回検知時だけ担当者と分類を指定してIssueを作成する。
        runGhCommand([
            'issue',
            'create',
            '--title',
            issueTitle,
            '--body',
            failureMessage,
            '--label',
            'bug',
            '--label',
            'area:testing',
            '--assignee',
            actor
        ]);
        // 作成直後のIssueを同じ実行内で復旧扱いしない。
        return;
    }

    // successかつ対応Issueが存在する場合だけ復旧としてクローズする。
    if (issueNumber !== null) {
        // 復旧根拠を残してから、監視Issueをcompletedとして閉じる。
        const recoveryMessage = `${checkName}の成功を確認したため、このIssueをクローズします。\n\n- 復旧確認日時: ${formatJstTimestamp(now())}\n- 対象コミット: \`${sha}\`\n- 実行ログ: ${runUrl}`;
        // 成功した実行情報をクローズ前の最終コメントとして残す。
        runGhCommand(['issue', 'comment', String(issueNumber), '--body', recoveryMessage]);
        // 復旧済みの監視Issueをcompletedとして閉じる。
        runGhCommand(['issue', 'close', String(issueNumber), '--reason', 'completed']);
    }
}

// GitHub Actionsから渡された各jobの結果を、同じルールで順番に処理する。
function main({ env = process.env, now = () => new Date(), runGhCommand = runGh } = {}) {
    // 作業ブランチの手動実行をmainの障害・復旧として報告しない。
    if (env.GITHUB_REF !== 'refs/heads/main') {
        // 対象refが不明な場合も監視Issueを変更せず終了する。
        return;
    }

    // 実行時点のmain以外の結果では現在の障害状態を変更しない。
    if (!env.GITHUB_SHA) {
        // 実行元コミットを識別できない場合は報告を見送る
        return;
    }
    // 比較対象はキャッシュしたrefではなくGitHub上の現在のmainとする。
    const currentMainSha = runGhCommand(['api', 'repos/{owner}/{repo}/commits/main', '--jq', '.sha']).trim();
    // 新しいコミットの失敗を古い成功で解消扱いしない。
    if (currentMainSha !== env.GITHUB_SHA) {
        // 最新のコミットに古い検証結果を投稿しない
        return;
    }

    // workflow共通の実行情報を1つにまとめ、各品質チェックへ再利用する。
    const context = {
        actor: env.GITHUB_ACTOR,
        now,
        runGhCommand,
        runUrl: env.RUN_URL,
        sha: env.GITHUB_SHA
    };

    // 一件の報告失敗で独立したチェックの通知を止めない。
    const failures = [];
    // 検査ごとの判定結果を個別に通知
    for (const [checkName, result] of [
        ['Nightly npm audit', env.AUDIT_RESULT],
        ['Nightly npm checks', env.NPM_RESULT],
        ['Weekly Windows script checks', env.WINDOWS_RESULT]
    ]) {
        // 一部の通知失敗後も残りの結果を報告
        try {
            // 実行元と検査名を対応させて結果を送信
            reportCheck({ ...context, checkName, result });
        } catch (error) {
            // 通知できなかった検査を理由付きで集約
            failures.push(checkName + '：' + error.message);
        }
    }
    // 全報告を試行した後に失敗したチェックをまとめて通知する。
    if (failures.length) {
        // 通知漏れがあれば処理全体を失敗として終了
        throw new Error(failures.join('\n'));
    }
}

// workflowから直接実行された場合だけGitHubのIssueを更新する。
if (require.main === module) {
    // 未捕捉例外もworkflowが検知できる失敗終了へ揃える。
    try {
        // 1回のjobでNightlyとWindowsの結果を同じ基準で報告する。
        main();
    } catch (error) {
        // 失敗原因をGitHub Actionsログへ簡潔に表示する。
        console.error(`エラー: 定期品質チェック結果を報告できませんでした: ${error.message}`);
        // workflowへ品質チェック結果の報告失敗を通知する。
        process.exitCode = 1;
    }
}

module.exports = { formatJstTimestamp, main, reportCheck, runGh };
