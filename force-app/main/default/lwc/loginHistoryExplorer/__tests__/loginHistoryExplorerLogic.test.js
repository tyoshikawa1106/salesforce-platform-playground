import { addToGroups, chartGroups, csvFilename, csvLine, displayRows, localTime, searchRequest, shiftMonth } from '../loginHistoryExplorerLogic';

jest.mock('@salesforce/i18n/timeZone', () => ({ default: 'Asia/Tokyo' }), { virtual: true });

it('uses the Salesforce timezone at the month boundary for dates and export names', () => {
    const date = new Date('2026-11-30T15:00:01.002Z');
    expect(localTime(date)).toBe('2026-12-01 00:00:01');
    expect(csvFilename('results', '2026-11', date)).toBe('LoginHistorySearchResults202611_20261201000001002.csv');
    expect(shiftMonth('2026-01', -1)).toBe('2025-12');
    expect(searchRequest('2026-12', { status: 'Success', userId: null }, 'fixed')).toEqual({ monthStart: '2026-12-01', cutoff: 'fixed', status: 'Success' });
});

it('aggregates pages independently of the list and uses the same local date for drilldown', () => {
    const totals = { day: new Map(), userId: new Map(), loginType: new Map(), status: new Map() };
    const page = { records: [{ UserId: 'a', LoginTime: '2026-11-30T15:00:00Z', LoginType: 'OAuth', Status: 'Success' }], usernames: { a: 'sample' } };
    addToGroups(totals, page);
    addToGroups(totals, page);
    const [users, days] = chartGroups(totals, { Username: 'ユーザー' });
    expect(users.rows[0]).toEqual({ label: 'sample', count: 2, filter: { userId: 'a' } });
    expect(days.rows[0].filter).toEqual({ day: '2026-12-01' });
    expect(displayRows({ ...page, usernames: {} })[0].Username).toBe('a');
    expect(csvLine({ Status: 'a,"b"\nc' })).toBe('"","","","a,""b""\nc","","","",""\n');
});
