import { createElement } from 'lwc';
import ApexBatchExplorer from 'c/apexBatchExplorer';
import loadPage from '@salesforce/apex/ApexBatchExplorerController.loadPage';

jest.mock('@salesforce/apex/ApexBatchExplorerController.loadPage', () => ({ default: jest.fn() }), { virtual: true });

const cutoff = '2026-12-03T02:00:00Z';
const response = (rows = [], nextCursor = '') => ({
    rows,
    cutoff,
    nextCursor,
    columns: [
        { fieldName: 'name', label: 'Job Name' },
        { fieldName: 'scheduler', label: 'Scheduler Class' }
    ]
});
const flush = () =>
    Promise.resolve()
        .then(() => Promise.resolve())
        .then(() => Promise.resolve());
const mount = () => {
    const element = createElement('c-apex-batch-explorer', { is: ApexBatchExplorer });
    document.body.appendChild(element);
    return element;
};
const schedule = (i) => ({ id: String(i), name: '予約' + i, kind: '7', cron: '0 0 2 * * ?', zone: 'Asia/Tokyo' });
afterEach(() => {
    while (document.body.firstChild) document.body.firstChild.remove();
    jest.resetAllMocks();
});

const buttonFor = (root, label) =>
    [...root.querySelectorAll('lightning-button')].find((button) => button.label === label);

it('ジョブ予定は照合済みの予約を250件ずつ表示し、検索で先頭に戻す', async () => {
    loadPage.mockResolvedValueOnce(
        response(Array.from({ length: 251 }, (_, i) => ({ ...schedule(i), scheduler: 'Job' + i })))
    );
    const element = mount();
    const root = element.shadowRoot;
    await flush();
    expect(root.querySelector('lightning-datatable').data).toHaveLength(250);
    expect(buttonFor(root, '前へ').disabled).toBe(true);
    buttonFor(root, '次へ').click();
    await flush();
    expect(root.querySelector('lightning-datatable').data[0].id).toBe('250');
    expect(buttonFor(root, '次へ').disabled).toBe(true);
    const input = root.querySelector('lightning-input');
    input.value = 'Job3';
    input.dispatchEvent(new CustomEvent('change'));
    await flush();
    expect(root.querySelector('lightning-datatable').data[0].id).toBe('3');
    expect(buttonFor(root, '前へ').disabled).toBe(true);
    expect(loadPage).toHaveBeenCalledTimes(1);
    await expect(element).toBeAccessible();
});

it.each(['history', 'batch', 'scheduler'])('%s は操作時だけ次ページを取得し、前の境界に戻る', async (tab) => {
    const first = {
        ...response(
            Array.from({ length: 250 }, (_, i) => schedule(i)),
            'after'
        ),
        totalCount: 251
    };
    loadPage
        .mockResolvedValueOnce(response())
        .mockResolvedValueOnce(first)
        .mockResolvedValueOnce(response([schedule(250)]))
        .mockResolvedValueOnce(first);
    const root = mount().shadowRoot;
    await flush();
    [...root.querySelectorAll('lightning-tab')]
        .find((item) => item.value === tab)
        .dispatchEvent(new CustomEvent('active'));
    await flush();
    expect(loadPage).toHaveBeenCalledTimes(2);
    buttonFor(root, '次へ').click();
    await flush();
    expect(JSON.parse(loadPage.mock.lastCall[0].request)).toEqual({ tab, cursor: 'after', cutoff });
    expect(root.querySelector('p[role=status]').textContent).toContain('251 ～ 251 件 / 全 251 件');
    expect(buttonFor(root, '次へ').disabled).toBe(true);
    buttonFor(root, '前へ').click();
    await flush();
    expect(JSON.parse(loadPage.mock.lastCall[0].request)).toEqual({ tab, cursor: '', cutoff });
    expect(root.querySelector('lightning-datatable').data[0].id).toBe('0');
});

it('クラス検索の変更をまとめて先頭から照会し、タブ変更で待機中の検索を取り消す', async () => {
    jest.useFakeTimers();
    try {
        const first = {
            ...response([schedule(1)], 'after'),
            columns: [{ fieldName: 'className', label: '名前' }],
            totalCount: 251
        };
        loadPage
            .mockResolvedValueOnce(response())
            .mockResolvedValueOnce(first)
            .mockResolvedValueOnce(response([schedule(2)]))
            .mockResolvedValueOnce(first)
            .mockResolvedValueOnce(response());
        const root = mount().shadowRoot;
        await flush();
        const activate = (tab) =>
            [...root.querySelectorAll('lightning-tab')]
                .find((item) => item.value === tab)
                .dispatchEvent(new CustomEvent('active'));
        activate('batch');
        await flush();
        buttonFor(root, '次へ').click();
        await flush();
        const input = root.querySelector('lightning-input');
        input.value = ' Sample_1 ';
        input.dispatchEvent(new CustomEvent('change'));
        const checkbox = [...root.querySelectorAll('lightning-input')].find((item) => item.label === '完全一致');
        checkbox.checked = false;
        checkbox.dispatchEvent(new CustomEvent('change'));
        jest.advanceTimersByTime(300);
        await flush();
        expect(JSON.parse(loadPage.mock.lastCall[0].request)).toEqual({
            tab: 'batch',
            search: 'Sample_1',
            exactMatch: false,
            cursor: '',
            cutoff: null
        });
        expect(buttonFor(root, '前へ').disabled).toBe(true);
        input.value = '';
        input.dispatchEvent(new CustomEvent('change'));
        activate('schedule');
        jest.advanceTimersByTime(300);
        await flush();
        expect(loadPage).toHaveBeenCalledTimes(5);
    } finally {
        jest.useRealTimers();
    }
});

it('履歴のCSVは未表示のページも含み、見出しを一度だけ出力する', async () => {
    const first = {
        ...response([{ id: '1', className: 'First' }], 'after'),
        columns: [{ fieldName: 'className', label: '名前' }],
        totalCount: 2
    };
    loadPage
        .mockResolvedValueOnce(response())
        .mockResolvedValueOnce(first)
        .mockResolvedValueOnce(first)
        .mockResolvedValueOnce(response([{ id: '2', className: 'Last' }]));
    const element = mount();
    await flush();
    [...element.shadowRoot.querySelectorAll('lightning-tab')]
        .find((item) => item.value === 'history')
        .dispatchEvent(new CustomEvent('active'));
    await flush();
    const { csv } = await downloadCsv(element);
    expect(csv.trim()).toBe('"名前"\r\n"First"\r\n"Last"');
});

it('旧タブの遅い応答を破棄して履歴の空状態を保持する', async () => {
    let finish;
    loadPage
        .mockReturnValueOnce(
            new Promise((resolve) => {
                finish = resolve;
            })
        )
        .mockResolvedValueOnce(response());
    const element = mount();
    await flush();
    Array.from(element.shadowRoot.querySelectorAll('lightning-tab'))
        .find((tab) => tab.value === 'history')
        .dispatchEvent(new CustomEvent('active'));
    await flush();
    finish(response([schedule(1)]));
    await flush();
    expect(JSON.parse(loadPage.mock.calls[1][0].request)).toMatchObject({ tab: 'history' });
    expect(element.shadowRoot.querySelector('lightning-datatable')).toBeNull();
    expect(element.shadowRoot.querySelector('[role=status]').textContent).toContain('表示するデータはありません');
});
it.each(['schedule', 'history', 'batch', 'scheduler'])('%s の更新中と完了後に選択タブを維持する', async (tab) => {
    loadPage.mockResolvedValue(response());
    const root = mount().shadowRoot;
    await flush();
    Array.from(root.querySelectorAll('lightning-tab'))
        .find((item) => item.value === tab)
        .dispatchEvent(new CustomEvent('active'));
    await flush();
    let complete;
    loadPage.mockReturnValueOnce(
        new Promise((resolve) => {
            complete = resolve;
        })
    );
    const button = root.querySelector('header lightning-button-icon');
    button.click();
    await flush();
    expect(JSON.parse(loadPage.mock.lastCall[0].request)).toEqual({ tab, cursor: '', cutoff: null });
    expect(button.disabled).toBe(true);
    expect(root.querySelector('lightning-tabset').activeTabValue).toBe(tab);
    expect(root.querySelector('lightning-input[type="search"]')).toBeNull();
    const fieldName = tab === 'schedule' ? 'scheduler' : 'className';
    const label = '更新後の列名';
    complete({
        ...response(),
        columns: [
            { fieldName: 'id', label: 'ID' },
            { fieldName, label }
        ]
    });
    await flush();
    expect(button.disabled).toBe(false);
    expect(root.querySelector('lightning-input')).toMatchObject({ label, placeholder: label + 'で検索' });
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
    expect(element.shadowRoot.querySelector('header lightning-button-icon')).toMatchObject({
        iconName: 'utility:refresh',
        alternativeText: '更新',
        title: '更新'
    });
    expect(element.shadowRoot.querySelector('lightning-tab lightning-button').disabled).toBe(true);
});
async function downloadCsv(element) {
    const create = URL.createObjectURL;
    const revoke = URL.revokeObjectURL;
    URL.createObjectURL = jest.fn(() => 'blob:download');
    URL.revokeObjectURL = jest.fn();
    try {
        const link = element.shadowRoot.querySelector('a[data-export]');
        const click = jest.spyOn(link, 'click').mockImplementation(() => {});
        Array.from(element.shadowRoot.querySelectorAll('lightning-button'))
            .find((button) => button.label === 'CSV出力')
            .dispatchEvent(new CustomEvent('click'));
        await flush();
        expect(click).toHaveBeenCalledTimes(1);
        const reader = new FileReader();
        const result = new Promise((resolve) => {
            reader.onload = () => resolve(reader.result);
        });
        reader.readAsText(URL.createObjectURL.mock.calls[0][0]);
        const csv = await result;
        return { csv, filename: link.download };
    } finally {
        element.remove();
        URL.createObjectURL = create;
        URL.revokeObjectURL = revoke;
    }
}

it.each(['', 'nightjob'])('検索条件「%s」で表示された行だけを保存する', async (keyword) => {
    loadPage.mockResolvedValueOnce(
        response(Array.from({ length: 51 }, (_, i) => ({ ...schedule(i), scheduler: i === 50 ? 'NightJob' : null })))
    );
    const element = mount();
    await flush();
    const input = element.shadowRoot.querySelector('lightning-input');
    input.value = keyword;
    input.dispatchEvent(new CustomEvent('change'));
    await flush();
    const { csv, filename } = await downloadCsv(element);
    expect(csv).not.toMatch(/ApexクラスID|取得基準日時|利用者タイムゾーン/);
    expect(csv).toContain('"予約50"');
    expect(csv.includes('"予約0"')).toBe(!keyword);
    expect(filename).toMatch(/^ジョブ予定_.*\.csv$/);
});

it('ジョブ履歴のIDと種別はCSVに残し、一覧から除外する', async () => {
    const columns = [
        { fieldName: 'id', label: 'ジョブ' },
        { fieldName: 'className', label: '名前' },
        { fieldName: 'kind', label: 'ジョブ種別' },
        { fieldName: 'state', label: '状況' },
        { fieldName: 'extendedStatus', label: '状況の詳細' }
    ];
    const rows = [
        {
            id: '707example',
            className: 'ExampleBatch',
            kind: 'BatchApex',
            state: '失敗',
            extendedStatus: 'First error: A, B'
        }
    ];
    loadPage.mockResolvedValueOnce(response()).mockResolvedValueOnce({ ...response(rows), columns });
    const element = mount();
    await flush();
    const root = element.shadowRoot;
    [...root.querySelectorAll('lightning-tab')]
        .find((tab) => tab.value === 'history')
        .dispatchEvent(new CustomEvent('active'));
    await flush();
    const table = root.querySelector('lightning-datatable');
    expect(table.columns.map((column) => column.fieldName)).toEqual(['className', 'state', 'extendedStatus']);
    expect(table.data[0].id).toBe('707example');
    const { csv } = await downloadCsv(element);
    expect(csv.trim()).toBe(
        '"ジョブ","名前","ジョブ種別","状況","状況の詳細"\r\n"707example","ExampleBatch","BatchApex","失敗","First error: A, B"'
    );
});

it('再接続後の一覧を離脱前の失敗で置き換えない', async () => {
    let rejectFirst;
    loadPage
        .mockReturnValueOnce(
            new Promise((resolve, reject) => {
                rejectFirst = reject;
            })
        )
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

it('予約名を検索対象から除き、0件時は出力を止めてクリアで全件を戻す', async () => {
    loadPage.mockResolvedValueOnce(response([{ ...schedule(1), scheduler: 'NightJob' }, schedule(2)]));
    const root = mount().shadowRoot;
    await flush();
    expect([...root.querySelectorAll('lightning-tab')].map((tab) => tab.label)).toEqual([
        'ジョブ予定',
        'ジョブ履歴',
        'スケジューラクラス',
        'バッチクラス'
    ]);
    const input = root.querySelector('lightning-input');
    const before = root.querySelector('lightning-datatable');
    before.dispatchEvent(new CustomEvent('resize', { detail: { columnWidths: [110, 220], isUserTriggered: true } }));
    before.dispatchEvent(
        new CustomEvent('headeraction', {
            detail: {
                action: { name: 'wrapText' },
                columnDefinition: before.columns[0]
            }
        })
    );
    input.value = '予約';
    input.dispatchEvent(new CustomEvent('change'));
    await flush();
    expect(root.querySelector('lightning-tab lightning-button').disabled).toBe(true);
    const footer = root.querySelector('p[role=status]');
    expect(footer.textContent).toMatch(/^0件・取得基準日時\s+2026-/);
    const checkbox = [...root.querySelectorAll('lightning-input')].find((item) => item.label === '完全一致');
    expect(checkbox.checked).toBe(true);
    input.value = 'night';
    input.dispatchEvent(new CustomEvent('change'));
    await flush();
    expect(root.querySelector('lightning-datatable')).toBeNull();
    checkbox.checked = false;
    checkbox.dispatchEvent(new CustomEvent('change'));
    await flush();
    expect(footer.textContent).toMatch(/^1 ～ 1 件 \/ 全 1 件・取得基準日時/);
    expect(root.querySelector('lightning-datatable').data.map((row) => row.id)).toEqual(['1']);
    const restored = root.querySelector('lightning-datatable');
    expect(restored.columns[0]).toMatchObject({ initialWidth: 110, wrapText: true });
    expect(restored.columns[1]).toMatchObject({ initialWidth: 220, wrapText: false });
    restored.dispatchEvent(
        new CustomEvent('headeraction', {
            detail: {
                action: { name: 'clipText' },
                columnDefinition: restored.columns[0]
            }
        })
    );
    expect(root.querySelector('lightning-tab lightning-button').disabled).toBe(false);
    input.value = '';
    input.dispatchEvent(new CustomEvent('change'));
    await flush();
    expect(root.querySelector('lightning-datatable').data).toHaveLength(2);
    expect(root.querySelector('lightning-datatable').columns[0]).toMatchObject({ initialWidth: 110, wrapText: false });
    expect(footer.textContent).toMatch(/^1 ～ 2 件 \/ 全 2 件・取得基準日時/);
    expect(loadPage).toHaveBeenCalledTimes(1);
});
