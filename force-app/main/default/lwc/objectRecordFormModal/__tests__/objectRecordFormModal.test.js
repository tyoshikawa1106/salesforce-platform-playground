import { createElement } from 'lwc';
import ObjectRecordFormModal from 'c/objectRecordFormModal';

describe('モーダル内の例外表示', () => {
    afterEach(() => {
        document.body.replaceChildren();
        jest.restoreAllMocks();
    });
    it('保存中だけ本文にスピナーを表示し、エラー後は解除する', async () => {
        const modal = createElement('c-object-record-form-modal', { is: ObjectRecordFormModal });
        document.body.appendChild(modal);
        const body = modal.shadowRoot.querySelector('lightning-modal-body');
        const form = body.querySelector('lightning-record-edit-form');
        expect(body.querySelector('lightning-spinner')).toBeNull();
        form.dispatchEvent(new CustomEvent('submit', { cancelable: true }));
        await Promise.resolve();
        expect(body.querySelector('lightning-spinner').alternativeText).toBe('保存中');
        form.dispatchEvent(new CustomEvent('error', { detail: { message: '保存失敗' } }));
        await Promise.resolve();
        expect(body.querySelector('lightning-spinner')).toBeNull();
    });

    it('閉じる処理の失敗をモーダル内に表示する', async () => {
        jest.spyOn(console, 'error').mockImplementation(() => {});
        const modal = createElement('c-objectRecordFormModal', { is: ObjectRecordFormModal });
        modal.closeHandler = () => {
            throw new TypeError('private-value');
        };
        document.body.appendChild(modal);
        const cancel = [...modal.shadowRoot.querySelectorAll('lightning-button')].find(
            (button) => button.label === 'キャンセル'
        );
        cancel.click();
        await Promise.resolve();
        const panel = modal.shadowRoot.querySelector('[data-client-error]');
        expect(panel.textContent).toContain('objectRecordFormModal.js / handleCancel');
        expect(panel.textContent).toContain('TypeError');
        await expect(modal).toBeAccessible();
    });
});

it('検証処理で例外になった場合はフォームの標準送信を止める', async () => {
    jest.spyOn(console, 'error').mockImplementation(() => {});
    const modal = createElement('c-object-record-form-modal', { is: ObjectRecordFormModal });
    modal.formSections = [
        { key: 'one', headingId: 'one-heading', label: '基本', fields: [{ apiName: 'Name', required: true }] }
    ];
    document.body.appendChild(modal);
    const form = modal.shadowRoot.querySelector('lightning-record-edit-form');
    const field = modal.shadowRoot.querySelector('lightning-input-field');
    field.reportValidity = jest.fn(() => {
        throw new TypeError('private');
    });
    const submit = new CustomEvent('submit', { cancelable: true });
    form.dispatchEvent(submit);
    await Promise.resolve();
    expect(submit.defaultPrevented).toBe(true);
    expect(modal.shadowRoot.querySelector('[data-client-error]').textContent).toContain('handleSubmit');
    document.body.replaceChildren();
    jest.restoreAllMocks();
});

it('レコード保存時の項目エラーをポップアップ内で先頭5件と総件数にまとめる', async () => {
    const modal = createElement('c-object-record-form-modal', { is: ObjectRecordFormModal });
    document.body.appendChild(modal);
    try {
        const reasons = Array.from({ length: 6 }, (_, i) => ({ message: `項目${i + 1}を確認してください。` }));
        const detail = { output: { fieldErrors: { Name: reasons } } };
        modal.shadowRoot
            .querySelector('lightning-record-edit-form')
            .dispatchEvent(new CustomEvent('error', { detail }));
        await Promise.resolve();
        const alert = modal.shadowRoot.querySelector('[role="alert"]');
        expect(modal.shadowRoot.querySelector('lightning-messages')).toBeNull();
        expect(alert.textContent).toContain('全6件のうち先頭5件を表示しています。');
        expect([...alert.querySelectorAll('li')].map((item) => item.textContent)).toEqual(
            reasons.slice(0, 5).map((reason) => reason.message)
        );
    } finally {
        modal.remove();
    }
});
