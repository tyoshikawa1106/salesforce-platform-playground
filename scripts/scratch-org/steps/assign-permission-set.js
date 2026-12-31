// 実行コマンド: node scripts/scratch-org/steps/assign-permission-set.js [--alias <alias>]
// 用途: setup.jsから呼び出し、Scratch OrgへPermission Setを割り当てる。

const { runSf, runSfWithOutput } = require('../../common/run-command');
const { getTargetOrgInfo, orgTypes, parseSfJson } = require('../../common/target-org');
const { repoRoot, scratchOrg } = require('../internal/context');
const { runAliasCommand } = require('../internal/command');

// helpと引数エラーで同じ実行例を表示する。
const usage = '実行コマンド: node scripts/scratch-org/steps/assign-permission-set.js [--alias <alias>]';

// 権限セットの直接付与とは別に、Admin Toolkitのグループを確認する。
function assignAdminToolkit(username, targetOrg, runSfQuery, runSfCommand) {
    // 接続ユーザーを固定して必要なレコードを照会する。
    function query(soql) {
        const result = parseSfJson(
            runSfQuery(['data', 'query', '--target-org', targetOrg, '--query', soql, '--json'], repoRoot),
            'Admin Toolkit の権限確認'
        );
        // 不完全な結果から割り当ての有無を推定しない。
        if (!Array.isArray(result?.records) || result.totalSize !== result.records.length)
            throw new Error('Admin Toolkit の権限を確認できません。');
        return result.records;
    }

    // 管理パッケージの同名グループは対象外。
    const groups = query(
        "SELECT Id, Status FROM PermissionSetGroup WHERE DeveloperName = 'AdminToolkitAccess' AND NamespacePrefix = null"
    );
    if (groups.length !== 1 || !groups[0].Id || groups[0].Status !== 'Updated')
        throw new Error('AdminToolkitAccess の反映と再計算の完了を確認してください。');
    const groupId = groups[0].Id;
    // 有効なグループ割り当てだけを再開時に引き継ぐ。
    const assignments = query(
        `SELECT Id FROM PermissionSetAssignment WHERE Assignee.Username = '${username}' AND PermissionSetGroupId = '${groupId}' AND IsActive = true`
    );
    if (assignments.length) return 0;
    // 個別権限がすべて付与済みでもグループがなければ追加する。
    const users = query(`SELECT Id FROM User WHERE Username = '${username}'`);
    if (users.length !== 1 || !users[0].Id) throw new Error('権限の割り当て先を特定できません。');
    return runSfCommand(
        [
            'data',
            'create',
            'record',
            '--sobject',
            'PermissionSetAssignment',
            '--values',
            `AssigneeId=${users[0].Id} PermissionSetGroupId=${groupId}`,
            '--target-org',
            targetOrg,
            '--json'
        ],
        repoRoot
    );
}

// 設定ファイルで指定したPermission SetをScratch Orgの実行ユーザーへ割り当てる。
function main({ argv = process.argv.slice(2), runSfCommand = runSf, runSfQuery = runSfWithOutput } = {}) {
    // 未指定時は再現設定のaliasを使い、指定時は検証済みaliasへ限定する。
    return runAliasCommand({
        argv,
        defaultAlias: scratchOrg.alias,
        usage,
        execute(alias) {
            // 単独実行でも権限付与先がScratch Orgであることを確認する。
            const orgInfo = getTargetOrgInfo({ repoRoot, runSfCommand: runSfQuery, targetOrg: alias });
            // 通常組織のユーザーには再構築用の権限を付与しない。
            if (orgInfo.type !== orgTypes.SCRATCH) {
                // 再構築対象以外への権限付与を拒否
                throw new Error('再構築用の権限割り当てはScratch Orgだけに実行できます。');
            }
            // 途中再開でも、確認済みの本人への有効な直接割り当てだけを既存と扱う。
            const username = orgInfo.username.replaceAll('\\', '\\\\').replaceAll("'", "\\'");
            // 同名の管理パッケージやグループ経由の権限を既存割り当てに含めない。
            const query = `SELECT PermissionSet.Name FROM PermissionSetAssignment WHERE Assignee.Username = '${username}' AND PermissionSetGroupId = null AND PermissionSet.NamespacePrefix = null AND IsActive = true`;
            // 割り当てに成功した直後の再実行でも重複エラーを発生させない。
            const result = parseSfJson(
                runSfQuery(['data', 'query', '--target-org', orgInfo.username, '--query', query, '--json'], repoRoot),
                '利用権限の割り当て確認'
            );
            // 不完全な照会で既存割り当てを見落とさない。
            if (
                !Array.isArray(result?.records) ||
                result.totalSize !== result.records.length ||
                result.records.some((row) => typeof row.PermissionSet?.Name !== 'string')
            )
                // 割り当てを確認できないまま後続の処理に進ませない
                throw new Error('利用権限の割り当てを確認できません。');
            // 設定したメンバーだけを割り当て対象として比較する。
            const assigned = new Set(result.records.map((row) => row.PermissionSet.Name));
            // 新規と途中からの再開は同じ定義リストを使用する。
            const missing = scratchOrg.permissionSets.filter((name) => !assigned.has(name));
            if (missing.length) {
                // 権限セット名を個別のオプションに変換する。
                const permissionSetArgs = missing.flatMap((name) => ['--name', name]);
                // 一部の割り当て失敗も終了状態へ反映し、後続のデータ投入を停止する。
                const status = runSfCommand(
                    [
                        'org',
                        'assign',
                        'permset',
                        // 設定済みの利用権限をまとめて指定する。
                        ...permissionSetArgs,
                        // 呼び出し元から受け取った組織へ割り当て先を限定する。
                        '--target-org',
                        orgInfo.username,
                        '--json'
                    ],
                    repoRoot
                );
                if (status !== 0) return status;
            }
            return assignAdminToolkit(username, orgInfo.username, runSfQuery, runSfCommand);
        }
    });
}

// コマンドとして実行された場合だけPermission Setを割り当てる。
if (require.main === module) {
    // setup.jsが引数エラーと割り当て失敗を検知できる終了状態にする。
    process.exitCode = main();
}

// CLI引数の組み立てを組織接続なしでテストできるようmainを公開する。
module.exports = { main };
