// 実行方法: Profile変換スクリプトから生成後の手動コマンド表示に使用する。
// 用途: 組織へ接続せず、今回のPermission Set出力だけを対象とする後続コマンドを作る。

const path = require('node:path');

// 実行場所に依存しない安全なsource directory表記へ変換する。
function getRelativeSourceDirectory({ projectRoot, sourceDirectory }) {
    // プロジェクト基準で出力先を比較
    const relativeSourceDirectory = path.relative(projectRoot, sourceDirectory);

    // 絶対パスや上位への移動による範囲外の指定を検出
    if (
        relativeSourceDirectory.length === 0 ||
        relativeSourceDirectory === '..' ||
        relativeSourceDirectory.startsWith(`..${path.sep}`) ||
        path.isAbsolute(relativeSourceDirectory)
    ) {
        // リポジトリ外の資材をデプロイ対象から除外
        throw new Error('Permission Set出力先がリポジトリ配下ではありません。');
    }

    // 環境依存の区切りをCLI用に統一
    return relativeSourceDirectory.split(path.sep).join('/');
}

// Permission SetだけをApexテストなしで検証する手動dry-runコマンドを作る。
function getDryRunCommand({ projectRoot, sourceDirectory }) {
    // 事前検証の対象を出力フォルダに限定
    const normalizedSourceDirectory = getRelativeSourceDirectory({ projectRoot, sourceDirectory });

    // 組織を変更せず検証するコマンドを返却
    return `sf project deploy start --dry-run --source-dir ${normalizedSourceDirectory} --wait 30`;
}

// 今回生成したフォルダだけをDefault Target Orgへ手動deployするコマンドを作る。
function getDeploymentCommand({ projectRoot, sourceDirectory }) {
    // 実反映にも検証と同じパス制約を適用
    const normalizedSourceDirectory = getRelativeSourceDirectory({ projectRoot, sourceDirectory });

    // 指定した資材だけを反映するコマンドを返却
    return `sf project deploy start --source-dir ${normalizedSourceDirectory} --wait 30`;
}

// 手動deploy後にDefault Target Orgへ保存されたPermission Setを再取得して比較するコマンドを作る。
function getVerificationCommand({ projectRoot, sourceDirectory }) {
    // 保存結果の比較元を同じ出力範囲に限定
    const normalizedSourceDirectory = getRelativeSourceDirectory({ projectRoot, sourceDirectory });

    // 生成物と組織の比較手順を返却
    return `npm run sf:verify:permissionsets -- --source-dir ${normalizedSourceDirectory}`;
}

module.exports = {
    getDeploymentCommand,
    getDryRunCommand,
    getVerificationCommand
};
