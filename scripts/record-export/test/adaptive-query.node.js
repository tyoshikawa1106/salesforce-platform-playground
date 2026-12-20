const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');
const { collectRecords, toCsv } = require('../internal/collector');
const { createCsvSpool } = require('../internal/csv-spool');
const { createQueryClient, RESPONSE_LIMIT } = require('../internal/query-client');
const ids = [3, 2, 1].map((n) => '001' + String(n).padStart(15, '0'));
const fields = ['Long', 'Name', 'Flag'].map((name) => ({ name, label: name, type: 'string', filterable: true }));
const data = ids.map((Id, i) => ({
    Id,
    CreatedDate: '2026-01-01T00:00:00Z',
    Long: `${i},"\r\n長文`,
    Name: `name-${i}`,
    Flag: false
}));
const quiet = () => {};
const response = (records) => ({ records, totalSize: records.length, done: true });
const error = (code) => Object.assign(new Error(code), { code });
function temp(t) {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'adaptive-test-'));
    t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
    return dir;
}
function composite(body, status = 200) {
    return { compositeResponse: [{ referenceId: 'records', httpStatusCode: status, body }] };
}

test('未知のAPIエラーでも元コードとHTTP診断を保持し、生本文は出力しない', async (t) => {
    for (const outerFailure of [false, true]) {
        const query = createQueryClient(
            temp(t),
            'test',
            async () => {
                const errors = [{ errorCode: 'UNEXPECTED_SERVER_ERROR', message: 'private-record-value' }];
                return outerFailure
                    ? { statusCode: 503, body: errors }
                    : {
                          statusCode: 200,
                          body: composite(errors, 500)
                      };
            },
            '/services/data/v67.0/sobjects/Account'
        );
        const check = (error) => {
            assert.equal(error.code, 'QUERY_FAILED');
            assert.match(error.diagnostic, /元エラーコード: UNEXPECTED_SERVER_ERROR/);
            assert.match(error.diagnostic, outerFailure ? /HTTP: 503/ : /検索HTTP: 500/);
            assert.match(error.diagnostic, /CLI終了コード: 0/);
            assert.match(error.diagnostic, /検索経過: \d+\.\d秒/);
            assert.ok(!error.message.includes('private-record-value'));
            assert.ok(!error.diagnostic.includes('private-record-value'));
            return true;
        };
        await assert.rejects(() => query('SELECT Id FROM Account LIMIT 1'), check);
    }
});

test('横型の途中CSVで長い行の部分書き込み後も複数行を順番に追記する', (t) => {
    const dir = temp(t);
    const output = path.join(dir, 'out.partial.csv');
    const spool = createCsvSpool(dir, fields, 'records', output);
    spool.activatePartial();
    const records = data.map((record, index) => (index === 1 ? { ...record, Long: '長文'.repeat(12000) } : record));
    for (const record of records) spool.append(record.Id, fields, record);
    const write = fs.writeSync;
    // 本文はバッファ境界をまたぎ、改行も 1 バイトずつ書き込む。
    const mock = t.mock.method(fs, 'writeSync', (fd, buffer, offset, length, position) =>
        write(fd, buffer, offset, Math.min(length, length === 2 ? 1 : 4096), position)
    );
    spool.publishPartial(ids);
    mock.mock.restore();
    assert.equal(fs.readFileSync(output, 'utf8'), toCsv({ fields, records }));
});

for (const failure of ['行の途中', '改行', '改行と切り戻し']) {
    test(`横型の途中CSVで${failure}に失敗しても同じ値を重複して追記しない`, (t) => {
        const dir = temp(t);
        const output = path.join(dir, 'out.partial.csv');
        const spool = createCsvSpool(dir, fields, 'records', output);
        spool.activatePartial();
        spool.append(ids[0], fields, data[0]);
        spool.publishPartial(ids);
        const first = fs.readFileSync(output, 'utf8');
        spool.append(ids[1], fields, data[1]);
        const write = fs.writeSync;
        // 本文または改行の一部を実際の末尾位置に書いてから失敗させる。
        const mock = t.mock.method(fs, 'writeSync', (fd, buffer, offset, length, position) => {
            assert.equal(position, fs.fstatSync(fd).size);
            if (failure === '行の途中' || buffer.toString('utf8', offset, offset + length) === '\r\n') {
                write(fd, buffer, offset, failure === '行の途中' ? 3 : 1, position);
                throw error('EIO');
            }
            return write(fd, buffer, offset, length, position);
        });
        if (failure === '改行と切り戻し') {
            const truncate = t.mock.method(fs, 'ftruncateSync', () => {
                throw error('ENOSPC');
            });
            assert.throws(() => spool.publishPartial(ids), /切り戻し/);
            truncate.mock.restore();
            mock.mock.restore();
            const failed = fs.readFileSync(output, 'utf8');
            assert.throws(() => spool.publishPartial(ids, true), /切り戻し/);
            assert.equal(fs.readFileSync(output, 'utf8'), failed);
            return;
        }
        assert.throws(() => spool.publishPartial(ids), { code: 'EIO' });
        mock.mock.restore();
        assert.equal(fs.readFileSync(output, 'utf8'), first);
        // 終了処理と同じ再試行で、改行を含む日本語の値も一度だけ出力する。
        spool.publishPartial(ids, true);
        assert.equal(fs.readFileSync(output, 'utf8'), toCsv({ fields, records: data.slice(0, 2) }, 'records'));
    });
}

test('サイズ・複雑さによる再分割後もIDと項目順で完全なCSVを生成する', async (t) => {
    const dir = temp(t),
        spool = createCsvSpool(dir, fields, 'records');
    const calls = [];
    const result = await collectRecords(
        { name: 'Account' },
        fields,
        { mode: 'records', recordLimit: 3 },
        async (soql) => {
            calls.push(soql);
            if (soql.startsWith('SELECT Id,CreatedDate'))
                return response(data.map(({ Id, CreatedDate }) => ({ Id, CreatedDate })));
            const requested = [...soql.matchAll(/'(001\d{15})'/g)].map((m) => m[1]);
            if (requested.length > 1) throw error('BUFFER_LIMIT');
            const names = soql.match(/^SELECT (.+) FROM/)[1].split(',');
            if (names.length > 3) throw error('QUERY_TOO_COMPLICATED');
            return response(
                data
                    .filter((row) => requested.includes(row.Id))
                    .reverse()
                    .map((row) => Object.fromEntries(names.map((name) => [name, row[name]])))
            );
        },
        quiet,
        spool.append
    );
    assert.equal(result.records.length, 0);
    assert.deepEqual(result.ids, ids);
    assert.ok(calls[1].includes('Id,Long,Name,Flag'));
    const output = path.join(dir, 'result.csv');
    spool.finish(result.ids, output);
    assert.equal(fs.readFileSync(output, 'utf8'), toCsv({ fields, records: data }, 'records'));
    assert.throws(() => spool.finish(result.ids, output), { code: 'EEXIST' });
    assert.equal(fs.readFileSync(output, 'utf8'), toCsv({ fields, records: data }, 'records'));
});

test('認証エラーと最小単位のサイズエラーは再分割し続けない', async () => {
    for (const code of ['AUTH_FAILED', 'INVALID_FIELD', 'CLI_TIMEOUT', 'BUFFER_LIMIT', 'QUERY_TOO_COMPLICATED']) {
        let count = 0;
        await assert.rejects(
            () =>
                collectRecords(
                    { name: 'Account' },
                    [fields[0]],
                    { mode: 'records', recordLimit: 1 },
                    async () => {
                        if (++count === 1) return response([data[0]]);
                        throw error(code);
                    },
                    quiet
                ),
            (e) => e.code === code
        );
        assert.equal(count, 2);
    }
});

test('CSV断片の欠落と順序違反を完成品として公開しない', (t) => {
    const dir = temp(t),
        spool = createCsvSpool(dir, fields, 'records');
    assert.throws(() => spool.append(ids[0], [fields[1]], data[0]), /順序/);
    spool.append(ids[0], [fields[0]], data[0]);
    assert.throws(() => spool.finish([ids[0]], path.join(dir, 'out.csv')), /揃って/);
    assert.equal(fs.existsSync(path.join(dir, 'out.csv')), false);
});

test('CompositeのPOST本文で検索しQuery Moreを重複なく取得する', async (t) => {
    const dir = temp(t),
        requests = [];
    const pages = [
        { records: [data[0]], totalSize: 2, done: false, nextRecordsUrl: '/services/data/v67.0/query/test-1' },
        { records: [data[1]], totalSize: 2, done: true }
    ];
    const query = createQueryClient(
        dir,
        'test-org',
        async (args) => {
            assert.deepEqual(args.slice(0, 4), ['api', 'request', 'rest', '/services/data/v67.0/composite']);
            assert.equal(args[args.indexOf('--method') + 1], 'POST');
            requests.push(JSON.parse(fs.readFileSync(args[args.indexOf('--body') + 1].slice(1), 'utf8')));
            assert.ok(!args.includes('--stream-to-file'));
            return { statusCode: 200, body: composite(pages.shift()) };
        },
        '/services/data/v67.0/sobjects/Account'
    );
    const soql = 'SELECT Id,Name FROM Account LIMIT 2';
    const result = await query(soql);
    assert.ok(requests[0].compositeRequest[0].url.startsWith('/services/data/v67.0/query/?q='));
    assert.equal(decodeURIComponent(requests[0].compositeRequest[0].url.split('?q=')[1]), soql);
    assert.equal(requests[1].compositeRequest[0].url, '/services/data/v67.0/query/test-1');
    assert.deepEqual(result.records, [data[0], data[1]]);
});

test('CompositeのHTTPエラー・不正ページ・不正JSONは安全に停止する', async (t) => {
    const dir = temp(t);
    for (const body of [
        composite([{ errorCode: 'QUERY_TOO_COMPLICATED', message: 'sensitive' }], 400),
        composite([{ errorCode: 'QUERY_TIMEOUT', message: 'sensitive' }], 400),
        composite([{ errorCode: 'OTHER', message: 'sensitive' }], 400),
        [{ errorCode: 'INVALID_SESSION_ID', message: 'sensitive' }],
        composite({ records: [data[0]], totalSize: 1, done: false, nextRecordsUrl: 'https://example.com' }),
        composite({ records: [], totalSize: 1, done: true }),
        'sensitive invalid JSON'
    ]) {
        const query = createQueryClient(
            dir,
            'test',
            async () => ({ statusCode: 200, body }),
            '/services/data/v67.0/sobjects/Account'
        );
        await assert.rejects(
            () => query('SELECT Id FROM Account'),
            (e) => !e.message.includes('sensitive') && typeof e.code === 'string'
        );
    }
});

test('複数ページの合計サイズ超過を分割処理へ渡す', async (t) => {
    const dir = temp(t);
    let calls = 0;
    const text = 'a'.repeat(RESPONSE_LIMIT / 32);
    const query = createQueryClient(
        dir,
        'test',
        async () => ({
            statusCode: 200,
            body: composite({
                records: [{ Id: String(++calls), Long__c: text }],
                totalSize: 33,
                done: false,
                nextRecordsUrl: `/services/data/v67.0/query/page-${calls}`
            })
        }),
        '/services/data/v67.0/sobjects/Account'
    );
    await assert.rejects(
        () => query('SELECT Id FROM Account'),
        (e) => e.code === 'BUFFER_LIMIT'
    );
});

test('プレビューの分割断片でも引用符・改行・元レコードと補完元を保持する', (t) => {
    const dir = temp(t),
        spool = createCsvSpool(dir, fields, 'record-fields-preview');
    const sources = new Map(fields.map((f, i) => [f.name, i === 1 ? ids[1] : ids[0]]));
    spool.append(ids[0], fields.slice(0, 1), data[0], sources, ids[0]);
    spool.append(ids[0], fields.slice(1), data[0], sources, ids[0]);
    const output = path.join(dir, 'preview.csv');
    spool.finish([ids[0]], output);
    assert.equal(
        fs.readFileSync(output, 'utf8'),
        toCsv({ fields, records: [data[0]], sources, latestId: ids[0] }, 'record-fields-preview')
    );
});

test('保存時の失敗をクエリ再試行にせずそのまま停止する', async () => {
    let calls = 0;
    await assert.rejects(
        () =>
            collectRecords(
                { name: 'Account' },
                fields,
                { mode: 'records', recordLimit: 1 },
                async () => {
                    calls++;
                    return response([data[0]]);
                },
                quiet,
                () => {
                    throw error('ENOSPC');
                }
            ),
        (e) => e.code === 'ENOSPC'
    );
    assert.equal(calls, 2);
});

test('DescribeのAPIバージョンが不明・不正なら検索を開始しない', () => {
    for (const url of [
        undefined,
        '',
        'https://example.com/services/data/v67.0/sobjects/User',
        '/services/data/v67.0/sobjects/User/../Account'
    ]) {
        assert.throws(() => createQueryClient('', 'test', () => assert.fail(), url), /APIバージョン/);
    }
});

test('補完は通常クエリを一項目ずつ実行し、失敗を次の項目へ波及させない', async (t) => {
    const dir = temp(t);
    let calls = 0;
    const query = createQueryClient(
        dir,
        'test',
        async (args, controls) => {
            const index = calls++;
            assert.deepEqual(args.slice(0, 2), ['data', 'query']);
            assert.equal(args[args.indexOf('--target-org') + 1], 'test');
            assert.equal(args[args.indexOf('--api-version') + 1], '67.0');
            assert.equal(controls.deadline, 12345 + index);
            assert.equal(
                fs.readFileSync(args[args.indexOf('--file') + 1], 'utf8'),
                `SELECT Id,F${index} FROM Account WHERE F${index} != NULL LIMIT 1`
            );
            if (index === 1) throw error('NETWORK_TIMEOUT');
            return response(index === 0 ? [] : [{ Id: ids[0], [`F${index}`]: 'value' }]);
        },
        '/services/data/v67.0/sobjects/Account'
    );
    const results = [];
    for (let i = 0; i < 5; i++) {
        const run = () =>
            query.supplement(`SELECT Id,F${i} FROM Account WHERE F${i} != NULL LIMIT 1`, { deadline: 12345 + i });
        if (i === 1) await assert.rejects(run, (e) => e.code === 'NETWORK_TIMEOUT');
        else results.push(await run());
    }
    assert.equal(calls, 5);
    assert.equal(results[0].totalSize, 0);
    assert.equal(results[3].records[0].F4, 'value');
    for (const invalid of [[], ['SELECT Id FROM Account LIMIT 1'], '', null])
        await assert.rejects(() => query.supplement(invalid));
    assert.equal(calls, 5);
});

test('縦型の途中CSVは全項目の未処理行から始まり、保存した項目の行だけ更新する', (t) => {
    const dir = temp(t),
        output = path.join(dir, 'preview.partial.csv');
    const spool = createCsvSpool(dir, fields, 'record-fields-preview', output);
    spool.activatePartial();
    const initial = fs.readFileSync(output, 'utf8');
    assert.equal((initial.match(/"未処理"/g) || []).length, fields.length);
    spool.append(ids[0], [fields[0]], data[0], new Map([[fields[0].name, ids[0]]]), ids[0]);
    spool.publishPartial([ids[0]], true);
    const updated = fs.readFileSync(output, 'utf8');
    assert.equal((updated.match(/"未処理"/g) || []).length, fields.length - 1);
    // 値内の改行をCSVのレコード境界として数えず、項目行の順序を検証する。
    assert.deepEqual(
        [...updated.matchAll(/^"(Long|Name|Flag)",/gm)].map((match) => match[1]),
        fields.map((field) => field.name)
    );
    assert.match(updated, /"取得成功"/);
    assert.throws(() => spool.finish([ids[0]], path.join(dir, 'complete.csv')), /揃って/);
});
