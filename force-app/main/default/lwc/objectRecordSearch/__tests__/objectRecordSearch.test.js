import '../../../../../test/jest-utils/objectRecordSearch/objectRecordSearchApexMocks';
import { getObjectInfo } from 'lightning/uiObjectInfoApi';
import { refreshApex } from '@salesforce/apex';
import searchRecords from '@salesforce/apex/ObjectRecordSearchController.searchRecords';
import deleteRecords from '@salesforce/apex/ObjectRecordSearchController.deleteRecords';
import {
    createComponent,
    createSearchResponse,
    findButton,
    flushPromises,
    searchResponse
} from '../../../../../test/jest-utils/objectRecordSearch/objectRecordSearchTestUtils';

describe('c-object-record-search', () => {
    it('連動Contactは全選択でも削除できず通常のContactだけ選択できる', async () => {
        const element = createComponent();
        const response = createSearchResponse({ objectApiName: 'Contact', metricKey: 'contacts' });
        const linked = { id: '003000000000001', isPersonAccount: true };
        const regular = { id: '003000000000002', isPersonAccount: false };
        searchRecords.emit({ ...response, records: [linked, regular] });
        await flushPromises();
        const table = element.shadowRoot.querySelector('lightning-datatable');
        expect(table.disabledRows).toEqual([linked.id]);
        table.dispatchEvent(new CustomEvent('rowselection', { detail: { selectedRows: [linked] } }));
        await flushPromises();
        expect(findButton(element, '選択したレコードを削除').disabled).toBe(true);
        table.dispatchEvent(new CustomEvent('rowselection', { detail: { selectedRows: [linked, regular] } }));
        await flushPromises();
        expect(table.selectedRows).toEqual([regular.id]);
    });

    it('同じ画面でgetObjectInfoの取得が復旧したら診断表示を解除する', async () => {
        const element = createComponent();
        searchRecords.emit(searchResponse);
        await flushPromises();
        getObjectInfo.error({ message: '取得失敗' });
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).not.toBeNull();

        getObjectInfo.emit({ apiName: 'Account', defaultRecordTypeId: '012000000000000AAA', fields: {} });
        await flushPromises();
        expect(element.shadowRoot.querySelector('lightning-datatable')).not.toBeNull();
        expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('renders searched records with a standard record URL', async () => {
        const element = createComponent();

        searchRecords.emit(searchResponse);
        await flushPromises();

        const datatable = element.shadowRoot.querySelector('lightning-datatable');
        expect(element.shadowRoot.querySelector('lightning-card').title).toBe('取引先 一覧');
        expect(datatable.data).toHaveLength(1);
        expect(datatable.data[0].recordUrl).toBe('/lightning/r/Account/001xx000003DGbYAAW/view');
        expect(datatable.columns[0].sortable).toBe(true);
        expect(Number(datatable.wrapTextMaxLines)).toBe(5);
        expect(datatable.columns.map((column) => column.label)).toEqual([
            '取引先名',
            '業種',
            '種別',
            'Webサイト',
            '電話',
            '都道府県',
            '市区郡'
        ]);
        expect(datatable.columns.map((column) => column.type)).toEqual([
            'url',
            'text',
            'text',
            'url',
            'phone',
            'text',
            'text'
        ]);
        expect(datatable.columns[3].typeAttributes).toEqual({
            label: { fieldName: 'displayField_Website' },
            target: '_blank'
        });
        expect(datatable.data[0].displayField_Industry).toBe('Technology');
        expect(datatable.data[0].displayField_Type).toBe('Prospect');
        expect(datatable.data[0].displayField_Website).toBe('https://example.com');
        expect(datatable.data[0].displayField_Phone).toBe('03-5555-0001');
        expect(datatable.data[0].displayField_BillingState).toBe('東京都');
        expect(datatable.data[0].displayField_BillingCity).toBe('千代田区');
        await expect(element).toBeAccessible();
    });

    it('deletes selected rows through Apex', async () => {
        const element = createComponent();
        const recordsChangedHandler = jest.fn();
        element.addEventListener('recordschanged', recordsChangedHandler);
        deleteRecords.mockResolvedValue({
            requestedCount: 1,
            deletedCount: 1,
            errors: []
        });

        searchRecords.emit(searchResponse);
        await flushPromises();

        const datatable = element.shadowRoot.querySelector('lightning-datatable');
        datatable.dispatchEvent(
            new CustomEvent('rowselection', {
                detail: { selectedRows: [searchResponse.records[0]] }
            })
        );
        await flushPromises();

        const deleteButton = findButton(element, '選択したレコードを削除');
        deleteButton.click();
        await flushPromises();

        expect(deleteRecords).toHaveBeenCalledWith({
            metricKey: 'accounts',
            recordIds: ['001xx000003DGbYAAW']
        });
        expect(refreshApex).toHaveBeenCalledTimes(1);
        expect(recordsChangedHandler).toHaveBeenCalledTimes(1);
    });

    it('shows a warning toast when Apex returns partial delete errors', async () => {
        const element = createComponent();
        const toastHandler = jest.fn();
        element.addEventListener('lightning__showtoast', toastHandler);
        deleteRecords.mockResolvedValue({
            requestedCount: 2,
            deletedCount: 1,
            errors: ['削除条件を確認してください。', '操作権限を確認してください。']
        });

        searchRecords.emit(searchResponse);
        await flushPromises();

        element.shadowRoot.querySelector('lightning-datatable').dispatchEvent(
            new CustomEvent('rowselection', {
                detail: { selectedRows: [searchResponse.records[0]] }
            })
        );
        findButton(element, '選択したレコードを削除').click();
        await flushPromises();

        expect(toastHandler).toHaveBeenCalledWith(
            expect.objectContaining({
                detail: expect.objectContaining({
                    title: '一部削除できませんでした',
                    message: '削除条件を確認してください。\n操作権限を確認してください。',
                    variant: 'warning'
                })
            })
        );
        expect([...element.shadowRoot.querySelectorAll('[role="alert"] li')].map((item) => item.textContent)).toEqual([
            '削除条件を確認してください。',
            '操作権限を確認してください。'
        ]);
    });

    it('does not show a success toast when no requested row was deleted', async () => {
        const element = createComponent();
        const toastHandler = jest.fn();
        element.addEventListener('lightning__showtoast', toastHandler);
        deleteRecords.mockResolvedValue({
            requestedCount: 1,
            deletedCount: 0,
            errors: ['選択したレコードを削除できませんでした。']
        });

        searchRecords.emit(searchResponse);
        await flushPromises();

        element.shadowRoot.querySelector('lightning-datatable').dispatchEvent(
            new CustomEvent('rowselection', {
                detail: { selectedRows: [searchResponse.records[0]] }
            })
        );
        findButton(element, '選択したレコードを削除').click();
        await flushPromises();

        expect(toastHandler).toHaveBeenCalledTimes(1);
        expect(toastHandler).toHaveBeenCalledWith(
            expect.objectContaining({
                detail: expect.objectContaining({
                    title: '削除できませんでした',
                    variant: 'warning'
                })
            })
        );
    });

    it('shows an error when delete fails', async () => {
        const element = createComponent();
        const toastHandler = jest.fn();
        element.addEventListener('lightning__showtoast', toastHandler);
        deleteRecords.mockRejectedValue({
            body: { message: '削除できませんでした。' }
        });

        searchRecords.emit(searchResponse);
        await flushPromises();

        element.shadowRoot.querySelector('lightning-datatable').dispatchEvent(
            new CustomEvent('rowselection', {
                detail: { selectedRows: [searchResponse.records[0]] }
            })
        );
        findButton(element, '選択したレコードを削除').click();
        await flushPromises();

        expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
            '削除できませんでした。'
        );
        expect(toastHandler).toHaveBeenCalledWith(
            expect.objectContaining({
                detail: expect.objectContaining({
                    title: '削除に失敗しました',
                    variant: 'error'
                })
            })
        );
    });

    it('keeps the record form closed when a non-edit row action is invoked', async () => {
        const element = createComponent();

        searchRecords.emit(searchResponse);
        await flushPromises();

        element.shadowRoot.querySelector('lightning-datatable').dispatchEvent(
            new CustomEvent('rowaction', {
                detail: {
                    action: { name: 'view' },
                    row: searchResponse.records[0]
                }
            })
        );
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-record-edit-form')).toBeNull();
    });

    it('explains when the record list cannot be loaded because of access', async () => {
        const element = createComponent();

        searchRecords.error(
            { message: 'insufficient access: 参照権限が必要です。システム管理者にお問い合わせください。' },
            403
        );
        await flushPromises();

        const alert = element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])');
        expect(alert.textContent).toContain('アクセス権限を確認してください');
        expect(alert.textContent).toContain('参照権限が必要です。システム管理者にお問い合わせください。');
        await expect(element).toBeAccessible();
    });

    it('explains access errors detected from an error message', async () => {
        const element = createComponent();

        searchRecords.error(
            { message: 'INSUFFICIENT ACCESS: 参照権限が必要です。システム管理者にお問い合わせください。' },
            500
        );
        await flushPromises();

        expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
            'アクセス権限を確認してください'
        );
    });

    it('shows unavailable actions when object permissions are missing', async () => {
        const element = createComponent();

        searchRecords.emit(
            createSearchResponse({
                createable: false,
                updateable: false,
                deletable: false
            })
        );
        await flushPromises();

        const text = element.shadowRoot.textContent;
        expect(findButton(element, '新規').disabled).toBe(true);
        expect(findButton(element, '選択したレコードを削除').disabled).toBe(true);
        expect(text).toContain('取引先を作成する権限が必要です。システム管理者にお問い合わせください。');
        expect(text).toContain('取引先を編集する権限が必要です。システム管理者にお問い合わせください。');
        expect(text).toContain('取引先を削除する権限が必要です。システム管理者にお問い合わせください。');
        expect(element.shadowRoot.querySelector('lightning-datatable').columns).not.toEqual(
            expect.arrayContaining([
                expect.objectContaining({
                    type: 'action'
                })
            ])
        );
        await expect(element).toBeAccessible();
    });

    it('does not open create or edit forms for email messages', async () => {
        const element = createComponent();

        searchRecords.emit(
            createSearchResponse({
                metricKey: 'emailMessages',
                objectApiName: 'EmailMessage',
                objectLabel: 'メールメッセージ'
            })
        );
        await flushPromises();

        expect(findButton(element, '新規').disabled).toBe(true);
        expect(element.shadowRoot.textContent).toContain('メールメッセージは汎用フォームの対象外です。');
        expect(element.shadowRoot.querySelector('lightning-datatable').columns).not.toEqual(
            expect.arrayContaining([
                expect.objectContaining({
                    type: 'action'
                })
            ])
        );
    });

    it('refreshes the current wire result from the refresh action', async () => {
        const element = createComponent();

        searchRecords.emit(searchResponse);
        await flushPromises();

        element.shadowRoot.querySelector('lightning-button-icon[title="再読み込み"]').click();
        await flushPromises();

        expect(refreshApex).toHaveBeenCalledTimes(1);
    });

    it('失敗した条件の再検索では応答待ちの間に古いエラーを消し、改めて取得する', async () => {
        const element = createComponent();
        searchRecords.emit(searchResponse);
        await flushPromises();
        searchRecords.error({ message: '検索失敗' });
        await flushPromises();
        let finish;
        refreshApex.mockReturnValueOnce(
            new Promise((resolve) => {
                finish = resolve;
            })
        );
        findButton(element, '検索').click();
        await flushPromises();
        expect(refreshApex).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
        expect(element.shadowRoot.textContent).not.toContain('検索条件に一致するレコードが見つかりません。');
        searchRecords.emit(searchResponse);
        finish();
        await flushPromises();
        expect(element.shadowRoot.querySelector('lightning-datatable')).not.toBeNull();
    });

    it('検索失敗後の再検索が0件なら診断を解除して該当なしを表示する', async () => {
        const element = createComponent();
        searchRecords.emit(searchResponse);
        await flushPromises();
        searchRecords.error({ message: '検索失敗' });
        await flushPromises();
        const root = element.shadowRoot;
        expect(root.querySelector('[data-client-error]').textContent).toContain('wiredRecords');
        const input = root.querySelector('lightning-input');
        input.value = 'Missing';
        input.dispatchEvent(new CustomEvent('change'));
        findButton(element, '検索').click();
        await flushPromises();
        expect(root.querySelector('[role="alert"]')).toBeNull();
        expect(root.textContent).not.toContain('検索条件に一致するレコードが見つかりません。');
        searchRecords.emit({ ...searchResponse, records: [] });
        await flushPromises();
        expect(root.querySelector('[role="alert"]')).toBeNull();
        expect(root.textContent).toContain('検索条件に一致するレコードが見つかりません。');
    });

    it('一覧の再取得に成功してもオブジェクト定義の取得エラーは保持する', async () => {
        const element = createComponent();
        searchRecords.emit(searchResponse);
        await flushPromises();
        getObjectInfo.error({ message: '定義の取得失敗' });
        await flushPromises();
        searchRecords.emit({ ...searchResponse, records: [] });
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]').textContent).toContain('wiredObjectInfo');
    });

    it('shows the search-specific empty message after searching', async () => {
        const element = createComponent();

        searchRecords.emit({
            ...searchResponse,
            records: []
        });
        await flushPromises();

        const input = element.shadowRoot.querySelector('lightning-input');
        input.value = 'Missing';
        input.dispatchEvent(new CustomEvent('change'));
        findButton(element, '検索').click();
        searchRecords.emit({
            ...searchResponse,
            records: []
        });
        await flushPromises();

        expect(element.shadowRoot.textContent).toContain('検索条件に一致するレコードが見つかりません。');
    });

    it('削除中の復帰を止め、結果通知後はデータボードへ戻れる', async () => {
        const element = createComponent();
        const back = jest.fn();
        const toast = jest.fn();
        element.addEventListener('back', back);
        element.addEventListener('lightning__showtoast', toast);
        searchRecords.emit(searchResponse);
        await flushPromises();
        let finish;
        deleteRecords.mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    finish = resolve;
                })
        );
        element.shadowRoot
            .querySelector('lightning-datatable')
            .dispatchEvent(new CustomEvent('rowselection', { detail: { selectedRows: [searchResponse.records[0]] } }));
        await flushPromises();

        const button = element.shadowRoot.querySelector('lightning-button-icon[title="データボードに戻る"]');
        findButton(element, '選択したレコードを削除').click();
        button.click();
        await flushPromises();
        expect(button.disabled).toBe(true);
        expect(back).not.toHaveBeenCalled();
        finish({ requestedCount: 1, deletedCount: 1, errors: [] });
        await flushPromises();
        await flushPromises();
        await flushPromises();
        expect(toast.mock.calls[0][0].detail.title).toBe('削除しました');
        expect(button.disabled).toBe(false);
        button.click();
        expect(back).toHaveBeenCalledTimes(1);
    });

    it.each([
        ['成功', 1, [], true],
        ['部分成功', 1, ['旧結果'], true],
        ['全件失敗', 0, ['旧結果'], false],
        ['通信失敗', null, [], false],
        ['切断中の完了', 1, [], false]
    ])(
        '削除要求の%s後、再接続先には古い通知を出さず一度だけ同期する',
        async (label, deletedCount, errors, reconnectFirst) => {
            const element = createComponent();
            const change = jest.fn();
            const toast = jest.fn();
            element.addEventListener('recordschanged', change);
            element.addEventListener('lightning__showtoast', toast);
            const records = [...searchResponse.records];
            if (deletedCount && errors.length) {
                records.push({ ...records[0], id: '001xx000003DGbZAAW', name: '追加の取引先' });
            }
            searchRecords.emit({ ...searchResponse, records });
            await flushPromises();
            let finish;
            deleteRecords.mockImplementationOnce(
                () =>
                    new Promise((resolve, reject) => {
                        finish = () => {
                            if (deletedCount === null) {
                                reject(new Error('旧結果'));
                            } else {
                                resolve({ requestedCount: records.length, deletedCount, errors });
                            }
                        };
                    })
            );
            element.shadowRoot
                .querySelector('lightning-datatable')
                .dispatchEvent(new CustomEvent('rowselection', { detail: { selectedRows: records } }));
            await flushPromises();
            findButton(element, '選択したレコードを削除').click();
            await flushPromises();
            element.remove();
            if (reconnectFirst) {
                document.body.appendChild(element);
                searchRecords.emit(searchResponse);
                await flushPromises();
            }
            expect(findButton(element, '選択したレコードを削除').disabled).toBe(true);
            finish();
            await flushPromises();
            expect(change).toHaveBeenCalledTimes(reconnectFirst ? 1 : 0);
            if (!reconnectFirst) {
                document.body.appendChild(element);
                searchRecords.emit(searchResponse);
            }
            await flushPromises();
            await flushPromises();
            expect(deleteRecords).toHaveBeenCalledTimes(1);
            expect(deleteRecords).toHaveBeenCalledWith({
                metricKey: 'accounts',
                recordIds: records.map((row) => row.id)
            });
            expect(toast).not.toHaveBeenCalled();
            expect(element.shadowRoot.textContent).not.toContain('旧結果');
            expect(change).toHaveBeenCalledTimes(1);
            expect(refreshApex).toHaveBeenCalledTimes(1);
            expect(element.shadowRoot.querySelector('lightning-button-icon[title="データボードに戻る"]').disabled).toBe(
                false
            );
        }
    );

    it('dispatches back when the back action is clicked', async () => {
        const element = createComponent();
        const backHandler = jest.fn();
        element.addEventListener('back', backHandler);

        searchRecords.emit(searchResponse);
        await flushPromises();

        element.shadowRoot.querySelector('lightning-button-icon[title="データボードに戻る"]').click();

        expect(backHandler).toHaveBeenCalledTimes(1);
    });

    it('削除成功後の再取得失敗を削除失敗と誤通知せず親へ変更を通知する', async () => {
        const element = createComponent();
        const toast = jest.fn();
        const changed = jest.fn();
        element.addEventListener('lightning__showtoast', toast);
        element.addEventListener('recordschanged', changed);
        deleteRecords.mockResolvedValueOnce({ requestedCount: 1, deletedCount: 1, errors: [] });
        refreshApex.mockRejectedValueOnce({ body: { message: '一覧の再取得に失敗' } });
        searchRecords.emit(searchResponse);
        await flushPromises();
        element.shadowRoot
            .querySelector('lightning-datatable')
            .dispatchEvent(new CustomEvent('rowselection', { detail: { selectedRows: [searchResponse.records[0]] } }));
        findButton(element, '選択したレコードを削除').click();
        await flushPromises();
        await flushPromises();
        expect(toast.mock.calls.map(([event]) => event.detail.title)).toEqual(['削除しました']);
        expect(changed).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
            '再取得'
        );
        expect(findButton(element, '選択したレコードを削除').disabled).toBe(true);
        await expect(element).toBeAccessible();
    });

    it('手動再取得中の重複操作を抑止し失敗後は再試行できる', async () => {
        const element = createComponent();
        let rejectRefresh;
        refreshApex.mockImplementationOnce(
            () =>
                new Promise((resolve, reject) => {
                    rejectRefresh = reject;
                })
        );
        searchRecords.emit(searchResponse);
        await flushPromises();
        const button = element.shadowRoot.querySelector('lightning-button-icon[title="再読み込み"]');
        button.click();
        button.click();
        await flushPromises();
        expect(refreshApex).toHaveBeenCalledTimes(1);
        expect(findButton(element, '検索').disabled).toBe(true);
        rejectRefresh({ body: { message: '再取得エラー' } });
        await flushPromises();
        expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
            '再取得エラー'
        );
        expect(button.disabled).toBe(false);
        refreshApex.mockResolvedValueOnce();
        button.click();
        await flushPromises();
        expect(refreshApex).toHaveBeenCalledTimes(2);
        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
    });

    it('削除応答が不明なら失敗と断定せず、同じ選択の再送を防ぐ', async () => {
        const element = createComponent();
        const toast = jest.fn();
        element.addEventListener('lightning__showtoast', toast);
        deleteRecords.mockRejectedValueOnce({ status: 504 });
        searchRecords.emit(searchResponse);
        await flushPromises();
        element.shadowRoot
            .querySelector('lightning-datatable')
            .dispatchEvent(new CustomEvent('rowselection', { detail: { selectedRows: [searchResponse.records[0]] } }));
        const button = findButton(element, '選択したレコードを削除');
        button.click();
        await flushPromises();
        expect(toast.mock.calls[0][0].detail.title).toBe('削除結果が不明です');
        expect(element.shadowRoot.textContent).toContain('一覧を再読み込み');
        expect(button.disabled).toBe(true);
        expect(element.shadowRoot.querySelector('lightning-datatable').selectedRows).toEqual([]);
    });
});

describe('処理場所付きエラー表示', () => {
    afterEach(() => {
        document.body.replaceChildren();
        jest.restoreAllMocks();
    });
    it('失敗した取得元を表示し、診断を閉じるボタンを表示しない', async () => {
        const log = jest.spyOn(console, 'error').mockImplementation(() => {});

        const element = createComponent();
        await Promise.resolve();
        searchRecords.error({ message: 'private-value' });
        await Array.from({ length: 35 }).reduce((pending) => pending.then(() => Promise.resolve()), Promise.resolve());
        const panel = element.shadowRoot.querySelector('[data-client-error]');
        expect(panel.textContent).toContain('objectRecordSearch.js / wiredRecords');
        expect(JSON.stringify(log.mock.calls)).not.toContain('private-value');
        expect(panel.querySelector('button, lightning-button, lightning-button-icon')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-client-error-dismiss]')).toBeNull();
        expect(element.isConnected).toBe(true);
        await expect(element).toBeAccessible();
    });
});
