import { createElement } from 'lwc';
import ApexBatchExplorer from 'c/apexBatchExplorer';
import loadPage from '@salesforce/apex/ApexBatchExplorerController.loadPage';

jest.mock('@salesforce/apex/ApexBatchExplorerController.loadPage', () => ({default: jest.fn()}), {virtual:true});

const cutoff = '2026-12-03T02:00:00Z';
const response = (rows = [], nextCursor = '') => ({rows, cutoff, nextCursor, columns: [{fieldName:'name', label:'Job Name'}]});
const flush = () => Promise.resolve().then(() => Promise.resolve()).then(() => Promise.resolve());
const mount = () => {
    const element = createElement('c-apex-batch-explorer', {is: ApexBatchExplorer});
    document.body.appendChild(element);
    return element;
};
const schedule = i => ({id:String(i), name:'予約' + i, kind:'7', cron:'0 0 2 * * ?', zone:'Asia/Tokyo'});
afterEach(() => {
    while (document.body.firstChild) document.body.firstChild.remove();
    jest.resetAllMocks();
});

it('取得した全件を同じ表に表示し、選択タブ内にCSV出力を置く', async () => {
    loadPage.mockResolvedValueOnce(response(Array.from({length:50}, (_, i) => schedule(i)), 'after'))
        .mockResolvedValueOnce(response([schedule(100)]));
    const element = mount();
    await flush();
    expect(JSON.parse(loadPage.mock.calls[1][0].request)).toMatchObject({cursor:'after', cutoff});
    const table = element.shadowRoot.querySelector('lightning-datatable');
    expect(table.data).toHaveLength(51);
    expect(table.data[50].id).toBe('100');
    expect(element.shadowRoot.querySelector('nav, lightning-input, lightning-combobox')).toBeNull();
    expect(element.shadowRoot.querySelector('lightning-tab lightning-button').label).toBe('CSV出力');
    await expect(element).toBeAccessible();
});
it('旧タブの遅い応答を破棄して履歴の空状態を保持する', async () => {
    let finish;
    loadPage.mockReturnValueOnce(new Promise(resolve => { finish = resolve; })).mockResolvedValueOnce(response());
    const element = mount();
    await flush();
    Array.from(element.shadowRoot.querySelectorAll('lightning-tab')).find(tab => tab.value === 'history').dispatchEvent(new CustomEvent('active'));
    await flush();
    finish(response([schedule(1)]));
    await flush();
    expect(JSON.parse(loadPage.mock.calls[1][0].request)).toMatchObject({tab:'history'});
    expect(element.shadowRoot.querySelector('lightning-datatable')).toBeNull();
    expect(element.shadowRoot.querySelector('[role=status]').textContent).toContain('表示するデータはありません');
});
it.each(['schedule', 'history', 'batch', 'scheduler'])('%s の更新中と完了後に選択タブを維持する', async tab => {
    loadPage.mockResolvedValue(response());
    const root = mount().shadowRoot;
    await flush();
    Array.from(root.querySelectorAll('lightning-tab')).find(item => item.value === tab).dispatchEvent(new CustomEvent('active'));
    await flush();
    let complete;
    loadPage.mockReturnValueOnce(new Promise(resolve => { complete = resolve; }));
    const button = root.querySelector('header lightning-button');
    button.click();
    await flush();
    expect(JSON.parse(loadPage.mock.lastCall[0].request)).toEqual({ tab, cursor: '', cutoff: null });
    expect(button.disabled).toBe(true);
    expect(root.querySelector('lightning-tabset').activeTabValue).toBe(tab);
    complete(response());
    await flush();
    expect(button.disabled).toBe(false);
    expect(root.querySelector('lightning-tabset').activeTabValue).toBe(tab);
});
it('取得エラー時の再試行で復旧し、通常時にはタブ内でCSV出力できる', async () => {
    loadPage.mockRejectedValueOnce(new Error()).mockResolvedValueOnce(response());
    const element = mount();
    await flush();
    expect(element.shadowRoot.querySelector('[role=alert]')).toBeTruthy();
    const retry = element.shadowRoot.querySelector('[role=alert] lightning-button');
    expect(retry.label).toBe('再試行');
    retry.dispatchEvent(new CustomEvent('click'));
    await flush();
    expect(element.shadowRoot.querySelector('[role=alert]')).toBeNull();
    expect(element.shadowRoot.querySelector('header lightning-button').label).toBe('更新');
    expect(element.shadowRoot.querySelector('lightning-tab lightning-button').disabled).toBe(true);
});
it('ダウンロードには表示された全件を含める', async () => {
    loadPage.mockResolvedValueOnce(response(Array.from({length:51}, (_, i) => schedule(i))));
    const element = mount();
    await flush();
    const create = URL.createObjectURL;
    const revoke = URL.revokeObjectURL;
    URL.createObjectURL = jest.fn(() => 'blob:download');
    URL.revokeObjectURL = jest.fn();
    try {
        const link = element.shadowRoot.querySelector('a[data-export]');
        const click = jest.spyOn(link, 'click').mockImplementation(() => {});
        Array.from(element.shadowRoot.querySelectorAll('lightning-button')).find(button => button.label === 'CSV出力').dispatchEvent(new CustomEvent('click'));
        expect(click).toHaveBeenCalledTimes(1);
        const reader = new FileReader();
        const result = new Promise(resolve => { reader.onload = () => resolve(reader.result); });
        reader.readAsText(URL.createObjectURL.mock.calls[0][0]);
        const csv = await result;
        expect(csv).not.toMatch(/ApexクラスID|取得基準日時|利用者タイムゾーン/);
        expect(csv).toContain('"予約50"');
        expect(link.download).toMatch(/^ジョブ予定_.*\.csv$/);
    } finally {
        element.remove();
        URL.createObjectURL = create;
        URL.revokeObjectURL = revoke;
    }
});

it('再接続後の一覧を離脱前の失敗で置き換えない', async () => {
    let rejectFirst;
    loadPage.mockReturnValueOnce(new Promise((resolve, reject) => { rejectFirst = reject; }))
        .mockResolvedValueOnce(response([schedule(3)]));
    const element = mount();
    element.remove();
    document.body.appendChild(element);
    await flush();
    rejectFirst(new Error());
    await flush();
    expect(element.shadowRoot.querySelector('[role=alert]')).toBeNull();
    expect(element.shadowRoot.querySelector('lightning-datatable').data[0].name).toBe('予約3');
});
