// 実行コマンド: node scripts/scratch-org/steps/run-apex-tests.js [--alias <alias>]
// 用途: 権限セットを割り当てた後、対象Scratch OrgのローカルApexテストを実行する。

const { runSfWithOutput } = require('../../common/run-command');
const { getTargetOrgInfo, orgTypes } = require('../../common/target-org');
const { runAndMonitorTests } = require('../../org-tests/internal/test-runner');
const { parseAlias } = require('../internal/command');
const { repoRoot, scratchOrg } = require('../internal/context');

// 再構築テストの対象を指定する使用例
const usage = '実行コマンド: node scripts/scratch-org/steps/run-apex-tests.js [--alias <alias>]';

// 再構築対象を照合してApexテストを実行する入口
async function main({
    argv = process.argv.slice(2),
    runSfQuery = runSfWithOutput,
    runTests = runAndMonitorTests
} = {}) {
    // 使用方法だけを求める呼び出しを検出
    if (argv.length === 1 && ['--help', '-h'].includes(argv[0])) {
        // 対象組織の指定方法を表示
        console.log(usage);
        // テストを開始せず正常終了
        return 0;
    }

    // 組織照合やテスト開始の例外を終了結果に反映
    try {
        // 指定がなければ再構築用の別名を使用
        const alias = parseAlias(argv, scratchOrg.alias, false);
        // 別名に対応する実行先と組織種別を照会
        const orgInfo = getTargetOrgInfo({ repoRoot, runSfCommand: runSfQuery, targetOrg: alias });
        // 再構築用に限定された組織種別を確認
        if (orgInfo.type !== orgTypes.SCRATCH) {
            // 意図しない組織でのテスト開始を拒否
            throw new Error('再構築のApexテストはScratch Orgだけに実行できます。');
        }
        // 照合済みの実行先にテスト範囲を固定して結果を返却
        return await runTests({ testType: 'apex', targetOrg: orgInfo.username, repoRoot });
    } catch (error) {
        // 実行できなかった理由を標準エラーへ通知
        console.error(`エラー: ${error.message}`);
        // 開始できなかった場合は失敗として終了
        return 1;
    }
}

// 読み込みだけで組織テストを開始しないための判定
if (require.main === module) {
    // テストの完了まで終了コードの設定を保留
    main().then((status) => {
        // テスト結果を再構築処理の成否に反映
        process.exitCode = status;
    });
}

module.exports = { main };
