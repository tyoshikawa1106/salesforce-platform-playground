// 未完了ToDo削除で実行ユーザーの共有範囲と操作権限を適用する箇所を検査する。
const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');

function readClass(name) {
    return readFileSync(resolve(__dirname, '../../../force-app/main/default/classes', name + '.cls'), 'utf8')
        .replace(/\/\*[\s\S]*?\*\/|\/\/[^\n]*/g, '')
        .replace(/\s+/g, ' ');
}

const selector = readClass('TaskCleanupBatchSelector');
const batch = readClass('TaskCleanupBatch');

test('未完了ToDoの候補取得と削除直前の照会に実行ユーザーの権限を適用する', () => {
    assert.match(selector, /with sharing class TaskCleanupBatchSelector\b/i);
    for (const method of ['getCandidates', 'getDeletableTasks']) {
        const body = selector.split(method + '(')[1]?.split(' public ')[0] ?? '';
        const queries = body.match(/\[ *SELECT [^\]]+\]/gi) ?? [];
        assert.equal(queries.length, 1, method);
        assert.match(queries[0], / FROM Task .* WITH USER_MODE\b/i, method);
    }
});

test('未完了ToDoの削除には再照会したレコードと実行ユーザーの削除権限を使う', () => {
    assert.match(batch, /with sharing class TaskCleanupBatch\b/i);
    assert.match(
        batch,
        /List<Task> (\w+) = this\.selector\.getDeletableTasks\(scope, this\.cutoffExclusive\); .*delete as user \1;/i
    );
});
