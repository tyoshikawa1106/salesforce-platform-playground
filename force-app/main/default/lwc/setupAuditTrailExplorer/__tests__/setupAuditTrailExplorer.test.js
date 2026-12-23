import { createElement } from 'lwc';
import ExportModal from 'c/csvExportModal';
import Explorer from 'c/setupAuditTrailExplorer';
import * as historyLogic from '../setupAuditTrailExplorerLogic';
import getColumnLabels from '@salesforce/apex/SetupAuditTrailExplorerController.getColumnLabels';
import countMatches from '@salesforce/apex/SetupAuditTrailExplorerController.countMatches';
import startSearch from '@salesforce/apex/SetupAuditTrailExplorerController.startSearch';
import loadFilterOptions from '@salesforce/apex/SetupAuditTrailExplorerController.loadOptionsAt';
import exportAllHistory from '@salesforce/apex/SetupAuditTrailExplorerController.exportAllHistory';
import load from '@salesforce/apex/SetupAuditTrailExplorerController.load';

jest.mock(
    '@salesforce/apex/SetupAuditTrailExplorerController.load',
    () => {
        const request = jest.fn();
        return {
            default: Object.assign(({ criteriaJson }) => request({ input: JSON.parse(criteriaJson) }), { request })
        };
    },
    { virtual: true }
);

jest.mock('@salesforce/apex/SetupAuditTrailExplorerController.startSearch', () => ({ default: jest.fn() }), {
    virtual: true
});

jest.mock(
    '@salesforce/apex/SetupAuditTrailExplorerController.countMatches',
    () => {
        const request = jest.fn();
        const month = jest.fn();
        return {
            default: Object.assign(
                ({ criteriaJson }) => {
                    const input = JSON.parse(criteriaJson);
                    return Object.hasOwn(input, 'day') ? request({ input }) : month(input);
                },
                { request, month }
            )
        };
    },
    { virtual: true }
);

jest.mock('@salesforce/apex/SetupAuditTrailExplorerController.loadOptionsAt', () => ({ default: jest.fn() }), {
    virtual: true
});

jest.mock('@salesforce/apex/SetupAuditTrailExplorerController.exportAllHistory', () => ({ default: jest.fn() }), {
    virtual: true
});

jest.mock('@salesforce/apex/SetupAuditTrailExplorerController.getColumnLabels', () => ({ default: jest.fn() }), {
    virtual: true
});

const labels = {
    CreatedDate: '作成日',
    Username: 'ユーザー名',
    ResponsibleNamespacePrefix: 'ソースの名前空間プレフィックス',
    Action: 'アクション',
    Display: '表示',
    Section: 'セクション',
    DelegateUser: '代理ユーザー',
    Id: '設定変更履歴 ID',
    CreatedById: '作成者 ID',
    SystemModstamp: 'System Modstamp',
    CreatedByContext: 'コンテキストによって作成',
    CreatedByIssuer: '発行者によって作成'
};
const expectedHeader =
    '作成日,ユーザー名,ソースの名前空間プレフィックス,アクション,表示,セクション,代理ユーザー,設定変更履歴 ID,作成者 ID,System Modstamp,コンテキストによって作成,発行者によって作成\n';
const countMonth = countMatches.month;
const cutoff = '2026-11-19T10:00:00.000Z';
let activeModal;

beforeEach(() => {
    getColumnLabels.mockReset().mockResolvedValue(labels);
    startSearch.mockReset().mockResolvedValue(cutoff);
    // 標準オーバーレイの開閉を模擬し、CSV 確認画面には実コンポーネントを使用
    jest.spyOn(ExportModal, 'open').mockImplementation(
        ({ size, ...options }) =>
            new Promise((resolve) => {
                const modal = createElement('c-csv-export-modal', { is: ExportModal });
                expect(size).toBe('small');
                Object.assign(modal, options);
                activeModal = modal;
                modal.closeHandler = (result) => {
                    modal.remove();
                    activeModal = undefined;
                    resolve(result);
                };
                document.body.appendChild(modal);
            })
    );
    loadFilterOptions.mockResolvedValue({
        options: { action: ['createdApexClass'], namespacePrefix: [], delegateUser: [] }
    });
    countMonth.mockResolvedValue(0);
    countMatches.request.mockResolvedValue(0);
});

jest.mock('@salesforce/i18n/timeZone', () => ({ default: 'Asia/Tokyo' }), { virtual: true });

/**
 * 非同期処理と画面の更新を待つ
 */
const flush = () => new Promise((resolve) => require('timers').setImmediate(resolve));

/**
 * 表示中のダイアログを取得する
 */
function currentDialog() {
    return activeModal?.shadowRoot;
}

/**
 * CSV 出力の確認操作を行う
 */
function confirmCsv() {
    const dialog = currentDialog();
    expect(dialog).not.toBeNull();
    [...dialog.querySelectorAll('lightning-button')].find((button) => button.label === '出力').click();
}

/**
 * コンポーネントを画面に追加して初期表示を待つ
 */
function mount() {
    const component = createElement('c-setup-audit-trail-explorer', { is: Explorer });
    document.body.appendChild(component);
    return component;
}

/**
 * 参照検索で指定した候補を選択する
 */
async function chooseLookup(component, field, value) {
    const root = component.shadowRoot;
    const clear = root.querySelector(`button[data-field="${field}"]`);
    if (clear) {
        clear.click();
        await flush();
    }
    if (!value) {
        return;
    }
    const input = root.querySelector(`input[data-field="${field}"]`);
    input.click();
    await flush();
    component.shadowRoot.querySelector(`[role="option"][data-value="${value}"]`).click();
    await flush();
}

/**
 * テスト対象の画面で検索を実行する
 */
async function search(component) {
    [...component.shadowRoot.querySelectorAll('lightning-button')].find((button) => button.label === '検索').click();
    await flush();
}

afterEach(() => {
    document.body.replaceChildren();
    loadFilterOptions.mockReset();
    exportAllHistory.mockReset();
    load.request.mockReset();
    countMonth.mockReset();
    countMatches.request.mockReset();
    jest.restoreAllMocks();
});

const accessDenied = {
    body: { message: '利用権限の確認：「設定変更履歴の参照」権限が必要です。システム管理者にお問い合わせください。' }
};

it('権限を確認できるまで履歴・分析・CSVの操作と取得を開始しない', async () => {
    let deny;
    startSearch.mockImplementationOnce(
        () =>
            new Promise((resolve, reject) => {
                deny = reject;
            })
    );
    const root = mount().shadowRoot;
    expect(root.querySelector('[role="status"]').textContent).toContain('利用権限を確認');
    expect(root.querySelector('lightning-button, lightning-tabset, lightning-button-menu')).toBeNull();
    deny(accessDenied);
    await flush();
    expect(root.querySelector('[role="alert"]').textContent).toBe(accessDenied.body.message);
    expect(root.querySelector('lightning-button')).toBeNull();
    expect(root.querySelector('lightning-tabset, lightning-button-menu, lightning-datatable')).toBeNull();
    for (const query of [
        getColumnLabels,
        countMonth,
        countMatches.request,
        load.request,
        loadFilterOptions,
        exportAllHistory
    ]) {
        expect(query).not.toHaveBeenCalled();
    }
    expect(startSearch).toHaveBeenCalledTimes(1);
    await expect(root.host).toBeAccessible();
});

it('権限照会の通信失敗と再接続前の古い許可応答で機能を開かない', async () => {
    let allow;
    startSearch
        .mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    allow = resolve;
                })
        )
        .mockRejectedValueOnce(new Error('offline'));
    const component = mount();
    component.remove();
    document.body.appendChild(component);
    await flush();
    allow(cutoff);
    await flush();
    const root = component.shadowRoot;
    expect(root.querySelector('[role="alert"]').textContent).toContain('利用権限を確認できませんでした');
    expect(root.querySelector('lightning-tabset, lightning-button-menu')).toBeNull();
    expect(load.request).not.toHaveBeenCalled();
});

it('CSV取得時の権限喪失で履歴とモーダルを閉じ、部分ファイルを保存しない', async () => {
    load.request.mockResolvedValueOnce({ records: [{ Id: 'visible' }] }).mockRejectedValueOnce(accessDenied);
    const root = mount().shadowRoot;
    await flush();
    const download = jest.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});
    root.querySelector('[data-monthly-export]').click();
    await flush();
    confirmCsv();
    await flush();
    expect(currentDialog()).toBeUndefined();
    expect(root.querySelector('[role="alert"]').textContent).toBe(accessDenied.body.message);
    expect(root.querySelector('lightning-datatable, lightning-tabset, [data-monthly-export]')).toBeNull();
    expect(download).not.toHaveBeenCalled();
});

it('uses the field labels returned by Salesforce when the list is retried', async () => {
    load.request.mockResolvedValue({ records: [{ Id: 'row' }] });
    getColumnLabels
        .mockRejectedValueOnce(new Error('offline'))
        .mockResolvedValue({ ...labels, Action: 'Action', Display: 'Display' });
    const root = mount().shadowRoot;
    await flush();
    expect(root.querySelector('lightning-datatable')).toBeNull();
    [...root.querySelectorAll('lightning-button')].find((button) => button.label === '再試行').click();
    await flush();
    expect(root.querySelector('lightning-datatable').columns.map((column) => column.label)).toEqual([
        '作成日',
        'ユーザー名',
        'ソースの名前空間プレフィックス',
        'Action',
        'Display',
        'セクション',
        '代理ユーザー',
        '設定変更履歴 ID',
        '作成者 ID',
        'System Modstamp',
        'コンテキストによって作成',
        '発行者によって作成'
    ]);
});

it('merges chart buckets across pages and reuses them as filter options', async () => {
    const bucket = { day: '2026-11-18', userId: '005000000000001', action: 'createdApexClass' };
    const namespacedBucket = { ...bucket, namespacePrefix: 'sample' };
    const delegatedBucket = { ...bucket, delegateUser: 'Delegate@example.com' };
    load.request
        .mockResolvedValueOnce({ records: [] })
        .mockResolvedValueOnce({
            buckets: [
                { ...bucket, count: 2 },
                { ...delegatedBucket, count: 4 }
            ],
            delegateNames: { 'delegate@example.com': '代理 担当' },
            nextId: 'cursor',
            nextTime: 'time'
        })
        .mockResolvedValueOnce({
            buckets: [
                { ...bucket, count: 3 },
                { ...namespacedBucket, count: 1 }
            ]
        });
    const component = mount();
    await flush();
    const [, chartTab] = component.shadowRoot.querySelectorAll('lightning-tab');
    chartTab.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(load.request).toHaveBeenLastCalledWith({
        input: expect.objectContaining({ chart: true, includeDelegateNames: true, nextId: 'cursor', nextTime: 'time' })
    });
    expect(component.shadowRoot.querySelector('c-setup-audit-trail-chart').buckets).toEqual([
        { ...bucket, count: 5 },
        { ...delegatedBucket, count: 4 },
        { ...namespacedBucket, count: 1 }
    ]);
    await chooseLookup(component, 'namespacePrefix', 'sample');
    await chooseLookup(component, 'delegateUser', delegatedBucket.delegateUser);
    expect(
        component.shadowRoot.querySelector('[aria-readonly="true"][data-field="delegateUser"]').textContent.trim()
    ).toBe('代理 担当');
    expect(loadFilterOptions).not.toHaveBeenCalled();
});

it('counts unnamed creators across chart pages with their original IDs', async () => {
    load.request
        .mockResolvedValueOnce({ records: [] })
        .mockResolvedValueOnce({
            buckets: [{ userId: 'employee', action: 'first', count: 1 }],
            nextId: 'row',
            nextTime: cutoff
        })
        .mockResolvedValueOnce({
            buckets: [
                { userId: 'employee', action: 'next', count: 2 },
                { userId: 'other', action: 'other', count: 4 }
            ]
        })
        .mockResolvedValue({ records: [] });
    const root = mount().shadowRoot;
    await flush();
    root.querySelectorAll('lightning-tab')[1].dispatchEvent(new CustomEvent('active'));
    await flush();
    const chart = root.querySelector('c-setup-audit-trail-chart');
    expect(chart.buckets).toEqual([
        { userId: 'employee', action: 'first', count: 1 },
        { userId: 'employee', action: 'next', count: 2 },
        { userId: 'other', action: 'other', count: 4 }
    ]);
});

it('loads candidates on demand and applies selected filters only on search', async () => {
    load.request.mockResolvedValue({ records: [] });
    loadFilterOptions
        .mockResolvedValueOnce({
            options: { action: [], namespacePrefix: ['first'], delegateUser: [] },
            nextId: 'cursor',
            nextTime: 'time'
        })
        .mockResolvedValue({
            options: {
                action: [],
                namespacePrefix: ['first', 'second'],
                delegateUser: ['Delegate@example.com', 'former@example.com']
            },
            delegateNames: { 'delegate@example.com': '代理 担当' }
        });
    const component = mount();
    await flush();
    expect(loadFilterOptions).not.toHaveBeenCalled();
    const namespace = component.shadowRoot.querySelector('input[data-field="namespacePrefix"]');
    namespace.click();
    await flush();
    expect([...component.shadowRoot.querySelectorAll('[role="option"]')].map((option) => option.dataset.value)).toEqual(
        ['first', 'second']
    );
    namespace.value = 'sec';
    namespace.dispatchEvent(new CustomEvent('input'));
    await flush();
    expect([...component.shadowRoot.querySelectorAll('[role="option"]')].map((option) => option.dataset.value)).toEqual(
        ['second']
    );
    namespace.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowUp' }));
    await flush();
    namespace.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter' }));
    await flush();
    expect(load.request).toHaveBeenCalledTimes(1);
    expect(countMatches.request).not.toHaveBeenCalled();
    await chooseLookup(component, 'delegateUser', 'Delegate@example.com');
    await search(component);
    expect(load.request).toHaveBeenCalledTimes(2);
    expect(load.request).toHaveBeenLastCalledWith({
        input: expect.objectContaining({ namespacePrefix: 'second', delegateUser: 'Delegate@example.com' })
    });
    await chooseLookup(component, 'namespacePrefix', '');
    await search(component);
    expect(component.shadowRoot.querySelector('input[data-field="namespacePrefix"]').value).toBe('');
    expect(
        component.shadowRoot.querySelector('[aria-readonly="true"][data-field="delegateUser"]').textContent.trim()
    ).toBe('代理 担当');
    component.shadowRoot.querySelector('input[data-field="namespacePrefix"]').click();
    await flush();
    expect([...component.shadowRoot.querySelectorAll('[role="option"]')].map((option) => option.dataset.value)).toEqual(
        ['first', 'second']
    );
    expect(load.request.mock.lastCall[0].input).not.toHaveProperty('namespacePrefix');
    await chooseLookup(component, 'delegateUser', 'former@example.com');
    expect(
        component.shadowRoot.querySelector('[aria-readonly="true"][data-field="delegateUser"]').textContent.trim()
    ).toBe('former@example.com');
});

it('finds a delegate by name or login and selects the login shown on the second line', async () => {
    const login = 'delegate@example.com';
    const other = 'other@example.com';
    load.request.mockResolvedValue({ records: [] });
    loadFilterOptions.mockResolvedValue({
        options: { delegateUser: [login, other] },
        delegateNames: { [login]: '代理 担当', [other]: '代理 担当' }
    });
    const component = mount();
    const root = component.shadowRoot;
    await flush();
    const input = root.querySelector('input[data-field="delegateUser"]');
    input.click();
    await flush();
    input.value = '担当';
    input.dispatchEvent(new CustomEvent('input'));
    await flush();
    expect(
        [...root.querySelectorAll('[role="option"]')].map((option) =>
            [...option.querySelector('.slds-media__body').children].map((line) => line.textContent)
        )
    ).toEqual([
        ['代理 担当', login],
        ['代理 担当', other]
    ]);
    input.value = 'OTHER@';
    input.dispatchEvent(new CustomEvent('input'));
    await flush();
    const options = root.querySelectorAll('[role="option"]');
    expect(options).toHaveLength(1);
    options[0].click();
    await flush();
    expect(root.querySelector('[aria-readonly="true"][data-field="delegateUser"]').textContent.trim()).toBe(
        '代理 担当'
    );
    await search(component);
    expect(load.request.mock.lastCall[0].input.delegateUser).toBe(other);
});

it('shows raw action codes and month users', async () => {
    const userId = '005000000000001';
    load.request.mockResolvedValue({ records: [] });
    loadFilterOptions.mockResolvedValue({
        options: { action: ['filteredLookupActivate'], namespacePrefix: [], delegateUser: [] },
        userOptions: { '005000000000002': 'other@example.com', [userId]: 'audit@example.com' },
        userNames: { '005000000000002': '山田 太郎', [userId]: '山田 太郎' }
    });
    const component = mount();
    await flush();
    const userInput = component.shadowRoot.querySelector('input[data-field="userId"]');
    userInput.click();
    await flush();
    const userOption = component.shadowRoot.querySelector(`[role="option"][data-value="${userId}"]`);
    expect(userOption.querySelector('c-lookup-object-icon').objectApiName).toBe('User');
    expect(userOption.querySelector('.slds-media__body').children[0].textContent).toBe('山田 太郎');
    expect(userOption.querySelector('.slds-media__body').children[1].textContent).toBe('audit@example.com');
    userOption.click();
    await flush();
    expect(component.shadowRoot.querySelector('[aria-readonly="true"][data-field="userId"]').textContent.trim()).toBe(
        '山田 太郎'
    );
    expect(component.shadowRoot.textContent).not.toContain(userId);
    const action = component.shadowRoot.querySelector('input[data-field="action"]');
    action.click();
    await flush();
    action.value = 'lookupactivate';
    action.dispatchEvent(new CustomEvent('input'));
    await flush();
    const option = component.shadowRoot.querySelector('[role="option"][data-value="filteredLookupActivate"]');
    expect(option.textContent).toContain('filteredLookupActivate');
    option.click();
    await flush();
    const selectedAction = component.shadowRoot.querySelector('[aria-readonly="true"][data-field="action"]');
    expect(selectedAction.textContent.trim()).toBe('filteredLookupActivate');
    const box = selectedAction.closest('section.slds-box');
    expect(
        box.querySelectorAll('.slds-combobox_container.slds-has-selection [role="combobox"][aria-readonly="true"]')
    ).toHaveLength(2);
    expect(box.querySelector('button[data-field="action"]').getAttribute('aria-label')).toBe('アクションの選択を解除');
    expect([...box.querySelectorAll('lightning-button')].some((button) => button.label === '検索')).toBe(true);
    await search(component);
    expect(load.request).toHaveBeenLastCalledWith({
        input: expect.objectContaining({ userId, action: 'filteredLookupActivate' })
    });

    component.shadowRoot.querySelector('input[data-field="delegateUser"]').click();
    await flush();
    expect(component.shadowRoot.textContent).toContain('候補がありません。');
    expect(component.shadowRoot.querySelector('[role="option"]')).toBeNull();
});

it('retries the same list page after a request fails', async () => {
    load.request.mockRejectedValueOnce({ body: { message: '取得エラー' } }).mockResolvedValueOnce({ records: [] });
    const component = mount();
    await flush();
    const retry = [...component.shadowRoot.querySelectorAll('lightning-button')].find(
        (button) => button.label === '再試行'
    );
    retry.click();
    await flush();
    expect(load.request).toHaveBeenCalledTimes(2);
    expect(load.request.mock.calls[0]).toEqual(load.request.mock.calls[1]);
    expect(component.shadowRoot.textContent).toContain('条件に一致する設定変更履歴はありません。');
});

it.each(['month', 'all'])(
    'downloads %s history with UTF-8 text and standard date and newline formatting',
    async (period) => {
        const originalCreate = URL.createObjectURL;
        const originalRevoke = URL.revokeObjectURL;
        const download = jest.spyOn(HTMLAnchorElement.prototype, 'click');
        const downloaded = new Promise((resolve) => download.mockImplementation(() => resolve()));
        const row = {
            CreatedDate: '2026-11-18T00:00:00.000Z',
            CreatedBy: { Username: 'audit@example.com' },
            ResponsibleNamespacePrefix: 'sample',
            Display: '=原文,"引用"\r\n続き🧪',
            Section: 'Apps',
            DelegateUser: 'delegate@example.com'
        };
        URL.createObjectURL = jest.fn(() => 'blob:audit');
        URL.revokeObjectURL = jest.fn();
        load.request.mockResolvedValue({ records: [] });
        const component = mount();
        try {
            await flush();
            await chooseLookup(component, 'action', 'createdApexClass');
            await search(component);
            const exportPage = period === 'month' ? load.request : exportAllHistory;
            const serverCutoff = '2026-11-19T13:43:07.912Z';
            startSearch.mockResolvedValueOnce(serverCutoff);
            const login = {
                ...row,
                Id: 'login',
                Action: 'suOrgAdminLogin',
                CreatedById: 'admin',
                CreatedBy: { Username: row.DelegateUser },
                Display: '対象 のログインアクセスを使用してログイン済み'
            };
            exportPage
                .mockResolvedValueOnce({ records: [row], nextId: 'cursor', nextTime: 'time', cutoff: serverCutoff })
                .mockResolvedValueOnce({
                    records: [{ ...row, Id: 'permission', CreatedById: 'employee', CreatedBy: null }, login],
                    cutoff: serverCutoff
                });
            const monthStart = load.request.mock.calls[0][0].input.monthStart;
            const menu = component.shadowRoot.querySelector('lightning-button-menu');
            const launcher = period === 'all' ? menu : component.shadowRoot.querySelector('[data-monthly-export]');
            const focusLauncher = jest.spyOn(launcher, 'focus');
            expect(menu.querySelector('lightning-menu-item').label).toBe('CSV出力 (全期間)');
            if (period === 'month') {
                [...component.shadowRoot.querySelectorAll('lightning-button')]
                    .find((button) => button.label === 'CSV出力')
                    .click();
            } else {
                menu.dispatchEvent(new CustomEvent('select', { detail: { value: 'all' } }));
            }
            await flush();
            expect(currentDialog().textContent).toContain(
                period === 'all' ? '取得可能な全期間' : monthStart.slice(0, 7)
            );
            expect(exportAllHistory).not.toHaveBeenCalled();
            expect(load.request.mock.calls.some(([{ input }]) => input.csv)).toBe(false);
            confirmCsv();
            await downloaded;
            await flush();

            const queries =
                period === 'month'
                    ? load.request.mock.calls.slice(2).map(([request]) => request.input)
                    : exportAllHistory.mock.calls.map(([request]) => request);
            const monthQuery = { monthStart, csv: true };
            expect(queries).toEqual([
                { ...(period === 'month' ? monthQuery : {}), cutoff: serverCutoff },
                { ...(period === 'month' ? monthQuery : {}), cutoff: serverCutoff, nextId: 'cursor', nextTime: 'time' }
            ]);
            expect(download).toHaveBeenCalledTimes(1);
            expect(focusLauncher).toHaveBeenCalled();
            expect(component.shadowRoot.querySelector('lightning-spinner')).toBeNull();
            const [blob] = URL.createObjectURL.mock.calls[0];
            const csv = await new Promise((resolve, reject) => {
                const reader = new FileReader();
                reader.onload = () => resolve(reader.result);
                reader.onerror = () => reject(reader.error);
                reader.readAsText(blob, 'utf-8');
            });
            const header = expectedHeader;
            /**
             * 権限変更を表す監査履歴を生成する
             */
            const permissionLine = (username, id, creatorId) =>
                '"2026/11/18 9:00:00 JST","' +
                username +
                '","sample","","\'=原文,""引用""\r\n続き🧪","Apps","delegate@example.com","' +
                id +
                '","' +
                creatorId +
                '","","",""\n';
            expect(csv).toBe(
                header +
                    permissionLine('audit@example.com', '', '') +
                    permissionLine('', 'permission', 'employee') +
                    '"2026/11/18 9:00:00 JST","delegate@example.com","sample","suOrgAdminLogin","' +
                    login.Display +
                    '","Apps","delegate@example.com","login","admin","","",""\n'
            );
            expect(component.shadowRoot.querySelector('a[data-download]').download).toMatch(
                new RegExp(
                    '^' +
                        (period === 'month'
                            ? 'SetupAuditTrailMonthly' + monthStart.slice(0, 7).replace('-', '')
                            : 'SetupAuditTrailAll') +
                        '_\\d{17}\\.csv$'
                )
            );
            component.remove();
            expect(URL.revokeObjectURL).toHaveBeenCalledWith('blob:audit');
        } finally {
            component.remove();
            URL.createObjectURL = originalCreate;
            URL.revokeObjectURL = originalRevoke;
        }
    }
);

it.each(['month', 'all'])(
    'rejects an empty continuation for %s but allows an empty first page on retry',
    async (period) => {
        const originalCreate = URL.createObjectURL;
        const originalRevoke = URL.revokeObjectURL;
        URL.createObjectURL = jest.fn(() => 'blob:audit');
        URL.revokeObjectURL = jest.fn();
        const download = jest.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});
        load.request.mockResolvedValue({ records: [] });
        const component = mount();
        try {
            await flush();
            const fetchPage = period === 'all' ? exportAllHistory : load.request;
            fetchPage
                .mockResolvedValueOnce({
                    records: [{ Id: 'last', CreatedDate: cutoff }],
                    nextId: 'last',
                    nextTime: cutoff,
                    cutoff
                })
                .mockResolvedValueOnce({ records: [], cutoff })
                .mockImplementationOnce((request) => {
                    const retry = period === 'all' ? request : request.input;
                    return Promise.resolve({
                        records: retry.cutoff === cutoff ? [] : [{ CreatedDate: cutoff, Display: '初回出力後の履歴' }]
                    });
                });
            // 基準時刻を取り直した場合だけ、初回の範囲外の履歴を返す
            startSearch.mockResolvedValueOnce(cutoff).mockResolvedValue('2026-11-19T11:00:00.000Z');
            if (period === 'all') {
                component.shadowRoot
                    .querySelector('lightning-button-menu')
                    .dispatchEvent(new CustomEvent('select', { detail: { value: 'all' } }));
            } else {
                component.shadowRoot.querySelector('[data-monthly-export]').click();
            }
            confirmCsv();
            await flush();
            expect(download).not.toHaveBeenCalled();
            expect(URL.createObjectURL).not.toHaveBeenCalled();
            expect(currentDialog().querySelector('[role="alert"]').textContent).toBe(
                '続きの履歴を取得できなかったため、CSVを保存しませんでした。もう一度出力してください。'
            );

            confirmCsv();
            await flush();
            expect(download).toHaveBeenCalledTimes(1);
            expect(currentDialog()).toBeUndefined();
            const reader = new FileReader();
            const contents = new Promise((resolve) => {
                reader.onload = () => resolve(reader.result);
            });
            reader.readAsText(URL.createObjectURL.mock.calls[0][0]);
            expect(await contents).toBe(expectedHeader);
        } finally {
            component.remove();
            URL.createObjectURL = originalCreate;
            URL.revokeObjectURL = originalRevoke;
        }
    }
);

it('retries only the failed CSV page after a temporary connection error', async () => {
    const page = { records: [{ CreatedDate: '2026-11-18T00:00:00Z' }], nextId: 'cursor', nextTime: 'time' };
    load.request
        .mockResolvedValueOnce({ records: [] })
        .mockResolvedValueOnce(page)
        .mockRejectedValueOnce({ status: 503 })
        .mockImplementationOnce(() => new Promise(() => {}));
    const component = mount();
    await flush();
    [...component.shadowRoot.querySelectorAll('lightning-button')].find((button) => button.label === 'CSV出力').click();
    confirmCsv();
    await flush();

    expect(load.request).toHaveBeenCalledTimes(4);
    expect(load.request.mock.calls[2]).toEqual(load.request.mock.calls[3]);
    expect(load.request.mock.calls[3][0].input).toEqual(
        expect.objectContaining({ nextId: 'cursor', nextTime: 'time' })
    );
    expect(currentDialog().querySelector('[role="status"]').textContent).toBe('CSVを作成中（1件取得済み）');
    expect(currentDialog().querySelector('[role="status"]').textContent).toContain('CSVを作成中');
});

it('shows a CSV permission error without retrying', async () => {
    load.request.mockResolvedValueOnce({ records: [] }).mockRejectedValueOnce({
        status: 403,
        body: { message: 'アクセス権限が必要です。システム管理者にお問い合わせください。' }
    });
    const component = mount();
    await flush();
    [...component.shadowRoot.querySelectorAll('lightning-button')].find((button) => button.label === 'CSV出力').click();
    confirmCsv();
    await flush();

    expect(load.request).toHaveBeenCalledTimes(2);
    expect(currentDialog().querySelector('[role="alert"]').textContent).toContain(
        'アクセス権限が必要です。システム管理者にお問い合わせください。'
    );
    expect(currentDialog().querySelector('[role="status"]')).toBeNull();
});

it('retries from the same modal after an export error and downloads only the completed file', async () => {
    load.request
        .mockResolvedValueOnce({ records: [] })
        .mockRejectedValueOnce({ body: { message: '一時的に出力できません。' } })
        .mockResolvedValueOnce({ records: [] });
    const component = mount();
    await flush();
    component.shadowRoot.querySelector('[data-monthly-export]').click();
    await expect(activeModal).toBeAccessible();
    confirmCsv();
    await flush();
    expect(currentDialog().querySelector('[role="alert"]').textContent).toBe('一時的に出力できません。');
    const previousCreate = URL.createObjectURL;
    const previousRevoke = URL.revokeObjectURL;
    URL.createObjectURL = jest.fn(() => 'blob:retry');
    URL.revokeObjectURL = jest.fn();
    const download = jest.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});
    try {
        confirmCsv();
        await flush();
        expect(download).toHaveBeenCalledTimes(1);
        expect(currentDialog()).toBeUndefined();
    } finally {
        component.remove();
        URL.createObjectURL = previousCreate;
        URL.revokeObjectURL = previousRevoke;
    }
});

it('stops fetching CSV pages when the component is removed', async () => {
    let finishPage;
    load.request.mockResolvedValueOnce({ records: [] }).mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finishPage = resolve;
            })
    );
    const component = mount();
    await flush();
    const button = [...component.shadowRoot.querySelectorAll('lightning-button')].find(
        (child) => child.label === 'CSV出力'
    );
    const originalController = window.AbortController;
    try {
        window.AbortController = undefined;
        button.click();
        confirmCsv();
        await flush();
    } finally {
        window.AbortController = originalController;
    }
    component.remove();
    finishPage({ records: [], nextId: 'cursor', nextTime: 'time' });
    await flush();
    expect(load.request).toHaveBeenCalledTimes(2);
});

it('reports how many CSV rows have been fetched while waiting for the next page', async () => {
    const row = { CreatedDate: '2026-11-18T00:00:00Z' };
    load.request
        .mockResolvedValueOnce({ records: [] })
        .mockResolvedValueOnce({ records: [row], nextId: 'cursor', nextTime: 'time' })
        .mockImplementationOnce(() => new Promise(() => {}));
    const component = mount();
    await flush();
    [...component.shadowRoot.querySelectorAll('lightning-button')].find((child) => child.label === 'CSV出力').click();
    confirmCsv();
    await flush();
    expect(currentDialog().querySelector('[role="status"]').textContent).toBe('CSVを作成中（1件取得済み）');
});

it('keeps the current result when the normalized action filter is unchanged', async () => {
    load.request.mockResolvedValue({ records: [] });
    const component = mount();
    await flush();
    await chooseLookup(component, 'action', 'createdApexClass');
    await chooseLookup(component, 'action', 'createdApexClass');
    expect(load.request).toHaveBeenCalledTimes(1);
});

it('shows the monthly count and keeps it when a list filter changes', async () => {
    countMonth.mockResolvedValue(21638);
    countMatches.request.mockResolvedValue(1001);
    load.request.mockResolvedValue({ records: [{ Id: 'first' }], nextId: 'cursor', nextTime: 'time' });
    const component = mount();
    await flush();
    expect(component.shadowRoot.textContent).toContain('月（21,638件）');
    await chooseLookup(component, 'action', 'createdApexClass');
    await search(component);
    expect(countMonth).toHaveBeenCalledTimes(2);
    expect(countMatches.request).toHaveBeenCalledTimes(1);
    expect(component.shadowRoot.textContent).toContain('1 / 2ページ');
    expect(component.shadowRoot.textContent).toContain('月（21,638件）');
});

it('renders the remaining local rows as the table approaches the end of a batch', async () => {
    const records = Array.from({ length: 51 }, (_, index) => ({ Id: String(index + 1) }));
    load.request.mockResolvedValueOnce({ records });
    const component = mount();
    await flush();
    const table = component.shadowRoot.querySelector('lightning-datatable');
    expect(table.data).toHaveLength(50);
    expect(Number(table.loadMoreOffset)).toBeGreaterThanOrEqual(600);
    expect(table.enableInfiniteLoading).toBe(true);
    table.dispatchEvent(new CustomEvent('loadmore'));
    await flush();
    expect(table.data.map((row) => row.Id)).toEqual(records.map((row) => row.Id));
    expect(table.enableInfiniteLoading).toBe(false);
    expect(load.request).toHaveBeenCalledTimes(1);
});

it('moves through adjacent pages and resets the cursor only after search', async () => {
    countMonth.mockResolvedValue(2002);
    load.request.mockImplementation(({ input: { nextId, action } }) => {
        if (action) {
            return Promise.resolve({ records: [] });
        }
        const row = { Id: nextId || 'first-page-row' };
        const next = { undefined: 'cursor-2', 'cursor-2': 'cursor-3' }[nextId];
        return Promise.resolve({ records: [row], nextId: next, nextTime: next ? 'time' : undefined });
    });
    const component = mount();
    const root = component.shadowRoot;
    /**
     * ラベルに対応するボタンを取得する
     */
    const button = (label) => [...root.querySelectorAll('nav lightning-button')].find((item) => item.label === label);
    await flush();
    expect([...root.querySelectorAll('nav lightning-button')].map((item) => item.label)).toEqual(['次へ']);
    expect(load.request.mock.calls[0][0].input).toMatchObject({ pageSize: 1000, chart: false });
    let finishPage;
    load.request.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finishPage = resolve;
            })
    );
    button('次へ').click();
    await flush();
    expect(root.querySelector('.c-history-viewport')).not.toBeNull();
    expect(root.querySelector('lightning-datatable')).toBeNull();
    finishPage({ records: [{ Id: 'cursor-2' }], nextId: 'cursor-3', nextTime: 'time' });
    await flush();
    expect(root.textContent).toContain('2 / 3ページ');
    expect(root.querySelector('lightning-datatable').rowNumberOffset).toBe(1000);
    button('次へ').click();
    await flush();
    expect(root.textContent).toContain('3 / 3ページ');
    expect(button('次へ')).toBeUndefined();
    const reads = load.request.mock.calls.length;
    button('前へ').click();
    await flush();
    expect(load.request).toHaveBeenCalledTimes(reads);
    expect(root.querySelector('lightning-datatable').data[0].Id).toBe('cursor-2');

    await chooseLookup(component, 'action', 'createdApexClass');
    expect(root.textContent).toContain('2 / 3ページ');
    await search(component);
    expect(load.request.mock.calls.at(-1)[0].input).not.toHaveProperty('nextId');
    expect(root.querySelector('.c-pagination')).toBeNull();
    expect(root.querySelector('[data-result-export]')).toBeNull();
    expect(root.textContent).not.toContain('0 / 0ページ');
    expect(
        root.querySelector('header + .slds-scoped-notification.slds-theme_info[role="status"]').textContent
    ).toContain('条件に一致する設定変更履歴はありません。');
});

it.each([1, 1000])('shows 1 / 1 without adjacent pages for a monthly total of %i', async (total) => {
    countMonth.mockResolvedValue(total);
    load.request.mockResolvedValue({ records: [{ Id: 'row' }] });
    const component = mount();
    await flush();
    const pagination = component.shadowRoot.querySelector('nav');
    expect(pagination.textContent).toContain('1 / 1ページ');
    expect(pagination.querySelector('lightning-button')).toBeNull();
});

it('counts all chart pages including delegated logins and reuses the monthly result on revisit', async () => {
    const login = { action: 'suOrgAdminLogin', userId: 'target', count: 1 };
    load.request.mockImplementation(({ input }) => {
        if (!input.chart) {
            return { records: [{ Id: 'first' }], nextId: 'detail', nextTime: 'time' };
        }
        return input.nextId
            ? { buckets: [{ action: 'change', count: 500 }, login] }
            : { buckets: [{ action: 'change', count: 500 }], nextId: 'more', nextTime: 'time' };
    });
    const root = mount().shadowRoot;
    await flush();
    const [history, chart] = root.querySelectorAll('lightning-tab');
    expect(history.querySelector('section[aria-label="検索条件"]')).toBeTruthy();
    expect(chart.querySelector('[data-field]')).toBeNull();
    await expect(root.host).toBeAccessible();
    chart.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(root.querySelector('h2[aria-live]').textContent).toContain('1,001件');
    expect(chart.querySelector('lightning-formatted-date-time').value).toBe(cutoff);
    history.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(history.textContent).toContain('1 / 2ページ');
    root.querySelector('[data-step="-1"]').click();
    await flush();
    root.querySelector('[data-step="1"]').click();
    await flush();
    chart.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(load.request.mock.calls.filter(([{ input }]) => input.chart)).toHaveLength(2);
    const summary = chart.querySelector('c-setup-audit-trail-chart');
    expect(summary.buckets).toHaveLength(2);
    expect(root.querySelector('h2[aria-live="polite"]').textContent).toContain('1,001件');
    for (const [action, count] of [
        ['change', '1,000'],
        ['suOrgAdminLogin', '1']
    ]) {
        const button = summary.shadowRoot.querySelector(`button[aria-label="${action} ${count}件"]`);
        expect(button).not.toBeNull();
        expect(button.disabled).toBe(false);
        expect(button.querySelector('.c-count').textContent).toBe(count);
    }
});

it.each([true, false])('ignores an old monthly analysis after switching months (failure: %s)', async (fails) => {
    let settle;
    load.request
        .mockResolvedValueOnce({ records: [] })
        .mockImplementationOnce(
            () =>
                new Promise((resolve, reject) => {
                    settle = () => {
                        return fails
                            ? reject(new Error('old month'))
                            : resolve({ buckets: [{ action: 'old', count: 10 }] });
                    };
                })
        )
        .mockResolvedValueOnce({ buckets: [{ action: 'current', count: 2 }] });
    const root = mount().shadowRoot;
    await flush();
    const chart = root.querySelectorAll('lightning-tab')[1];
    chart.dispatchEvent(new CustomEvent('active'));
    await flush();
    root.querySelector('[data-step="-1"]').click();
    await flush();
    settle();
    await flush();
    expect(chart.querySelector('c-setup-audit-trail-chart').buckets).toEqual([{ action: 'current', count: 2 }]);
    expect(chart.querySelector('[role="alert"]')).toBeNull();
});

it('keeps a pending filtered count independent of the monthly analysis', async () => {
    let finishCount;
    countMatches.request.mockImplementation(
        () =>
            new Promise((resolve) => {
                finishCount = resolve;
            })
    );
    load.request.mockImplementation(({ input }) => {
        return input.chart
            ? { buckets: [{ action: 'change', count: 2001 }] }
            : { records: [{ Id: 'first' }], nextId: 'detail', nextTime: 'time' };
    });
    const component = mount();
    await flush();
    await chooseLookup(component, 'action', 'createdApexClass');
    await search(component);
    const [history, chart] = component.shadowRoot.querySelectorAll('lightning-tab');
    chart.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(load.request.mock.lastCall[0].input.action).toBeUndefined();
    finishCount(1001);
    await flush();
    history.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(history.textContent).toContain('1 / 2ページ');
    expect(history.querySelector('[aria-readonly="true"][data-field="action"]').textContent.trim()).toBe(
        'createdApexClass'
    );
    expect(countMatches.request).toHaveBeenCalledTimes(1);
});

it('finishes monthly analysis in the background without replacing a newer history search', async () => {
    let finishChart;
    const newer = '2026-11-20T01:00:00.000Z';
    startSearch.mockResolvedValueOnce(cutoff).mockResolvedValueOnce(newer);
    countMonth.mockResolvedValueOnce(2500).mockResolvedValueOnce(3000);
    load.request.mockImplementation(({ input }) => {
        if (!input.chart) {
            return { records: [{ Id: 'first' }], nextId: 'detail', nextTime: 'time' };
        }
        return input.nextId
            ? new Promise((resolve) => {
                  finishChart = resolve;
              })
            : { buckets: [{ action: 'change', count: 1 }], nextId: 'more', nextTime: 'time' };
    });
    countMatches.request.mockResolvedValue(1001);
    const component = mount();
    const root = component.shadowRoot;
    await flush();
    const [history, chart] = root.querySelectorAll('lightning-tab');
    chart.dispatchEvent(new CustomEvent('active'));
    await flush();
    history.dispatchEvent(new CustomEvent('active'));
    await chooseLookup(component, 'action', 'createdApexClass');
    await search(component);
    finishChart({ buckets: [{ action: 'change', count: 2000 }] });
    await flush();
    expect(root.querySelector('h2[aria-live]').textContent).toContain('3,000件');
    expect(history.textContent).toContain('1 / 2ページ');
    chart.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(root.querySelector('h2[aria-live]').textContent).toContain('2,001件');
    expect(load.request.mock.calls.filter(([{ input }]) => input.chart)).toHaveLength(2);
    chart
        .querySelector('c-setup-audit-trail-chart')
        .dispatchEvent(new CustomEvent('selectfilter', { detail: { day: '2026-11-02' } }));
    await flush();
    expect(load.request.mock.lastCall[0].input).toMatchObject({ action: null, day: '2026-11-02', cutoff });
});

it.each([
    { records: [], summary: '条件に一致する設定変更履歴はありません。' },
    { records: [{ Id: 'only' }], summary: '1 / 1ページ' }
])('shows $summary for a complete filtered page without a count query', async ({ records, summary }) => {
    load.request.mockResolvedValue({ records });
    const component = mount();
    await flush();
    await chooseLookup(component, 'action', 'createdApexClass');
    await search(component);
    expect(component.shadowRoot.textContent).toContain(summary);
    expect(countMatches.request).not.toHaveBeenCalled();
});

it('limits month navigation to the current month and the six preceding months', async () => {
    load.request.mockResolvedValue({ records: [] });
    const component = mount();
    await flush();
    const previous = component.shadowRoot.querySelector('[data-step="-1"]');
    const next = component.shadowRoot.querySelector('[data-step="1"]');
    expect(next.disabled).toBe(true);
    expect(previous.disabled).toBe(false);
    expect(component.shadowRoot.querySelector('.c-month-navigation h2').textContent).toMatch(
        /^\d{4}年\d{1,2}月（0件）$/
    );
    for (let offset = 0; offset < 6; offset += 1) {
        previous.click();
    }
    await flush();
    expect(previous.disabled).toBe(true);
    expect(next.disabled).toBe(false);
    previous.click();
    expect(startSearch).toHaveBeenCalledTimes(7);
});

it.each([true, false])('keeps one spinner until both counts settle (success: %s)', async (succeeds) => {
    let resolveRequests;
    let rejectRequests;
    const pending = new Promise((resolve, reject) => {
        resolveRequests = resolve;
        rejectRequests = reject;
    });
    let finishMonth;
    countMonth.mockReturnValueOnce(
        new Promise((resolve) => {
            finishMonth = resolve;
        })
    );
    countMatches.request.mockReturnValueOnce(pending.then(() => 1001));
    load.request.mockResolvedValue({ records: [{ Id: 'first' }], nextId: 'cursor', nextTime: 'time' });

    const component = mount();
    const root = component.shadowRoot;
    await flush();
    expect(root.querySelectorAll('lightning-spinner')).toHaveLength(1);
    expect(root.querySelector('header lightning-spinner').variant).toBe('brand');
    await chooseLookup(component, 'action', 'createdApexClass');
    await search(component);
    expect(root.querySelectorAll('lightning-spinner')).toHaveLength(1);
    expect(root.querySelector('header lightning-spinner').variant).toBe('brand');

    finishMonth(42);
    await flush();
    expect(root.querySelectorAll('lightning-spinner')).toHaveLength(1);
    if (succeeds) {
        resolveRequests();
    } else {
        rejectRequests(new Error('Request failed'));
    }
    await flush();
    expect(root.querySelector('lightning-spinner')).toBeNull();
});

it.each([true, false])('clears the filter candidate spinner after loading (success: %s)', async (succeeds) => {
    let finishRequest;
    loadFilterOptions.mockImplementationOnce(
        () =>
            new Promise((resolve, reject) => {
                finishRequest = () => {
                    if (succeeds) {
                        resolve({ options: { action: ['createdApexClass'] } });
                    } else {
                        reject(new Error('Request failed'));
                    }
                };
            })
    );
    load.request.mockResolvedValue({ records: [] });
    const component = mount();
    const root = component.shadowRoot;
    await flush();

    root.querySelector('input[data-field="action"]').click();
    await flush();
    expect(root.querySelectorAll('lightning-spinner')).toHaveLength(1);
    expect(root.querySelector('header lightning-spinner').variant).toBe('brand');
    finishRequest();
    await flush();
    expect(root.querySelector('lightning-spinner')).toBeNull();
});

it('queries ordinary actions for the selected creator with normal detail pagination', async () => {
    loadFilterOptions.mockResolvedValue({
        options: { action: ['changedApexClass'] },
        userOptions: { target: 'target' }
    });
    load.request.mockResolvedValue({ records: [] });
    const component = mount();
    await flush();
    await chooseLookup(component, 'userId', 'target');
    await chooseLookup(component, 'action', 'changedApexClass');
    await search(component);
    expect(load.request.mock.calls.map(([{ input }]) => input.matchIndex)).toEqual([undefined, undefined]);
    expect(load.request.mock.lastCall[0].input).toMatchObject({
        action: 'changedApexClass',
        userId: 'target',
        pageSize: 1000
    });
    expect(countMatches.request).not.toHaveBeenCalled();
});

it('shows recorded usernames and actions on screen and indexes the section across source pages', async () => {
    const target = {
        Id: 'login',
        Action: 'suOrgAdminLogin',
        Display: '対象 のログインアクセスを使用してログイン済み',
        CreatedDate: '2026-11-02T03:00:00Z',
        CreatedById: 'admin',
        CreatedBy: { Username: 'admin' },
        DelegateUser: 'admin',
        Section: 'ログイン'
    };
    const logout = {
        ...target,
        Id: 'logout',
        Action: 'suOrgAdminLogout',
        Display: '対象 のログインアクセスを使用してログアウト済み',
        CreatedDate: '2026-11-02T03:00:05Z',
        CreatedById: 'targetId',
        CreatedBy: { Name: '対象', Username: 'target' }
    };
    const changed = {
        Id: 'changed',
        CreatedById: 'service',
        Action: 'PermSetEntityPermChanged',
        Section: '権限',
        Display: '権限セット X を変更: ArchiveJobSession オブジェクト権限を 参照'
    };
    loadFilterOptions.mockResolvedValue({
        options: { section: ['ログイン', '権限'] },
        userOptions: { targetId: 'target' }
    });
    load.request.mockImplementation(({ input }) => {
        if (input.matchIndex) {
            return input.nextId ? { records: [] } : { records: [logout], nextId: 'cursor', nextTime: 'time' };
        }
        if (input.chart) {
            return {
                buckets: [{ userId: 'admin', loginName: 'admin', day: '2026-11-02', section: 'ログイン', count: 1 }]
            };
        }
        return { records: input.recordIds ? [logout] : [target, changed] };
    });
    const component = mount();
    await flush();
    /**
     * データテーブルを取得する
     */
    const table = () => component.shadowRoot.querySelector('lightning-datatable');
    expect(table().data.map((row) => row.displayedUser)).toEqual(['admin', undefined]);
    expect(table().data.map((row) => row.DelegateUser)).toEqual(['admin', undefined]);
    expect(table().columns.slice(3, 5)).toMatchObject([
        { fieldName: 'Action', label: 'アクション' },
        { fieldName: 'Display', label: '表示' }
    ]);
    expect(table().data[1]).toMatchObject({ Action: 'PermSetEntityPermChanged', Display: changed.Display });
    await chooseLookup(component, 'section', 'ログイン');
    await chooseLookup(component, 'userId', 'targetId');
    await search(component);
    await flush();
    expect(load.request).toHaveBeenLastCalledWith({ input: expect.objectContaining({ recordIds: ['logout'] }) });
    expect(table().data.map((row) => row.displayedUser)).toEqual(['target']);
    expect(countMatches.request).not.toHaveBeenCalled();
    component.shadowRoot.querySelector('[data-result-export]').click();
    await flush();
    const dialog = currentDialog();
    expect(dialog.textContent).toContain('全1件');
    expect(dialog.textContent).toContain('セクション：ログイン');
    load.request.mockRejectedValueOnce({ body: { message: 'CSV取得エラー' } });
    confirmCsv();
    await flush();
    expect(load.request.mock.lastCall[0].input).toMatchObject({
        csv: true,
        userId: 'targetId',
        section: 'ログイン',
        cutoff,
        recordIds: ['logout']
    });
    expect(dialog.querySelector('[role="alert"]').textContent).toBe('CSV取得エラー');
    [...dialog.querySelectorAll('lightning-button')].find((button) => button.label === 'キャンセル').click();

    const chartTab = [...component.shadowRoot.querySelectorAll('lightning-tab')].find((tab) => tab.value === 'chart');
    chartTab.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(component.shadowRoot.querySelector('c-setup-audit-trail-chart').buckets[0]).toMatchObject({
        userId: 'admin',
        loginName: 'admin',
        day: '2026-11-02',
        section: 'ログイン'
    });
});

it('preserves the lookup through keyboard selection, IME composition and clearing', async () => {
    load.request.mockResolvedValue({ records: [] });
    const root = mount().shadowRoot;
    await flush();
    let input = root.querySelector('input[data-field="action"]');
    /**
     * キー入力を通知する
     */
    const key = (value, composing = false) =>
        input.dispatchEvent(new KeyboardEvent('keydown', { key: value, isComposing: composing }));
    input.focus();
    await flush();
    key('ArrowDown');
    await flush();
    key('Enter', true);
    await flush();
    expect(input.getAttribute('aria-activedescendant')).toBe(root.querySelector('[role="option"]').id);
    expect(input.readOnly).toBe(false);
    key('Enter');
    await flush();
    input = root.querySelector('[aria-readonly="true"][data-field="action"]');
    expect(root.activeElement).toBe(input);
    expect(input.textContent.trim()).toBe('createdApexClass');
    expect(input.closest('.slds-has-selection')).not.toBeNull();
    key('Delete');
    await flush();
    input = root.querySelector('input[data-field="action"]');
    expect(input.readOnly).toBe(false);
    expect(input.value).toBe('');
    key('ArrowDown');
    await flush();
    key('Escape');
    await flush();
    expect(input.getAttribute('aria-expanded')).toBe('false');
});

it('allows retry inside the failed lookup and displays the returned options', async () => {
    load.request.mockResolvedValue({ records: [] });
    loadFilterOptions.mockRejectedValueOnce(new Error('error'));
    const root = mount().shadowRoot;
    await flush();
    root.querySelector('input[data-field="action"]').focus();
    await flush();
    const dropdown = root.querySelector('.slds-dropdown');
    expect(dropdown.querySelector('[role="alert"]')).not.toBeNull();
    dropdown.querySelector('lightning-button').click();
    await flush();
    expect(dropdown.querySelector('[role="option"]').textContent).toContain('createdApexClass');
});

it('refreshes monthly pagination and ignores the previous monthly count after search', async () => {
    let finishInitialCount;
    countMonth
        .mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    finishInitialCount = resolve;
                })
        )
        .mockResolvedValueOnce(1001);
    // Apex 応答に総件数とページ境界を設定し、明細は各ページの代表行に限定
    const firstPage = [{ Id: 'first' }];
    load.request
        .mockResolvedValueOnce({ records: firstPage })
        .mockResolvedValueOnce({ records: firstPage, nextId: 'cursor', nextTime: 'time' })
        .mockResolvedValueOnce({ records: [{ Id: 'last' }] });
    const component = mount();
    await flush();
    await search(component);
    finishInitialCount(1000);
    await flush();
    const root = component.shadowRoot;
    expect(root.querySelector('.c-month-navigation h2').textContent).toContain('1,001件');
    [...root.querySelectorAll('nav lightning-button')].find((button) => button.label === '次へ').click();
    await flush();
    expect(root.querySelector('nav').textContent).toContain('2 / 2ページ');
});

it('reloads candidates after each search even if a previous options request finishes last', async () => {
    load.request.mockResolvedValue({ records: [] });
    let finishStale;
    loadFilterOptions
        .mockResolvedValueOnce({ options: { action: ['original'] } })
        .mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    finishStale = resolve;
                })
        )
        .mockResolvedValueOnce({ options: { action: ['latest'] } });
    const component = mount();
    const root = component.shadowRoot;
    /**
     * 操作メニューを開く
     */
    const openActions = async () => {
        root.querySelector('input[data-field="action"]').click();
        await flush();
    };
    await flush();
    await openActions();
    expect(root.querySelector('[role="option"]').dataset.value).toBe('original');
    await search(component);
    await openActions();
    expect(root.querySelector('[role="option"]')).toBeNull();
    await search(component);
    await openActions();
    finishStale({ options: { action: ['stale'] } });
    await flush();
    expect([...root.querySelectorAll('[role="option"]')].map((option) => option.dataset.value)).toEqual(['latest']);
});

it.each([
    ['担当者', '担当者'],
    [null, 'viewer@example.com']
])(
    'replaces the day filter and keeps the monthly chart user label on drilldown with name %s',
    async (userName, label) => {
        const userId = 'target';
        load.request.mockImplementation(({ input }) => {
            return input.chart
                ? { buckets: [{ userId, userName, loginName: 'viewer@example.com', day: input.monthStart, count: 1 }] }
                : { records: [] };
        });
        const component = mount();
        const root = component.shadowRoot;
        await flush();
        const day = load.request.mock.calls[0][0].input.monthStart;
        root.querySelector('[data-field="day"]').dispatchEvent(new CustomEvent('change', { detail: { value: day } }));
        await search(component);
        root.querySelectorAll('lightning-tab')[1].dispatchEvent(new CustomEvent('active'));
        await flush();
        const chart = root.querySelector('c-setup-audit-trail-chart');
        chart.shadowRoot.querySelector('section[aria-label="ユーザー"] button').click();
        await flush();
        expect(root.querySelector('[aria-readonly="true"][data-field="userId"]').textContent.trim()).toBe(label);
        expect(load.request.mock.lastCall[0].input).toMatchObject({ day: null, userId, pageSize: 1000 });
        expect(loadFilterOptions).not.toHaveBeenCalled();
    }
);

it('uses the actual last page when a delayed filtered count includes unavailable pages', async () => {
    let finishCount;
    countMatches.request.mockImplementation(
        () =>
            new Promise((resolve) => {
                finishCount = resolve;
            })
    );
    load.request.mockImplementation(({ input }) => {
        return input.nextId
            ? { records: [{ Id: 'last' }] }
            : { records: [{ Id: 'first' }], nextId: 'second-page', nextTime: 'time' };
    });
    const component = mount();
    await flush();
    await chooseLookup(component, 'action', 'createdApexClass');
    await search(component);
    component.shadowRoot.querySelector('nav lightning-button').click();
    await flush();
    finishCount(2001);
    await flush();
    expect(component.shadowRoot.querySelector('nav').textContent).toContain('2 / 2ページ');
});

it('hides an obsolete monthly page count when the cursor already proves another page exists', async () => {
    countMonth.mockResolvedValue(1000);
    load.request.mockResolvedValue({ records: [{ Id: 'first' }], nextId: 'next', nextTime: 'time' });
    const component = mount();
    await flush();
    expect(component.shadowRoot.querySelector('nav').textContent).toBe('1ページ');
    expect(component.shadowRoot.querySelector('nav lightning-button').label).toBe('次へ');
});

it('can retry a failed filtered count without reloading the visible records', async () => {
    countMatches.request.mockRejectedValueOnce(new Error('count')).mockResolvedValueOnce(1001);
    load.request.mockResolvedValue({ records: [{ Id: 'first' }], nextId: 'next', nextTime: 'time' });
    const component = mount();
    await flush();
    await chooseLookup(component, 'action', 'createdApexClass');
    await search(component);
    const nav = component.shadowRoot.querySelector('nav');
    const reads = load.request.mock.calls.length;
    const retry = [...nav.querySelectorAll('lightning-button')].find((item) => item.label === '絞り込み件数を再取得');
    expect(retry).toBeDefined();
    retry.click();
    await flush();
    expect(load.request).toHaveBeenCalledTimes(reads);
    expect(nav.textContent).toContain('1 / 2ページ');
    expect([...nav.querySelectorAll('lightning-button')].map((item) => item.label)).toEqual(['次へ']);
});

it('returns to available history if records beyond the saved cursor have expired', async () => {
    startSearch.mockResolvedValueOnce(cutoff).mockResolvedValueOnce('2026-11-20T01:00:00.000Z');
    countMonth.mockResolvedValueOnce(1001).mockResolvedValueOnce(1);
    load.request
        .mockResolvedValueOnce({ records: [{ Id: 'first' }], nextId: 'expired', nextTime: 'time' })
        .mockResolvedValueOnce({ records: [] })
        .mockResolvedValueOnce({ records: [{ Id: 'remaining' }] });
    const component = mount();
    await flush();
    const root = component.shadowRoot;
    root.querySelector('nav lightning-button').click();
    await flush();
    expect(load.request.mock.calls.map(([{ input }]) => input.cutoff)).toEqual([cutoff, cutoff, cutoff]);
    expect(countMonth.mock.calls.map(([input]) => input.cutoff)).toEqual([cutoff, cutoff]);
    expect(root.querySelector('nav').textContent).toContain('1 / 1ページ');
    expect(root.querySelector('lightning-datatable').data.map((row) => row.Id)).toEqual(['remaining']);
    expect(root.querySelector('.c-month-navigation h2').textContent).toContain('（1件）');
});

it('shows a full matched page while probing later source batches and resumes at the next match', async () => {
    // 3 行で次ページの先読み境界を再現
    jest.replaceProperty(historyLogic, 'PAGE_SIZE', 2);
    let finishProbe;
    let probeReads = 0;
    loadFilterOptions.mockResolvedValue({ options: { section: ['A'] } });
    load.request.mockImplementation(({ input }) => {
        if (input.matchIndex) {
            if (!input.nextId) {
                return { records: [{ Id: 'a' }, { Id: 'b' }], nextId: 'b', nextTime: 'time' };
            }
            if (input.nextId === 'b') {
                return { records: [], nextId: 'skip', nextTime: 'time' };
            }
            if (++probeReads === 1) {
                return new Promise((resolve) => {
                    finishProbe = resolve;
                });
            }
            return { records: [{ Id: 'c' }] };
        }
        return { records: (input.recordIds || []).map((Id) => ({ Id })) };
    });
    const component = mount();
    await flush();
    await chooseLookup(component, 'section', 'A');
    await search(component);
    const root = component.shadowRoot;
    /**
     * 表示行のレコード ID を取得する
     */
    const rows = () => root.querySelector('lightning-datatable').data.map((row) => row.Id);
    expect(rows()).toEqual(['a', 'b']);
    expect(root.querySelector('nav [aria-live]').textContent).toBe('1ページ');
    expect(root.querySelector('nav [role="status"]').textContent).toContain('次の一致を確認中');
    expect(root.querySelector('nav lightning-button')).toBeNull();
    finishProbe({ records: [{ Id: 'c' }] });
    await flush();
    root.querySelector('nav lightning-button').click();
    await flush();
    expect(rows()).toEqual(['c']);
    expect(root.querySelector('nav').textContent).toBe('2 / 2ページ');
    expect(probeReads).toBe(1);
});

it('uses one server cutoff across views and renews it on explicit search', async () => {
    const newer = '2026-11-20T01:00:00.000Z';
    startSearch.mockResolvedValueOnce(cutoff).mockResolvedValueOnce(newer);
    load.request.mockImplementation(({ input }) => (input.chart ? { buckets: [] } : { records: [] }));
    const component = mount();
    await flush();
    component.shadowRoot.querySelector('input[data-field="action"]').click();
    await flush();
    expect(JSON.parse(loadFilterOptions.mock.lastCall[0].criteriaJson)).toEqual({
        monthStart: load.request.mock.calls[0][0].input.monthStart,
        cutoff
    });
    const chart =
        component.shadowRoot.querySelector('lightning-tab[value="chart"]') ||
        [...component.shadowRoot.querySelectorAll('lightning-tab')].find((item) => item.value === 'chart');
    chart.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(load.request.mock.calls.map(([{ input }]) => input.cutoff)).toEqual([cutoff, cutoff]);
    component.shadowRoot.querySelectorAll('lightning-tab')[0].dispatchEvent(new CustomEvent('active'));
    await flush();
    await search(component);
    expect(load.request.mock.lastCall[0].input.cutoff).toBe(newer);
    expect(countMonth.mock.calls.map(([input]) => input.cutoff)).toEqual([cutoff, newer]);
});

it('cancels a confirmed CSV export and ignores its outstanding page', async () => {
    let finish;
    exportAllHistory.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finish = resolve;
            })
    );
    load.request.mockResolvedValue({ records: [] });
    const component = mount();
    await flush();
    const root = component.shadowRoot;
    root.querySelector('lightning-button-menu').dispatchEvent(new CustomEvent('select', { detail: { value: 'all' } }));
    confirmCsv();
    await flush();
    expect(currentDialog().querySelector('[role="status"]').textContent).toContain('0件取得済み');
    activeModal.close();
    finish({ records: [], nextId: 'later', nextTime: 'time' });
    await flush();
    expect(currentDialog()).toBeUndefined();
    expect(exportAllHistory).toHaveBeenCalledTimes(1);
});

it('reuses five pages and refetches the evicted page with the original cutoff', async () => {
    countMonth.mockResolvedValue(6000);
    load.request.mockImplementation(({ input }) => {
        const page = Number(input.nextId ?? 1);
        return { records: [{ Id: String(page) }], ...(page < 6 ? { nextId: String(page + 1), nextTime: 'time' } : {}) };
    });
    const component = mount();
    await flush();
    const root = component.shadowRoot;
    /**
     * 指定したボタンでページを移動する
     */
    async function move(label) {
        [...root.querySelectorAll('nav lightning-button')].find((button) => button.label === label).click();
        await flush();
    }
    /**
     * 指定した方向へページを順に移動する
     */
    function visit(pages, direction) {
        return pages.reduce(
            (previous, page) =>
                previous.then(async () => {
                    await move(direction);
                    expect(root.querySelector('lightning-datatable').data[0].Id).toBe(String(page));
                }),
            Promise.resolve()
        );
    }
    await visit([2, 3, 4, 5, 6], '次へ');
    await visit([5, 4, 3, 2], '前へ');
    expect(load.request).toHaveBeenCalledTimes(6);
    let finishPage;
    load.request.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finishPage = resolve;
            })
    );
    await move('前へ');
    expect(load.request).toHaveBeenCalledTimes(7);
    expect(load.request.mock.lastCall[0].input).toMatchObject({ cutoff });
    expect(root.querySelector('.c-history-viewport')).not.toBeNull();
    expect(root.querySelector('lightning-datatable')).toBeNull();
    finishPage({ records: [{ Id: '1' }], nextId: '2', nextTime: 'time' });
    await flush();
    expect(root.querySelector('lightning-datatable').data[0].Id).toBe('1');
});

it('preserves the indexed history page on a tab round trip and clears the section on drilldown', async () => {
    jest.replaceProperty(historyLogic, 'PAGE_SIZE', 2);
    const rows = ['c', 'b', 'a'].map((Id) => ({ Id, CreatedDate: 'time' }));
    loadFilterOptions.mockResolvedValue({ options: { section: ['A'] } });
    load.request.mockImplementation(({ input }) => {
        if (input.matchIndex) {
            return { records: input.nextId === 'b' ? rows.slice(2) : rows };
        }
        if (input.chart) {
            return { buckets: [{ action: 'change', count: rows.length }] };
        }
        return { records: rows.filter((row) => input.recordIds?.includes(row.Id)) };
    });
    const component = mount();
    await flush();
    await chooseLookup(component, 'section', 'A');
    await search(component);
    const root = component.shadowRoot;
    root.querySelector('nav lightning-button').click();
    await flush();
    expect(root.querySelector('lightning-datatable').data.map((row) => row.Id)).toEqual(['a']);
    const chartTab = [...root.querySelectorAll('lightning-tab')].find((item) => item.value === 'chart');
    chartTab.dispatchEvent(new CustomEvent('active'));
    await flush();
    const chart = root.querySelector('c-setup-audit-trail-chart');
    expect(chart.buckets[0].count).toBe(3);
    expect(load.request.mock.calls.filter(([{ input }]) => input.matchIndex)).toHaveLength(1);
    const reads = load.request.mock.calls.length;
    root.querySelectorAll('lightning-tab')[0].dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(root.querySelector('lightning-datatable').data.map((row) => row.Id)).toEqual(['a']);
    expect(root.querySelector('nav').textContent).toContain('2 / 2ページ');
    chartTab.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(load.request.mock.calls).toHaveLength(reads);
    const starts = startSearch.mock.calls.length;
    chart.dispatchEvent(new CustomEvent('selectfilter', { detail: { action: 'change' } }));
    await flush();
    expect(startSearch).toHaveBeenCalledTimes(starts);
    expect(load.request.mock.lastCall[0].input).toMatchObject({ action: 'change', cutoff, pageSize: 2 });
    expect(load.request.mock.lastCall[0].input.section).toBeUndefined();
});

it('retains monthly lookup options from the chart until the next explicit search', async () => {
    load.request.mockImplementation(({ input }) => {
        return input.chart ? { buckets: [{ action: 'change', section: 'A', count: 1 }] } : { records: [] };
    });
    loadFilterOptions.mockResolvedValue({ options: { section: ['B'] } });
    const component = mount();
    const root = component.shadowRoot;
    await flush();
    root.querySelectorAll('lightning-tab')[1].dispatchEvent(new CustomEvent('active'));
    await flush();
    root.querySelector('c-setup-audit-trail-chart').dispatchEvent(
        new CustomEvent('selectfilter', { detail: { action: 'change' } })
    );
    await flush();
    /**
     * セクションの一覧を開く
     */
    const openSections = async () => {
        root.querySelector('input[data-field="section"]').click();
        await flush();
        return [...root.querySelectorAll('[role="option"]')].map((item) => item.dataset.value);
    };
    expect(await openSections()).toEqual(['A']);
    expect(loadFilterOptions).not.toHaveBeenCalled();
    await search(component);
    expect(await openSections()).toEqual(['B']);
    expect(loadFilterOptions).toHaveBeenCalledTimes(1);
});

it('retries the visible detail page before probing more matches after detail retrieval fails', async () => {
    jest.replaceProperty(historyLogic, 'PAGE_SIZE', 1);
    const login = {
        Id: 'first',
        CreatedDate: cutoff,
        Action: 'suOrgAdminLogin',
        DelegateUser: 'admin',
        CreatedBy: { Username: 'admin' },
        Display: '対象 のログインアクセスを使用してログイン済み'
    };
    loadFilterOptions.mockResolvedValue({ options: { section: ['A'] } });
    let failDetail = true;
    load.request.mockImplementation(({ input }) => {
        if (input.matchIndex && !input.nextId) {
            return { records: [login], nextId: login.Id, nextTime: cutoff };
        }
        if (input.recordIds && failDetail) {
            failDetail = false;
            throw new Error('offline');
        }
        return { records: input.recordIds ? [login] : [] };
    });
    const component = mount();
    await flush();
    await chooseLookup(component, 'section', 'A');
    await search(component);
    const root = component.shadowRoot;
    expect(root.querySelector('lightning-datatable')).toBeNull();
    [...root.querySelectorAll('lightning-button')].find((button) => button.label === '再試行').click();
    await flush();
    expect(root.querySelector('lightning-datatable').data.map((row) => row.Id)).toEqual(['first']);
    expect(root.querySelector('nav').textContent).toContain('1 / 1ページ');
});

it('keeps a long lookup bounded while scrolling, choosing the last item and searching all candidates', async () => {
    const actions = Array.from({ length: 20 }, (_, index) => 'action' + String(index).padStart(2, '0'));
    loadFilterOptions.mockResolvedValue({ options: { action: actions } });
    load.request.mockResolvedValue({ records: [] });
    const root = mount().shadowRoot;
    await flush();
    let input = root.querySelector('input[data-field="action"]');
    /**
     * キー入力を通知する
     */
    const key = (value) => input.dispatchEvent(new KeyboardEvent('keydown', { key: value }));
    input.focus();
    await flush();
    /**
     * 選択可能な候補を取得する
     */
    const options = () => [...root.querySelectorAll('[role="option"]')];
    const initialLength = options().length;
    expect(initialLength).toBeLessThan(actions.length);
    expect(options()[0].dataset.value).toBe(actions[0]);
    const list = root.querySelector('[role="listbox"]');
    options()[0].getBoundingClientRect = () => ({ height: 32 });
    list.scrollTop = 480;
    list.dispatchEvent(new CustomEvent('scroll'));
    await flush();
    expect(options()).toHaveLength(initialLength);
    expect(options().at(-1).dataset.value).toBe(actions.at(-1));
    key('ArrowUp');
    await flush();
    expect(input.getAttribute('aria-activedescendant')).toBe(options().at(-1).id);
    key('Enter');
    await flush();
    input = root.querySelector('[aria-readonly="true"][data-field="action"]');
    expect(input.textContent.trim()).toBe(actions.at(-1));
    key('Delete');
    await flush();
    input = root.querySelector('input[data-field="action"]');
    input.value = '19';
    input.dispatchEvent(new CustomEvent('input'));
    await flush();
    expect(options().map((option) => option.dataset.value)).toEqual([actions.at(-1)]);
    options()[0].click();
    await flush();
    input = root.querySelector('[aria-readonly="true"][data-field="action"]');
    expect(input.textContent.trim()).toBe(actions.at(-1));
    expect(loadFilterOptions).toHaveBeenCalledTimes(1);
});

it.each(['before', 'after'])('uses a complete monthly chart if the monthly count fails %s analysis', async (timing) => {
    let failCount;
    let finishChart;
    countMonth.mockImplementationOnce(
        () =>
            new Promise((resolve, reject) => {
                failCount = reject;
            })
    );
    load.request
        .mockResolvedValueOnce({ records: [{ Id: 'first' }], nextId: 'detail', nextTime: 'time' })
        .mockResolvedValueOnce({ buckets: [{ count: 1000 }], nextId: 'chart', nextTime: 'time' })
        .mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    finishChart = resolve;
                })
        );
    const root = mount().shadowRoot;
    /**
     * 再試行ボタンの表示を確認する
     */
    const retryShown = () =>
        [...root.querySelectorAll('lightning-button')].some((button) => button.label === '総件数を再取得');
    await flush();
    const [history, chart] = root.querySelectorAll('lightning-tab');
    chart.dispatchEvent(new CustomEvent('active'));
    await flush();
    if (timing === 'before') {
        failCount(new Error('count'));
        await flush();
    }
    expect(retryShown()).toBe(timing === 'before');
    expect(root.querySelector('.c-month-navigation h2').textContent).not.toContain('件');
    expect(root.querySelector('.c-tab-results [role="status"]').textContent).toContain('1,000件集計済み');
    finishChart({ buckets: [{ count: 1 }] });
    await flush();
    if (timing === 'after') {
        failCount(new Error('count'));
        await flush();
    }
    expect(root.querySelector('.c-month-navigation h2').textContent).toContain('（1,001件）');
    expect(retryShown()).toBe(false);
    history.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(root.querySelector('nav').textContent).toContain('1 / 2ページ');
    expect(countMonth).toHaveBeenCalledTimes(1);
});

it('retries only the failed chart page with the same snapshot and counts it once', async () => {
    load.request
        .mockResolvedValueOnce({ records: [] })
        .mockResolvedValueOnce({ buckets: [{ action: 'change', count: 2 }], nextId: 'next', nextTime: 'time' })
        .mockRejectedValueOnce({ status: 503 })
        .mockResolvedValueOnce({ buckets: [{ action: 'change', count: 1 }] });
    const root = mount().shadowRoot;
    await flush();
    root.querySelectorAll('lightning-tab')[1].dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(load.request.mock.calls.map(([{ input }]) => input.nextId)).toEqual([undefined, undefined, 'next', 'next']);
    expect(load.request.mock.calls[2]).toEqual(load.request.mock.calls[3]);
    expect(root.querySelector('c-setup-audit-trail-chart').buckets).toEqual([{ action: 'change', count: 3 }]);
});

it('keeps a failed monthly analysis retry separate from the visible history tab', async () => {
    let failChart;
    load.request.mockResolvedValueOnce({ records: [{ Id: 'first' }] }).mockImplementationOnce(
        () =>
            new Promise((resolve, reject) => {
                failChart = reject;
            })
    );
    const root = mount().shadowRoot;
    await flush();
    const [history, chart] = root.querySelectorAll('lightning-tab');
    chart.dispatchEvent(new CustomEvent('active'));
    await flush();
    history.dispatchEvent(new CustomEvent('active'));
    load.request.mockRejectedValueOnce({ status: 503, body: { message: '集計エラー' } });
    failChart({ status: 503 });
    await flush();
    expect(load.request).toHaveBeenCalledTimes(3);
    expect(history.querySelector('lightning-datatable').data[0].Id).toBe('first');
    expect(history.querySelector('[role="alert"]')).toBeNull();
    expect(root.querySelector('main > [role="alert"]')).toBeNull();
    load.request.mockRejectedValue({ status: 503 });
    chart.dispatchEvent(new CustomEvent('active'));
    await flush();
    const notification = root.querySelector('header + [role="alert"]');
    expect(notification.textContent).toContain('月全体の分析を取得できませんでした。もう一度お試しください。');
    load.request.mockResolvedValueOnce({ buckets: [] });
    notification.querySelector('lightning-button').click();
    await flush();
    expect(root.querySelector('main > [role="alert"]')).toBeNull();
    expect(
        root.querySelector('header + .slds-scoped-notification.slds-theme_info[role="status"]').textContent
    ).toContain('この月の設定変更履歴はありません。');
    expect(chart.textContent).not.toContain('この月の設定変更履歴はありません。');
    history.dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(root.querySelector('header + .slds-scoped-notification.slds-theme_info[role="status"]')).toBeNull();
});

it('closes the unfinished lookup on reconnect and uses fresh candidates when reopened', async () => {
    let finishOldOptions;
    loadFilterOptions
        .mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    finishOldOptions = resolve;
                })
        )
        .mockResolvedValueOnce({ options: { action: ['current'] } });
    load.request.mockResolvedValue({ records: [] });
    const component = mount();
    await flush();
    /**
     * 操作名の入力項目を取得する
     */
    const action = () => component.shadowRoot.querySelector('input[data-field="action"]');
    action().click();
    await flush();
    component.remove();
    document.body.appendChild(component);
    await flush();
    expect(action().getAttribute('aria-expanded')).toBe('false');
    expect(loadFilterOptions).toHaveBeenCalledTimes(1);
    action().click();
    await flush();
    finishOldOptions({ options: { action: ['obsolete'] } });
    await flush();
    expect([...component.shadowRoot.querySelectorAll('[role="option"]')].map((row) => row.dataset.value)).toEqual([
        'current'
    ]);
});

it('restores an open lookup and its typed search after recovering an expired page', async () => {
    let finishPage;
    let finishOldOptions;
    load.request
        .mockResolvedValueOnce({ records: [{ Id: 'first' }], nextId: 'expired', nextTime: 'time' })
        .mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    finishPage = resolve;
                })
        )
        .mockResolvedValueOnce({ records: [{ Id: 'remaining' }] });
    loadFilterOptions
        .mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    finishOldOptions = resolve;
                })
        )
        .mockResolvedValueOnce({ options: { action: ['change', 'create'] } });
    const root = mount().shadowRoot;
    await flush();
    root.querySelector('nav lightning-button').click();
    const input = root.querySelector('input[data-field="action"]');
    input.click();
    input.value = 'chan';
    input.dispatchEvent(new CustomEvent('input'));
    await flush();
    finishPage({ records: [] });
    await flush();
    finishOldOptions({ options: { action: ['changedObsolete'] } });
    await flush();
    expect(input.value).toBe('chan');
    expect([...root.querySelectorAll('[role="option"]')].map((row) => row.dataset.value)).toEqual(['change']);
    expect(loadFilterOptions).toHaveBeenCalledTimes(2);
    expect(startSearch).toHaveBeenCalledTimes(1);
});

it.each(['lookup', 'chart'])(
    'offers name-only users by ID from %s data, including delegated logins',
    async (source) => {
        const delegated = { userId: 'other', userName: '同じ氏名', action: 'suOrgAdminLogin', count: 1 };
        load.request.mockImplementation(({ input }) => {
            return input.chart
                ? {
                      buckets: [
                          { userId: 'first', userName: '同じ氏名', count: 1 },
                          { userId: 'noLabel', count: 1 },
                          delegated
                      ]
                  }
                : { records: [] };
        });
        loadFilterOptions.mockResolvedValueOnce({ options: {}, userNames: { first: '同じ氏名', other: '同じ氏名' } });
        const component = mount();
        const root = component.shadowRoot;
        await flush();
        if (source === 'chart') {
            root.querySelectorAll('lightning-tab')[1].dispatchEvent(new CustomEvent('active'));
            await flush();
            root.querySelectorAll('lightning-tab')[0].dispatchEvent(new CustomEvent('active'));
            await flush();
        }
        const input = root.querySelector('input[data-field="userId"]');
        input.click();
        await flush();
        expect(
            [...root.querySelectorAll('[role="option"]')]
                .map((option) => [
                    option.dataset.value,
                    ...[...option.querySelector('.slds-media__body').children].map((line) => line.textContent)
                ])
                .sort()
        ).toEqual([
            ['first', '同じ氏名', 'first'],
            ['other', '同じ氏名', 'other']
        ]);
        input.value = 'other';
        input.dispatchEvent(new CustomEvent('input'));
        await flush();
        root.querySelector('[role="option"]').click();
        await search(component);
        expect(load.request.mock.lastCall[0].input.userId).toBe('other');
        expect(root.querySelector('[aria-readonly="true"][data-field="userId"]').textContent.trim()).toBe('同じ氏名');
    }
);

it.each([false, true])('shares the pending list count with CSV confirmation (filtered: %s)', async (filtered) => {
    const counter = filtered ? countMatches.request : countMonth;
    let finishCount;
    counter.mockImplementation(
        () =>
            new Promise((resolve) => {
                finishCount = resolve;
            })
    );
    load.request.mockResolvedValue({ records: [{ Id: 'first' }], nextId: 'next', nextTime: cutoff });
    const component = mount();
    await flush();
    if (filtered) {
        await chooseLookup(component, 'action', 'createdApexClass');
        await search(component);
    }
    component.shadowRoot.querySelector('[data-result-export]').click();
    await flush();
    expect(currentDialog().textContent).toContain('件数を確認中');
    expect(countMatches.request).toHaveBeenCalledTimes(filtered ? 1 : 0);
    expect(countMonth).toHaveBeenCalledTimes(filtered ? 2 : 1);

    finishCount(1001);
    await flush();
    expect(currentDialog().textContent).toContain('全1,001件');
    expect(component.shadowRoot.querySelector('nav').textContent).toContain('1 / 2ページ');
});

it('exports all result pages with the applied action and original cutoff from the second history page', async () => {
    jest.replaceProperty(historyLogic, 'PAGE_SIZE', 1);
    const rows = ['first', 'second'].map((Id) => ({ Id, CreatedDate: cutoff, Display: Id }));
    const boundary = { nextId: 'first', nextTime: cutoff };
    countMatches.request.mockResolvedValue(2);
    load.request.mockImplementation(({ input }) => {
        return input.nextId ? { records: [rows[1]] } : { records: [rows[0]], ...boundary };
    });
    const component = mount();
    const root = component.shadowRoot;
    await flush();
    await chooseLookup(component, 'action', 'createdApexClass');
    await search(component);
    root.querySelector('nav lightning-button').click();
    await flush();
    await chooseLookup(component, 'action', null);
    const launcher = root.querySelector('[data-result-export]');
    const originalCreate = URL.createObjectURL;
    const originalRevoke = URL.revokeObjectURL;
    URL.createObjectURL = jest.fn(() => 'blob:results');
    URL.revokeObjectURL = jest.fn();
    const click = jest.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});
    try {
        launcher.click();
        await flush();
        expect(currentDialog().textContent).toContain('アクション：createdApexClass');
        expect(currentDialog().textContent).toContain('全2件');
        confirmCsv();
        await flush();
        const queries = load.request.mock.calls.map(([{ input }]) => input).filter((input) => input.csv);
        expect(queries[0].nextId).toBeUndefined();
        expect(queries).toEqual([
            expect.objectContaining({ action: 'createdApexClass', cutoff }),
            expect.objectContaining({ action: 'createdApexClass', cutoff, ...boundary })
        ]);
        expect(click).toHaveBeenCalledTimes(1);
        const exportMonth = queries[0].monthStart.slice(0, 7).replace('-', '');
        expect(root.querySelector('a[data-download]').download).toMatch(
            new RegExp('^SetupAuditTrailSearchResults' + exportMonth + '_\\d{17}\\.csv$')
        );
        const reader = new FileReader();
        const csv = new Promise((resolve) => {
            reader.onload = () => resolve(reader.result);
        });
        reader.readAsText(URL.createObjectURL.mock.calls[0][0]);
        expect((await csv).split('\n').slice(1, 3)).toEqual([
            expect.stringContaining('"first"'),
            expect.stringContaining('"second"')
        ]);
    } finally {
        component.remove();
        URL.createObjectURL = originalCreate;
        URL.revokeObjectURL = originalRevoke;
    }
});

it('uses the same section match IDs for confirmation and export, and rejects incomplete CSV data', async () => {
    const row = { Id: 'matches', CreatedDate: cutoff };
    loadFilterOptions.mockResolvedValue({ options: { section: ['A'] } });
    load.request.mockImplementation(({ input }) => {
        if (input.csv) {
            return { records: [] };
        }
        if (input.matchIndex && !input.nextId) {
            return { records: [], nextId: 'other', nextTime: cutoff };
        }
        return { records: [row] };
    });
    const component = mount();
    await flush();
    await chooseLookup(component, 'section', 'A');
    await search(component);
    component.shadowRoot.querySelector('[data-result-export]').click();
    await flush();
    expect(currentDialog().textContent).toContain('全1件');
    const download = jest.spyOn(HTMLAnchorElement.prototype, 'click');
    confirmCsv();
    await flush();
    expect(load.request.mock.lastCall[0].input).toMatchObject({
        section: 'A',
        recordIds: ['matches'],
        cutoff,
        csv: true
    });
    expect(currentDialog().querySelector('[role="alert"]').textContent).toContain('再検索');
    expect(download).not.toHaveBeenCalled();
});

it('未処理のApex例外を一覧取得の案内に置き換える', async () => {
    const component = mount();
    load.request.mockRejectedValueOnce({
        body: { exceptionType: 'System.QueryException', message: 'Unexpected query failure' }
    });
    await flush();
    expect(component.shadowRoot.textContent).toContain('設定変更履歴を取得できませんでした。もう一度お試しください。');
    expect(component.shadowRoot.textContent).not.toContain('Unexpected query failure');
});

it('照合IDの一部が消えた一覧は再試行時にIDから読み直す', async () => {
    const rows = ['a', 'b'].map((Id) => ({ Id, CreatedDate: cutoff }));
    let changed = false;
    loadFilterOptions.mockResolvedValue({ options: { section: ['A'] } });
    load.request.mockImplementation(({ input }) => {
        if (input.matchIndex) return { records: changed ? rows.slice(0, 1) : rows };
        if (input.recordIds) changed = true;
        return { records: rows.slice(0, 1) };
    });
    const component = mount();
    await flush();
    await chooseLookup(component, 'section', 'A');
    await search(component);
    const root = component.shadowRoot;
    expect(root.querySelector('[role="alert"]').textContent).toContain('検索結果の履歴が変わりました。');
    [...root.querySelectorAll('lightning-button')].find((button) => button.label === '再試行').click();
    await flush();
    expect(root.querySelector('lightning-datatable').data.map((row) => row.Id)).toEqual(['a']);
});
