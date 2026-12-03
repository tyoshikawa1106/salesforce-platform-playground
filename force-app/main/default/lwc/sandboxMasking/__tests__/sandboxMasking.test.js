import { createSectionGroups } from '../sandboxMaskingLogic';
import { createElement } from 'lwc';
import SandboxMasking from 'c/sandboxMasking';
import getFields from '@salesforce/apex/SandboxMaskingController.getFields';
import preview from '@salesforce/apex/SandboxMaskingController.preview';
import startRun from '@salesforce/apex/SandboxMaskingController.startRun';

jest.mock('@salesforce/apex/SandboxMaskingController.getFields', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/SandboxMaskingController.preview', () => ({ default: jest.fn() }), { virtual: true });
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
        getFields.mockImplementation(async ({ objectName }) => (['Task', 'Event'].includes(objectName)
            ? [{ label: '説明', value: 'Description', dataType: 'TEXTAREA', methods: ['DESCRIPTION'] }]
            : [{ label: 'メール', value: 'Email', dataType: 'EMAIL', methods: ['EMAIL'] }]));
        preview.mockResolvedValue({Account: 4, Contact: 6, Lead: 1, Task: 2, Event: 3});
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
            expect(box.querySelector('h3').textContent).toBe('説明');
            expect([...box.querySelector('tbody tr').children].map((cell) => cell.textContent)).toEqual([
                '説明', 'Description', '********'
            ]);
        }
        expect(root.querySelector('header').nextElementSibling.contains(boxes[0])).toBe(true);
        for (const box of [...boxes].slice(0, 3)) {
            const table = box.querySelector('table');
            expect(box.querySelector('h3').textContent).toBe('メール型項目');
            expect([...table.querySelectorAll('thead th')].map((cell) => cell.textContent)).toEqual(['項目名', 'API参照名', '置換方法']);
            expect([...table.querySelector('tbody tr').children].map((cell) => cell.textContent)).toEqual([
                'メール', 'Email', '架空メール（レコード ID@example.com）'
            ]);
        }
        expect(root.querySelectorAll('lightning-button')).toHaveLength(1);
        const run = root.querySelector('header lightning-button');
        run.click();
        run.click();
        await flush();
        expect(startRun).toHaveBeenCalledTimes(1);
        expect(startRun).toHaveBeenCalledWith();
        expect(run.disabled).toBe(true);
        await expect(element).toBeAccessible();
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
        preview.mockRejectedValue({body:{message:'参照・更新権限が必要です。'}});
        const element = await mount();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('権限');
        expect(element.shadowRoot.querySelector('lightning-button').disabled).toBe(true);
    });

    it('再接続前の件数照会の応答を破棄する', async () => {
        let resolveOld;
        preview.mockImplementationOnce(() => new Promise((resolve) => {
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
