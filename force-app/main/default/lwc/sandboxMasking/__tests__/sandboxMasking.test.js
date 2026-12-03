import { createSectionGroups } from '../sandboxMaskingLogic';
import { createElement } from 'lwc';
import SandboxMasking from 'c/sandboxMasking';
import LightningConfirm from 'lightning/confirm';
import getPreview from '@salesforce/apex/SandboxMaskingController.getPreview';
import startRun from '@salesforce/apex/SandboxMaskingController.startRun';

jest.mock('lightning/confirm', () => ({ __esModule: true, default: { open: jest.fn() } }), { virtual: true });
jest.mock('@salesforce/apex/SandboxMaskingController.getPreview', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/SandboxMaskingController.startRun', () => ({ default: jest.fn() }), { virtual: true });

/**
 * 非同期処理と画面の更新を待つ
 */
async function flush() {
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
}

/**
 * コンポーネントを画面に追加して初期表示を待つ
 */
async function mount() {
    const element = createElement('c-sandbox-masking', { is: SandboxMasking });
    document.body.appendChild(element);
    await flush();
    return element;
}

describe('Sandboxマスキング', () => {
    beforeEach(() => {
        const customerFields = [{ label: 'メール', value: 'Email', dataType: 'EMAIL', methods: ['EMAIL'] }];
        const activityFields = [{ label: '説明', value: 'Description', dataType: 'TEXTAREA', methods: ['DESCRIPTION'] }];
        getPreview.mockResolvedValue({
            Account: { recordCount: 4, fields: customerFields },
            Contact: { recordCount: 6, fields: customerFields },
            Lead: { recordCount: 1, fields: customerFields },
            Task: { recordCount: 2, fields: activityFields },
            Event: { recordCount: 3, fields: activityFields }
        });
        LightningConfirm.open.mockResolvedValue(true);
        startRun.mockResolvedValue('job');
    });

    afterEach(() => {
        while (document.body.firstChild) document.body.firstChild.remove();
        jest.resetAllMocks();
    });

    it('全対象のルール・件数を表示し1回で一括受付する', async () => {
        const element = await mount();
        const root = element.shadowRoot;
        expect([...root.querySelectorAll('h2')].map((h) => h.textContent)).toEqual([
            '取引先 - Account（4 件）', '取引先責任者 - Contact（6 件）', 'リード - Lead（1 件）', 'ToDo - Task（2 件）', '行動 - Event（3 件）'
        ]);
        const boxes = root.querySelectorAll('section.slds-box');
        expect(boxes).toHaveLength(5);
        for (const box of [...boxes].slice(3)) {
            expect(box.querySelector('table').parentElement.classList.contains('slds-scrollable')).toBe(false);
            expect(box.querySelector('table').parentElement.hasAttribute('tabindex')).toBe(false);
            expect(box.querySelector('[data-group="activity"] h3').textContent).toBe('活動情報');
            expect([...box.querySelector('tbody tr').children].map((cell) => cell.textContent)).toEqual([
                '説明', 'Description', '********'
            ]);
        }
        expect(root.querySelector('header').nextElementSibling.contains(boxes[0])).toBe(true);
        for (const box of [...boxes].slice(0, 3)) {
            const table = box.querySelector('table');
            expect(table.parentElement.hasAttribute('tabindex')).toBe(false);
            expect(box.querySelector('h3').textContent).toBe('メール型項目');
            expect([...table.querySelectorAll('thead th')].map((cell) => cell.textContent)).toEqual(['項目名', 'API参照名', '置換方法']);
            expect([...table.querySelector('tbody tr').children].map((cell) => cell.textContent)).toEqual([
                'メール', 'Email', '架空メール（レコード ID@example.com）'
            ]);
        }
        expect(root.querySelectorAll('lightning-button')).toHaveLength(1);
        const run = root.querySelector('header lightning-button');
        expect(getPreview).toHaveBeenCalledTimes(1);
        run.click();
        run.click();
        expect(LightningConfirm.open).toHaveBeenCalledTimes(1);
        expect(LightningConfirm.open).toHaveBeenCalledWith(expect.objectContaining({ message: expect.stringContaining('16 件') }));
        expect(startRun).not.toHaveBeenCalled();
        await flush();
        expect(startRun).toHaveBeenCalledTimes(1);
        expect(startRun).toHaveBeenCalledWith();
        expect(run.disabled).toBe(true);
        await expect(element).toBeAccessible();
    });

    it.each(['EMAIL', 'PHONE'])('%sの表は6行目からスクロールする', (type) => {
        const fields = Array.from({ length: 6 }, (_, index) => ({
            label: String(index), value: String(index), dataType: type, methods: [type]
        }));
        for (const count of [5, 6]) {
            const [group] = createSectionGroups(fields.slice(0, count), '取引先');
            expect(group.sections[0].tabIndex).toBe(count === 6 ? 0 : null);
            expect(group.sections[0].rows).toHaveLength(count);
        }
    });

    it('キャンセルすると送信せず、再確認してOKを押した場合だけ開始する', async () => {
        LightningConfirm.open.mockResolvedValueOnce(false);
        const element = await mount();
        const button = element.shadowRoot.querySelector('header lightning-button');
        button.click();
        await flush();
        expect(startRun).not.toHaveBeenCalled();
        expect(button.disabled).toBe(false);
        button.click();
        await flush();
        expect(startRun).toHaveBeenCalledTimes(1);
    });

    it('離脱前のOK応答は再接続後の受付を開始しない', async () => {
        let resolveOld;
        LightningConfirm.open.mockImplementationOnce(() => new Promise(resolve => { resolveOld = resolve; }));
        const element = await mount();
        element.shadowRoot.querySelector('header lightning-button').click();
        element.remove();
        document.body.appendChild(element);
        await flush();
        resolveOld(true);
        await flush();
        expect(startRun).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('header lightning-button').disabled).toBe(false);
    });

    it('確認画面を開けない場合は処理を開始せず再試行できる', async () => {
        LightningConfirm.open.mockRejectedValueOnce(new Error());
        const element = await mount();
        const button = element.shadowRoot.querySelector('header lightning-button');
        button.click();
        await flush();
        expect(startRun).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('確認画面');
        expect(button.disabled).toBe(false);
    });

    it('空の型を除外し固定ルールを表示する', () => {
        const groups = createSectionGroups([
            { label: '取引先名', value: 'Name', dataType: 'STRING', methods: ['TEXT'] },
            { label: '郵送先の町名・番地', value: 'PersonMailingStreet', dataType: 'TEXTAREA', methods: ['STREET'] }
        ], '取引先');
        expect(groups).toHaveLength(1);
        const sections = groups[0].sections;
        expect(sections.map((section) => section.label)).toEqual(['取引先名', '住所']);
        expect(sections[1].rows[0].method).toBe('◯◯◯◯ ◯◯◯◯');
    });

    it('一方の対象が取得できなければ実行しない', async () => {
        getPreview.mockRejectedValue({body:{message:'参照・更新権限が必要です。'}});
        const element = await mount();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('権限');
        expect(element.shadowRoot.querySelector('lightning-button').disabled).toBe(true);
    });

    it('再接続前の件数照会の応答を破棄する', async () => {
        let resolveOld;
        getPreview.mockImplementationOnce(() => new Promise((resolve) => {
            resolveOld = resolve;
        }));
        const element = await mount();
        element.remove();
        document.body.appendChild(element);
        resolveOld({Account:99, Contact:99});
        await flush();
        expect(element.shadowRoot.textContent).not.toContain('99 件');
    });
});
