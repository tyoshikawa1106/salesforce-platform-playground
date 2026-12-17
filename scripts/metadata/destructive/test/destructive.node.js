// 実行コマンド: node --test scripts/metadata/destructive/test/destructive.node.js
// 用途: destructiveスクリプトの接続先確認、組織制御、dry-run、実削除を検証する。

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const { main, validateDestructiveManifest } = require('../destructive');
const { deployOperations } = require('../internal/deploy-runner');

// 組織表示は各テストの検証対象ではないため、テストランナーの出力へ混在させない。
test.beforeEach((t) => {
    t.mock.method(console, 'log', () => {});
});

// destructiveスクリプトをリポジトリルート基準で実行する。
const repoRoot = path.resolve(__dirname, '../../../..');
const { sourceApiVersion } = require('../../../../sfdx-project.json');
const version = '<version>' + sourceApiVersion + '</version>';

test('削除用の両 manifest は通常時に対象を含まず、プロジェクトの API バージョンを使う', () => {
    const project = JSON.parse(fs.readFileSync(path.join(repoRoot, 'sfdx-project.json'), 'utf8'));
    for (const filename of ['destructivePackage.xml', 'destructiveChanges.xml']) {
        const manifest = fs.readFileSync(path.join(repoRoot, 'manifest', filename), 'utf8');
        assert.doesNotMatch(manifest, /<types>|REPLACE_WITH_/, filename);
        assert.equal(manifest.match(/<version>([^<]+)<\/version>/)?.[1], project.sourceApiVersion, filename);
    }
});

test('削除対象manifestにプレースホルダーが残る場合は拒否する', () => {
    assert.throws(
        () =>
            validateDestructiveManifest({
                readFileSync() {
                    return (
                        '<Package><types><members>REPLACE_WITH_APEX_CLASS_NAME</members></types>' +
                        version +
                        '</Package>'
                    );
                }
            }),
        /プレースホルダーが残っています/
    );
});

test('削除対象manifestに削除対象がない場合は拒否する', () => {
    assert.throws(
        () =>
            validateDestructiveManifest({
                readFileSync() {
                    return '<Package></Package>';
                }
            }),
        /削除対象が設定されていません/
    );
});

test('削除対象manifestにmetadata名がある場合は許可する', () => {
    assert.doesNotThrow(() =>
        validateDestructiveManifest({
            readFileSync() {
                return (
                    '<Package><types><members>UnusedClass</members><name>ApexClass</name></types>' +
                    version +
                    '</Package>'
                );
            }
        })
    );
});

test('削除対象manifestの複数typeとmembersを許可する', () => {
    assert.doesNotThrow(() =>
        validateDestructiveManifest({
            readFileSync() {
                return (
                    '<Package><types><members>OldClass</members><name>ApexClass</name></types>' +
                    '<types><members>Account.OldField__c</members><members>Contact.OldField__c</members>' +
                    '<name>CustomField</name></types>' +
                    version +
                    '</Package>'
                );
            }
        })
    );
});

test('削除範囲を個別指定できないワイルドカードは拒否する', () => {
    assert.throws(
        () =>
            validateDestructiveManifest({
                readFileSync() {
                    return (
                        '<Package><types><members>*</members><name>ApexClass</name></types>' + version + '</Package>'
                    );
                }
            }),
        /ワイルドカードは使用できません/
    );
});

test('削除対象が未設定の場合はSalesforce CLI実行前に停止する', async () => {
    let commandCount = 0;

    await assert.rejects(
        () =>
            main({
                argv: [],
                runSfWithOutputCommand() {
                    commandCount += 1;
                }
            }),
        /削除対象が設定されていません/
    );

    assert.equal(commandCount, 0);
});

// 確認への回答と質問を順番に記録し、最後にcloseされたことを確認できるようにする。
function createPrompt(answers) {
    let closed = false;
    const questions = [];

    return {
        prompt: {
            async question(message) {
                questions.push(message);
                return answers.shift();
            },
            close() {
                closed = true;
            }
        },
        getQuestions() {
            return questions;
        },
        isClosed() {
            return closed;
        }
    };
}

// Salesforce CLIのJSON成功結果を子プロセスの戻り値形式で作成する。
function createSfResult(result) {
    return {
        status: 0,
        stderr: '',
        stdout: JSON.stringify({ status: 0, result })
    };
}

// Default Target Orgと指定種別の認証済み組織一覧を返す処理を作成する。
function createOrgInfoCommand(type = 'sandbox') {
    return (args) => {
        if (args[0] === 'config') {
            return createSfResult([{ name: 'target-org', success: true, value: 'test-org' }]);
        }

        const baseOrg = {
            alias: 'test-org',
            instanceUrl: 'https://example.my.salesforce.com',
            orgId: '00D000000000001',
            username: 'user@example.com'
        };
        const scratchOrgs = type === 'scratch' ? [{ ...baseOrg, expirationDate: '2099-01-01' }] : [];
        const nonScratchOrg = {
            ...baseOrg,
            isSandbox: type === 'sandbox',
            orgEdition: type === 'developer' ? 'Developer Edition' : 'Enterprise Edition'
        };
        const nonScratchOrgs = type === 'scratch' ? [] : [nonScratchOrg];
        const sandboxes = type === 'sandbox' ? [nonScratchOrg] : [];

        return createSfResult({ nonScratchOrgs, sandboxes, scratchOrgs });
    };
}

// dry-runと実削除の監視呼び出しを記録し、指定した終了コードを順番に返す。
function createDeployCommand(statuses = [0]) {
    const calls = [];

    return {
        calls,
        async command(options) {
            calls.push(options);
            return statuses.shift() ?? 0;
        }
    };
}

test('destructive scriptは引数をSalesforce CLI実行前に拒否する', () => {
    const result = spawnSync(process.execPath, ['scripts/metadata/destructive/destructive.js', '--unknown'], {
        cwd: repoRoot,
        encoding: 'utf8'
    });

    assert.equal(result.status, 1);
    assert.match(result.stderr, /エラー: このスクリプトは引数を受け付けません。/);
    assert.match(result.stderr, /実行コマンド: npm run sf:destructive/);
});

test('Default Target Orgを確認できない場合は入力確認を開始しない', async () => {
    let promptCount = 0;

    await assert.rejects(
        () =>
            main({
                argv: [],
                validateManifest() {},
                createPrompt() {
                    promptCount += 1;
                },
                runSfWithOutputCommand() {
                    return createSfResult([{ name: 'target-org', success: true }]);
                }
            }),
        /Default Target Orgが設定されていません/
    );

    assert.equal(promptCount, 0);
});

test('接続組織が承認されない場合はdry-runを実行しない', async () => {
    const deploy = createDeployCommand();
    const prompt = createPrompt(['n']);
    const status = await main({
        argv: [],
        validateManifest() {},
        createPrompt: () => prompt.prompt,
        runDeployCommand: deploy.command,
        runSfWithOutputCommand: createOrgInfoCommand()
    });

    assert.equal(status, 0);
    assert.equal(deploy.calls.length, 0);
    assert.deepEqual(prompt.getQuestions(), ['この接続組織で続行しますか？ [y/N]: ']);
    assert.equal(prompt.isClosed(), true);
});

for (const [type, label] of [
    ['developer', 'Developer Edition'],
    ['production', '本番環境']
]) {
    test(`${label}の追加確認が承認されない場合はdry-runを実行しない`, async () => {
        const deploy = createDeployCommand();
        const prompt = createPrompt(['y', 'n']);
        const status = await main({
            argv: [],
            validateManifest() {},
            createPrompt: () => prompt.prompt,
            runDeployCommand: deploy.command,
            runSfWithOutputCommand: createOrgInfoCommand(type)
        });

        assert.equal(status, 0);
        assert.equal(deploy.calls.length, 0);
        assert.deepEqual(prompt.getQuestions(), [
            'この接続組織で続行しますか？ [y/N]: ',
            `${label}です。メタデータ削除を実行してよろしいですか？ [y/N]: `
        ]);
        assert.equal(prompt.isClosed(), true);
    });
}

test('Sandboxでは環境別の追加確認なしでdry-run後に実削除する', async () => {
    const deploy = createDeployCommand([0, 0]);
    const prompt = createPrompt(['y']);
    const status = await main({
        argv: [],
        validateManifest() {
            return [{ type: 'ApexClass', fullName: 'OldClass' }];
        },
        createPrompt: () => prompt.prompt,
        runDeployCommand: deploy.command,
        runSfWithOutputCommand: createOrgInfoCommand('sandbox')
    });

    assert.equal(status, 0);
    assert.equal(deploy.calls.length, 2);
    assert.equal(deploy.calls[0].operation, deployOperations.DRY_RUN);
    assert.equal(deploy.calls[1].operation, deployOperations.DEPLOY);
    assert.deepEqual(prompt.getQuestions(), ['この接続組織で続行しますか？ [y/N]: ']);
});

test('dry-run後にaliasを別組織へ変更しても開始と監視は承認済みの接続ユーザーを使う', async () => {
    const approved = 'user@example.com';
    let aliasUsername = approved;
    const resolve = (value) => (value === 'test-org' ? aliasUsername : value);
    const targets = [];

    const status = await main({
        argv: [],
        validateManifest() {},
        createPrompt: () => createPrompt(['y']).prompt,
        runSfWithOutputCommand: createOrgInfoCommand(),
        async runDeployCommand({ deployArgs, targetOrg }) {
            targets.push([resolve(deployArgs[deployArgs.indexOf('--target-org') + 1]), resolve(targetOrg)]);
            aliasUsername = 'other@example.com';
            return 0;
        }
    });

    assert.equal(status, 0);
    assert.deepEqual(targets, [
        [approved, approved],
        [approved, approved]
    ]);
});

test('検査後に作業ツリーのmanifestが変わってもdry-runと実削除は同じ内容を使う', async (t) => {
    const project = fs.mkdtempSync(path.join(os.tmpdir(), 'destructive-test-'));
    t.after(() => fs.rmSync(project, { recursive: true, force: true }));
    fs.mkdirSync(path.join(project, 'manifest'));
    const packageFile = path.join(project, 'manifest/destructivePackage.xml');
    const changesFile = path.join(project, 'manifest/destructiveChanges.xml');
    const emptyPackage = '<Package>' + version + '</Package>';
    const changes =
        '<Package><types><members>OldClass</members><name>ApexClass</name></types>' + version + '</Package>';
    fs.writeFileSync(packageFile, emptyPackage);
    fs.writeFileSync(changesFile, changes);
    const contents = [];

    const status = await main({
        argv: [],
        repoRoot: project,
        createPrompt() {
            fs.writeFileSync(packageFile, emptyPackage.replace(sourceApiVersion, '65.0'));
            return createPrompt(['y']).prompt;
        },
        runSfWithOutputCommand: createOrgInfoCommand(),
        async runDeployCommand({ deployArgs }) {
            const readArg = (flag) =>
                fs.readFileSync(path.resolve(project, deployArgs[deployArgs.indexOf(flag) + 1]), 'utf8');
            contents.push([readArg('--manifest'), readArg('--post-destructive-changes')]);
            fs.writeFileSync(packageFile, emptyPackage.replace(sourceApiVersion, '66.0'));
            fs.writeFileSync(changesFile, changes.replace('OldClass', 'OtherClass'));
            return 0;
        }
    });

    assert.equal(status, 0);
    assert.deepEqual(contents, [
        [emptyPackage, changes],
        [emptyPackage, changes]
    ]);
});

test('dry-runが失敗した場合は実削除を実行しない', async () => {
    const deploy = createDeployCommand([1]);
    const prompt = createPrompt(['y']);
    const lines = [];
    const status = await main({
        argv: [],
        validateManifest() {
            return [{ type: 'ApexClass', fullName: 'OldClass' }];
        },
        createPrompt: () => prompt.prompt,
        runDeployCommand: deploy.command,
        runSfWithOutputCommand: createOrgInfoCommand('sandbox'),
        writeLine(message) {
            lines.push(message);
        }
    });

    assert.equal(status, 1);
    assert.equal(deploy.calls.length, 1);
    assert.equal(deploy.calls[0].operation, deployOperations.DRY_RUN);
    assert.deepEqual(lines, ['dry-runによるメタデータ削除の検証を開始します。']);
    assert.equal(prompt.isClosed(), true);
});

test('本番環境では1回の実行でdry-run後に実削除し、Apexテストを案内する', async () => {
    const deploy = createDeployCommand([0, 0]);
    const prompt = createPrompt(['y', 'y']);
    const lines = [];
    const status = await main({
        argv: [],
        validateManifest() {
            return [{ type: 'ApexClass', fullName: 'OldClass' }];
        },
        createPrompt: () => prompt.prompt,
        runDeployCommand: deploy.command,
        runSfWithOutputCommand: createOrgInfoCommand('production'),
        writeLine(message) {
            lines.push(message);
        }
    });
    const [dryRun, actual] = deploy.calls;
    const manifestDirectory = path.dirname(dryRun.deployArgs[4]);
    const deployArgs = [
        'project',
        'deploy',
        'start',
        '--manifest',
        path.join(manifestDirectory, 'destructivePackage.xml'),
        '--post-destructive-changes',
        path.join(manifestDirectory, 'destructiveChanges.xml'),
        '--target-org',
        'user@example.com'
    ];

    assert.equal(status, 0);
    assert.equal(deploy.calls.length, 2);
    assert.deepEqual(deploy.calls[0].deployArgs, deployArgs);
    assert.deepEqual(actual.deployArgs, deployArgs);
    assert.equal(fs.existsSync(manifestDirectory), false);
    assert.equal(deploy.calls[0].operation, deployOperations.DRY_RUN);
    assert.equal(deploy.calls[1].operation, deployOperations.DEPLOY);
    assert.deepEqual(prompt.getQuestions(), [
        'この接続組織で続行しますか？ [y/N]: ',
        '本番環境です。メタデータ削除を実行してよろしいですか？ [y/N]: '
    ]);
    assert.deepEqual(lines, [
        'dry-runによるメタデータ削除の検証を開始します。',
        'dry-runによるメタデータ削除の検証が成功しました。',
        'メタデータの実削除を開始します。',
        'メタデータの削除が完了しました。',
        '削除後の確認としてApexテストの実行を推奨します: npm run sf:test:apex'
    ]);
    assert.equal(prompt.isClosed(), true);
});

test('実削除が失敗した場合はApexテストを案内しない', async () => {
    const deploy = createDeployCommand([0, 1]);
    const prompt = createPrompt(['y']);
    const lines = [];
    const status = await main({
        argv: [],
        validateManifest() {
            return [{ type: 'ApexClass', fullName: 'OldClass' }];
        },
        createPrompt: () => prompt.prompt,
        runDeployCommand: deploy.command,
        runSfWithOutputCommand: createOrgInfoCommand('sandbox'),
        writeLine(message) {
            lines.push(message);
        }
    });

    assert.equal(status, 1);
    assert.equal(deploy.calls.length, 2);
    assert.equal(deploy.calls[0].operation, deployOperations.DRY_RUN);
    assert.equal(deploy.calls[1].operation, deployOperations.DEPLOY);
    assert.equal(deploy.calls[1].deployArgs.includes('--test-level'), false);
    assert.deepEqual(lines, [
        'dry-runによるメタデータ削除の検証を開始します。',
        'dry-runによるメタデータ削除の検証が成功しました。',
        'メタデータの実削除を開始します。'
    ]);
    assert.equal(prompt.isClosed(), true);
});

for (const phase of ['dry-run', 'transition', 'deploy']) {
    test(`${phase}で中断すると130を保持し、後続処理を開始しない`, async () => {
        const prompt = createPrompt(['y']);
        const calls = [];
        let interrupt;
        let unregistered = false;
        const lines = [];
        const status = await main({
            argv: [],
            validateManifest() {},
            createPrompt: () => prompt.prompt,
            runSfWithOutputCommand: createOrgInfoCommand(),
            registerInterrupt(handler) {
                interrupt = handler;
                return () => {
                    unregistered = true;
                };
            },
            async runDeployCommand(options) {
                calls.push(options);
                if (phase === 'transition') {
                    setImmediate(interrupt);
                    return 0;
                }
                if (options.operation === phase) {
                    interrupt();
                    assert.equal(options.signal.aborted, true);
                    return 130;
                }
                return 0;
            },
            writeLine: (line) => lines.push(line)
        });
        assert.equal(status, 130);
        assert.equal(calls.length, phase === 'deploy' ? 2 : 1);
        if (calls.length === 2) assert.equal(calls[0].signal, calls[1].signal);
        assert.equal(
            lines.some((line) => line.includes('削除が完了')),
            false
        );
        assert.equal(unregistered, true);
        assert.equal(prompt.isClosed(), true);
    });
}

for (const type of ['sandbox', 'production']) {
    test(`${type}の全承認が終わった後、dry-run開始前に入力を閉じる`, async () => {
        const prompt = createPrompt(['y', 'y']);
        let calls = 0;
        const status = await main({
            argv: [],
            validateManifest() {},
            createPrompt: () => prompt.prompt,
            runSfWithOutputCommand: createOrgInfoCommand(type),
            async runDeployCommand() {
                assert.equal(prompt.isClosed(), true);
                assert.equal(prompt.getQuestions().length, type === 'production' ? 2 : 1);
                calls++;
                return 0;
            },
            writeLine() {}
        });
        assert.equal(status, 0);
        assert.equal(calls, 2);
    });
}

test('コメントだけの対象・空要素の混在・不完全なXMLは拒否し、実際の対象だけを使う', () => {
    const type = '<types><members>Example</members><name>ApexClass</name></types>';
    const validate = (body) => {
        const source = '<Package>' + body + version + '</Package>';
        validateDestructiveManifest({ contents: source });
    };
    assert.throws(() => validate('<!--' + type + '-->'), /対象/);
    assert.throws(() => validate(type.replace('<name>', '<members/><name>')), /不正|解釈/);
    assert.throws(() => validate(type.replace('</types>', '')), /XML/);
    assert.throws(() => validate(type.replace('<name>', '<name>Other</name><name>')), /不正|解釈/);
    assert.doesNotThrow(() => validate(type + '<!--' + type.replace('Example', '*') + '-->'));
});

test('削除対象の数値文字参照を解決し、空白とワイルドカードを拒否する', () => {
    const validate = (member) =>
        validateDestructiveManifest({
            contents:
                '<Package><types><name>ApexClass</name><members>' +
                member +
                '</members></types>' +
                version +
                '</Package>'
        });
    for (const value of ['&#42;', '&#x2A;', 'A&#0042;', '&#32;', '<![CDATA[  ]]>']) {
        assert.throws(() => validate(value), /ワイルドカード|不正/);
    }
    assert.doesNotThrow(() => validate('A&amp;B'));
});

test('削除用通常manifestは同一APIバージョンだけを許可する', () => {
    const type = '<types><name>ApexClass</name><members>Example</members></types>';
    const contents = '<Package>' + type + version + '</Package>';
    const validate = (packageContents) => validateDestructiveManifest({ contents, packageContents });
    for (const source of [
        contents,
        '<Package/>',
        '<Package>',
        '<Other/>',
        '<Package>' + version.repeat(2) + '</Package>',
        '<Package><version>1.0</version></Package>'
    ]) {
        assert.throws(() => validate(source), /不正|version/);
    }
    const packageContents = '<Package><!--' + type + '-->' + version + '</Package>';
    assert.doesNotThrow(() => validate(packageContents));
    assert.throws(
        () => validateDestructiveManifest({ packageContents, contents: contents.replace(version, '') }),
        /version/
    );
});
