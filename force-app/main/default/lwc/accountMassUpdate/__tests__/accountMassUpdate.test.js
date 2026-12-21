import { createElement } from 'lwc';
import AccountMassUpdate from 'c/accountMassUpdate';
import searchAccounts from '@salesforce/apex/AccountMassUpdateController.searchAccounts';
import saveAccounts from '@salesforce/apex/AccountMassUpdateController.saveAccounts';
import LightningConfirm from 'lightning/confirm';
import { getPicklistValuesByRecordType } from 'lightning/uiObjectInfoApi';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';

jest.mock('@salesforce/apex/AccountMassUpdateController.searchAccounts', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/AccountMassUpdateController.saveAccounts', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('lightning/confirm', () => ({ open: jest.fn() }), { virtual: true });

const record = {
    Id: '001000000000001AAA',
    Name: 'テスト法人',
    OwnerId: '005000000000001AAA',
    Rating: 'Hot',
    RecordTypeId: '012000000000001AAA',
    CreatedDate: '2026-09-24T01:00:00.000Z',
    LastModifiedDate: '2026-09-24T01:00:00.000Z'
};
const response = {
    records: [record],
    hasNext: false,
    editableFields: ['OwnerId', 'Industry', 'Type', 'Rating'],
    errorMessage: ''
};
/**
 * 非同期処理と画面の更新を待つ
 */
const flush = async () => {
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
};
/**
 * ラベルに対応するボタンを取得する
 */
const button = (element, label) =>
    [...element.shadowRoot.querySelectorAll('lightning-button')].find((item) => item.label === label);

/**
 * テスト対象のコンポーネントを生成する
 */
async function createComponent() {
    const element = createElement('c-account-mass-update', { is: AccountMassUpdate });
    document.body.appendChild(element);
    await flush();
    element.shadowRoot.querySelectorAll('lightning-input').forEach((input) => {
        input.reportValidity = jest.fn();
        input.checkValidity = jest.fn(() => true);
    });
    return element;
}

/**
 * テスト対象の画面で検索を実行する
 */
async function search(element) {
    button(element, '検索').click();
    await flush();
    getPicklistValuesByRecordType.emit({
        picklistFieldValues: {
            Industry: { values: [] },
            Type: { values: [] },
            Rating: {
                values: [
                    { label: '高', value: 'Hot' },
                    { label: '低', value: 'Cold' }
                ]
            }
        }
    });
    await flush();
    element.shadowRoot.querySelectorAll('[data-field]').forEach((input) => {
        input.reportValidity = jest.fn();
        input.checkValidity = jest.fn(() => true);
    });
}

/**
 * 編集操作を行う
 */
function edit(element, value = 'Cold') {
    element.shadowRoot
        .querySelector('[data-field="Rating"]')
        .dispatchEvent(new CustomEvent('change', { detail: { value } }));
}

describe('取引先一括更新画面', () => {
    it('検索が失敗したときは前の検索の0件案内を表示しない', async () => {
        const element = await createComponent();
        searchAccounts.mockResolvedValueOnce({ ...response, records: [] });
        button(element, '検索').click();
        await flush();
        expect(element.shadowRoot.querySelector('table')).toBeNull();
        expect(button(element, '前へ')).toBeUndefined();
        expect(button(element, '次へ')).toBeUndefined();
        expect(element.shadowRoot.textContent).not.toContain('現在のページ');
        expect(
            element.shadowRoot.querySelector('header + .slds-scoped-notification.slds-theme_info[role="status"]')
                .textContent
        ).toContain('条件に一致する法人取引先はありません。');
        searchAccounts.mockResolvedValueOnce({ errorMessage: '取得失敗' });
        button(element, '検索').click();
        await flush();
        expect(element.shadowRoot.textContent).toContain('取得失敗');
        expect(element.shadowRoot.textContent).not.toContain('条件に一致する法人取引先はありません');
    });

    beforeEach(() => {
        searchAccounts.mockResolvedValue(response);
        LightningConfirm.open.mockResolvedValue(true);
        notifyRecordUpdateAvailable.mockResolvedValue();
    });
    afterEach(() => {
        document.body.replaceChildren();
        jest.resetAllMocks();
    });

    it('初期表示では検索せず、検索後に編集行をハイライトして取消できる', async () => {
        const element = await createComponent();
        expect(searchAccounts).not.toHaveBeenCalled();
        await search(element);
        edit(element);
        await flush();
        expect(element.shadowRoot.querySelector('tbody tr').className).toBe('c-row-changed');
        expect(element.shadowRoot.textContent).toContain('未保存の変更：1件');
        button(element, '変更を取り消す').click();
        await flush();
        expect(element.shadowRoot.querySelector('tbody tr').className).toBe('');
        expect(button(element, '変更を保存').disabled).toBe(true);
        await expect(element).toBeAccessible();
    });

    it('ページ移動の破棄確認を取り消したら変更と現在ページを維持する', async () => {
        searchAccounts.mockResolvedValue({ ...response, hasNext: true });
        const element = await createComponent();
        await search(element);
        edit(element);
        await flush();
        LightningConfirm.open.mockResolvedValue(false);
        button(element, '次へ').click();
        await flush();
        expect(searchAccounts).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.textContent).toContain('未保存の変更：1件');
        expect(button(element, '変更を保存').disabled).toBe(false);
    });

    it.each(['次へ', '検索'])('再接続前の「%s」の確認結果で編集内容や新しい確認を変更しない', async (label) => {
        searchAccounts.mockResolvedValue({ ...response, hasNext: true });
        const element = await createComponent();
        await search(element);
        edit(element);
        await flush();
        let oldConfirm;
        let newConfirm;
        LightningConfirm.open
            .mockImplementationOnce(
                () =>
                    new Promise((resolve) => {
                        oldConfirm = resolve;
                    })
            )
            .mockImplementationOnce(
                () =>
                    new Promise((resolve) => {
                        newConfirm = resolve;
                    })
            );
        button(element, label).click();
        await flush();
        element.remove();
        document.body.appendChild(element);
        await flush();
        button(element, '次へ').click();
        oldConfirm(true);
        await flush();
        expect(searchAccounts).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.textContent).toContain('未保存の変更：1件');
        expect(button(element, '次へ').disabled).toBe(true);
        newConfirm(false);
        await flush();
        expect(button(element, '次へ').disabled).toBe(false);
    });

    it('検索応答待ちで再接続しても古いページを適用しない', async () => {
        searchAccounts.mockResolvedValue({ ...response, hasNext: true });
        const element = await createComponent();
        await search(element);
        edit(element);
        await flush();
        let finish;
        searchAccounts.mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    finish = resolve;
                })
        );
        button(element, '次へ').click();
        await flush();
        element.remove();
        document.body.appendChild(element);
        finish(response);
        await flush();
        expect(element.shadowRoot.textContent).toContain('現在のページ：1');
        expect(element.shadowRoot.textContent).toContain('未保存の変更：1件');
    });

    it('ページ取得失敗でも変更を維持し、成功時だけ次ページへ移動する', async () => {
        searchAccounts.mockResolvedValueOnce({ ...response, hasNext: true });
        const element = await createComponent();
        await search(element);
        edit(element);
        await flush();
        searchAccounts.mockRejectedValueOnce(new Error('network'));
        button(element, '次へ').click();
        await flush();
        expect(element.shadowRoot.textContent).toContain('未保存の変更：1件');
        expect(element.shadowRoot.textContent).toContain('ページを取得できませんでした');
        LightningConfirm.open.mockResolvedValueOnce(false);
        button(element, '次へ').click();
        await flush();
        expect(element.shadowRoot.textContent).toContain('ページを取得できませんでした');
        let finish;
        searchAccounts.mockReturnValueOnce(
            new Promise((resolve) => {
                finish = resolve;
            })
        );
        button(element, '次へ').click();
        await flush();
        expect(element.shadowRoot.textContent).not.toContain('ページを取得できませんでした');
        expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
        expect(element.shadowRoot.textContent).toContain('未保存の変更：1件');
        finish({ ...response, records: [{ ...record, Id: '001000000000002AAA' }] });
        await flush();
        expect(searchAccounts).toHaveBeenLastCalledWith(
            expect.objectContaining({
                request: expect.objectContaining({ afterId: record.Id, afterCreated: record.CreatedDate })
            })
        );
        expect(element.shadowRoot.textContent).toContain('現在のページ：2');
        expect(element.shadowRoot.textContent).toContain('未保存の変更：0件');
    });

    it('保存成功後は新しい値を表示し未保存の変更を解除する', async () => {
        const element = await createComponent();
        await search(element);
        edit(element);
        await flush();
        saveAccounts.mockResolvedValue({ successIds: [record.Id], errors: {}, errorMessage: '' });
        searchAccounts.mockResolvedValue({ ...response, records: [{ ...record, Rating: 'Cold' }] });
        button(element, '変更を保存').click();
        await flush();
        expect(saveAccounts).toHaveBeenCalledWith({
            changes: [{ Id: record.Id, Rating: 'Cold' }],
            versions: { [record.Id]: record.LastModifiedDate }
        });
        const notice = element.shadowRoot.querySelector('main > [role="status"]');
        expect(notice.textContent).toBe('1件を保存しました。');
        expect(notice.classList.contains('slds-theme_success')).toBe(true);
        expect(element.shadowRoot.querySelector('[data-field="Rating"]').value).toBe('Cold');
        expect(element.shadowRoot.textContent).toContain('未保存の変更：0件');
    });

    it('一部の行だけ保存できた場合は成功数と失敗数を通知し、失敗行の変更を残す', async () => {
        const other = { ...record, Id: '001000000000002AAA' };
        searchAccounts.mockResolvedValue({ ...response, records: [record, other] });
        const element = await createComponent();
        await search(element);
        element.shadowRoot.querySelectorAll('[data-field="Rating"]').forEach((input) => {
            input.dispatchEvent(new CustomEvent('change', { detail: { value: 'Cold' } }));
        });
        await flush();
        saveAccounts.mockResolvedValue({ successIds: [record.Id], errors: { [other.Id]: '更新できません。' } });
        button(element, '変更を保存').click();
        await flush();
        expect(element.shadowRoot.querySelector('main > [role="alert"]').textContent).toBe(
            '1件を保存しました。1件を保存できませんでした。一覧の「状態」を確認してください。'
        );
        expect(element.shadowRoot.textContent).toContain('未保存の変更：1件');
    });

    it('競合行の値と元バージョンを保持し、再保存で競合を迂回しない', async () => {
        const element = await createComponent();
        await search(element);
        edit(element);
        await flush();
        saveAccounts.mockResolvedValue({ successIds: [], errors: { [record.Id]: '検索後に変更されています' } });
        searchAccounts.mockResolvedValue({
            ...response,
            records: [{ ...record, Rating: 'Warm', LastModifiedDate: '2026-09-25T00:00:00.000Z' }]
        });
        button(element, '変更を保存').click();
        await flush();
        expect(element.shadowRoot.querySelector('[data-field="Rating"]').value).toBe('Cold');
        expect(element.shadowRoot.textContent).toContain('検索後に変更されています');
        expect(element.shadowRoot.querySelector('main > [role="alert"]').textContent).toBe(
            '1件を保存できませんでした。一覧の「状態」を確認してください。'
        );
        button(element, '変更を保存').click();
        await flush();
        expect(saveAccounts).toHaveBeenLastCalledWith(
            expect.objectContaining({ versions: { [record.Id]: record.LastModifiedDate } })
        );
    });

    it('保存後の検索が0件でも入力を保持した失敗行があれば該当なしと表示しない', async () => {
        const element = await createComponent();
        await search(element);
        edit(element);
        await flush();
        saveAccounts.mockResolvedValue({ successIds: [], errors: { [record.Id]: '対象を更新できません。' } });
        searchAccounts.mockResolvedValue({ ...response, records: [], hasNext: false });

        button(element, '変更を保存').click();
        await flush();

        expect(element.shadowRoot.querySelectorAll('tbody tr')).toHaveLength(1);
        const menus = element.shadowRoot.querySelectorAll('thead lightning-button-menu');
        expect([...menus].map((menu) => menu.dataset.key)).toEqual(['name', 'created', 'modified', 'status']);
        menus[3].dispatchEvent(new CustomEvent('select', { detail: { value: 'wrap' } }));
        await flush();
        expect(element.shadowRoot.querySelector('[data-text="status"]').dataset.wrap).toBe('true');
        expect(element.shadowRoot.querySelector('[data-field="Rating"]').value).toBe('Cold');
        expect(element.shadowRoot.textContent).toContain('対象を更新できません。');
        expect(element.shadowRoot.textContent).toContain('未保存の変更：1件');
        expect(element.shadowRoot.textContent).not.toContain('条件に一致する法人取引先はありません。');

        button(element, '検索').click();
        await flush();
        expect(element.shadowRoot.querySelectorAll('tbody tr')).toHaveLength(0);
        expect(element.shadowRoot.textContent).toContain('条件に一致する法人取引先はありません。');
    });

    it('保存後の再取得失敗を保存失敗として表示せず成功行の再送を防ぐ', async () => {
        const element = await createComponent();
        await search(element);
        edit(element);
        await flush();
        saveAccounts.mockResolvedValue({ successIds: [record.Id], errors: {} });
        searchAccounts.mockRejectedValueOnce(new Error('refresh failed'));
        button(element, '変更を保存').click();
        await flush();
        expect(element.shadowRoot.querySelector('main > [role="status"]').textContent).toContain('1件を保存しました');
        expect(element.shadowRoot.textContent).toContain('再取得に失敗');
        expect(element.shadowRoot.textContent).not.toContain('条件に一致する法人取引先はありません');
        expect(button(element, '変更を保存').disabled).toBe(true);
    });

    it('検索の権限拒否とゼロ件を区別して表示する', async () => {
        const element = await createComponent();
        searchAccounts.mockResolvedValueOnce({
            errorMessage: '参照権限が必要です。システム管理者にお問い合わせください。'
        });
        button(element, '検索').click();
        await flush();
        expect(element.shadowRoot.textContent).toContain('参照権限が必要です');
        expect(element.shadowRoot.textContent).not.toContain('条件に一致する法人取引先はありません');
        searchAccounts.mockResolvedValueOnce({ ...response, records: [] });
        button(element, '検索').click();
        await flush();
        expect(element.shadowRoot.textContent).toContain('条件に一致する法人取引先はありません');
        await expect(element).toBeAccessible();
    });
    it('保存で末尾行が見えなくなっても元の境界から次ページへ移動できる', async () => {
        const last = { ...record, Id: '001000000000002AAA' };
        const following = { ...record, Id: '001000000000003AAA' };
        searchAccounts.mockResolvedValueOnce({ ...response, records: [record, last], hasNext: true });
        const element = await createComponent();
        await search(element);
        element.shadowRoot
            .querySelector(`[data-id="${last.Id}"][data-field="OwnerId"]`)
            .dispatchEvent(new CustomEvent('change', { detail: { recordId: '005000000000002AAA' } }));
        await flush();
        saveAccounts.mockResolvedValue({ successIds: [last.Id], errors: {} });
        // 所有者移転で参照できなくなった末尾行は再取得されない
        searchAccounts.mockResolvedValueOnce({ ...response, records: [record], hasNext: false });
        button(element, '変更を保存').click();
        await flush();
        expect(element.shadowRoot.querySelectorAll('tbody tr')).toHaveLength(1);
        expect(searchAccounts).toHaveBeenLastCalledWith({
            request: expect.objectContaining({ pageIds: [record.Id, last.Id] })
        });
        expect(button(element, '次へ').disabled).toBe(false);
        searchAccounts.mockResolvedValueOnce({ ...response, records: [following] });
        button(element, '次へ').click();
        await flush();
        expect(searchAccounts).toHaveBeenLastCalledWith({ request: expect.objectContaining({ afterId: last.Id }) });
        expect(element.shadowRoot.querySelector('tbody a').href).toContain(following.Id);
    });

    it('レコードタイプごとの選択肢が揃うまでページ移動を待ち、別の型の選択肢を混ぜない', async () => {
        const another = { ...record, Id: '001000000000002AAA', RecordTypeId: '012000000000002AAA' };
        searchAccounts.mockResolvedValueOnce({ ...response, records: [record, another], hasNext: true });
        const element = await createComponent();
        button(element, '検索').click();
        await flush();
        expect(button(element, '次へ').disabled).toBe(true);
        expect(getPicklistValuesByRecordType.getLastConfig().recordTypeId).toBe(record.RecordTypeId);
        getPicklistValuesByRecordType.emit({
            picklistFieldValues: { Rating: { values: [{ label: '一つ目', value: 'Hot' }] } }
        });
        await flush();
        expect(button(element, '次へ').disabled).toBe(true);
        expect(getPicklistValuesByRecordType.getLastConfig().recordTypeId).toBe(another.RecordTypeId);
        getPicklistValuesByRecordType.emit({
            picklistFieldValues: { Rating: { values: [{ label: '二つ目', value: 'Hot' }] } }
        });
        await flush();
        const ratings = element.shadowRoot.querySelectorAll('[data-field="Rating"]');
        expect(ratings[0].options).toContainEqual({ label: '一つ目', value: 'Hot' });
        expect(ratings[1].options).toContainEqual({ label: '二つ目', value: 'Hot' });
        expect(button(element, '次へ').disabled).toBe(false);
    });

    it('Master行と独自タイプの行にそれぞれの選択肢を取得し、Masterだけの値を保存できる', async () => {
        const masterId = '012000000000000AAA';
        const masterRecord = { ...record, Id: '001000000000002AAA', RecordTypeId: null, Rating: null };
        searchAccounts.mockResolvedValueOnce({ ...response, records: [record, masterRecord] });
        const element = await createComponent();
        button(element, '検索').click();
        await flush();
        expect(getPicklistValuesByRecordType.getLastConfig().recordTypeId).toBe(record.RecordTypeId);
        getPicklistValuesByRecordType.emit({
            picklistFieldValues: { Rating: { values: [{ label: '高', value: 'Hot' }] } }
        });
        await flush();
        expect(getPicklistValuesByRecordType.getLastConfig().recordTypeId).toBe(masterId);
        getPicklistValuesByRecordType.emit({
            picklistFieldValues: {
                Rating: {
                    values: [
                        { label: '高', value: 'Hot' },
                        { label: '低', value: 'Cold' }
                    ]
                }
            }
        });
        await flush();
        const ratings = element.shadowRoot.querySelectorAll('[data-field="Rating"]');
        expect(ratings[0].options.map((option) => option.value)).toEqual(['', 'Hot']);
        expect(ratings[1].options.map((option) => option.value)).toEqual(['', 'Hot', 'Cold']);
        expect(ratings[1].disabled).toBe(false);
        element.shadowRoot.querySelectorAll('[data-field]').forEach((input) => {
            input.reportValidity = jest.fn();
            input.checkValidity = jest.fn(() => true);
        });
        ratings[1].dispatchEvent(new CustomEvent('change', { detail: { value: 'Cold' } }));
        await flush();
        saveAccounts.mockResolvedValue({ successIds: [masterRecord.Id], errors: {} });
        searchAccounts.mockResolvedValue({ ...response, records: [record, { ...masterRecord, Rating: 'Cold' }] });
        button(element, '変更を保存').click();
        await flush();
        expect(saveAccounts).toHaveBeenCalledWith({
            changes: [{ Id: masterRecord.Id, Rating: 'Cold' }],
            versions: { [masterRecord.Id]: masterRecord.LastModifiedDate }
        });
        expect(element.shadowRoot.querySelectorAll('[data-field="Rating"]')[1].value).toBe('Cold');
        await expect(element).toBeAccessible();
    });
});

describe('選択肢の再取得', () => {
    beforeEach(() => {
        searchAccounts.mockResolvedValue(response);
        LightningConfirm.open.mockResolvedValue(true);
    });
    afterEach(() => {
        document.body.replaceChildren();
        jest.resetAllMocks();
    });

    it.each([null, record.RecordTypeId])('取得失敗後の再検索でタイプ%sの編集を復旧する', async (recordTypeId) => {
        searchAccounts.mockResolvedValue({ ...response, records: [{ ...record, RecordTypeId: recordTypeId }] });
        const expectedTypeId = recordTypeId || '012000000000000AAA';
        const element = await createComponent();
        button(element, '検索').click();
        await flush();
        expect(getPicklistValuesByRecordType.getLastConfig().recordTypeId).toBe(expectedTypeId);
        getPicklistValuesByRecordType.error({ message: 'Temporary failure' });
        await flush();
        expect(element.shadowRoot.querySelector('[data-field="Rating"]').disabled).toBe(true);
        expect(getPicklistValuesByRecordType.getLastConfig().recordTypeId).toBeUndefined();
        expect(element.shadowRoot.textContent).toContain('再検索して取得し直してください');

        button(element, '検索').click();
        await flush();
        expect(getPicklistValuesByRecordType.getLastConfig().recordTypeId).toBe(expectedTypeId);
        expect(button(element, '検索').disabled).toBe(true);
        getPicklistValuesByRecordType.emit({
            picklistFieldValues: { Rating: { values: [{ label: '高', value: 'Hot' }] } }
        });
        await flush();
        expect(element.shadowRoot.querySelector('[data-field="Rating"]').disabled).toBe(false);
        expect(element.shadowRoot.textContent).not.toContain('一部の選択肢を取得できませんでした');

        button(element, '検索').click();
        await flush();
        expect(getPicklistValuesByRecordType.getLastConfig().recordTypeId).toBeUndefined();
        expect(element.shadowRoot.querySelector('[data-field="Rating"]').disabled).toBe(false);
        await expect(element).toBeAccessible();
    });

    it('失敗したタイプだけを再取得し、再失敗しても無限に要求しない', async () => {
        const another = { ...record, Id: '001000000000002AAA', RecordTypeId: '012000000000002AAA' };
        searchAccounts.mockResolvedValue({ ...response, records: [record, another] });
        const element = await createComponent();
        button(element, '検索').click();
        await flush();
        getPicklistValuesByRecordType.error({ message: 'Temporary failure' });
        await flush();
        expect(getPicklistValuesByRecordType.getLastConfig().recordTypeId).toBe(another.RecordTypeId);
        getPicklistValuesByRecordType.emit({
            picklistFieldValues: { Rating: { values: [{ label: '高', value: 'Hot' }] } }
        });
        await flush();
        button(element, '検索').click();
        await flush();
        expect(getPicklistValuesByRecordType.getLastConfig().recordTypeId).toBe(record.RecordTypeId);
        getPicklistValuesByRecordType.error({ message: 'Temporary failure' });
        await flush();
        expect(getPicklistValuesByRecordType.getLastConfig().recordTypeId).toBeUndefined();
        const ratings = element.shadowRoot.querySelectorAll('[data-field="Rating"]');
        expect(ratings[0].disabled).toBe(true);
        expect(ratings[1].disabled).toBe(false);
        expect(button(element, '検索').disabled).toBe(false);
        expect(element.shadowRoot.textContent).toContain('再検索して取得し直してください');
    });
});

describe('処理場所付きエラー表示', () => {
    afterEach(() => {
        document.body.replaceChildren();
        jest.restoreAllMocks();
    });
    it('失敗した取得元を表示し、診断を閉じるボタンを表示しない', async () => {
        const log = jest.spyOn(console, 'error').mockImplementation(() => {});

        const element = createElement('c-accountMassUpdate', { is: AccountMassUpdate });
        document.body.appendChild(element);
        await Promise.resolve();
        searchAccounts.mockResolvedValue(response);
        button(element, '検索').click();
        await flush();
        getPicklistValuesByRecordType.error({ message: 'private-value' });
        await Array.from({ length: 35 }).reduce((pending) => pending.then(() => Promise.resolve()), Promise.resolve());
        const panel = element.shadowRoot.querySelector('[data-client-error]');
        expect(panel.textContent).toContain('accountMassUpdate.js / handlePicklists');
        expect(JSON.stringify(log.mock.calls)).not.toContain('private-value');
        expect(panel.querySelector('button, lightning-button, lightning-button-icon')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-client-error-dismiss]')).toBeNull();
        expect(element.isConnected).toBe(true);
        await expect(element).toBeAccessible();
    });
});

it('途中ページが空ならそのページの案内と前へ戻る操作を表示する', async () => {
    searchAccounts
        .mockResolvedValueOnce({ ...response, hasNext: true })
        .mockResolvedValueOnce({ ...response, records: [], hasNext: false });
    const element = await createComponent();
    await search(element);
    button(element, '次へ').click();
    await flush();
    expect(button(element, '前へ').disabled).toBe(false);
    expect(element.shadowRoot.textContent).toContain('このページに表示できる法人取引先はありません。');
});
