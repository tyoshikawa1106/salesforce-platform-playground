// 実行コマンド: node --test scripts/setup/test/import-test-data-core.node.js
// 用途: テストデータ投入の引数、パス、plan、Apexソース構成を検証する。

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { parseArgs, prepareEntries, readPlan, resolveInsideRepo } = require('../internal/import-test-data-core');

// 実際のimport planとApexファイルをリポジトリルート基準で参照する。
const repoRoot = path.resolve(__dirname, '../../..');

test('CLI引数を型付きの設定へ変換する', () => {
    // すべての主要オプションを指定した解析結果を確認する。
    assert.deepEqual(parseArgs(['--dry-run', '--only', 'contacts', '--repeat', '2']), {
        defaultRepeat: null,
        dryRun: true,
        help: false,
        only: 'contacts',
        plan: 'scripts/setup/plans/import-test-data-plan.json',
        repeat: 2
    });
});

test('値が必要なCLIオプションを値なしで指定できない', () => {
    // 値なし、または次のオプションを値として扱わないことを確認する。
    assert.throws(() => parseArgs(['--plan']), /--planには値が必要です/);
    assert.throws(() => parseArgs(['--plan', '--dry-run']), /--planには値が必要です/);
});

test('Target OrgのCLI指定を拒否する', () => {
    assert.throws(() => parseArgs(['--target-org', 'test-org']), /未対応の引数が指定されました: --target-org/);
    assert.throws(() => parseArgs(['-o', 'test-org']), /未対応の引数が指定されました: -o/);
});

test('リポジトリ外のパスを拒否する', () => {
    // 親ディレクトリへ移動する相対パスが拒否されることを確認する。
    assert.throws(() => resolveInsideRepo(repoRoot, '../outside.apex'), /リポジトリ内のパスを指定してください/);
});

test('共通preambleと個別ソースを空行で区切り、周囲の空白を除いて合成する', () => {
    const sources = new Map([
        [path.join(repoRoot, 'preamble.apexpart'), '  Integer count = 1;\n'],
        [path.join(repoRoot, 'entry.apexpart'), '\ncount += 1;  ']
    ]);
    const [prepared] = prepareEntries({
        args: { defaultRepeat: null, only: 'sample', repeat: null },
        fileSystem: {
            existsSync: (file) => sources.has(file),
            readFileSync: (file) => sources.get(file)
        },
        plan: {
            preamble: 'preamble.apexpart',
            imports: [
                { label: 'sample', operation: 'apex', file: 'entry.apexpart' },
                { label: 'unselected', operation: 'apex', file: 'unread.apexpart' }
            ]
        },
        repoRoot
    });
    assert.deepEqual(prepared.sourcePaths, ['preamble.apexpart', 'entry.apexpart']);
    assert.equal(prepared.source, 'Integer count = 1;\n\ncount += 1;\n');
    assert.equal(prepared.repeatCount, 1);
});

test('実際のimport planの全entryを定義順に準備できる', () => {
    // 実際のplanに含まれるすべてのentryを準備する。
    const plan = readPlan({
        fileSystem: fs,
        planPath: 'scripts/setup/plans/import-test-data-plan.json',
        repoRoot
    });
    const preparedEntries = prepareEntries({
        args: {
            defaultRepeat: null,
            only: null,
            repeat: null
        },
        fileSystem: fs,
        plan,
        repoRoot
    });
    assert.deepEqual(
        preparedEntries.map(({ entry }) => entry.label),
        plan.imports.map(({ label }) => label)
    );
    for (const [index, entry] of plan.imports.entries()) {
        assert.deepEqual(
            preparedEntries[index].sourcePaths,
            entry.standalone ? [entry.file] : [plan.preamble, entry.file]
        );
    }
});

test('空の対象指定を全件投入として受け付けない', () => {
    for (const value of ['', '   ']) {
        assert.throws(() => parseArgs(['--only', value]), /--only/);
    }
});

test('繰り返し回数の丸め込みと安全な整数範囲外の指定を拒否する', () => {
    for (const option of ['--repeat', '--default-repeat']) {
        for (const value of ['9007199254740993', '1.0000000000000001', '0', '1e3']) {
            assert.throws(() => parseArgs([option, value]), /正の整数/);
        }
    }
    const args = parseArgs([]);
    const plan = readPlan({ fileSystem: fs, planPath: args.plan, repoRoot });
    for (const target of [plan.imports[0], plan]) {
        target.repeat = Number.MAX_SAFE_INTEGER + 1;
        assert.throws(() => prepareEntries({ args, fileSystem: fs, plan, repoRoot }), /正の整数/);
        delete target.repeat;
    }
});

test('後続entryのラベルや単独実行指定が不正ならplan読込時に停止する', () => {
    const first = { label: 'first', operation: 'apex', file: 'first.apex', standalone: true };
    for (const invalid of [{ label: 42 }, { label: '  ' }, { standalone: 'false' }, { repeat: null }]) {
        const imports = [first, { ...first, label: 'second', ...invalid }];
        const fileSystem = { readFileSync: () => JSON.stringify({ imports }) };
        assert.throws(() => readPlan({ fileSystem, repoRoot, planPath: 'plan.json' }), /label|standalone|正の整数/);
    }
});
