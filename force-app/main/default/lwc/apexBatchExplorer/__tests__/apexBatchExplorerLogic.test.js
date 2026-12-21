import { filterByClass, scheduleTiming, buildCsv, displayRow, columnsFor } from '../apexBatchExplorerLogic';

describe('監査に提出するスケジュールとCSV', () => {
    it.each([
        ['0 0 2 * * ?', '毎日 02:00'],
        ['0 5 23 ? * MON-FRI *', '月〜金 23:05'],
        ['0 0 3 1 * ?', '毎月1日 03:00'],
        ['0 30 7 ? * SUN', '毎週日曜 07:30'],
        ['0 0 2 * * ? 2027', '0 0 2 * * ? 2027'],
        ['0 0/5 * * * ?', '0 0/5 * * * ?']
    ])('%s の実行タイミングを保つ', (expression, expected) => {
        expect(scheduleTiming(expression, '7')).toBe(expected);
    });
    it('単発の予約を定期実行と区別する', () => {
        expect(scheduleTiming(null, '9')).toBe('単発');
    });
    it('複数行・数式・日本語をExcelのセルに保持する', () => {
        const columns = [{ label: 'クラス', fieldName: 'name' }];
        const csv = buildCsv(columns, [{ name: '山,"田"\n部' }, { name: ' =1+1' }]);
        expect(csv).toBe('\uFEFF"クラス"\r\n"山,""田""\n部"\r\n"\' =1+1"\r\n');
    });
});

it('予約の次回予定は予約タイムゾーン、履歴の投入日時は利用者タイムゾーンで日付をまたぐ', () => {
    const instant = '2026-12-03T16:30:00Z';
    const slot = displayRow('schedule', { kind: '7', zone: 'Asia/Tokyo', nextFire: instant, state: 'PAUSED' }, 'UTC');
    const job = displayRow('history', { submitted: instant, state: 'Processing' }, 'UTC');
    expect(slot.nextFire).toBe('2026-12-04 01:30:00');
    expect(slot.state).toBe('一時停止');
    expect(job.submitted).toBe('2026-12-03 16:30:00');
    expect(job.completed).toBe('');
});

it.each(['schedule', 'batch', 'scheduler', 'history'])('%s は表示と CSV で同じ監査日時を使う', (tab) => {
    const created = '2026-01-01T19:00:00Z';
    const modified = '2026-02-01T20:00:00Z';
    const row = displayRow(tab, { created, submitted: created, modified }, 'Asia/Tokyo');
    const fieldName = tab === 'history' ? 'submitted' : 'created';
    const columns = columnsFor([{ fieldName, label: 'Created Date' }]);
    expect(columns[0].label).toBe('Created Date');
    expect(row[fieldName]).toBe('2026-01-02 04:00:00');
    expect(buildCsv(columns, [row])).toContain('"Created Date"');
    const expectedModified = ['batch', 'scheduler'].includes(tab) ? '2026-02-02 05:00:00' : modified;
    expect(row.modified).toBe(expectedModified);
});

it('異なる予約の現地時刻が同じでもタイムゾーンと種別はCSVだけに残す', () => {
    const columns = [
        { fieldName: 'zone', label: '予約タイムゾーン' },
        { fieldName: 'nextFire', label: '次回' },
        { fieldName: 'kind', label: '種別' }
    ];
    expect(columnsFor(columns, 'schedule')).toEqual([
        expect.objectContaining({ fieldName: 'nextFire', wrapText: false })
    ]);
    const rows = [
        displayRow('schedule', { zone: 'Asia/Tokyo', nextFire: '2026-12-13T00:00:00Z' }, 'UTC'),
        displayRow('schedule', { zone: 'America/New_York', nextFire: '2026-12-13T14:00:00Z' }, 'UTC')
    ];
    expect(rows[0].nextFire).toBe(rows[1].nextFire);
    const csv = buildCsv(columns, rows);
    expect(csv).toContain('"Asia/Tokyo","2026-12-13 09:00:00"');
    expect(csv).toContain('"America/New_York","2026-12-13 09:00:00"');
});

it('実行タイミングと元のCron式を別の列に表示し、式がない予約は空欄にする', () => {
    const columns = columnsFor([
        { fieldName: 'timing', label: '実行タイミング' },
        { fieldName: 'cron', label: 'Cron式' }
    ]);
    const rows = [
        displayRow('schedule', { kind: '7', cron: '0 0 9 ? * MON-FRI' }, 'UTC'),
        displayRow('schedule', { kind: '9', cron: null }, 'UTC')
    ];
    expect(rows[0]).toMatchObject({ timing: '月〜金 09:00', cron: '0 0 9 ? * MON-FRI' });
    const csv = buildCsv(columns, rows);
    expect(csv).toContain('"月〜金 09:00","0 0 9 ? * MON-FRI"');
    expect(csv).toContain('"単発",""');
});

it.each(['＝', '＋', '－', '＠', '　＝', ' +', '\t'])('文字列の先頭 %s を保護し、負数は変換しない', (prefix) => {
    const csv = buildCsv([{ label: '値', fieldName: 'value' }], [{ value: prefix + '1' }, { value: -1 }]);
    expect(csv.split('\r\n').slice(1, 3)).toEqual(['"\'' + prefix + '1"', '"-1"']);
});

it.each(['history', 'batch', 'scheduler'])('%s でクラス名の完全一致と部分一致を切り替える', (tab) => {
    const rows = [{ className: 'AccountBatch' }, { className: 'Other' }, { className: null }];
    expect(filterByClass(rows, tab, ' COUNT ', true)).toEqual([]);
    expect(filterByClass(rows, tab, ' COUNT ', false)).toEqual([rows[0]]);
    expect(filterByClass(rows, tab, ' accountBATCH ', true)).toEqual([rows[0]]);
    expect(filterByClass(rows, tab, ' ', false)).toEqual(rows);
});

it('クラス名や日時を含む列の幅はデータテーブルに委ねる', () => {
    const columns = columnsFor(
        ['className', 'codeLength', 'allowsCallouts', 'created'].map((fieldName) => ({ fieldName }))
    );
    expect(columns.every((column) => column.initialWidth === undefined && column.fixedWidth === undefined)).toBe(true);
});
