// 用途: Scratch OrgのOAuthログイン情報の登録中だけREST APIでシークレットを取得できるようにする。

const { mkdirSync, readFileSync, readdirSync, writeFileSync } = require('node:fs');
const path = require('node:path');
const { XMLParser } = require('fast-xml-parser');
const { sourceApiVersion } = require('../../../sfdx-project.json');
const { repoRoot, scratchOrg } = require('./context');

// 取得した組織設定の形式を照合する名前空間
const namespace = 'http://soap.sforce.com/2006/04/metadata';
// 既存の設定を識別するファイル名
const settingsFile = 'ExternalClientApp.settings';

// OAuthログイン情報の登録前後に組織の参照設定を維持する処理
function withRestSecretAccess({ username, directory, runSfCommand }, registerCredentials) {
    // 変更前の設定を作業用の定義と分離
    const retrievedDirectory = path.join(directory, 'rest-secret-access-original');
    // 取得と反映の組織と待機条件を統一
    const targetArgs = ['--target-org', username, '--wait', String(scratchOrg.waitMinutes)];
    // 復元に必要な現行設定を指定組織から取得
    const retrieved = runSfCommand(
        [
            'project',
            'retrieve',
            'start',
            '--metadata',
            'Settings:ExternalClientApp',
            '--target-metadata-dir',
            retrievedDirectory,
            '--unzip',
            ...targetArgs
        ],
        repoRoot
    );
    // 取得失敗時は設定変更を開始しない
    if (retrieved !== 0) throw new Error('Scratch Orgのシークレット参照設定を取得できません。');
    // 対象の設定ファイルを取得結果から抽出
    const files = readdirSync(retrievedDirectory, { recursive: true }).filter(
        (file) => path.basename(file) === settingsFile
    );
    // 欠落や重複があれば変更を中止
    if (files.length !== 1) throw new Error('Scratch Orgのシークレット参照設定を一意に確認できません。');
    // 名前空間を残して元の設定を解析
    const original = new XMLParser({ ignoreAttributes: false }).parse(
        readFileSync(path.join(retrievedDirectory, files[0]), 'utf8')
    ).ExternalClientAppSettings;
    // 参照可否の初期状態を取得
    const enabled = original?.enableClientSecretInRestApiAccess;
    // 設定の種別と真偽値を検証
    if (original?.['@_xmlns'] !== namespace || typeof enabled !== 'boolean') {
        // 状態不明のまま設定を変更しないよう拒否
        throw new Error('Scratch Orgのシークレット参照設定を確認できません。');
    }
    // 許可済みなら組織設定を変更せず登録
    if (enabled) return registerCredentials();

    // 設定反映用の一時資材を取得元から分離
    const packageDirectory = path.join(directory, 'rest-secret-access-deploy');
    // 設定ファイルの出力先を確定
    const settingsDirectory = path.join(packageDirectory, 'settings');
    // 反映用の設定ディレクトリを準備
    mkdirSync(settingsDirectory, { recursive: true });
    // 参照設定だけに対象を絞る定義を保存
    writeFileSync(
        path.join(packageDirectory, 'package.xml'),
        `<?xml version="1.0" encoding="UTF-8"?>
<Package xmlns="${namespace}">
    <types><members>ExternalClientApp</members><name>Settings</name></types>
    <version>${sourceApiVersion}</version>
</Package>\n`
    );

    // 指定された参照可否を対象組織へ反映する処理
    function deployAccess(value) {
        // 今回の設定値を一時XMLに反映
        writeFileSync(
            path.join(settingsDirectory, settingsFile),
            `<?xml version="1.0" encoding="UTF-8"?>
<ExternalClientAppSettings xmlns="${namespace}">
    <enableClientSecretInRestApiAccess>${value}</enableClientSecretInRestApiAccess>
</ExternalClientAppSettings>\n`
        );
        // 組織への反映結果を終了コードで返却
        return runSfCommand(
            [
                'project',
                'deploy',
                'start',
                '--metadata-dir',
                packageDirectory,
                '--test-level',
                'NoTestRun',
                ...targetArgs
            ],
            repoRoot
        );
    }

    // 復元後に通知する登録失敗を保持
    let registrationError;
    // 復元の成否を登録結果と区別
    let restoreStatus;
    // 登録の成否を問わず元の設定に戻す
    try {
        // 一時的な変更が確認できない場合は登録を中止
        if (deployAccess(true) !== 0) throw new Error('Scratch Orgのシークレット参照を一時的に有効化できません。');
        // 設定が有効な間に限って登録を実施
        registerCredentials();
    } catch (error) {
        // 復元を優先するため失敗理由を保持
        registrationError = error;
    } finally {
        // 一時変更した参照設定を無効に戻す
        restoreStatus = deployAccess(false);
    }
    // 復元に失敗した場合を優先して検出
    if (restoreStatus !== 0) {
        // 登録エラーとの因果関係を残して復元失敗を通知
        throw new Error('Scratch Orgのシークレット参照設定を復元できません。', { cause: registrationError });
    }
    // 復元できた場合は元の登録失敗を呼び出し側に伝達
    if (registrationError) throw registrationError;
}

module.exports = { withRestSecretAccess };
