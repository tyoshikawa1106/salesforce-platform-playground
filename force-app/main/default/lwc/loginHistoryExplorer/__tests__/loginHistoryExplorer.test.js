import { createElement } from 'lwc';
import Explorer from 'c/loginHistoryExplorer';
import ExportModal from 'c/setupAuditTrailExportModal';
import initialize from '@salesforce/apex/LoginHistoryExplorerController.initialize';
import load from '@salesforce/apex/LoginHistoryExplorerController.load';
import searchEvents from '@salesforce/apex/LoginHistoryExplorerController.searchEvents';
import countMatches from '@salesforce/apex/LoginHistoryExplorerController.countMatches';

jest.mock('@salesforce/apex/LoginHistoryExplorerController.searchEvents', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/LoginHistoryExplorerController.initialize', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/LoginHistoryExplorerController.load', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/LoginHistoryExplorerController.countMatches', () => ({ default: jest.fn() }), { virtual: true });

const cutoff = '2026-11-01T12:00:00Z';
const labels = Object.fromEntries(['Id', 'UserId', 'LoginTime', 'Status', 'LoginType', 'Browser', 'Platform', 'SourceIp', 'Application'].map(field => [field, field]));
const row = { Id: 'first', UserId: 'user', LoginTime: cutoff, Status: 'Success' };
const page = { cutoff, records: [row], usernames: { user: 'sample' } };
const flush = () => new Promise(resolve => require('timers').setImmediate(resolve));
const mount = () => document.body.appendChild(createElement('c-login-history-explorer', { is: Explorer }));
const button = (root, label) => [...root.querySelectorAll('lightning-button')].find(element => element.label === label);
const eventSearchButton = root => button([...root.querySelectorAll('lightning-tab')].find(tab => tab.value === 'investigation'), '検索');

beforeEach(() => {
    initialize.mockReset().mockResolvedValue({ cutoff, labels });
    load.mockReset().mockResolvedValue(page);
    countMatches.mockReset();
    searchEvents.mockReset().mockResolvedValue({ events: [], cutoff });
});
afterEach(() => {
    document.body.replaceChildren();
    jest.restoreAllMocks();
});

it('keeps history and exports closed until access is confirmed and allows retry', async () => {
    initialize.mockRejectedValueOnce({ body: { message: 'ログイン履歴の監視権限が必要です。' } });
    const root = mount().shadowRoot;
    await flush();
    expect(root.querySelector('[role="alert"]').textContent).toContain('監視権限');
    expect(load).not.toHaveBeenCalled();
    expect(root.querySelector('[data-period]')).toBeNull();
    button(root, '再読み込み').click();
    await flush();
    expect(root.querySelector('lightning-datatable').data[0].UserId).toBe('user');
    await expect(root.host).toBeAccessible();
});

it('pages by time and id, and ignores a late response from another month', async () => {
    load.mockResolvedValueOnce({ ...page, nextId: 'first', nextTime: cutoff });
    const root = mount().shadowRoot;
    await flush();
    let finish;
    load.mockImplementationOnce(() => new Promise(resolve => { finish = resolve; }));
    button(root, '次へ').click();
    expect(JSON.parse(load.mock.lastCall[0].request)).toMatchObject({ cutoff, nextTime: cutoff, nextId: 'first' });
    button(root, '前月').click();
    await flush();
    finish({ ...page, records: [] });
    await flush();
    expect(root.querySelector('lightning-datatable').data).toHaveLength(1);
    expect(button(root, '前へ')).toBeUndefined();
});

it('opens the selected analysis group as a history search', async () => {
    const root = mount().shadowRoot;
    await flush();
    const analysis = [...root.querySelectorAll('lightning-tab')].find(tab => tab.value === 'analysis');
    analysis.dispatchEvent(new CustomEvent('active'));
    await flush();
    const chart = root.querySelector('c-setup-audit-trail-chart');
    chart.shadowRoot.querySelector('button[aria-label="Success 1件"]').click();
    await flush();
    expect(JSON.parse(load.mock.lastCall[0].request)).toMatchObject({ cutoff, status: 'Success' });
});

it('uses applied filters and checks the confirmed count before saving a results export', async () => {
    const root = mount().shadowRoot;
    await flush();
    const modal = jest.spyOn(ExportModal, 'open').mockResolvedValue(undefined);
    button(root, '検索結果をCSV出力').click();
    const options = modal.mock.lastCall[0];
    countMatches.mockResolvedValue(2);
    const selection = await options.prepareSelection();
    expect(JSON.parse(countMatches.mock.lastCall[0].request)).toMatchObject({ cutoff });
    const progress = jest.fn();
    await expect(options.buildFile(selection, () => true, progress)).rejects.toThrow('件数が変わりました');
    expect(progress).toHaveBeenCalledWith(1);
});

it('drops responses received after disconnect and recovers from temporary list failures', async () => {
    let reject;
    load.mockImplementationOnce(() => new Promise((resolve, fail) => { reject = fail; }));
    const element = mount();
    await flush();
    element.remove();
    load.mockRejectedValueOnce(new Error('temporary'));
    document.body.appendChild(element);
    await flush();
    reject({ body: { message: 'ログイン履歴の監視権限が必要です。' } });
    await flush();
    expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('履歴を取得できません');
    button(element.shadowRoot, '検索').click();
    await flush();
    expect(element.shadowRoot.querySelector('lightning-datatable')).toBeTruthy();
});

it('skips empty status batches and counts matching pages before exporting', async () => {
    const root = mount().shadowRoot;
    await flush();
    const status = root.querySelector('[data-field="status"]');
    status.click();
    await flush();
    root.querySelector('[role="option"][data-value="Success"]').click();
    const emptyBatch = { ...page, records: [], nextId: 'boundary', nextTime: cutoff };
    load.mockResolvedValueOnce(emptyBatch).mockResolvedValueOnce(page);
    button(root, '検索').click();
    await flush();
    expect(JSON.parse(load.mock.lastCall[0].request)).toMatchObject({ nextId: 'boundary', status: 'Success', cutoff });
    expect(root.querySelector('lightning-datatable').data[0].Id).toBe('first');
    const modal = jest.spyOn(ExportModal, 'open').mockResolvedValue(undefined);
    button(root, '検索結果をCSV出力').click();
    const options = modal.mock.lastCall[0];
    load.mockResolvedValueOnce(emptyBatch).mockResolvedValueOnce(page);
    const selection = await options.prepareSelection(() => true);
    expect(selection).toEqual({ count: 1 });
    expect(countMatches).not.toHaveBeenCalled();
    const progress = jest.fn();
    await options.buildFile(selection, () => true, progress);
    expect(progress).toHaveBeenLastCalledWith(1);
});

it.each([['month', 'CSV出力'], ['all', 'CSV出力 (全期間)']])('uses the login history subject for %s and stops a canceled export', async (period, label) => {
    const root = mount().shadowRoot;
    await flush();
    const modal = jest.spyOn(ExportModal, 'open').mockResolvedValue(undefined);
    expect(button(root, 'CSV出力 (全期間)')).toBeUndefined();
    if (period === 'all') {
        root.querySelector('lightning-button-menu').dispatchEvent(new CustomEvent('select', { detail: { value: 'all' } }));
    } else {
        button(root, label).click();
    }
    const options = modal.mock.lastCall[0];
    expect(options.exportSubject).toContain('ログイン履歴');
    load.mockResolvedValueOnce({ ...page, nextId: 'next', nextTime: cutoff });
    let active = true;
    const progress = jest.fn(() => { active = false; });
    load.mockClear();
    await options.buildFile(undefined, () => active, progress);
    const query = JSON.parse(load.mock.lastCall[0].request);
    expect(Boolean(query.allHistory)).toBe(period === 'all');
    expect(load).toHaveBeenCalledTimes(1);
});

it('ページ取得の複数理由をヘッダー直下の1枠にまとめ、同じ境界で再試行する', async () => {
    load.mockResolvedValueOnce({ ...page, nextId: 'first', nextTime: cutoff });
    const root = mount().shadowRoot;
    await flush();
    const reasons = ['理由1', '理由2', '理由3', '理由4', '理由5', '理由6', '理由1'];
    load.mockRejectedValueOnce({ body: reasons.map(message => ({ message })) });
    button(root, '次へ').click();
    await flush();
    expect(root.querySelectorAll('[role="alert"]')).toHaveLength(1);
    const alert = root.querySelector('header').nextElementSibling;
    expect(alert.getAttribute('role')).toBe('alert');
    expect(alert.classList.contains('slds-scoped-notification')).toBe(true);
    expect([...alert.querySelectorAll('li')].map(line => line.textContent)).toEqual(reasons.slice(0, 5));
    expect(alert.textContent).toContain('全6件');
    const failed = load.mock.lastCall[0];
    button(root, '再試行').click();
    await flush();
    expect(load.mock.lastCall[0]).toEqual(failed);
    expect(root.querySelector('[role="alert"]')).toBeNull();
});

it('分析の内部例外は操作別の案内に変換し、履歴タブでは非表示にする', async () => {
    const root = mount().shadowRoot;
    await flush();
    load.mockRejectedValueOnce({ body: { exceptionType: 'System.QueryException', message: 'internal-query' } });
    const [list, analysis] = root.querySelectorAll('lightning-tab');
    analysis.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(root.querySelector('[role="alert"]').textContent).toContain('分析を取得できませんでした');
    expect(root.textContent).not.toContain('internal-query');
    list.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(root.querySelector('[role="alert"]')).toBeNull();
});


it.each(['day', 'username', 'status', 'sourceIp', 'loginKey', 'sessionKey', 'country', 'application', 'browser', 'platform'])('調査条件 %s を単独で検索し、空のページの続きも表示する', async field => {
    const root = mount().shadowRoot;
    await flush();
    const tab = [...root.querySelectorAll('lightning-tab')].find(item => item.value === 'investigation');
    tab.dispatchEvent(new CustomEvent('active'));
    const input = root.querySelector('[data-event-field="' + field + '"]');
    const value = field === 'day' ? '2026-11-01' : 'sample';
    input.value = value;
    input.dispatchEvent(new CustomEvent('change', { detail: { value } }));
    await flush();
    searchEvents.mockResolvedValueOnce({ events: [], cutoff, nextTime: cutoff, eventIdentifier: 'cursor' })
        .mockResolvedValueOnce({ events: [{ EventIdentifier: 'E1', LoginKey: 'sample' }], cutoff });
    eventSearchButton(root).click();
    await flush();
    const request = JSON.parse(searchEvents.mock.lastCall[0].request);
    expect({ ...request, ...request.eventFilter }).toMatchObject({ [field]: value, eventTime: cutoff, eventIdentifier: 'cursor' });
    expect(tab.querySelector('lightning-datatable').data[0].EventIdentifier).toBe('E1');
    expect(button(root, 'CSV出力')).toBeUndefined();
});

it('イベント調査の見出しは月の履歴件数を表示し、月変更前のイベント応答は破棄する', async () => {
    const root = mount().shadowRoot;
    await flush();
    const tab = () => [...root.querySelectorAll('lightning-tab')].find(item => item.value === 'investigation');
    let finish;
    searchEvents.mockImplementationOnce(() => new Promise(resolve => { finish = resolve; }));
    tab().dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(root.querySelector('h2').textContent).toContain('（1件）');
    button(root, '前月').click();
    await flush();
    expect(JSON.parse(searchEvents.mock.lastCall[0].request).eventFilter).toEqual({});
    expect(root.querySelector('h2').textContent).toContain('（1件）');
    expect(tab().textContent).toContain('この月に記録されたログインイベントはありません。');
    finish({ events: [{ EventIdentifier: 'old' }], cutoff });
    await flush();
    expect(tab().querySelector('lightning-datatable')).toBeNull();
    searchEvents.mockResolvedValueOnce({ events: [{ EventIdentifier: 'A' }, { EventIdentifier: 'B' }], cutoff });
    button(root, '次月').click();
    await flush();
    expect(root.querySelector('h2').textContent).toContain('（1件）');
    expect(tab().querySelector('lightning-datatable').data).toHaveLength(2);
    eventSearchButton(root).click();
    await flush();
    expect(tab().querySelector('lightning-datatable').data).toHaveLength(2);
});

it('条件なしのイベント検索はヘッダーにエラーを1件表示し、日付を指定すれば検索できる', async () => {
    const root = mount().shadowRoot;
    await flush();
    const tab = [...root.querySelectorAll('lightning-tab')].find(item => item.value === 'investigation');
    tab.dispatchEvent(new CustomEvent('active'));
    const submit = eventSearchButton(root);
    expect(submit.disabled).toBeFalsy();
    const before = searchEvents.mock.calls.length;
    submit.click();
    await flush();
    expect(searchEvents.mock.calls).toHaveLength(before);
    expect(root.querySelectorAll('[role="alert"]')).toHaveLength(1);
    expect(root.querySelector('[role="alert"]').textContent).toContain('検索条件を1つ以上指定してください。');
    expect(button(root, '再試行')).toBeUndefined();
    root.querySelector('[data-event-field="day"]').dispatchEvent(new CustomEvent('change', { detail: { value: '2026-11-01' } }));
    searchEvents.mockResolvedValueOnce({ events: [], cutoff });
    submit.click();
    await flush();
    expect(JSON.parse(searchEvents.mock.lastCall[0].request)).toMatchObject({ day: '2026-11-01', eventFilter: {} });
    expect(root.querySelector('[role="alert"]')).toBeNull();
    expect(root.querySelector('h2').textContent).toContain('（1件）');
});

it('調査日付を消してユーザー名で再検索したとき、空の日付をApexへ渡さない', async () => {
    const root = mount().shadowRoot;
    await flush();
    const day = root.querySelector('[data-event-field="day"]');
    day.dispatchEvent(new CustomEvent('change', { detail: { value: '2026-11-01' } }));
    day.dispatchEvent(new CustomEvent('change', { detail: { value: '' } }));
    const user = root.querySelector('[data-event-field="username"]');
    user.value = ' sample ';
    user.dispatchEvent(new CustomEvent('change'));
    searchEvents.mockResolvedValueOnce({ events: [], cutoff });
    await flush();
    eventSearchButton(root).click();
    expect(JSON.parse(searchEvents.mock.lastCall[0].request).eventFilter).toEqual({ username: 'sample' });
});

it('履歴から関連するイベントを調査し、照会失敗を0件と区別する', async () => {
    const root = mount().shadowRoot;
    await flush();
    searchEvents.mockRejectedValueOnce({ body: { message: 'イベントの参照権限を確認してください。' } });
    root.querySelector('lightning-datatable').dispatchEvent(new CustomEvent('rowaction', { detail: { row } }));
    await flush();
    expect(JSON.parse(searchEvents.mock.lastCall[0].request)).toMatchObject({ eventFilter: { loginHistoryId: row.Id } });
    expect(root.querySelector('[role="alert"]').textContent).toContain('参照権限');
    expect(root.textContent).not.toContain('該当するログインイベントはありません');
});
it('0件の場合は条件変更を案内しページ操作を隠す', async () => {
    load.mockResolvedValueOnce({ ...page, records: [] });
    const root = mount().shadowRoot;
    await flush();
    expect(root.querySelector('[role="status"]').textContent).toContain('対象月または検索条件を変更');
    expect(button(root, '次へ')).toBeUndefined();
    expect(root.querySelector('[role="alert"]')).toBeNull();
});

it('履歴を月の件数・連番・日付選択付きで表示し、直接一致がない場合は別条件で候補を照合する', async () => {
    load.mockResolvedValueOnce({ ...page, records: [{ ...row, SourceIp: '192.0.2.1' }] });
    const root = mount().shadowRoot;
    await flush();
    expect(root.querySelector('header lightning-icon').iconName).toBe('standard:record_update');
    expect(root.querySelector('h2').textContent).toContain('月（1件）');
    expect(root.querySelector('[data-field="day"]').options[0].label).toBe('すべて');
    const table = root.querySelector('lightning-datatable');
    expect(table.showRowNumberColumn).toBe(true);
    searchEvents.mockResolvedValue({ events: [], cutoff });
    table.dispatchEvent(new CustomEvent('rowaction', { detail: { row: table.data[0] } }));
    await flush();
    expect(root.textContent).toContain('選択した履歴IDに紐づく');
    button(root, '同じユーザー・IPの前後1分を調べる').click();
    await flush();
    expect(JSON.parse(searchEvents.mock.lastCall[0].request)).toMatchObject({
        eventFilter: { nearTime: cutoff }, userId: row.UserId, sourceIp: '192.0.2.1'
    });
    expect(root.textContent).toContain('同じユーザー・IPの前後1分に候補はありません');
});

it.each(['month', 'all', 'results'])('確認後に %s の範囲と内容で保存リンクを起動する', async period => {
    const root = mount().shadowRoot;
    await flush();
    countMatches.mockResolvedValue(1);
    jest.spyOn(ExportModal, 'open').mockImplementation(async options => {
        expect(options.label).toBe('CSV出力');
        const selection = period === 'results' ? await options.prepareSelection(() => true) : undefined;
        await options.buildFile(selection, () => true, jest.fn());
        return true;
    });
    const link = root.querySelector('a[data-download]');
    const save = jest.spyOn(link, 'click').mockImplementation(() => {});
    const previous = Object.getOwnPropertyDescriptor(URL, 'createObjectURL');
    const makeUrl = jest.fn(() => 'blob:sample');
    Object.defineProperty(URL, 'createObjectURL', { configurable: true, value: makeUrl });
    try {
        if (period === 'all') {
            root.querySelector('lightning-button-menu').dispatchEvent(new CustomEvent('select', { detail: { value: 'all' } }));
        } else {
            root.querySelector('[data-period="' + period + '"]').click();
        }
        await flush();
        expect(save).toHaveBeenCalledTimes(1);
        expect(link.download).toMatch(/^LoginHistory.*[.]csv$/);
        const bytes = await new Promise(resolve => {
            const reader = new FileReader();
            reader.onload = () => resolve(new Uint8Array(reader.result));
            reader.readAsArrayBuffer(makeUrl.mock.calls[0][0]);
        });
        expect(Array.from(bytes.slice(0, 3))).toEqual([239, 187, 191]);
        expect(Buffer.from(bytes).toString('utf8')).toContain('"user"');
    } finally {
        if (previous) Object.defineProperty(URL, 'createObjectURL', previous);
        else delete URL.createObjectURL;
        // jsdomにはブラウザーのBlob URL解放機能がないため、切断時だけ補う。
        const revoke = Object.getOwnPropertyDescriptor(URL, 'revokeObjectURL');
        Object.defineProperty(URL, 'revokeObjectURL', { configurable: true, value: jest.fn() });
        root.host.remove();
        if (revoke) Object.defineProperty(URL, 'revokeObjectURL', revoke);
        else delete URL.revokeObjectURL;
    }
});

it('月の移動でその履歴のCSV確認だけを閉じ、次の月から再出力できる', async () => {
    const root = mount().shadowRoot;
    await flush();
    let finish;
    const modal = jest.spyOn(ExportModal, 'open').mockImplementation(() => new Promise(resolve => { finish = resolve; }));
    button(root, 'CSV出力').click();
    const signal = modal.mock.lastCall[0].ownerSignal;
    const close = jest.fn(() => finish());
    signal.addEventListener('abort', close);
    button(root, '前月').click();
    await flush();
    expect(signal.aborted).toBe(true);
    expect(close).toHaveBeenCalledTimes(1);
    modal.mockResolvedValue(undefined);
    button(root, 'CSV出力').click();
    expect(modal.mock.lastCall[0].ownerSignal.aborted).toBe(false);
});

it('月内の全ページから選んだ候補だけを適用し、別の月の候補を破棄する', async () => {
    load.mockResolvedValueOnce({ ...page, nextId: 'first', nextTime: cutoff });
    const root = mount().shadowRoot;
    await flush();
    const status = root.querySelector('input[data-field="status"]');
    load.mockResolvedValueOnce({ ...page, records: [{ ...row, Status: 'Later' }] });
    status.click();
    await flush();
    expect(JSON.parse(load.mock.lastCall[0].request)).toMatchObject({ nextId: 'first', cutoff });
    expect([...root.querySelectorAll('[role="option"]')].map(e => e.dataset.value)).toEqual(['Later', 'Success']);
    status.value = 'Unrecorded';
    status.dispatchEvent(new CustomEvent('input'));
    await flush();
    expect(root.querySelector('[role="option"]')).toBeNull();
    status.value = 'lat';
    status.dispatchEvent(new CustomEvent('input'));
    status.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown' }));
    status.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter' }));
    await flush();
    expect(status.readOnly).toBe(true);
    button(root, '検索').click();
    await flush();
    expect(JSON.parse(load.mock.lastCall[0].request).status).toBe('Later');
    button(root, '前月').click();
    await flush();
    root.querySelector('input[data-field="status"]').click();
    await flush();
    expect([...root.querySelectorAll('[role="option"]')].map(e => e.dataset.value)).toEqual(['Success']);
});

it('表は50行ずつ描画し、件数の照会だけが失敗しても明細を保つ', async () => {
    const records = Array.from({ length: 90 }, (_, i) => ({ ...row, Id: String(i) }));
    load.mockResolvedValueOnce({ ...page, records, nextId: 'next', nextTime: cutoff });
    countMatches.mockRejectedValueOnce(new Error('failure')).mockResolvedValueOnce(1002);
    const root = mount().shadowRoot;
    await flush();
    const table = root.querySelector('lightning-datatable');
    expect(table.data).toHaveLength(50);
    table.dispatchEvent(new CustomEvent('loadmore'));
    await flush();
    expect(table.data).toHaveLength(90);
    button(root, '件数を再取得').click();
    await flush();
    expect(root.querySelector('[role="alert"]')).toBeNull();
    expect(root.querySelector('h2').textContent).toContain('1,002件');
});

it('月別CSVは最初の出力時刻で再試行し、続きが消えたときは保存しない', async () => {
    const root = mount().shadowRoot;
    await flush();
    const modal = jest.spyOn(ExportModal, 'open').mockResolvedValue(undefined);
    button(root, 'CSV出力').click();
    const later = '2026-11-01T13:00:00Z';
    initialize.mockResolvedValueOnce({ labels, cutoff: later });
    const build = modal.mock.lastCall[0].buildFile;
    load.mockResolvedValueOnce({ ...page, cutoff: later, nextId: 'cursor', nextTime: cutoff })
        .mockResolvedValueOnce({ ...page, cutoff: later, records: [] });
    await expect(build(undefined, () => true, jest.fn())).rejects.toThrow('続きのログイン履歴');
    await build(undefined, () => true, jest.fn());
    expect(JSON.parse(load.mock.lastCall[0].request).cutoff).toBe(later);
    expect(initialize).toHaveBeenCalledTimes(2);
});

it('別の月に移ってから到着した候補の続きは一覧へ反映しない', async () => {
    load.mockResolvedValueOnce({ ...page, nextId: 'next', nextTime: cutoff });
    const root = mount().shadowRoot;
    await flush();
    let previousMonthResponse;
    load.mockImplementationOnce(() => new Promise(resolve => { previousMonthResponse = resolve; }));
    root.querySelector('input[data-field="status"]').click();
    button(root, '前月').click();
    await flush();
    previousMonthResponse({ ...page, records: [{ ...row, Status: 'Old value' }] });
    await flush();
    root.querySelector('input[data-field="status"]').click();
    await flush();
    expect([...root.querySelectorAll('[role="option"]')].map(e => e.dataset.value)).toEqual(['Success']);
});

it('長い月別候補は末尾までキーボードで選択でき、個別に解除できる', async () => {
    const records = Array.from({ length: 75 }, (_, index) => ({ ...row, SourceIp: '192.0.2.' + index }));
    load.mockResolvedValueOnce({ ...page, records });
    const root = mount().shadowRoot;
    await flush();
    const input = root.querySelector('input[data-field="sourceIp"]');
    input.click();
    await flush();
    expect(root.querySelectorAll('[role="option"]')).toHaveLength(30);
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowUp' }));
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter' }));
    await flush();
    expect(input.value).toBe('192.0.2.9');
    const clear = root.querySelector('lightning-button-icon[data-field="sourceIp"]');
    clear.click();
    await flush();
    expect(input.readOnly).toBe(false);
    expect(input.value).toBe('');
});

it('履歴の追加表示列と日付を組み合わせ、空の照合ページを越えて一覧とCSVに同じ条件を渡す', async () => {
    const selected = { ...row, Application: 'Browser', Browser: 'Chrome', Platform: 'Linux' };
    load.mockResolvedValue({ ...page, records: [selected] });
    const root = mount().shadowRoot;
    await flush();
    const choose = async key => {
        const field = root.querySelector('input[data-field="' + key + '"]');
        field.click();
        await flush();
        root.querySelector('[role="option"]').click();
        await flush();
    };
    expect(root.querySelector('[data-field="instant"]')).toBeNull();
    root.querySelector('[data-field="day"]').dispatchEvent(new CustomEvent('change', { detail: { value: '2026-11-01' } }));
    await choose('application');
    await choose('browser');
    await choose('platform');
    load.mockResolvedValueOnce({ ...page, records: [], nextId: 'more', nextTime: cutoff });
    button(root, '検索').click();
    await flush();
    const historyFilter = { application: 'Browser', browser: 'Chrome', platform: 'Linux' };
    expect(JSON.parse(load.mock.lastCall[0].request)).toMatchObject({ nextId: 'more', day: '2026-11-01', historyFilter });
    expect(root.querySelector('lightning-datatable').data).toHaveLength(1);
    const modal = jest.spyOn(ExportModal, 'open').mockResolvedValue(undefined);
    button(root, '検索結果をCSV出力').click();
    const config = modal.mock.lastCall[0];
    expect(await config.prepareSelection(() => true)).toEqual({ count: 1 });
    expect(JSON.parse(load.mock.lastCall[0].request)).toMatchObject({ day: '2026-11-01', historyFilter, analysis: true });
    expect(config.filters).toContain('Platform：Linux');
});
