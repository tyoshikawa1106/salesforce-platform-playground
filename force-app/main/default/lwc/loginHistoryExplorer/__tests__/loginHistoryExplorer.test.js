import { createElement } from 'lwc';
import Explorer from 'c/loginHistoryExplorer';
import ExportModal from 'c/csvExportModal';
import initialize from '@salesforce/apex/LoginHistoryExplorerController.initialize';
import load from '@salesforce/apex/LoginHistoryExplorerController.load';
import countMatches from '@salesforce/apex/LoginHistoryExplorerController.countMatches';

jest.mock('@salesforce/apex/LoginHistoryExplorerController.initialize', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/LoginHistoryExplorerController.load', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/LoginHistoryExplorerController.countMatches', () => ({ default: jest.fn() }), {
    virtual: true
});

const cutoff = '2026-11-01T12:00:00Z';
const labels = Object.fromEntries(
    [
        'Id',
        'UserId',
        'LoginTime',
        'Status',
        'LoginType',
        'Browser',
        'Platform',
        'SourceIp',
        'Application',
        'LoginUrl',
        'LoginSubType',
        'TlsProtocol',
        'CountryIso',
        'OptionsIsPost'
    ].map((field) => [field, field])
);
const row = { Id: 'first', UserId: 'user', LoginTime: cutoff, Status: 'Success' };
const page = { cutoff, records: [row], usernames: { user: 'sample' }, displayNames: { user: '山田 太郎' } };
/**
 * 非同期処理と画面の更新を待つ
 */
const flush = () => new Promise((resolve) => require('timers').setImmediate(resolve));
/**
 * コンポーネントを画面に追加して初期表示を待つ
 */
const mount = () => document.body.appendChild(createElement('c-login-history-explorer', { is: Explorer }));
/**
 * ラベルに対応するボタンを取得する
 */
const button = (root, label) =>
    [...root.querySelectorAll('lightning-button')].find((element) => element.label === label);

beforeEach(() => {
    initialize.mockReset().mockResolvedValue({ cutoff, labels });
    load.mockReset().mockResolvedValue(page);
    countMatches.mockReset();
});
afterEach(() => {
    document.body.replaceChildren();
    jest.restoreAllMocks();
});

it('keeps month controls and filters visible without data or exports during access recheck', async () => {
    const root = mount().shadowRoot;
    await flush();
    let finish;
    initialize.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finish = resolve;
            })
    );
    button(root, '前月').click();
    await flush();
    expect(button(root, '前月')).toBeDefined();
    expect(root.querySelector('input[data-field="status"]')).not.toBeNull();
    expect(button(root, '検索').disabled).toBe(true);
    expect(root.querySelector('[data-period]')).toBeNull();
    expect(root.querySelector('lightning-datatable')).toBeNull();
    expect(root.querySelector('header lightning-spinner').variant).toBe('brand');
    finish({ cutoff, labels });
    await flush();
    expect(button(root, '検索').disabled).toBe(false);
    expect(root.querySelector('lightning-datatable')).not.toBeNull();
});

it('keeps history and exports closed until access is confirmed and allows retry', async () => {
    initialize.mockRejectedValueOnce({
        body: { message: 'ログイン履歴の監視権限が必要です。システム管理者にお問い合わせください。' }
    });
    const root = mount().shadowRoot;
    await flush();
    expect(root.querySelector('[role="alert"]').textContent).toContain('監視権限');
    expect(load).not.toHaveBeenCalled();
    expect(root.querySelector('[data-period]')).toBeNull();
    button(root, '再読み込み').click();
    await flush();
    const table = root.querySelector('lightning-datatable');
    const column = table.columns.find((item) => item.label === 'ユーザー氏名');
    expect(table.data[0][column.fieldName]).toBe('山田 太郎');
    expect(table.data[0].UserId).toBe('user');
    await expect(root.host).toBeAccessible();
});

it('氏名を取得できないユーザーの履歴には元のIDを表示する', async () => {
    load.mockResolvedValue({ ...page, displayNames: {} });
    const root = mount().shadowRoot;
    await flush();
    expect(root.querySelector('lightning-datatable').data[0].userDisplayName).toBe('user');
});

it('pages by time and id, and ignores a late response from another month', async () => {
    load.mockResolvedValueOnce({ ...page, nextId: 'first', nextTime: cutoff });
    const root = mount().shadowRoot;
    await flush();
    let finish;
    load.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finish = resolve;
            })
    );
    button(root, '次へ').click();
    expect(JSON.parse(load.mock.lastCall[0].request)).toMatchObject({ cutoff, nextTime: cutoff, nextId: 'first' });
    button(root, '前月').click();
    await flush();
    finish({ ...page, records: [] });
    await flush();
    expect(root.querySelector('lightning-datatable').data).toHaveLength(1);
    expect(button(root, '前へ')).toBeUndefined();
});

it.each([
    ['Success', 'status'],
    ['192.0.2.8', 'sourceIp']
])('opens the selected chart value %s as a history search', async (value, field) => {
    load.mockResolvedValue({ ...page, records: [{ ...row, SourceIp: '192.0.2.8' }] });
    const root = mount().shadowRoot;
    await flush();
    const analysis = [...root.querySelectorAll('lightning-tab')].find((tab) => tab.value === 'analysis');
    analysis.dispatchEvent(new CustomEvent('active'));
    await flush();
    const chart = root.querySelector('c-login-history-chart');
    chart.shadowRoot.querySelector(`button[aria-label="${value} 1件"]`).click();
    await flush();
    expect(JSON.parse(load.mock.lastCall[0].request)).toMatchObject({ cutoff, [field]: value });
});

it.each([
    ['application', 'Application'],
    ['browser', 'Browser'],
    ['platform', 'Platform'],
    ['loginUrl', 'LoginUrl'],
    ['loginSubType', 'LoginSubType'],
    ['tlsProtocol', 'TlsProtocol']
])('keeps the %s chart selection visible and filters history with it', async (field, column) => {
    load.mockResolvedValue({ ...page, records: [{ ...row, [column]: 'example' }] });
    const root = mount().shadowRoot;
    await flush();
    const tab = [...root.querySelectorAll('lightning-tab')].find((item) => item.value === 'analysis');
    tab.dispatchEvent(new CustomEvent('active'));
    await flush();
    const chart = root.querySelector('c-login-history-chart');
    chart.shadowRoot.querySelector(`button[data-id="${field}-0"]`).click();
    await flush();
    expect(JSON.parse(load.mock.lastCall[0].request)).toMatchObject({ cutoff, historyFilter: { [field]: 'example' } });
    expect(root.querySelector(`[aria-readonly="true"][data-field="${field}"]`).textContent.trim()).toBe('example');
});

it('日付・国・履歴ID・falseを含む全項目を初期検索と分析に表示する', async () => {
    const fields =
        'LoginTime UserId LoginType Status SourceIp Application Browser Platform ForwardedForIp CountryIso LoginUrl LoginSubType AuthMethodReference AuthContextClassRef TlsProtocol CipherSuite ApiType ApiVersion ClientVersion OptionsIsGet OptionsIsPost AuthenticationServiceId LoginGeoId Id'.split(
            ' '
        );
    initialize.mockResolvedValue({ cutoff, labels: Object.fromEntries(fields.map((key) => [key, key])) });
    load.mockResolvedValue({
        ...page,
        records: [
            { ...row, OptionsIsPost: false },
            { ...row, Id: 'second', OptionsIsPost: true }
        ]
    });
    const root = mount().shadowRoot;
    await flush();
    expect(root.querySelectorAll('section[aria-label="検索条件"] [data-field]')).toHaveLength(24);
    const tabs = [...root.querySelectorAll('lightning-tab')];
    tabs.find((tab) => tab.value === 'analysis').dispatchEvent(new CustomEvent('active'));
    await flush();
    const chart = root.querySelector('c-login-history-chart');
    expect(chart.groups).toHaveLength(24);
    expect(chart.groups.every((group) => group.rows.reduce((count, item) => count + item.count, 0) === 2)).toBe(true);
    chart.shadowRoot.querySelector('button[aria-label="false 1件"]').click();
    await flush();
    expect(JSON.parse(load.mock.lastCall[0].request).historyFilter).toEqual({ optionsIsPost: 'false' });
});

it('selects a user by login name and shows the name with the User icon', async () => {
    load.mockResolvedValue({ ...page, displayNames: { user: '山田 太郎' } });
    const root = mount().shadowRoot;
    await flush();
    const input = root.querySelector('input[data-field="userId"]');
    input.click();
    await flush();
    input.value = 'sample';
    input.dispatchEvent(new CustomEvent('input'));
    await flush();
    const option = root.querySelector('[role="option"]');
    expect(option.textContent).toContain('山田 太郎');
    expect(option.textContent).toContain('sample');
    option.click();
    await flush();
    const selected = root.querySelector('[aria-readonly="true"][data-field="userId"]');
    expect(selected.textContent.trim()).toBe('山田 太郎');
    expect(option.querySelector('c-lookup-object-icon').objectApiName).toBe('User');
    expect(selected.parentElement.querySelector('c-lookup-object-icon').objectApiName).toBe('User');
    selected.dispatchEvent(new KeyboardEvent('keydown', { key: 'Delete' }));
    await flush();
    expect(root.activeElement).toBe(root.querySelector('input[data-field="userId"]'));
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
    load.mockImplementationOnce(
        () =>
            new Promise((resolve, fail) => {
                reject = fail;
            })
    );
    const element = mount();
    await flush();
    element.remove();
    load.mockRejectedValueOnce(new Error('temporary'));
    document.body.appendChild(element);
    await flush();
    reject({ body: { message: 'ログイン履歴の監視権限が必要です。システム管理者にお問い合わせください。' } });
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

it.each([
    ['month', 'CSV出力'],
    ['all', 'CSV出力 (全期間)']
])('uses the login history subject for %s and stops a canceled export', async (period, label) => {
    const root = mount().shadowRoot;
    await flush();
    const modal = jest.spyOn(ExportModal, 'open').mockResolvedValue(undefined);
    expect(button(root, 'CSV出力 (全期間)')).toBeUndefined();
    if (period === 'all') {
        root.querySelector('lightning-button-menu').dispatchEvent(
            new CustomEvent('select', { detail: { value: 'all' } })
        );
    } else {
        button(root, label).click();
    }
    const options = modal.mock.lastCall[0];
    expect(options.exportSubject).toContain('ログイン履歴');
    load.mockResolvedValueOnce({ ...page, nextId: 'next', nextTime: cutoff });
    let active = true;
    const progress = jest.fn(() => {
        active = false;
    });
    load.mockClear();
    await options.buildFile(undefined, () => active, progress);
    const query = JSON.parse(load.mock.lastCall[0].request);
    expect(query.includeUserLabels).toBe(false);
    expect(Boolean(query.allHistory)).toBe(period === 'all');
    expect(load).toHaveBeenCalledTimes(1);
});

it('続きの履歴がなくなったら同じ検索条件の先頭に戻る', async () => {
    load.mockResolvedValueOnce({ ...page, nextId: 'first', nextTime: cutoff });
    const root = mount().shadowRoot;
    await flush();
    load.mockResolvedValueOnce({ ...page, records: [] }).mockResolvedValueOnce(page);
    button(root, '次へ').click();
    await flush();
    expect(load).toHaveBeenCalledTimes(3);
    expect(JSON.parse(load.mock.lastCall[0].request).nextId).toBeUndefined();
    expect(root.querySelector('lightning-datatable').data).toHaveLength(page.records.length);
    expect(button(root, '次へ')).toBeUndefined();
    expect(button(root, '前へ')).toBeUndefined();
});

it('ページ取得の複数理由をヘッダー直下の1枠にまとめ、同じ境界で再試行する', async () => {
    load.mockResolvedValueOnce({ ...page, nextId: 'first', nextTime: cutoff });
    const root = mount().shadowRoot;
    await flush();
    const reasons = ['理由1', '理由2', '理由3', '理由4', '理由5', '理由6', '理由1'];
    load.mockRejectedValueOnce({ body: reasons.map((message) => ({ message })) });
    button(root, '次へ').click();
    await flush();
    expect(root.querySelectorAll('[role="alert"]')).toHaveLength(1);
    const alert = root.querySelector('header').nextElementSibling;
    expect(alert.getAttribute('role')).toBe('alert');
    expect(alert.classList.contains('slds-scoped-notification')).toBe(true);
    expect([...alert.querySelectorAll('li')].map((line) => line.textContent)).toEqual(reasons.slice(0, 5));
    expect(alert.textContent).toContain('全6件');
    const failed = load.mock.lastCall[0];
    button(alert, '再試行').click();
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

it('0件の場合は条件変更を案内しページ操作を隠す', async () => {
    load.mockResolvedValueOnce({ ...page, records: [] });
    const root = mount().shadowRoot;
    await flush();
    expect(
        root.querySelector('header + .slds-scoped-notification.slds-theme_info[role="status"]').textContent
    ).toContain('対象月または検索条件を変更');
    expect(button(root, '次へ')).toBeUndefined();
    expect(root.querySelector('[role="alert"]')).toBeNull();
});

it('日付指定の再検索で月間件数を一覧と同じ基準時刻に更新する', async () => {
    const root = mount().shadowRoot;
    await flush();
    const day = root.querySelector('[data-field="day"]');
    day.dispatchEvent(new CustomEvent('change', { detail: { value: day.options[1].value } }));
    const later = '2026-11-01T13:00:00Z';
    load.mockResolvedValueOnce({ ...page, cutoff: later, records: [row, { ...row, Id: 'second' }] });
    countMatches.mockResolvedValueOnce(3);
    button(root, '検索').click();
    await flush();
    const request = JSON.parse(load.mock.lastCall[0].request);
    expect(request.day).toBe(day.options[1].value);
    expect(root.querySelector('lightning-datatable').data).toHaveLength(2);
    expect(root.querySelector('h2').textContent).toContain('月（3件）');
    expect(JSON.parse(countMatches.mock.lastCall[0].request)).toEqual({
        monthStart: request.monthStart,
        cutoff: later
    });
});

it('再検索前の月間件数が遅れて届いても最新の見出しを維持する', async () => {
    const root = mount().shadowRoot;
    await flush();
    const day = root.querySelector('[data-field="day"]');
    day.dispatchEvent(new CustomEvent('change', { detail: { value: day.options[1].value } }));
    let finish;
    countMatches
        .mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    finish = resolve;
                })
        )
        .mockResolvedValueOnce(4);
    load.mockResolvedValueOnce({ ...page, cutoff: '2026-11-01T13:00:00Z' }).mockResolvedValueOnce({
        ...page,
        cutoff: '2026-11-01T14:00:00Z'
    });
    button(root, '検索').click();
    await flush();
    expect(root.querySelector('h2').textContent).not.toContain('1件');
    button(root, '検索').click();
    await flush();
    finish(2);
    await flush();
    expect(root.querySelector('h2').textContent).toContain('月（4件）');
});

it('ログイン履歴と分析の2タブで月の件数・連番・日付を表示する', async () => {
    load.mockResolvedValueOnce({ ...page, records: [{ ...row, SourceIp: '192.0.2.1' }] });
    const root = mount().shadowRoot;
    await flush();
    expect(root.querySelector('header lightning-icon').iconName).toBe('standard:record_update');
    expect(root.querySelector('h2').textContent).toContain('月（1件）');
    expect(root.querySelector('[data-field="day"]').options[0].label).toBe('すべて');
    const table = root.querySelector('lightning-datatable');
    expect(table.showRowNumberColumn).toBe(true);
    expect([...root.querySelectorAll('lightning-tab')].map((tab) => tab.label)).toEqual(['ログイン履歴', '分析']);
    expect(table.columns.some((column) => column.type === 'action')).toBe(false);
});

it.each(['month', 'all', 'results'])('確認後に %s の範囲と内容で保存リンクを起動する', async (period) => {
    initialize.mockResolvedValueOnce({
        cutoff,
        labels: { ...labels, Id: 'ログイン履歴 ID', UserId: 'ユーザー ID', LoginGeoId: 'ログイン位置情報ID' }
    });
    const root = mount().shadowRoot;
    await flush();
    expect(root.querySelector('lightning-datatable').columns.map((col) => col.label)).toEqual(
        expect.arrayContaining(['ログイン履歴', 'ユーザー氏名', 'ログイン位置情報'])
    );
    countMatches.mockResolvedValue(2);
    load.mockResolvedValueOnce({ ...page, nextId: row.Id, nextTime: cutoff }).mockResolvedValueOnce({
        ...page,
        records: [{ ...row, UserId: '次のユーザー', Status: '改行\n"引用"' }]
    });
    const progress = jest.fn();
    jest.spyOn(ExportModal, 'open').mockImplementation(async (options) => {
        expect(options.label).toBe('CSV出力');
        const selection = period === 'results' ? await options.prepareSelection(() => true) : undefined;
        await options.buildFile(selection, () => true, progress);
        return true;
    });
    const link = root.querySelector('a[data-download]');
    const save = jest.spyOn(link, 'click').mockImplementation(() => {});
    const previous = Object.getOwnPropertyDescriptor(URL, 'createObjectURL');
    const makeUrl = jest.fn(() => 'blob:sample');
    Object.defineProperty(URL, 'createObjectURL', { configurable: true, value: makeUrl });
    try {
        if (period === 'all') {
            root.querySelector('lightning-button-menu').dispatchEvent(
                new CustomEvent('select', { detail: { value: 'all' } })
            );
        } else {
            root.querySelector('[data-period="' + period + '"]').click();
        }
        await flush();
        expect(save).toHaveBeenCalledTimes(1);
        expect(link.download).toMatch(/^LoginHistory.*[.]csv$/);
        const bytes = await new Promise((resolve) => {
            const reader = new FileReader();
            reader.onload = () => resolve(new Uint8Array(reader.result));
            reader.readAsArrayBuffer(makeUrl.mock.calls[0][0]);
        });
        expect(Array.from(bytes.slice(0, 3))).toEqual([239, 187, 191]);
        const csv = Buffer.from(bytes).toString('utf8');
        expect(csv.match(/\uFEFF/g)).toHaveLength(1);
        expect(csv.split('\n')[0]).toContain('"ログイン位置情報","ログイン履歴"');
        expect(csv.split('\n')[0]).toContain('"ユーザー"');
        expect(csv).toMatch(/"user"[\s\S]*"次のユーザー"/);
        expect(csv).toContain('"改行\n""引用"""');
        expect(progress.mock.calls).toEqual([[1], [2]]);
    } finally {
        if (previous) Object.defineProperty(URL, 'createObjectURL', previous);
        else delete URL.createObjectURL;
        // 切断時に呼ばれる Blob URL の解放を jsdom で模擬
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
    const modal = jest.spyOn(ExportModal, 'open').mockImplementation(
        () =>
            new Promise((resolve) => {
                finish = resolve;
            })
    );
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
    expect([...root.querySelectorAll('[role="option"]')].map((e) => e.dataset.value)).toEqual(['Later', 'Success']);
    status.value = 'Unrecorded';
    status.dispatchEvent(new CustomEvent('input'));
    await flush();
    expect(root.querySelector('[role="option"]')).toBeNull();
    status.value = 'lat';
    status.dispatchEvent(new CustomEvent('input'));
    status.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown' }));
    status.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter' }));
    await flush();
    expect(root.querySelector('[aria-readonly="true"][data-field="status"]').textContent.trim()).toBe('Later');
    button(root, '検索').click();
    await flush();
    expect(JSON.parse(load.mock.lastCall[0].request).status).toBe('Later');
    button(root, '前月').click();
    await flush();
    root.querySelector('input[data-field="status"]').click();
    await flush();
    expect([...root.querySelectorAll('[role="option"]')].map((e) => e.dataset.value)).toEqual(['Success']);
});

it('日付検索が0件でも案内を残し、同じ基準時刻で月間件数だけを再取得する', async () => {
    const root = mount().shadowRoot;
    await flush();
    const day = root.querySelector('[data-field="day"]');
    day.dispatchEvent(new CustomEvent('change', { detail: { value: day.options[1].value } }));
    const later = '2026-11-01T13:00:00Z';
    load.mockResolvedValueOnce({ ...page, cutoff: later, records: [] });
    countMatches.mockRejectedValueOnce(new Error('failure')).mockResolvedValueOnce(3);
    button(root, '検索').click();
    await flush();
    expect(root.querySelector('[role="alert"]').textContent).toContain('履歴の件数を取得できませんでした');
    expect(root.textContent).toContain('該当するログイン履歴はありません');
    expect(button(root, '検索結果をCSV出力')).toBeUndefined();
    button(root, '件数を再取得').click();
    await flush();
    expect(countMatches).toHaveBeenCalledTimes(2);
    expect(countMatches.mock.calls[1]).toEqual(countMatches.mock.calls[0]);
    expect(JSON.parse(countMatches.mock.lastCall[0].request)).toEqual({
        monthStart: JSON.parse(load.mock.lastCall[0].request).monthStart,
        cutoff: later
    });
    expect(load).toHaveBeenCalledTimes(2);
    expect(root.querySelector('h2').textContent).toContain('月（3件）');
    expect(root.textContent).toContain('該当するログイン履歴はありません');
    expect(root.querySelector('[role="alert"]')).toBeNull();
    expect(button(root, '件数を再取得')).toBeUndefined();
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
    load.mockResolvedValueOnce({ ...page, cutoff: later, nextId: 'cursor', nextTime: cutoff }).mockResolvedValueOnce({
        ...page,
        cutoff: later,
        records: []
    });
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
    load.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                previousMonthResponse = resolve;
            })
    );
    root.querySelector('input[data-field="status"]').click();
    button(root, '前月').click();
    await flush();
    previousMonthResponse({ ...page, records: [{ ...row, Status: 'Old value' }] });
    await flush();
    root.querySelector('input[data-field="status"]').click();
    await flush();
    expect([...root.querySelectorAll('[role="option"]')].map((e) => e.dataset.value)).toEqual(['Success']);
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
    const selected = root.querySelector('[aria-readonly="true"][data-field="sourceIp"]');
    expect(selected.textContent.trim()).toBe('192.0.2.9');
    expect(selected.closest('.slds-combobox_container').classList.contains('slds-has-selection')).toBe(true);
    expect(selected.classList.contains('slds-combobox__input-value')).toBe(true);
    expect(selected.parentElement.querySelector('c-lookup-object-icon')).not.toBeNull();
    const clear = root.querySelector('button[data-field="sourceIp"]');
    clear.click();
    await flush();
    expect(root.querySelector('input[data-field="sourceIp"]').value).toBe('');
});

it('履歴の追加表示列と日付を組み合わせ、空の照合ページを越えて一覧とCSVに同じ条件を渡す', async () => {
    const selected = { ...row, Application: 'Browser', Browser: 'Chrome', Platform: 'Linux' };
    load.mockResolvedValue({ ...page, records: [selected] });
    const root = mount().shadowRoot;
    await flush();
    /**
     * 指定した候補を選択する
     */
    const choose = async (key) => {
        const field = root.querySelector('input[data-field="' + key + '"]');
        field.click();
        await flush();
        root.querySelector('[role="option"]').click();
        await flush();
    };
    expect(root.querySelector('[data-field="instant"]')).toBeNull();
    root.querySelector('[data-field="day"]').dispatchEvent(
        new CustomEvent('change', { detail: { value: '2026-11-01' } })
    );
    await choose('application');
    await choose('browser');
    await choose('platform');
    load.mockResolvedValueOnce({ ...page, records: [], nextId: 'more', nextTime: cutoff });
    button(root, '検索').click();
    await flush();
    const historyFilter = { application: 'Browser', browser: 'Chrome', platform: 'Linux' };
    expect(JSON.parse(load.mock.lastCall[0].request)).toMatchObject({
        nextId: 'more',
        day: '2026-11-01',
        historyFilter
    });
    expect(root.querySelector('lightning-datatable').data).toHaveLength(1);
    const modal = jest.spyOn(ExportModal, 'open').mockResolvedValue(undefined);
    button(root, '検索結果をCSV出力').click();
    const config = modal.mock.lastCall[0];
    expect(await config.prepareSelection(() => true)).toEqual({ count: 1 });
    expect(JSON.parse(load.mock.lastCall[0].request)).toMatchObject({
        day: '2026-11-01',
        historyFilter,
        includeUserLabels: false
    });
    expect(config.filters).toContain('Platform：Linux');
});

it('最終ページで総件数が確定すると件数エラーと再取得ボタンが消える', async () => {
    load.mockResolvedValueOnce({ ...page, nextId: 'next', nextTime: cutoff }).mockResolvedValueOnce(page);
    countMatches.mockRejectedValueOnce(new Error('failure'));
    const root = mount().shadowRoot;
    await flush();
    expect(button(root, '件数を再取得')).toBeDefined();
    button(root, '次へ').click();
    await flush();
    expect(root.querySelector('h2').textContent).toContain('1,001件');
    expect(button(root, '件数を再取得')).toBeUndefined();
    expect(root.querySelector('[role="alert"]')).toBeNull();
});
