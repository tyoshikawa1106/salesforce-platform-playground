import {
    auditCsvFileName,
    historyColumnDefinitions,
    formatCsvPage,
    historyRow,
    matchPageBoundary,
    remainingMatchRecords,
    sameRecordIds
} from '../setupAuditTrailExplorerLogic';

jest.mock('@salesforce/i18n/timeZone', () => ({ default: 'Asia/Tokyo' }), { virtual: true });

it('対象月を保持し、利用者のタイムゾーンで出力日時を付ける', () => {
    expect(auditCsvFileName('SetupAuditTrailMonthly202610', new Date('2026-11-24T15:00:00.123Z'))).toBe(
        'SetupAuditTrailMonthly202610_20261125000000123.csv'
    );
});

it('escapes metadata labels that contain CSV separators', () => {
    const { columns, csvHeader } = historyColumnDefinitions({
        CreatedDate: 'Date',
        Username: 'User',
        ResponsibleNamespacePrefix: 'Namespace',
        Action: 'A, B',
        Display: 'C"D',
        Section: 'E\nF',
        DelegateUser: 'Delegate',
        Id: 'ID',
        CreatedById: 'Creator',
        SystemModstamp: 'Stamp',
        CreatedByContext: 'Context',
        CreatedByIssuer: 'Issuer'
    });
    expect(columns.every((column) => !column.wrapText && !column.hideDefaultActions && !column.fixedWidth)).toBe(true);
    expect(csvHeader).toBe('Date,User,Namespace,"A, B","C""D","E\nF",Delegate,ID,Creator,Stamp,Context,Issuer\n');
});

it.each([
    ['PermSetEntityPermChanged', 'Changed permission set Sample'],
    ['suOrgAdminLogin', null],
    [null, '本文'],
    [null, null]
])('keeps action and display independent when either value is missing', (Action, Display) => {
    expect(historyRow({ Action, Display })).toMatchObject({ Action, Display });
});

it('formats midnight and afternoon in local time and retains Unicode across line breaks', () => {
    const records = [
        { CreatedDate: '2026-11-17T15:01:02Z', Display: '日本語\rภาษาไทย\n続き' },
        {
            CreatedDate: '2026-11-18T14:03:04Z',
            Id: 'record',
            CreatedById: 'user',
            SystemModstamp: '2026-11-18T15:00:01Z',
            CreatedByContext: 'ctx',
            CreatedByIssuer: 'issuer'
        }
    ];
    expect(formatCsvPage(records)).toBe(
        '"2026/11/18 0:01:02 JST","","","","日本語\rภาษาไทย\n続き","","","","","","",""\n' +
            '"2026/11/18 23:03:04 JST","","","","","","","record","user","2026/11/19 0:00:01 JST","ctx","issuer"\n'
    );
});

it('keeps the source action and section in their original language', () => {
    const row = {
        CreatedDate: '2026-09-15T00:00:00Z',
        CreatedBy: { UserType: 'AutomatedProcess' },
        Action: 'PermSetEntityPermChanged',
        Display: 'Changed permission set Sample: Account object permissions were changed',
        Section: 'Manage Users'
    };
    expect(formatCsvPage([row])).toBe(
        '"2026/09/15 9:00:00 JST","","","PermSetEntityPermChanged","' +
            row.Display +
            '","Manage Users","","","","","",""\n'
    );
});

it.each([
    [{ Name: '表示名のみ' }, ''],
    [{ Username: 'auto', UserType: 'AutomatedProcess' }, 'auto'],
    [null, '']
])('preserves the recorded username and action for the table and CSV', (creator, username) => {
    const row = {
        CreatedDate: '2026-11-18T00:00:00Z',
        CreatedById: 'id',
        CreatedBy: creator,
        Display: '権限セット X を変更: Account オブジェクト権限を 参照',
        DelegateUser: 'Admin'
    };
    expect(historyRow(row)).toEqual({ ...row, displayedUser: creator?.Username });
    expect(formatCsvPage([row])).toBe(
        '"2026/11/18 9:00:00 JST","' + username + '","","","' + row.Display + '","","Admin","","id","","",""\n'
    );
});

describe('matched page boundaries', () => {
    const rows = ['c', 'b', 'a'].map((Id) => ({ Id, CreatedDate: 'same' }));
    const cursor = { nextId: 'source', nextTime: 'later' };

    it('resumes after the last displayed ID even on the final source page', () => {
        expect(matchPageBoundary(rows, 2, {})).toEqual({ next: { nextId: 'b', nextTime: 'same' }, probe: null });
    });

    it('probes ahead only when a full page ends at a source boundary', () => {
        expect(matchPageBoundary(rows, 3, cursor)).toEqual({ next: {}, probe: cursor });
        expect(matchPageBoundary(rows, 3, {})).toEqual({ next: {}, probe: null });
    });

    it('keeps collecting matches until the source is exhausted', () => {
        expect(matchPageBoundary(rows, 4, cursor)).toBeNull();
        expect(matchPageBoundary([], 4, cursor)).toBeNull();
        expect(matchPageBoundary([], 4, {})).toEqual({ next: {}, probe: null });
    });

    it.each([
        [[], [], true],
        [['a', 'b'], ['a', 'b'], true],
        [['a', 'b'], ['b', 'a'], false],
        [['a', 'b'], ['a', 'a'], false],
        [['a', 'b'], ['a'], false],
        [['a'], ['a', 'b'], false]
    ])('compares requested IDs %j with detail IDs %j', (ids, details, expected) => {
        expect(
            sameRecordIds(
                ids,
                details.map((Id) => ({ Id }))
            )
        ).toBe(expected);
    });
});

it('reuses only matches after the same ID and timestamp within the cached range', () => {
    const rows = ['b', 'a'].map((Id) => ({ Id, CreatedDate: 'same' }));
    const batch = { start: { nextId: 'c', nextTime: 'start' }, records: rows };
    expect(remainingMatchRecords(batch, batch.start)).toBe(rows);
    expect(remainingMatchRecords(batch, { nextId: 'b', nextTime: 'same' })).toEqual([rows[1]]);
    expect(remainingMatchRecords(batch, { nextId: 'a', nextTime: 'same' })).toEqual([]);
    expect(remainingMatchRecords(batch, { nextId: 'b', nextTime: 'other' })).toBeUndefined();
    expect(remainingMatchRecords(batch, {})).toBeUndefined();
});

it.each(['=1', '  +2', '-2', '@a,"b"\nc', '＝1', '＋2', '－2', '＠a,"b"\nc', '　＝1', '\ttext', '\rtext', '\ntext'])(
    'CSVの数式開始文字を保護して元の文字列を保持する %j',
    (value) => {
        const csv = formatCsvPage([{ Action: value, Display: -2, Section: null }]);
        expect(csv).toContain('"\'' + value.replace(/"/g, '""') + '","-2",""');
    }
);
