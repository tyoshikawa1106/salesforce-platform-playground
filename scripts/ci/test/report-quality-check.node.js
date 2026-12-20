// 実行コマンド: node --test scripts/ci/test/report-quality-check.node.js
// 用途: 定期品質チェックの失敗、継続失敗、復旧時のIssue操作を検証する。

const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const yaml = require('js-yaml');
const { formatJstTimestamp, main, reportCheck, runGh } = require('../report-quality-check');

const fixedDate = new Date('2026-08-22T07:00:00.000Z');
const baseContext = {
    actor: 'ci-actor',
    checkName: 'Nightly npm checks',
    now: () => fixedDate,
    runUrl: 'https://github.example/actions/runs/123',
    sha: 'abc123'
};

// GitHub CLIの引数を記録し、open Issue一覧だけ指定値で返す。
function createGhRecorder(openIssues = []) {
    const calls = [];

    return {
        calls,
        runGhCommand(args) {
            if (args[0] === 'api') return 'abc123';
            calls.push(args);
            return args[0] === 'issue' && args[1] === 'list' ? JSON.stringify(openIssues) : '';
        }
    };
}

test('夜間の監査と品質チェックは独立して実行し、失敗時も両結果を報告する', () => {
    const { jobs } = yaml.load(readFileSync(resolve(__dirname, '../../../.github/workflows/ci.yml'), 'utf8'));
    const { audit, npm, report } = jobs;
    assert.equal(audit.if, npm.if);
    assert.equal(audit.needs, undefined);
    assert.equal(npm.needs, undefined);
    assert.ok(!audit['continue-on-error']);
    const command = 'npm audit --audit-level=high';
    const auditStep = audit.steps.find((step) => step.run === command);
    assert.ok(auditStep && !auditStep['continue-on-error']);
    assert.ok(!npm.steps.some((step) => step.run?.startsWith('npm audit')));
    assert.ok(npm.steps.some((step) => step.run === 'npm run code-analyzer:ci'));
    assert.ok(npm.steps.some((step) => step.run?.startsWith('npm run test:unit')));
    assert.ok(report.needs.includes('audit') && report.needs.includes('npm'));
    assert.equal(report.if, 'always()');
    const { env } = report.steps.find((step) => step.run === 'node scripts/ci/report-quality-check.js');
    assert.equal(env.AUDIT_RESULT, '${{ needs.audit.result }}');
    assert.equal(env.NPM_RESULT, '${{ needs.npm.result }}');
});

test('監査失敗時に監査Issueを作成し、成功した品質チェックのIssueだけを閉じる', () => {
    const recorder = createGhRecorder([{ number: 42, title: 'CI: Nightly npm checksが失敗しています' }]);
    main({
        env: {
            GITHUB_REF: 'refs/heads/main',
            GITHUB_SHA: 'abc123',
            AUDIT_RESULT: 'failure',
            NPM_RESULT: 'success',
            WINDOWS_RESULT: 'skipped'
        },
        runGhCommand: recorder.runGhCommand
    });
    const changes = recorder.calls.filter((args) => args[1] !== 'list');
    assert.deepEqual(
        changes.map((args) => args.slice(1, 3)),
        [
            ['create', '--title'],
            ['comment', '42'],
            ['close', '42']
        ]
    );
    assert.equal(changes[0][3], 'CI: Nightly npm auditが失敗しています');
});

test('監査復旧時は監査Issueだけを閉じ、継続中の品質チェック障害には追記する', () => {
    const recorder = createGhRecorder([
        { number: 41, title: 'CI: Nightly npm auditが失敗しています' },
        { number: 42, title: 'CI: Nightly npm checksが失敗しています' }
    ]);
    main({
        env: {
            GITHUB_REF: 'refs/heads/main',
            GITHUB_SHA: 'abc123',
            AUDIT_RESULT: 'success',
            NPM_RESULT: 'failure',
            WINDOWS_RESULT: 'skipped'
        },
        runGhCommand: recorder.runGhCommand
    });
    const changes = recorder.calls.filter((args) => args[1] !== 'list');
    assert.deepEqual(
        changes.map((args) => args.slice(1, 3)),
        [
            ['comment', '41'],
            ['close', '41'],
            ['comment', '42']
        ]
    );
});

test('JST日時を固定形式で表示する', () => {
    assert.equal(formatJstTimestamp(fixedDate), '2026-08-22 16:00:00 JST');
    assert.equal(formatJstTimestamp(new Date('2026-08-21T15:00:00.000Z')), '2026-08-22 00:00:00 JST');
});

test('対象外の結果ではGitHub CLIを実行しない', () => {
    const recorder = createGhRecorder();

    for (const result of ['skipped', 'cancelled', undefined]) {
        reportCheck({ ...baseContext, result, runGhCommand: recorder.runGhCommand });
    }

    assert.deepEqual(recorder.calls, []);
});

test('初回失敗時はラベルと担当者を指定してIssueを作成する', () => {
    const recorder = createGhRecorder();

    main({
        env: {
            GITHUB_ACTOR: 'ci-actor',
            GITHUB_REF: 'refs/heads/main',
            GITHUB_SHA: 'abc123',
            NPM_RESULT: 'failure',
            RUN_URL: 'https://github.example/actions/runs/123',
            WINDOWS_RESULT: 'skipped'
        },
        now: () => fixedDate,
        runGhCommand: recorder.runGhCommand
    });
    assert.equal(recorder.calls.length, 2);

    assert.deepEqual(recorder.calls[0], [
        'issue',
        'list',
        '--state',
        'open',
        '--search',
        '"CI: Nightly npm checksが失敗しています" in:title',
        '--limit',
        '1000',
        '--json',
        'number,title'
    ]);
    assert.deepEqual(recorder.calls[1].slice(0, 4), [
        'issue',
        'create',
        '--title',
        'CI: Nightly npm checksが失敗しています'
    ]);
    assert.equal(recorder.calls[1].includes('bug'), true);
    assert.equal(recorder.calls[1].includes('area:testing'), true);
    assert.equal(recorder.calls[1].at(-1), 'ci-actor');

    const body = recorder.calls[1][recorder.calls[1].indexOf('--body') + 1];
    assert.match(body, /検知日時: 2026-08-22 16:00:00 JST/);
    assert.match(body, /対象コミット: `abc123`/);
    assert.match(body, /https:\/\/github\.example\/actions\/runs\/123/);
});

test('継続失敗時は同じタイトルのopen Issueへコメントする', () => {
    const recorder = createGhRecorder([
        { number: 42, title: 'CI: Nightly npm checksが失敗しています' },
        { number: 99, title: '別のIssue' }
    ]);

    reportCheck({ ...baseContext, result: 'failure', runGhCommand: recorder.runGhCommand });

    assert.equal(recorder.calls.length, 2);
    assert.deepEqual(recorder.calls[1].slice(0, 3), ['issue', 'comment', '42']);
});

test('成功時は同じタイトルのopen Issueへ復旧コメントを追加してクローズする', () => {
    const recorder = createGhRecorder([{ number: 42, title: 'CI: Nightly npm checksが失敗しています' }]);

    main({
        env: {
            GITHUB_ACTOR: 'ci-actor',
            GITHUB_REF: 'refs/heads/main',
            GITHUB_SHA: 'abc123',
            NPM_RESULT: 'success',
            RUN_URL: 'https://github.example/actions/runs/123',
            WINDOWS_RESULT: 'skipped'
        },
        now: () => fixedDate,
        runGhCommand: recorder.runGhCommand
    });

    assert.equal(recorder.calls.length, 3);
    assert.deepEqual(recorder.calls[1].slice(0, 3), ['issue', 'comment', '42']);
    assert.match(recorder.calls[1][4], /復旧確認日時: 2026-08-22 16:00:00 JST/);
    assert.deepEqual(recorder.calls[2], ['issue', 'close', '42', '--reason', 'completed']);
});

test('成功時に対応するopen Issueがなければ更新しない', () => {
    const recorder = createGhRecorder();

    reportCheck({ ...baseContext, result: 'success', runGhCommand: recorder.runGhCommand });

    assert.equal(recorder.calls.length, 1);
    assert.deepEqual(recorder.calls[0].slice(0, 2), ['issue', 'list']);
});

test('open Issue一覧がJSONでない場合は処理を中止する', () => {
    assert.throws(
        () => reportCheck({ ...baseContext, result: 'failure', runGhCommand: () => 'not-json' }),
        /open Issue一覧のJSONを解析できませんでした/
    );
});

test('GitHub CLIをshell経由なしで実行して標準出力を返す', () => {
    const output = runGh(['issue', 'list'], (command, args, options) => {
        assert.equal(command, 'gh');
        assert.deepEqual(args, ['issue', 'list']);
        assert.deepEqual(options, { encoding: 'utf8' });
        return { status: 0, stderr: '', stdout: '[]' };
    });

    assert.equal(output, '[]');
});

test('GitHub CLIの起動失敗と終了コードをエラーとして扱う', () => {
    assert.throws(
        () => runGh(['issue', 'list'], () => ({ error: new Error('not found'), status: null })),
        /GitHub CLIを開始できませんでした: not found/
    );
    assert.throws(
        () => runGh(['issue', 'list'], () => ({ status: 1, stderr: 'permission denied', stdout: '' })),
        /GitHub CLIが失敗しました: permission denied/
    );
});

for (const [ref, result] of [
    ['refs/heads/codex/fix', 'failure'],
    ['refs/tags/v1', 'success'],
    [undefined, 'failure']
]) {
    test(`main以外または不明なrefでは監視Issueを操作しない: ${ref}`, () => {
        main({
            env: { GITHUB_REF: ref, GITHUB_SHA: 'abc123', NPM_RESULT: result, WINDOWS_RESULT: result },
            runGhCommand: () => assert.fail('対象外のrefでGitHub CLIを実行した')
        });
    });
}

test('古いmainの成功も失敗も現在の障害Issueを変更しない', () => {
    for (const result of ['success', 'failure']) {
        const calls = [];
        main({
            env: { GITHUB_REF: 'refs/heads/main', GITHUB_SHA: 'older-commit', NPM_RESULT: result },
            runGhCommand(args) {
                calls.push(args);
                return 'newer-commit';
            }
        });
        assert.deepEqual(calls, [['api', 'repos/{owner}/{repo}/commits/main', '--jq', '.sha']]);
    }
});

test('現在のmainを確認できない場合はIssueを変更しない', () => {
    assert.throws(
        () =>
            main({
                env: { GITHUB_REF: 'refs/heads/main', GITHUB_SHA: 'abc123', NPM_RESULT: 'success' },
                runGhCommand() {
                    throw new Error('lookup failed');
                }
            }),
        /lookup failed/
    );
});

test('複数の報告失敗をまとめて通知し、最後のチェックも報告する', () => {
    const recorder = createGhRecorder();
    const env = {
        GITHUB_REF: 'refs/heads/main',
        GITHUB_SHA: 'abc123',
        AUDIT_RESULT: 'failure',
        NPM_RESULT: 'failure',
        WINDOWS_RESULT: 'failure'
    };
    assert.throws(
        () =>
            main({
                env,
                runGhCommand(args) {
                    if (args[1] === 'create' && !args[3].includes('Windows')) {
                        throw new Error('報告失敗');
                    }
                    return recorder.runGhCommand(args);
                }
            }),
        /Nightly npm audit：報告失敗\nNightly npm checks：報告失敗/
    );
    assert.equal(recorder.calls.at(-1)[3], 'CI: Weekly Windows script checksが失敗しています');
});

test('同名Issueの番号が不正なら障害と復旧のどちらでも書き込まない', () => {
    for (const result of ['failure', 'success']) {
        for (const number of [undefined, null, 0, -1, 1.5, '42', Number.MAX_SAFE_INTEGER + 1]) {
            const recorder = createGhRecorder([{ number, title: 'CI: Nightly npm checksが失敗しています' }]);
            assert.throws(
                () => reportCheck({ ...baseContext, result, runGhCommand: recorder.runGhCommand }),
                /Issue番号/
            );
            assert.deepEqual(
                recorder.calls.map((args) => args.slice(0, 2)),
                [['issue', 'list']]
            );
        }
    }
});
