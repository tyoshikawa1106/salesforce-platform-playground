// 実行コマンド: npm run sf:verify:permissionsets -- --source-dir <生成フォルダ>/permissionsets
// 用途: 手動deploy後のPermission Setを再取得し、生成XMLとの意味的な差分を検出する。

const fs = require('node:fs');
const path = require('node:path');
const { runSfWithOutput } = require('../common/run-command');
const { getDefaultTargetOrg, getTargetOrgInfo, printTargetOrgInfo } = require('../common/target-org');
const {
    comparePermissionSetDirectories,
    listPermissionSetApiNames,
    retrievePermissionSets
} = require('./internal/permission-set-verifier');

// 起動ディレクトリに依存しない比較の基点
const repoRoot = path.resolve(__dirname, '../..');
// 変換結果から検証対象を選べる範囲
const outputsRootRelativePath = 'scripts/permissionset-conversion/outputs';
// CLI応答がない場合の待機上限
const sfCommandTimeoutMs = 120_000;

// 保存結果確認で受け付ける生成フォルダだけを解析する。
function parseArguments(argv) {
    // 重複指定を検出するため解析済みの引数を保持
    const options = {};
    // 値を伴うオプションと格納先の対応
    const valueOptions = new Map([['--source-dir', 'sourceDirectory']]);

    // 入力順にフラグと値を区別
    for (let index = 0; index < argv.length; index += 1) {
        // 今回判定する引数を取得
        const argument = argv[index];

        // 使い方だけを表示する指定を確認
        if (argument === '--help') {
            // 組織照合を省略する設定を保持
            options.help = true;
            // 値を伴わないため次の引数へ移動
            continue;
        }

        // 指定されたフラグを内部の設定名に変換
        const optionName = valueOptions.get(argument);

        // 対応表にないオプションを検出
        if (!optionName) {
            // 不明な指定を無視せず利用者に通知
            throw new Error(`未対応の引数です: ${argument}`);
        }

        // 直後の引数を設定値の候補として取得
        const value = argv[index + 1];

        // 別のフラグを値として消費しないよう確認
        if (!value || value.startsWith('--')) {
            // 不足している値の指定先を案内
            throw new Error(`${argument}の値を指定してください。`);
        }

        // 同一設定が既に指定済みかを確認
        if (options[optionName] !== undefined) {
            // 後勝ちで対象を変更せず重複を拒否
            throw new Error(`${argument}は1回だけ指定してください。`);
        }

        // 確認済みの値を実行条件に追加
        options[optionName] = value;
        // 値として処理した引数を読み飛ばす
        index += 1;
    }

    // 対象フォルダとヘルプの指定を呼び出し側に渡す
    return options;
}

// outputs配下の実行単位にあるpermissionsetsフォルダだけを比較元として受け付ける。
function resolveSourceDirectory({
    existsSync = fs.existsSync,
    projectRoot = repoRoot,
    sourceDirectory,
    statSync = fs.statSync
}) {
    // 空白だけの指定を未入力として判定
    if (typeof sourceDirectory !== 'string' || sourceDirectory.trim() === '') {
        // 比較元の指定がなければ取得を開始しない
        throw new Error('--source-dirを指定してください。');
    }

    // 入力をプロジェクト基準の絶対パスに変換
    const resolved = path.resolve(projectRoot, sourceDirectory);
    // 許可する生成物の起点を確定
    const outputsRoot = path.resolve(projectRoot, outputsRootRelativePath);
    // 生成物からの相対位置で対象範囲を判定
    const relative = path.relative(outputsRoot, resolved);

    // 実行ごとの権限セット出力先に限定できるか確認
    if (
        relative === '' ||
        relative === '..' ||
        relative.startsWith(`..${path.sep}`) ||
        path.isAbsolute(relative) ||
        path.basename(resolved) !== 'permissionsets' ||
        relative.split(path.sep).length !== 2
    ) {
        // 生成フォルダ以外の指定を拒否
        throw new Error('--source-dirはoutputs/<実行日時>/permissionsetsを指定してください。');
    }

    // 指定した出力先が実在するディレクトリか確認
    if (!existsSync(resolved) || !statSync(resolved).isDirectory()) {
        // 生成結果がなければ組織照会を中止
        throw new Error(`Permission Set生成フォルダが見つかりません: ${resolved}`);
    }

    // 検証済みのパスを比較処理へ渡す
    return resolved;
}

// 同じ実行結果内に上書きしない日時別の検証フォルダを確保する。
function resolveVerificationDirectory({ mkdirSync = fs.mkdirSync, now = () => new Date(), sourceDirectory }) {
    // 対象資材を生成した実行単位を特定
    const runDirectory = path.dirname(sourceDirectory);
    // 再確認の結果を時刻ごとに区別
    const timestamp = now()
        .toISOString()
        .replace(/[-:TZ.]/gu, '')
        .slice(0, 17);
    // 比較結果を変換元とは別の領域に保存
    const verificationRoot = path.join(runDirectory, 'verification');
    // 親フォルダだけは複数実行で共有する。
    mkdirSync(verificationRoot, { recursive: true });

    // 同じ時刻の確認結果との衝突を上限付きで回避
    for (let sequence = 0; sequence < 10_000; sequence += 1) {
        // 既存の結果と重なる場合だけ連番を追加
        const suffix = sequence === 0 ? '' : `-${String(sequence).padStart(4, '0')}`;
        // 確認結果を個別に保存する候補を作成
        const candidate = path.join(verificationRoot, `${timestamp}${suffix}`);

        // 存在確認と作成を分けず、作成成功を実行専用フォルダの確保とする。
        try {
            // 既存フォルダは成功扱いせず、他実行の取得先を使用しない。
            mkdirSync(candidate);
            // この実行だけが確保した保存先を返す。
            return candidate;
        } catch (error) {
            // 名前の競合だけ連番で再試行し、権限やI/Oの失敗は隠さない。
            if (error.code !== 'EEXIST') {
                // 取得処理を始める前に元のエラーで停止する。
                throw error;
            }
        }
    }

    // 過去の結果を上書きせず保存先の確保失敗を通知
    throw new Error(`一意な保存結果確認フォルダを確保できませんでした: ${verificationRoot}`);
}

// 比較差分の先頭を画面へ出し、全件はJSONレポートへ委ねる。
function printDifferences(comparison, writeLine) {
    // 権限セットごとの差を表示用に集約
    const differences = comparison.results.flatMap((result) =>
        result.differences.map((difference) => ({ apiName: result.apiName, ...difference }))
    );

    // 端末には先頭の差異を抜粋
    for (const difference of differences.slice(0, 20)) {
        // 要素が特定できる差異には要素名を付加
        const element = difference.element ? `.${difference.element}` : '';
        // 対象を識別できる場合は名前を付加
        const name = difference.name ? `.${difference.name}` : '';
        // 権限セット内の位置と差異の種類を通知
        writeLine(`・${difference.apiName}${element}${name}: ${difference.kind}`);
    }

    // 画面に表示しきれない差異を検出
    if (differences.length > 20) {
        // 省略した件数と詳細の確認先を案内
        writeLine(`・ほか${differences.length - 20}件は保存結果確認レポートを確認してください。`);
    }
}

// CLI実行時の標準依存をテスト差し替え値と一箇所で合成する。
function resolveMainDependencies(overrides) {
    // 実行環境に対応する入出力処理を一組で返却
    return {
        argv: process.argv.slice(2),
        existsSync: fs.existsSync,
        mkdirSync: fs.mkdirSync,
        now: () => new Date(),
        projectRoot: repoRoot,
        runSfWithOutputCommand: runSfWithOutput,
        statSync: fs.statSync,
        writeFileSync: fs.writeFileSync,
        writeLine: console.log,
        ...overrides
    };
}

// 指定組織から対象Permission Setだけを取得し、生成値との比較結果を保存する。
async function main(overrides = {}) {
    // 今回の検証に使う引数と実行処理を取り出す
    const {
        argv,
        existsSync,
        mkdirSync,
        now,
        projectRoot,
        runSfWithOutputCommand,
        statSync,
        writeFileSync,
        writeLine
    } = resolveMainDependencies(overrides);
    // コマンドの指定を検証条件に変換
    const options = parseArguments(argv);

    // 使い方だけを表示する経路を選択
    if (options.help) {
        // 検証対象となる生成先の指定方法を表示
        writeLine('npm run sf:verify:permissionsets -- --source-dir <生成フォルダ>/permissionsets');
        // 照会せず正常終了
        return 0;
    }

    // 比較を許可するディレクトリを確定
    const sourceDirectory = resolveSourceDirectory({
        existsSync,
        projectRoot,
        sourceDirectory: options.sourceDirectory,
        statSync
    });
    // 生成された権限セット名に取得範囲を限定
    const apiNames = listPermissionSetApiNames(sourceDirectory);
    // 組織確認用CLIが停止し続けないよう共通の時間上限を適用する。
    const runOrgInfoCommand = (args, workingDirectory) =>
        runSfWithOutputCommand(args, workingDirectory, undefined, undefined, sfCommandTimeoutMs);
    // CLI設定から引数指定のないDefault Target Orgを取得する。
    const targetOrg = getDefaultTargetOrg({ repoRoot: projectRoot, runSfCommand: runOrgInfoCommand });
    // 認証済み組織一覧から取得対象の組織情報を確定する。
    const orgInfo = getTargetOrgInfo({
        repoRoot: projectRoot,
        runSfCommand: runOrgInfoCommand,
        targetOrg
    });
    // 比較前に接続先の情報を利用者に通知
    printTargetOrgInfo(orgInfo, writeLine);
    // 今回の検証専用の保存先を確保
    const verificationDirectory = resolveVerificationDirectory({ mkdirSync, now, sourceDirectory });
    // 再取得結果を変換元と分けて保存
    const retrievedDirectory = path.join(verificationDirectory, 'retrieved');
    // 比較元の絶対パスを通知
    writeLine(`Permission Set保存結果確認対象: ${sourceDirectory}`);
    // 組織から取得する権限セット数を通知
    writeLine(`再取得対象: ${apiNames.length}件`);
    // 該当する権限セットだけを組織から取得
    retrievePermissionSets({
        apiNames,
        outputDirectory: retrievedDirectory,
        projectRoot,
        runSfWithOutputCommand,
        // 表示した組織から取得し、比較レポートの対象と一致させる。
        targetOrg: orgInfo.username
    });
    // 生成内容と再取得内容を要素単位で照合
    const comparison = comparePermissionSetDirectories({
        retrievedDirectory: path.join(retrievedDirectory, 'permissionsets'),
        sourceDirectory
    });
    // 比較した時点を記録
    const checkedAt = now().toISOString();
    // 対象と比較結果を確認用にまとめる
    const report = {
        schemaVersion: 1,
        checkedAt,
        sourceDirectory: path.relative(projectRoot, sourceDirectory).split(path.sep).join('/'),
        targetOrg,
        summary: {
            permissionSets: comparison.permissionSets,
            equal: comparison.equal,
            different: comparison.different,
            differences: comparison.differences
        },
        results: comparison.results
    };
    // 今回の検証先にレポートの保存先を設定
    const reportPath = path.join(verificationDirectory, 'comparison-report.json');
    // 既存結果を上書きせず比較内容を保存
    writeFileSync(reportPath, `${JSON.stringify(report, null, 2)}\n`, { encoding: 'utf8', flag: 'wx' });
    // 比較件数と一致状況を表示
    writeLine(
        `保存結果確認: 一致${comparison.equal}件、差異あり${comparison.different}件、差分${comparison.differences}件`
    );

    // 個別に確認すべき差異の有無を判定
    if (comparison.different > 0) {
        // 差があった資材と該当箇所を案内
        printDifferences(comparison, writeLine);
    }

    // 詳細を再確認できる保存場所を通知
    writeLine(`保存結果確認レポート: ${reportPath}`);
    // 差異が一件でもあれば失敗として終了
    return comparison.different === 0 ? 0 : 1;
}

// モジュールの読み込みだけでは組織照会を開始しない
if (require.main === module) {
    // 比較処理の終了を待つ
    main()
        .then((status) => {
            // 比較結果をコマンドの終了コードに反映
            process.exitCode = status;
        })
        .catch((error) => {
            // 比較そのものの失敗を標準エラーへ通知
            console.error(`エラー: Permission Setの保存結果を確認できませんでした: ${error.message}`);
            // 結果が得られなければ異常終了
            process.exitCode = 1;
        });
}

module.exports = {
    main,
    parseArguments,
    printDifferences,
    resolveSourceDirectory,
    resolveVerificationDirectory
};
