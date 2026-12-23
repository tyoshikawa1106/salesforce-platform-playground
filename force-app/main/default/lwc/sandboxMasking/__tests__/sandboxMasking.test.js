import { createSectionGroups } from '../sandboxMaskingLogic';
import { createElement } from 'lwc';
import SandboxMasking from 'c/sandboxMasking';
import LightningConfirm from 'lightning/confirm';
import getAdditionalObjects from '@salesforce/apex/SandboxMaskingController.getAdditionalObjects';
import getAdditionalCount from '@salesforce/apex/SandboxMaskingController.getAdditionalCount';
import getFields from '@salesforce/apex/SandboxMaskingController.getFields';
import getPopulatedPreview from '@salesforce/apex/SandboxMaskingController.getPopulatedPreview';
import getPreview from '@salesforce/apex/SandboxMaskingController.getPreview';
import startRun from '@salesforce/apex/SandboxMaskingController.startRunWithFields';

jest.mock('@salesforce/apex/SandboxMaskingController.getAdditionalObjects', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/SandboxMaskingController.getAdditionalCount', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/SandboxMaskingController.getFields', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('lightning/confirm', () => ({ __esModule: true, default: { open: jest.fn() } }), { virtual: true });
jest.mock('@salesforce/apex/SandboxMaskingController.getPopulatedPreview', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/SandboxMaskingController.getPreview', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/SandboxMaskingController.startRunWithFields', () => ({ default: jest.fn() }), {
    virtual: true
});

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
    await new Promise((resolve) => require('timers').setImmediate(resolve));
    return element;
}

/** 入力欄の編集をコンポーネントに通知する */
function edit(input, value) {
    input.value = value;
    input.dispatchEvent(new CustomEvent('change'));
}

/** モーダルの検索語を変更して候補の描画を待つ */
async function searchFor(root, term) {
    const input = root.querySelector('[role="combobox"]');
    input.value = term;
    input.dispatchEvent(new CustomEvent('input'));
    await flush();
}

function buttonByLabel(root, label) {
    return [...root.querySelectorAll('lightning-button')].find((button) => button.label === label);
}

describe('Sandboxマスキング', () => {
    beforeEach(() => {
        getAdditionalObjects.mockResolvedValue([]);
        getPopulatedPreview.mockResolvedValue({});
        const customerFields = [{ label: 'メール', value: 'Email', dataType: 'EMAIL', methods: ['EMAIL'] }];
        const activityFields = [
            { label: '説明', value: 'Description', dataType: 'TEXTAREA', methods: ['DESCRIPTION'] }
        ];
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

    it('同じ項目がある別の表に折り返しや列幅の操作が波及しない', async () => {
        const element = await mount();
        const [first, second] = element.shadowRoot.querySelectorAll('table');
        const menu = first.querySelector('lightning-button-menu');
        menu.dispatchEvent(new CustomEvent('select', { detail: { value: 'wrap' } }));
        const handle = first.querySelector('[role="separator"]');
        const width = second.style.width;
        handle.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowRight' }));
        await Promise.resolve();
        expect(first.querySelector('tbody th').dataset.wrap).toBe('true');
        expect(second.querySelector('tbody th').dataset.wrap).toBe('false');
        expect(second.style.width).toBe(width);
        expect(parseFloat(first.style.width)).toBe(parseFloat(width) + 16);
    });

    it('全対象のルール・件数を表示し1回で一括受付する', async () => {
        const element = await mount();
        const root = element.shadowRoot;
        expect([...root.querySelectorAll('main section h2')].map((h) => h.textContent)).toEqual([
            '取引先 - Account（4件）',
            '取引先責任者 - Contact（6件）',
            'リード - Lead（1件）',
            'ToDo - Task（2件）',
            '行動 - Event（3件）'
        ]);
        const boxes = root.querySelectorAll('section.slds-box');
        expect(boxes).toHaveLength(5);
        for (const box of [...boxes].slice(3)) {
            expect(box.querySelector('table').parentElement.classList.contains('slds-scrollable')).toBe(false);
            expect(box.querySelector('table').parentElement.hasAttribute('tabindex')).toBe(false);
            expect(box.querySelector('[data-group="activity"] h3').textContent).toBe('活動情報');
            expect([...box.querySelector('tbody tr').children].map((cell) => cell.textContent)).toEqual([
                '説明',
                'Description',
                '********'
            ]);
        }
        expect(root.querySelector('header').nextElementSibling.contains(boxes[0])).toBe(true);
        for (const box of [...boxes].slice(0, 3)) {
            const table = box.querySelector('table');
            expect(table.parentElement.hasAttribute('tabindex')).toBe(false);
            expect(box.querySelector('h3').textContent).toBe('メール型項目');
            expect([...table.querySelectorAll('thead th')].map((cell) => cell.textContent)).toEqual([
                '項目名',
                'API参照名',
                '置換方法'
            ]);
            expect([...table.querySelector('tbody tr').children].map((cell) => cell.textContent)).toEqual([
                'メール',
                'Email',
                '架空メール（レコード ID@example.com）'
            ]);
        }
        expect([...root.querySelectorAll('header lightning-button')].map((button) => button.label)).toEqual([
            'オブジェクトを追加',
            'マスキングを実行'
        ]);
        const run = buttonByLabel(root, 'マスキングを実行');
        expect(getPreview).toHaveBeenCalledTimes(1);
        run.click();
        run.click();
        expect(LightningConfirm.open).toHaveBeenCalledTimes(1);
        expect(LightningConfirm.open).toHaveBeenCalledWith(
            expect.objectContaining({ message: expect.stringContaining('16件') })
        );
        expect(startRun).not.toHaveBeenCalled();
        await flush();
        expect(startRun).toHaveBeenCalledTimes(1);
        expect(startRun).toHaveBeenCalledWith({ fieldsByObject: {} });
        expect(root.querySelector('.slds-theme_success[role="status"]').textContent).toContain('Chatterフィード');
        expect(run.disabled).toBe(true);
        await expect(element).toBeAccessible();
    });

    it.each(['EMAIL', 'PHONE'])('%sの表は6行目からスクロールする', (type) => {
        const fields = Array.from({ length: 6 }, (_, index) => ({
            label: String(index),
            value: String(index),
            dataType: type,
            methods: [type]
        }));
        for (const count of [5, 6]) {
            const [group] = createSectionGroups(fields.slice(0, count), '取引先');
            expect(group.sections[0].tabIndex).toBe(count === 6 ? 0 : null);
            expect(group.sections[0].rows).toHaveLength(count);
        }
    });

    it('手動設定の編集中は表の高さ監視を張り直さず、離脱時に解除する', async () => {
        const preview = await getPreview();
        preview.Account.fields = Array.from({ length: 6 }, (_, index) => ({
            label: String(index),
            value: 'Phone' + index,
            dataType: 'PHONE',
            methods: ['PHONE']
        }));
        getPreview.mockResolvedValue(preview);
        const previous = global.ResizeObserver;
        const observer = { observe: jest.fn(), disconnect: jest.fn() };
        global.ResizeObserver = jest.fn(() => observer);
        try {
            const element = await mount();
            expect(observer.observe).toHaveBeenCalledTimes(1);
            edit(element.shadowRoot.querySelector('lightning-textarea'), 'Description');
            await flush();
            expect(observer.observe).toHaveBeenCalledTimes(1);
            expect(observer.disconnect).not.toHaveBeenCalled();
            element.remove();
            expect(observer.disconnect).toHaveBeenCalledTimes(1);
        } finally {
            global.ResizeObserver = previous;
        }
    });

    it('オブジェクト別の入力を送り、拒否時は修正でき、受付後に入力を消去する', async () => {
        const element = await mount();
        const inputs = element.shadowRoot.querySelectorAll('lightning-textarea');
        expect(inputs[0].label).toBe('項目のAPI名（カンマまたは改行区切り）');
        expect(inputs[0].fieldLevelHelp).toBe('テキスト、テキストエリア、ロングテキストエリア');
        expect([...inputs].map((input) => input.dataset.object)).toEqual([
            'Account',
            'Contact',
            'Lead',
            'Task',
            'Event'
        ]);
        edit(inputs[0], 'Memo__c,Code__c');
        edit(inputs[4], 'MissingField__c');
        startRun.mockRejectedValueOnce({ body: { message: 'Event.MissingField__c：項目が存在しません。' } });
        const run = buttonByLabel(element.shadowRoot, 'マスキングを実行');
        run.click();
        await flush();
        expect(startRun).toHaveBeenCalledWith({
            fieldsByObject: { Account: 'Memo__c,Code__c', Event: 'MissingField__c' }
        });
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('Event.MissingField__c');
        const restored = element.shadowRoot.querySelectorAll('lightning-textarea');
        expect(restored[0].value).toBe('Memo__c,Code__c');
        edit(restored[4], 'Note__c\nMemo__c');
        run.click();
        await flush();
        expect(startRun).toHaveBeenLastCalledWith({
            fieldsByObject: { Account: 'Memo__c,Code__c', Event: 'Note__c\nMemo__c' }
        });
        expect(element.shadowRoot.querySelector('lightning-textarea')).toBeNull();
        const locked = element.shadowRoot.querySelectorAll('.c-locked-control textarea');
        expect(locked).toHaveLength(5);
        expect([...locked].every((field) => field.disabled && field.value === '')).toBe(true);
    });

    it('商談とカスタムオブジェクトを追加し、空欄・重複を防いで削除後の対象だけを送る', async () => {
        getAdditionalObjects.mockResolvedValue([
            { value: 'Opportunity', label: '商談' },
            { value: 'Survey__c', label: '調査' }
        ]);
        getAdditionalCount.mockResolvedValue(3);
        getFields.mockResolvedValue([]);
        const element = await mount();
        const root = element.shadowRoot;
        const clickLabel = (label) => buttonByLabel(root, label).click();
        clickLabel('オブジェクトを追加');
        await flush();
        const search = root.querySelector('[role="combobox"]');
        const searchIcon = search.parentElement.querySelector('span.slds-input__icon_right lightning-icon');
        expect(searchIcon.iconName).toBe('utility:search');
        expect(searchIcon.parentElement.style.pointerEvents).toBe('none');
        search.value = 'oppor';
        search.dispatchEvent(new CustomEvent('input'));
        await flush();
        expect(root.querySelectorAll('[role="option"][data-name]')).toHaveLength(1);
        const option = root.querySelector('[role="option"][data-name="Opportunity"]');
        expect(option.querySelector('c-lookup-object-icon').objectApiName).toBe('Opportunity');
        const optionLabel = option.textContent.trim();
        expect(optionLabel).toBe('商談（Opportunity）');
        option.click();
        await flush();
        expect(root.querySelectorAll('main section h2')).toHaveLength(5);
        expect(root.querySelector('[role="option"][data-name="Opportunity"]')).toBeNull();
        const pill = root.querySelector('lightning-pill');
        expect(pill.label).toBe(optionLabel);
        expect(search.compareDocumentPosition(pill) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
        expect(root.querySelector('[role="listbox"]')).toBeNull();
        search.value = '調査';
        search.dispatchEvent(new CustomEvent('input'));
        await flush();
        search.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter' }));
        await flush();
        expect(getAdditionalCount).not.toHaveBeenCalled();
        expect([...root.querySelectorAll('lightning-pill')].map((item) => item.name)).toEqual([
            'Opportunity',
            'Survey__c'
        ]);
        clickLabel('OK');
        await flush();
        await flush();
        expect(root.querySelectorAll('main section h2')).toHaveLength(7);
        expect(root.querySelector('[role="combobox"]')).toBeNull();
        const opportunity = root.querySelector('lightning-textarea[data-object="Opportunity"]');
        expect(opportunity.required).toBe(true);
        clickLabel('マスキングを実行');
        expect(LightningConfirm.open).not.toHaveBeenCalled();
        edit(opportunity, 'Memo__c');
        clickLabel('オブジェクトを追加');
        await flush();
        expect([...root.querySelectorAll('lightning-pill')].map((item) => item.name)).toEqual([
            'Opportunity',
            'Survey__c'
        ]);
        await searchFor(root, '商談');
        expect(root.querySelectorAll('[role="option"]')).toHaveLength(0);
        expect(root.querySelector('[role="dialog"] [role="status"]').textContent).toContain(
            '該当するオブジェクトがありません'
        );
        clickLabel('キャンセル');
        await flush();
        root.querySelector('lightning-button-icon[data-name="Survey__c"]').click();
        await flush();
        clickLabel('マスキングを実行');
        await flush();
        expect(LightningConfirm.open).toHaveBeenCalledWith(
            expect.objectContaining({ message: expect.stringContaining('6オブジェクト') })
        );
        expect(startRun).toHaveBeenCalledWith({ fieldsByObject: { Opportunity: 'Memo__c' } });
    });

    it('選択解除・キャンセルはフォームに反映せず、読込失敗後は同じ選択を再試行できる', async () => {
        getAdditionalObjects.mockResolvedValue([
            { value: 'Case', label: 'ケース' },
            { value: 'Asset', label: '納入商品' }
        ]);
        getAdditionalCount.mockResolvedValue(0);
        getFields.mockResolvedValue([]);
        const root = (await mount()).shadowRoot;
        const background = root.querySelector('main');
        expect(background.hasAttribute('inert')).toBe(false);
        const click = (label) => buttonByLabel(root, label).click();
        click('オブジェクトを追加');
        await flush();
        expect(background.hasAttribute('inert')).toBe(true);
        expect(buttonByLabel(root, 'OK').disabled).toBe(true);
        await searchFor(root, 'Case');
        root.querySelector('[data-name="Case"]').click();
        await flush();
        root.querySelector('lightning-pill').dispatchEvent(new CustomEvent('remove'));
        await flush();
        expect(buttonByLabel(root, 'OK').disabled).toBe(true);
        await searchFor(root, 'Case');
        root.querySelector('[data-name="Case"]').click();
        await flush();
        root.querySelector('[role="dialog"]').dispatchEvent(
            new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true })
        );
        await flush();
        expect(root.querySelector('[role="dialog"]')).toBeNull();
        expect(background.hasAttribute('inert')).toBe(false);
        expect(getAdditionalCount).not.toHaveBeenCalled();
        click('オブジェクトを追加');
        await flush();
        expect(background.hasAttribute('inert')).toBe(true);
        expect(root.querySelector('lightning-pill')).toBeNull();
        await searchFor(root, 'Case');
        root.querySelector('[role="option"][data-name="Case"]').click();
        await flush();
        await searchFor(root, 'Asset');
        root.querySelector('[role="option"][data-name="Asset"]').click();
        await flush();
        getFields.mockRejectedValueOnce({ body: { message: '項目取得失敗' } });
        click('OK');
        await flush();
        await flush();
        expect(root.querySelector('[role="alert"]').textContent).toContain('項目取得失敗');
        expect(background.hasAttribute('inert')).toBe(true);
        expect(root.querySelectorAll('main section h2')).toHaveLength(5);
        expect(root.querySelectorAll('[role="dialog"] lightning-pill')).toHaveLength(2);
        click('OK');
        await flush();
        await flush();
        expect(background.hasAttribute('inert')).toBe(false);
        expect([...root.querySelectorAll('lightning-textarea')].slice(-2).map((field) => field.dataset.object)).toEqual(
            ['Case', 'Asset']
        );
    });

    it('カンマを含む入力も一つの検索語として扱い、選んだ候補だけを確定する', async () => {
        getAdditionalObjects.mockResolvedValue([
            { value: 'Case', label: 'ケース' },
            { value: 'Opportunity', label: '商談' }
        ]);
        getAdditionalCount.mockResolvedValue(1);
        getFields.mockResolvedValue([]);
        const root = (await mount()).shadowRoot;
        buttonByLabel(root, 'オブジェクトを追加').click();
        await flush();
        await searchFor(root, 'Case, Opportunity');
        expect(root.querySelectorAll('[role="option"]')).toHaveLength(0);
        root.querySelector('[role="combobox"]').dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter' }));
        await flush();
        expect(root.querySelector('lightning-pill')).toBeNull();
        expect(buttonByLabel(root, 'OK').disabled).toBe(true);
        await searchFor(root, 'Case');
        root.querySelector('[role="option"]').click();
        await flush();
        await searchFor(root, 'Opportunity');
        buttonByLabel(root, 'OK').click();
        await flush();
        await flush();
        expect(getAdditionalCount.mock.calls).toEqual([[{ objectName: 'Case' }]]);
    });

    it('活動と追加対象の電話・メールを表示し、Userを除いた候補から手動指定なしで受付する', async () => {
        const contacts = [
            { label: '連絡電話', value: 'Callback__c', dataType: 'PHONE', methods: ['PHONE'] },
            { label: '返信先', value: 'ReplyTo__c', dataType: 'EMAIL', methods: ['EMAIL'] }
        ];
        const preview = await getPreview();
        for (const name of ['Task', 'Event']) preview[name].fields = [...preview[name].fields, ...contacts];
        getPreview.mockResolvedValue(preview);
        getAdditionalObjects.mockResolvedValue([
            { value: 'User', label: 'ユーザー' },
            { value: 'Inquiry__c', label: '問合せ' }
        ]);
        getAdditionalCount.mockResolvedValue(1);
        getFields.mockResolvedValue(contacts);
        const element = await mount();
        const root = element.shadowRoot;
        const button = [...root.querySelectorAll('lightning-button')].find(
            (item) => item.label === 'オブジェクトを追加'
        );
        const card = button.closest('header');
        expect(card.querySelector('[role="combobox"]')).toBeNull();
        expect(getAdditionalObjects).toHaveBeenCalledTimes(1);
        button.click();
        await flush();
        const input = root.querySelector('[role="dialog"] [role="combobox"]');
        expect(button.iconName).toBeFalsy();
        expect(input).not.toBeNull();
        expect(root.activeElement).toBe(input);
        expect(root.querySelector('main').hasAttribute('inert')).toBe(true);
        input.click();
        input.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown' }));
        await searchFor(root, '　 ');
        expect(root.querySelector('[role="listbox"]')).toBeNull();
        expect(getAdditionalObjects).toHaveBeenCalledTimes(1);
        await searchFor(root, 'User');
        expect(root.querySelector('[role="option"]')).toBeNull();
        await searchFor(root, '問合');
        input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }));
        await flush();
        expect(root.querySelector('[role="listbox"]')).toBeNull();
        input.click();
        await flush();
        expect([...root.querySelectorAll('[role="option"]')].map((option) => option.dataset.name)).toEqual([
            'Inquiry__c'
        ]);
        await searchFor(root, '');
        expect(root.querySelector('[role="listbox"]')).toBeNull();
        await searchFor(root, 'inQui');
        input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter' }));
        await flush();
        buttonByLabel(root, 'OK').click();
        await flush();
        await flush();
        for (const name of ['Task', 'Event', 'Inquiry__c']) {
            const manual = root.querySelector(`lightning-textarea[data-object="${name}"]`);
            const group = manual.closest('section').querySelector('[data-group="communication"]');
            expect([...group.querySelectorAll('td:first-of-type')].map((cell) => cell.textContent)).toEqual([
                'ReplyTo__c',
                'Callback__c'
            ]);
            expect(group.textContent).toContain('0005111222～0009999999');
            expect(manual.required).toBe(false);
        }
        buttonByLabel(root, 'マスキングを実行').click();
        await flush();
        expect(startRun).toHaveBeenCalledWith({ fieldsByObject: { Inquiry__c: '' } });
    });

    it('データのある追加対象を全ページから初期選択し、解除しても再追加しない', async () => {
        const options = Array.from({ length: 21 }, (_, i) => ({ value: 'Form' + i + '__c', label: '対象' + i }));
        getAdditionalObjects.mockResolvedValue(options);
        const email = { label: 'メール', value: 'Email__c', dataType: 'EMAIL', methods: ['EMAIL'] };
        const phone = { label: '電話', value: 'Phone__c', dataType: 'PHONE', methods: ['PHONE'] };
        getPopulatedPreview
            .mockResolvedValueOnce({ Form0__c: { objectLabel: '対象0', recordCount: 3, fields: [email] } })
            .mockResolvedValueOnce({ Form20__c: { objectLabel: '対象20', recordCount: 1, fields: [phone] } });
        const root = (await mount()).shadowRoot;
        expect(getPopulatedPreview.mock.calls.map(([page]) => page.objectNames)).toEqual([
            options.slice(0, 20).map((item) => item.value),
            ['Form20__c']
        ]);
        expect(root.querySelectorAll('main section h2')).toHaveLength(7);
        buttonByLabel(root, 'オブジェクトを追加').click();
        await flush();
        const pills = [...root.querySelectorAll('lightning-pill')];
        expect(pills.map((p) => p.name)).toEqual(['Form0__c', 'Form20__c']);
        pills[0].dispatchEvent(new CustomEvent('remove'));
        await flush();
        buttonByLabel(root, 'OK').click();
        await flush();
        await flush();
        expect([...root.querySelectorAll('lightning-button-icon[data-name]')].map((b) => b.dataset.name)).toEqual([
            'Form20__c'
        ]);
        expect(getPopulatedPreview).toHaveBeenCalledTimes(2);
    });

    it('初期表示の追加対象とピルを同期し、順番の変更・全解除・フォームの×を反映する', async () => {
        const preview = await getPreview();
        preview.Product2 = { objectLabel: '商品', recordCount: 2, fields: [] };
        preview.Case = { objectLabel: 'ケース', recordCount: 1, fields: [] };
        getPreview.mockResolvedValue(preview);
        getAdditionalObjects.mockResolvedValue([
            { value: 'Case', label: 'ケース' },
            { value: 'Product2', label: '商品' }
        ]);
        const root = (await mount()).shadowRoot;
        const click = (label) => buttonByLabel(root, label).click();
        const pills = () => [...root.querySelectorAll('lightning-pill')];
        const forms = () => [...root.querySelectorAll('lightning-button-icon[data-name]')];
        const input = () => root.querySelector('lightning-textarea[data-object="Case"]');
        edit(input(), 'Description');
        click('オブジェクトを追加');
        await flush();
        expect(pills().map((p) => p.label)).toEqual(['ケース（Case）', '商品（Product2）']);
        pills()[0].dispatchEvent(new CustomEvent('remove'));
        await flush();
        click('キャンセル');
        await flush();
        click('オブジェクトを追加');
        await flush();
        expect(pills().map((p) => p.name)).toEqual(['Case', 'Product2']);
        pills()[0].dispatchEvent(new CustomEvent('remove'));
        await flush();
        await searchFor(root, 'Case');
        root.querySelector('[role="option"][data-name="Case"]').click();
        await flush();
        expect(pills().map((p) => p.name)).toEqual(['Product2', 'Case']);
        expect(forms().map((f) => f.dataset.name)).toEqual(['Case', 'Product2']);
        click('OK');
        await flush();
        await flush();
        expect(forms().map((f) => f.dataset.name)).toEqual(['Product2', 'Case']);
        expect(input().value).toBe('Description');
        expect(getAdditionalCount).not.toHaveBeenCalled();
        expect(getFields).not.toHaveBeenCalled();
        expect(forms()[0].iconName).toBe('utility:close');
        expect(forms()[0].alternativeText).toBe('商品を取り除く');
        forms()[0].click();
        await flush();
        click('オブジェクトを追加');
        await flush();
        expect(pills().map((p) => p.name)).toEqual(['Case']);
        pills()[0].dispatchEvent(new CustomEvent('remove'));
        await flush();
        expect(buttonByLabel(root, 'OK').disabled).toBe(false);
        click('OK');
        await flush();
        await flush();
        expect(root.querySelectorAll('main section h2')).toHaveLength(5);
        expect(forms()).toHaveLength(0);
    });

    it('初期値から編集・削除した今回の画面内容を送信する', async () => {
        const preview = await getPreview();
        preview.Account.initialFieldNames = ['Description', 'Site'];
        preview.Product2 = { objectLabel: '商品', recordCount: 2, fields: [], initialFieldNames: ['Name'] };
        preview.Survey__c = { objectLabel: '調査', recordCount: 1, fields: [], initialFieldNames: [] };
        getPreview.mockResolvedValue(preview);
        const element = await mount();
        const root = element.shadowRoot;
        const input = (name) => root.querySelector(`lightning-textarea[data-object="${name}"]`);
        expect(input('Account').value).toBe('Description\nSite');
        expect(input('Product2').value).toBe('Name');
        expect(input('Survey__c').required).toBe(true);
        expect(input('Survey__c').value).toBe('');
        expect(startRun).not.toHaveBeenCalled();
        edit(input('Account'), '');
        edit(input('Survey__c'), 'Notes__c');
        root.querySelector('lightning-button-icon[data-name="Product2"]').click();
        await flush();
        buttonByLabel(root, 'マスキングを実行').click();
        await flush();
        expect(startRun).toHaveBeenCalledWith({ fieldsByObject: { Survey__c: 'Notes__c' } });
        expect(root.querySelector('textarea[data-object="Survey__c"]').value).toBe('');
        expect(preview.Account.initialFieldNames).toEqual(['Description', 'Site']);
    });

    it('キャンセルすると送信せず、再確認してOKを押した場合だけ開始する', async () => {
        LightningConfirm.open.mockResolvedValueOnce(false);
        const element = await mount();
        const button = buttonByLabel(element.shadowRoot, 'マスキングを実行');
        button.click();
        await flush();
        expect(startRun).not.toHaveBeenCalled();
        expect(button.disabled).toBe(false);
        button.click();
        await flush();
        expect(startRun).toHaveBeenCalledTimes(1);
    });

    it.each([true, false])('受付中に再接続しても同じ要求の結果を確認する 成功=%s', async (success) => {
        let finish;
        startRun.mockImplementationOnce(
            () =>
                new Promise((resolve, reject) => {
                    finish = () => (success ? resolve('job') : reject({ body: { message: '受付拒否' } }));
                })
        );
        const element = await mount();
        const root = element.shadowRoot;
        buttonByLabel(root, 'マスキングを実行').click();
        await flush();
        element.remove();
        document.body.appendChild(element);
        await flush();
        expect(buttonByLabel(root, 'マスキングを実行').disabled).toBe(true);
        finish();
        await flush();
        expect(root.textContent).toContain(success ? '実行を受け付けました' : '受付拒否');
        expect(buttonByLabel(root, 'マスキングを実行').disabled).toBe(success);
        expect(startRun).toHaveBeenCalledTimes(1);
    });

    it('離脱前のOK応答は再接続後の受付を開始しない', async () => {
        let resolveOld;
        LightningConfirm.open.mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    resolveOld = resolve;
                })
        );
        const element = await mount();
        buttonByLabel(element.shadowRoot, 'マスキングを実行').click();
        element.remove();
        document.body.appendChild(element);
        await flush();
        resolveOld(true);
        await flush();
        expect(startRun).not.toHaveBeenCalled();
        expect(buttonByLabel(element.shadowRoot, 'マスキングを実行').disabled).toBe(false);
    });

    it('確認画面を開けない場合は処理を開始せず再試行できる', async () => {
        LightningConfirm.open.mockRejectedValueOnce(new Error());
        const element = await mount();
        const button = buttonByLabel(element.shadowRoot, 'マスキングを実行');
        button.click();
        await flush();
        expect(startRun).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('確認画面');
        expect(button.disabled).toBe(false);
    });

    it('空の型を除外し固定ルールを表示する', () => {
        const groups = createSectionGroups(
            [
                { label: '取引先名', value: 'Name', dataType: 'STRING', methods: ['TEXT'] },
                { label: '名', value: 'FirstName', dataType: 'STRING', methods: ['FIRST_NAME'] },
                { label: '郵送先の町名・番地', value: 'PersonMailingStreet', dataType: 'TEXTAREA', methods: ['STREET'] }
            ],
            '取引先'
        );
        expect(groups).toHaveLength(1);
        const sections = groups[0].sections;
        expect(sections.map((section) => section.label)).toEqual(['取引先名', '住所']);
        expect(sections[0].rows.find((row) => row.value === 'FirstName').method).toBe('********');
        expect(sections[1].rows[0].method).toBe('********');
    });

    it('一方の対象が取得できなければ実行しない', async () => {
        getPreview.mockRejectedValue({
            body: { message: '参照・更新権限が必要です。システム管理者にお問い合わせください。' }
        });
        const element = await mount();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('権限');
        expect(element.shadowRoot.querySelector('lightning-button').disabled).toBe(true);
    });

    it('再接続前の件数照会の応答を破棄する', async () => {
        let resolveOld;
        getPreview.mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    resolveOld = resolve;
                })
        );
        const element = await mount();
        const root = element.shadowRoot;
        expect(root.querySelector('header h1').textContent).toBe('Sandboxマスキング');
        expect(buttonByLabel(root, 'オブジェクトを追加').disabled).toBe(true);
        expect(buttonByLabel(root, 'マスキングを実行').disabled).toBe(true);
        expect(root.querySelector('header lightning-spinner').alternativeText).toBe('対象を読み込み中');
        expect(root.querySelector('section')).toBeNull();
        element.remove();
        document.body.appendChild(element);
        resolveOld({ Account: 99, Contact: 99 });
        await flush();
        expect(element.shadowRoot.textContent).not.toContain('99件');
    });
    it('受付応答が失われた場合は再送を止め、Apexジョブの確認を案内する', async () => {
        startRun.mockRejectedValueOnce({ status: 504 });
        const element = await mount();
        const root = element.shadowRoot;
        const button = buttonByLabel(root, 'マスキングを実行');
        button.click();
        await flush();
        expect(root.textContent).toContain('受付結果が不明です');
        expect(root.textContent).toContain('Apexジョブ');
        expect(button.disabled).toBe(true);
        button.click();
        await flush();
        expect(startRun).toHaveBeenCalledTimes(1);
    });
});
