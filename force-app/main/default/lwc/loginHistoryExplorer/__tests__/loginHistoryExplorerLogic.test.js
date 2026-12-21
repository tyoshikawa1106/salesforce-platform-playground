import {
    addToGroups,
    chartGroups,
    columnsFor,
    csvFilename,
    csvLine,
    displayRow,
    localTime,
    searchRequest,
    shiftMonth
} from '../loginHistoryExplorerLogic';

jest.mock('@salesforce/i18n/timeZone', () => ({ default: 'Asia/Tokyo' }), { virtual: true });

it('uses the Salesforce timezone at the month boundary for dates and export names', () => {
    const date = new Date('2026-11-30T15:00:01.002Z');
    expect(localTime(date)).toBe('2026-12-01 00:00:01');
    expect(csvFilename('results', '2026-11', date)).toBe('LoginHistorySearchResults202611_20261201000001002.csv');
    expect(shiftMonth('2026-01', -1)).toBe('2025-12');
    expect(searchRequest('2026-12', { status: 'Success', userId: null }, 'fixed')).toEqual({
        monthStart: '2026-12-01',
        cutoff: 'fixed',
        status: 'Success'
    });
});

it('aggregates pages independently of the list and uses the same local date for drilldown', () => {
    const totals = { day: new Map(), userId: new Map(), loginType: new Map(), status: new Map(), sourceIp: new Map() };
    const page = {
        records: [
            {
                UserId: 'a',
                LoginTime: '2026-11-30T15:00:00Z',
                LoginType: 'OAuth',
                Status: 'Success',
                SourceIp: '192.0.2.8'
            }
        ],
        usernames: { a: 'sample' }
    };
    addToGroups(totals, page);
    addToGroups(totals, page);
    const groups = chartGroups(totals, { Username: 'ユーザー', SourceIp: 'アクセス元 IP' });
    const [users, days] = groups;
    expect(groups.find((group) => group.key === 'sourceIp')).toEqual({
        key: 'sourceIp',
        title: 'アクセス元 IP',
        rows: [{ label: '192.0.2.8', count: 2, filter: { sourceIp: '192.0.2.8' } }]
    });
    expect(users.rows[0]).toEqual({ label: 'sample', count: 2, filter: { userId: 'a' } });
    expect(days.rows[0].filter).toEqual({ day: '2026-12-01' });
    expect(displayRow(page.records[0]).UserId).toBe('a');
});

it('uses the same native fields for the table, CSV headers and values including false and blank', () => {
    const labels = {
        OptionsIsPost: 'POST',
        Status: '状況',
        Id: 'ID',
        ForwardedForIp: '転送元',
        FutureField: '追加項目'
    };
    const columns = columnsFor(labels);
    expect(columns.every((column) => !column.wrapText && !column.hideDefaultActions && !column.fixedWidth)).toBe(true);
    const fields = columns.map((column) => column.fieldName);
    expect(fields).toEqual(['Status', 'ForwardedForIp', 'OptionsIsPost', 'Id', 'FutureField']);
    expect(csvLine(labels, fields)).toBe('"状況","転送元","POST","ID","追加項目"\n');
    expect(csvLine({ Id: 'row', Username: 'other object', OptionsIsPost: false, Status: 'a,"b"\nc' }, fields)).toBe(
        '"a,""b""\nc","","false","row",""\n'
    );
});

it.each(['=1', '  +2', '-2', '@a,"b"\nc', '＝1', '＋2', '－2', '＠a,"b"\nc', '　＝1', '\ttext', '\rtext', '\ntext'])(
    'CSVの数式開始文字を保護して元の文字列を保持する %j',
    (value) => {
        expect(csvLine({ value, amount: -2, blank: null }, ['value', 'amount', 'blank'])).toBe(
            '"\'' + value.replace(/"/g, '""') + '","-2",""\n'
        );
    }
);
