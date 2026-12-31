import { createElement } from 'lwc';
import {
    getModal,
    getModalRoot,
    mockModalOpen
} from '../../../../../test/jest-utils/objectRecordSearch/objectRecordFormModalMock';
import '../../../../../test/jest-utils/objectRecordSearch/objectRecordSearchApexMocks';
import ObjectRecordSearch from 'c/objectRecordSearch';
import { refreshApex } from '@salesforce/apex';
import ObjectRecordFormModal from 'c/objectRecordFormModal';
import { getObjectInfo } from 'lightning/uiObjectInfoApi';
import { getLayout } from 'lightning/uiLayoutApi';
import searchRecords from '@salesforce/apex/ObjectRecordSearchController.searchRecords';
import {
    createComponent,
    createSearchResponse,
    findButton,
    flushPromises,
    searchResponse
} from '../../../../../test/jest-utils/objectRecordSearch/objectRecordSearchTestUtils';

describe('c-object-record-search form flows', () => {
    beforeEach(() => mockModalOpen());
    const business = '012000000000001AAA';
    const person = '012000000000002AAA';

    /** 取引先の作成権限と既定の法人レイアウトを配信 */
    async function openAccountTypes(available = true) {
        const element = createComponent();
        searchRecords.emit(searchResponse);
        await flushPromises();
        emitObjectInfo({}, business, {
            [business]: { recordTypeId: business, available: true, name: '法人取引先' },
            [person]: { recordTypeId: person, available, name: '個人取引先' }
        });
        await flushPromises();
        emitLayout({ recordTypeId: business });
        await flushPromises();
        findButton(element, '新規').click();
        await flushPromises();
        return element;
    }

    /** 個人取引先を選択してレイアウト取得を開始 */
    async function choosePerson() {
        const radio = getModalRoot().querySelector('lightning-radio-group');
        expect(radio.value).toBe(business);
        radio.dispatchEvent(new CustomEvent('change', { detail: { value: person } }));
        await flushPromises();
        findButton(getModal(), '次へ').click();
        await flushPromises();
        await flushPromises();
    }

    it('選択した個人取引先のレイアウトだけを使用し、閉じて再選択すると法人を初期表示する', async () => {
        const element = await openAccountTypes();
        await choosePerson();
        expect(getModal()).toBeNull();
        emitLayout({ mode: 'Create', recordTypeId: person, fields: ['LastName', 'FirstName'] });
        await flushPromises();
        await flushPromises();
        expect(getModalRoot().querySelector('lightning-record-edit-form').recordTypeId).toBe(person);
        const fields = getModal().formSections.flatMap((section) => section.fields);
        expect(fields).toContainEqual({ apiName: 'FirstName', required: false });
        expect(fields.some((field) => field.apiName === 'Name')).toBe(false);
        getModal().close();
        await flushPromises();
        findButton(element, '新規').click();
        await flushPromises();
        findButton(getModal(), '次へ').click();
        await flushPromises();
        await flushPromises();
        expect(getModal().recordTypeId).toBe(business);
        expect(getModal().label).toBe('法人取引先を作成');
    });

    it('個人取引先の作成レイアウト待機中に離脱すると再接続後も入力画面を開かない', async () => {
        const element = await openAccountTypes();
        await choosePerson();
        element.remove();
        document.body.appendChild(element);
        await flushPromises();
        emitLayout({ mode: 'Create', recordTypeId: person, fields: ['LastName'] });
        await flushPromises();
        await flushPromises();
        expect(getModal()).toBeNull();
    });

    it('利用可能なタイプが法人だけなら直接フォームを開く', async () => {
        await openAccountTypes(false);
        await flushPromises();
        expect(getModalRoot().querySelector('lightning-record-edit-form').recordTypeId).toBe(business);
    });

    it('タイプ選択を取り消した後に再選択し、取得失敗時は既定フォームを開かず再試行できる', async () => {
        const element = await openAccountTypes();
        findButton(getModal(), 'キャンセル').click();
        await flushPromises();
        await flushPromises();
        expect(getModal()).toBeNull();
        findButton(element, '新規').click();
        await flushPromises();
        await choosePerson();
        getLayout.emitError({ body: { message: '取得失敗' }, status: 500 }, (config) => config.recordTypeId === person);
        await flushPromises();
        await flushPromises();
        expect(getModal()).toBeNull();
        expect(findButton(element, '新規').disabled).toBe(false);
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
        jest.restoreAllMocks();
    });

    it.each([
        ['Create', 'Edit'],
        ['Edit', 'Create']
    ])('%sレイアウトの診断を同じモードの復旧時だけ解除する', async (mode, otherMode) => {
        const element = createComponent();
        searchRecords.emit(searchResponse);
        await flushPromises();
        emitObjectInfo();
        await flushPromises();
        getLayout.emitError({ body: { message: '取得失敗' }, status: 500 }, (config) => config.mode === mode);
        await flushPromises();
        emitLayout({ mode: otherMode });
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).not.toBeNull();

        emitLayout({ mode });
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
    });

    it('isConnectedが公開されない環境でも接続中は作成モーダルを開く', async () => {
        /**
         * 接続状態を取得できない実行環境を再現する
         */
        class RuntimeWithoutIsConnected extends ObjectRecordSearch {
            /**
             * テストで指定する接続状態を返す
             */
            get isConnected() {
                return undefined;
            }
        }
        const element = createElement('c-object-record-search', { is: RuntimeWithoutIsConnected });
        element.metricKey = 'accounts';
        document.body.appendChild(element);
        searchRecords.emit(searchResponse);
        await flushPromises();
        emitObjectInfo();
        await flushPromises();
        emitLayout({ mode: 'Create', fields: ['Name'] });
        await flushPromises();
        findButton(element, '新規').click();
        await flushPromises();
        expect(getModalRoot().querySelector('lightning-record-edit-form')).not.toBeNull();
    });

    it('作成可能項目がなくても更新可能なレコードを編集できる', async () => {
        const element = createComponent();
        searchRecords.emit(createSearchResponse({ createable: false, updateable: true }));
        await flushPromises();
        emitObjectInfo({ Name: { custom: false, createable: false, updateable: true } });
        await flushPromises();
        emitLayout({ mode: 'Create', fields: [] });
        await flushPromises();
        expect(findButton(element, '新規').disabled).toBe(true);
        let table = element.shadowRoot.querySelector('lightning-datatable');
        expect(table.columns.some((column) => column.type === 'action')).toBe(false);

        emitLayout({ mode: 'Edit', fields: ['Name'] });
        await flushPromises();
        table = element.shadowRoot.querySelector('lightning-datatable');
        expect(table.columns.some((column) => column.type === 'action')).toBe(true);
        table.dispatchEvent(
            new CustomEvent('rowaction', {
                detail: { action: { name: 'edit' }, row: searchResponse.records[0] }
            })
        );
        await flushPromises();
        expect(getModalRoot().querySelector('lightning-record-edit-form').recordId).toBe(searchResponse.records[0].id);
        expect(getInputFieldNames()).toContain('Name');
        await expect(element).toBeAccessible();
    });

    it('編集レイアウトに項目がなくても作成操作は有効にする', async () => {
        const element = createComponent();
        searchRecords.emit(searchResponse);
        await flushPromises();
        emitObjectInfo();
        await flushPromises();
        emitLayout({ mode: 'Create', fields: ['Name'] });
        emitLayout({ mode: 'Edit', fields: [] });
        await flushPromises();
        expect(findButton(element, '新規').disabled).toBe(false);
        const table = element.shadowRoot.querySelector('lightning-datatable');
        expect(table.columns.some((column) => column.type === 'action')).toBe(false);
        findButton(element, '新規').click();
        await flushPromises();
        expect(getInputFieldNames()).toContain('Name');
    });

    it('作成レイアウトの応答前でも編集レイアウトから編集を許可する', async () => {
        const element = createComponent();
        searchRecords.emit(searchResponse);
        await flushPromises();
        emitObjectInfo();
        await flushPromises();
        emitLayout({ mode: 'Edit', fields: ['Name'] });
        await flushPromises();
        expect(findButton(element, '新規').disabled).toBe(true);
        const table = element.shadowRoot.querySelector('lightning-datatable');
        expect(table.columns.some((column) => column.type === 'action')).toBe(true);
        emitLayout({ mode: 'Create', fields: [] });
        await flushPromises();
        expect(table.columns.some((column) => column.type === 'action')).toBe(true);
    });

    it('切替先のレコードタイプに編集可能な項目がなければ空の編集画面を開かない', async () => {
        const element = await createRecordFormReadyComponent();
        const record = { ...searchResponse.records[0], recordTypeId: '012000000000001AAA' };
        const toast = jest.fn();
        element.addEventListener('lightning__showtoast', toast);
        searchRecords.emit({ ...searchResponse, records: [record] });
        await flushPromises();
        element.shadowRoot.querySelector('lightning-datatable').dispatchEvent(
            new CustomEvent('rowaction', {
                detail: { action: { name: 'edit' }, row: record }
            })
        );
        await flushPromises();
        emitLayout({ mode: 'Edit', recordTypeId: record.recordTypeId, fields: ['Custom_Text__c'] });
        await flushPromises();
        await flushPromises();

        expect(getModal()).toBeNull();
        expect(toast).toHaveBeenCalledWith(
            expect.objectContaining({
                detail: expect.objectContaining({ title: 'このレコードを編集できません', variant: 'warning' })
            })
        );
        await openNewRecordForm(element);
        expect(getInputFieldNames()).toContain('Name');
    });

    it('編集対象のレコードタイプへ切り替え、対応レイアウトの確定後に開く', async () => {
        const element = await createRecordFormReadyComponent();
        const record = { ...searchResponse.records[0], recordTypeId: '012000000000001AAA' };
        searchRecords.emit({ ...searchResponse, records: [record] });
        await flushPromises();
        const table = element.shadowRoot.querySelector('lightning-datatable');
        table.dispatchEvent(new CustomEvent('rowaction', { detail: { action: { name: 'edit' }, row: record } }));
        await flushPromises();
        expect(getModal()).toBeNull();
        emitObjectInfo({ Type: { custom: false, createable: true, updateable: true } });
        await flushPromises();
        emitLayout({ mode: 'Edit', recordTypeId: record.recordTypeId, fields: ['Name', 'Type'] });
        await flushPromises();
        await flushPromises();
        expect(getModalRoot().querySelector('lightning-record-edit-form').recordTypeId).toBe(record.recordTypeId);
        expect(getInputFieldNames()).toContain('Type');
        expect(getModal().recordTypeId).toBe(record.recordTypeId);
    });

    it.each([null, '012000000000000AAA'])(
        'Master行(%s)の編集と既定カスタムタイプの新規作成を分離する',
        async (recordTypeId) => {
            const masterTypeId = '012000000000000AAA';
            const defaultTypeId = '012000000000001AAA';
            const element = createComponent();
            const record = { ...searchResponse.records[0], recordTypeId };
            searchRecords.emit({ ...searchResponse, records: [record] });
            await flushPromises();
            emitObjectInfo(
                {
                    Type: { custom: false, createable: true, updateable: true },
                    Rating: { custom: false, createable: true, updateable: true }
                },
                defaultTypeId
            );
            await flushPromises();
            emitLayout({ recordTypeId: defaultTypeId, fields: ['Name', 'Rating'] });
            await flushPromises();

            element.shadowRoot.querySelector('lightning-datatable').dispatchEvent(
                new CustomEvent('rowaction', {
                    detail: { action: { name: 'edit' }, row: record }
                })
            );
            await flushPromises();
            expect(getModal()).toBeNull();
            emitLayout({ mode: 'Edit', recordTypeId: masterTypeId, fields: ['Name', 'Type'] });
            await flushPromises();
            await flushPromises();
            expect(getModalRoot().querySelector('lightning-record-edit-form').recordTypeId).toBe(masterTypeId);
            expect(getInputFieldNames()).toContain('Type');
            expect(getInputFieldNames()).not.toContain('Rating');
            expect(getInputFields().find((field) => field.fieldName === 'Type').required).toBe(true);
            await expect(element).toBeAccessible();

            getModal().close();
            await flushPromises();
            await openNewRecordForm(element);
            const createForm = getModalRoot().querySelector('lightning-record-edit-form');
            expect(createForm.recordId).toBeUndefined();
            expect(createForm.recordTypeId).toBe(defaultTypeId);
            expect(getInputFieldNames()).toContain('Rating');
            expect(getInputFieldNames()).not.toContain('Type');
        }
    );

    it.each([false, true])('レイアウト待機中の離脱後は再接続=%sでも古いフォームを開かない', async (reconnect) => {
        const element = await createRecordFormReadyComponent();
        const record = { ...searchResponse.records[0], recordTypeId: '012000000000001AAA' };
        searchRecords.emit({ ...searchResponse, records: [record] });
        await flushPromises();
        element.shadowRoot
            .querySelector('lightning-datatable')
            .dispatchEvent(new CustomEvent('rowaction', { detail: { action: { name: 'edit' }, row: record } }));
        await flushPromises();
        element.remove();
        if (reconnect) document.body.appendChild(element);
        await flushPromises();
        expect(getModal()).toBeNull();
    });

    it('opens a create form for the target object', async () => {
        const element = await createRecordFormReadyComponent();

        await openNewRecordForm(element);

        const form = getModalRoot().querySelector('lightning-record-edit-form');
        const modal = getModal();
        expect(getModal().label).toBe('取引先を作成');
        expect(modal.dataset.size).toBe('large');
        expect(form.objectApiName).toBe('Account');
        expect(form.recordId).toBeUndefined();
        expect(getInputFieldNames()).toEqual(['Name', 'Industry']);
        await expect(element).toBeAccessible();
    });

    it('重複起動を防ぎ、キャンセル後は一覧を更新せず新しいモーダルを開ける', async () => {
        const element = await createRecordFormReadyComponent();
        await openNewRecordForm(element);
        const firstModal = getModal();
        findButton(element, '新規').click();
        expect(ObjectRecordFormModal.open).toHaveBeenCalledTimes(1);
        firstModal.close();
        await flushPromises();
        expect(refreshApex).not.toHaveBeenCalled();
        expect(getModal()).toBeNull();
        await openNewRecordForm(element);
        expect(ObjectRecordFormModal.open).toHaveBeenCalledTimes(2);
        expect(getModal()).not.toBe(firstModal);
    });

    it.each(['success', 'error'])('離脱前のフォームの%sで再接続先の一覧やフォームを変更しない', async (outcome) => {
        const element = await createRecordFormReadyComponent();
        let finishOld;
        let finishNew;
        ObjectRecordFormModal.open
            .mockImplementationOnce(
                () =>
                    new Promise((resolve, reject) => {
                        finishOld =
                            outcome === 'success'
                                ? () => resolve({ title: '作成しました' })
                                : () => reject(new Error('終了済み'));
                    })
            )
            .mockImplementationOnce(
                () =>
                    new Promise((resolve) => {
                        finishNew = resolve;
                    })
            );
        await openNewRecordForm(element);
        element.remove();
        document.body.appendChild(element);
        await flushPromises();
        const changed = jest.fn();
        const toast = jest.fn();
        element.addEventListener('recordschanged', changed);
        element.addEventListener('lightning__showtoast', toast);
        await openNewRecordForm(element);
        finishOld();
        await flushPromises();
        await openNewRecordForm(element);
        expect(ObjectRecordFormModal.open).toHaveBeenCalledTimes(2);
        expect(changed).not.toHaveBeenCalled();
        expect(toast).not.toHaveBeenCalled();
        expect(refreshApex).not.toHaveBeenCalled();
        finishNew(undefined);
        await flushPromises();
    });

    it('モーダルの起動失敗を通知して再試行できる', async () => {
        const element = await createRecordFormReadyComponent();
        const toast = jest.fn();
        element.addEventListener('lightning__showtoast', toast);
        ObjectRecordFormModal.open.mockRejectedValueOnce(new Error('起動失敗'));
        await openNewRecordForm(element);
        expect(toast).toHaveBeenCalledWith(
            expect.objectContaining({
                detail: expect.objectContaining({ title: 'フォームを開けませんでした', variant: 'error' })
            })
        );
        await openNewRecordForm(element);
        expect(getModal()).not.toBeNull();
    });

    it('explains layout fallback when the page layout cannot be loaded', async () => {
        const element = createComponent();

        searchRecords.emit(searchResponse);
        await flushPromises();
        emitObjectInfo();
        getLayout.error({
            status: 403,
            body: { message: 'ページレイアウトを取得できません。' }
        });
        await flushPromises();

        expect(element.shadowRoot.textContent).toContain(
            'ページレイアウトを取得できないため、標準の入力項目で表示します。'
        );

        findButton(element, '新規').click();
        await flushPromises();

        expect(getInputFieldNames()).toEqual(['Name', 'Industry']);
    });

    it('レイアウト取得失敗時も更新専用の項目では新規作成を許可しない', async () => {
        const element = createComponent();
        searchRecords.emit(searchResponse);
        await flushPromises();
        emitObjectInfo({
            Name: createFieldInfo({ createable: false }),
            Industry: createFieldInfo({ createable: false })
        });
        getLayout.error({ status: 403 });
        await flushPromises();

        expect(findButton(element, '新規').disabled).toBe(true);
        expect(element.shadowRoot.textContent).not.toContain('標準の入力項目で表示します');
        expect(element.shadowRoot.querySelector('lightning-datatable').columns).toContainEqual(
            expect.objectContaining({ type: 'action' })
        );
    });

    it('groups record form fields by layout section', async () => {
        const element = createComponent();

        searchRecords.emit(searchResponse);
        await flushPromises();
        emitObjectInfo();
        emitLayout({
            sections: [
                { heading: '基本情報', fields: ['Name'] },
                { heading: '追加情報', fields: ['Industry'] }
            ]
        });
        await flushPromises();

        findButton(element, '新規').click();
        await flushPromises();

        const sections = getModalRoot().querySelectorAll('.c-form-section');
        expect(sections).toHaveLength(2);
        expect(sections[0].textContent).toContain('基本情報');
        expect(sections[1].textContent).toContain('追加情報');
        expect(sections[0].querySelector('lightning-input-field').fieldName).toBe('Name');
        expect(sections[1].querySelector('lightning-input-field').fieldName).toBe('Industry');
    });

    it('uses editable standard fields from the page layout and skips custom fields', async () => {
        const element = createComponent();

        searchRecords.emit(searchResponse);
        await flushPromises();
        emitObjectInfo();
        emitLayout({ fields: ['Name', 'Industry', 'Custom_Text__c'] });
        await flushPromises();

        findButton(element, '新規').click();
        await flushPromises();

        expect(getInputFieldNames()).toEqual(['Name', 'Industry']);
    });

    it('renders split required name fields for contacts', async () => {
        const element = createComponent();

        searchRecords.emit(
            createSearchResponse({
                metricKey: 'contacts',
                objectApiName: 'Contact',
                objectLabel: '取引先責任者'
            })
        );
        await flushPromises();
        emitObjectInfo();
        emitLayout({
            objectApiName: 'Contact',
            fields: ['FirstName', 'LastName']
        });
        await flushPromises();

        const newButton = findButton(element, '新規');
        expect(newButton.disabled).toBe(false);
        newButton.click();
        await flushPromises();

        const fields = getInputFields();
        expect(fields.map((field) => field.fieldName)).toEqual(['FirstName', 'LastName']);
        expect(fields.every((field) => field.required)).toBe(true);
    });

    it('renders required lead fields including company', async () => {
        const element = createComponent();

        searchRecords.emit(
            createSearchResponse({
                metricKey: 'leads',
                objectApiName: 'Lead',
                objectLabel: 'リード'
            })
        );
        await flushPromises();
        emitObjectInfo();
        emitLayout({
            objectApiName: 'Lead',
            fields: ['FirstName', 'LastName', 'Company']
        });
        await flushPromises();

        findButton(element, '新規').click();
        await flushPromises();

        const fields = getInputFields();
        expect(fields.map((field) => field.fieldName)).toEqual(['FirstName', 'LastName', 'Company']);
        expect(fields.every((field) => field.required)).toBe(true);
    });

    it('renders required opportunity fields that are needed to save', async () => {
        const element = createComponent();

        searchRecords.emit(
            createSearchResponse({
                metricKey: 'opportunities',
                objectApiName: 'Opportunity',
                objectLabel: '商談'
            })
        );
        await flushPromises();
        emitObjectInfo();
        emitLayout({
            objectApiName: 'Opportunity',
            fields: ['Name', 'StageName', 'CloseDate']
        });
        await flushPromises();

        findButton(element, '新規').click();
        await flushPromises();

        const fields = getInputFields();
        expect(fields.map((field) => field.fieldName)).toEqual(['Name', 'StageName', 'CloseDate']);
        expect(fields.every((field) => field.required)).toBe(true);
    });

    it('opens an edit form from the row action', async () => {
        const element = await createRecordFormReadyComponent();

        element.shadowRoot.querySelector('lightning-datatable').dispatchEvent(
            new CustomEvent('rowaction', {
                detail: {
                    action: { name: 'edit' },
                    row: searchResponse.records[0]
                }
            })
        );
        await flushPromises();

        const form = getModalRoot().querySelector('lightning-record-edit-form');
        expect(getModal().label).toBe('取引先を編集');
        expect(form.recordId).toBe('001xx000003DGbYAAW');
    });

    it('opens a file upload dialog for files and refreshes after upload', async () => {
        const element = createComponent();
        const recordsChangedHandler = jest.fn();
        const toastHandler = jest.fn();
        element.addEventListener('recordschanged', recordsChangedHandler);
        element.addEventListener('lightning__showtoast', toastHandler);

        searchRecords.emit(
            createSearchResponse({
                metricKey: 'files',
                objectApiName: 'ContentDocument',
                objectLabel: 'ファイル',
                createable: false,
                updateable: false
            })
        );
        await flushPromises();

        findButton(element, 'アップロード').click();
        await flushPromises();

        const upload = getModalRoot().querySelector('lightning-file-upload');
        expect(upload).not.toBeNull();
        expect(getModal().label).toBe('ファイルをアップロード');
        expect(element.shadowRoot.textContent).toContain('ファイルはアップロードで新規登録します。');
        await expect(element).toBeAccessible();

        upload.dispatchEvent(
            new CustomEvent('uploadfinished', {
                detail: {
                    files: [{ name: 'proposal.pdf' }]
                }
            })
        );
        await flushPromises();

        expect(refreshApex).toHaveBeenCalledTimes(1);
        expect(recordsChangedHandler).toHaveBeenCalledTimes(1);
        expect(toastHandler).toHaveBeenCalledWith(
            expect.objectContaining({
                detail: expect.objectContaining({
                    title: 'アップロードしました',
                    message: '1件のファイルを登録しました。',
                    variant: 'success'
                })
            })
        );
    });

    it('prevents record form submit when field validation fails', async () => {
        const element = await createRecordFormReadyComponent();

        await openNewRecordForm(element);

        getModalRoot().querySelector('lightning-input-field').reportValidity = jest.fn().mockReturnValue(false);
        const submitEvent = new CustomEvent('submit', { cancelable: true });
        submitEvent.preventDefault = jest.fn();
        getModalRoot().querySelector('lightning-record-edit-form').dispatchEvent(submitEvent);

        expect(submitEvent.preventDefault).toHaveBeenCalledTimes(1);
    });

    it('enters saving state when record form validation succeeds', async () => {
        const element = await createRecordFormReadyComponent();

        await openNewRecordForm(element);

        getModalRoot()
            .querySelectorAll('lightning-input-field')
            .forEach((field) => {
                field.reportValidity = jest.fn().mockReturnValue(true);
            });
        getModalRoot().querySelector('lightning-record-edit-form').dispatchEvent(new CustomEvent('submit'));
        await flushPromises();

        expect(findButton(getModal(), '保存').disabled).toBe(true);
        expect(getModal().disableClose).toBe(false);
        const duplicateSubmit = new CustomEvent('submit', { cancelable: true });
        getModalRoot().querySelector('lightning-record-edit-form').dispatchEvent(duplicateSubmit);
        expect(duplicateSubmit.defaultPrevented).toBe(true);
    });

    it.each(['閉じる', '標準'])('保存応答を待たずに%s操作で閉じても保存成功を通知しない', async (action) => {
        const element = await createRecordFormReadyComponent();
        const changed = jest.fn();
        element.addEventListener('recordschanged', changed);
        await openNewRecordForm(element);
        const modal = getModal();
        getModalRoot()
            .querySelectorAll('lightning-input-field')
            .forEach((field) => {
                field.reportValidity = () => true;
            });
        getModalRoot().querySelector('lightning-record-edit-form').dispatchEvent(new CustomEvent('submit'));
        await flushPromises();

        expect(findButton(modal, '閉じる').disabled).toBeFalsy();
        if (action === '閉じる') findButton(modal, '閉じる').click();
        else modal.close();
        await flushPromises();

        expect(getModal()).toBeNull();
        expect(changed).not.toHaveBeenCalled();
        expect(refreshApex).not.toHaveBeenCalled();
    });

    it('保存エラーにメッセージがない場合はフォーム内に代替案内を表示する', async () => {
        const element = await createRecordFormReadyComponent();
        await openNewRecordForm(element);
        getModalRoot().querySelector('lightning-record-edit-form').dispatchEvent(new CustomEvent('error'));
        await flushPromises();
        expect(getModalRoot().querySelector('[role="alert"]:not([data-client-error])').textContent).toBe(
            '取引先を保存できませんでした。'
        );
        expect(getModal().disableClose).toBe(false);
    });

    it('refreshes rows and dispatches recordschanged when a form save succeeds', async () => {
        const element = await createRecordFormReadyComponent();
        const recordsChangedHandler = jest.fn();
        const toastHandler = jest.fn();
        element.addEventListener('recordschanged', recordsChangedHandler);
        element.addEventListener('lightning__showtoast', toastHandler);

        await openNewRecordForm(element);

        getModalRoot().querySelector('lightning-record-edit-form').dispatchEvent(new CustomEvent('success'));
        await flushPromises();

        expect(refreshApex).toHaveBeenCalledTimes(1);
        expect(recordsChangedHandler).toHaveBeenCalledTimes(1);
        expect(toastHandler).toHaveBeenCalledWith(
            expect.objectContaining({
                detail: expect.objectContaining({
                    title: '作成しました',
                    variant: 'success'
                })
            })
        );
        expect(getModal()).toBeNull();
    });
    it.each(['save', 'upload'])('%s成功後の取得失敗でも成功通知と親通知を維持する', async (operation) => {
        const element = operation === 'save' ? await createRecordFormReadyComponent() : createComponent();
        const changed = jest.fn();
        const toast = jest.fn();
        element.addEventListener('recordschanged', changed);
        element.addEventListener('lightning__showtoast', toast);
        refreshApex.mockRejectedValueOnce({ body: { message: '一覧の再取得に失敗' } });
        if (operation === 'save') {
            await openNewRecordForm(element);
            getModalRoot().querySelector('lightning-record-edit-form').dispatchEvent(new CustomEvent('success'));
        } else {
            searchRecords.emit(
                createSearchResponse({ metricKey: 'files', objectApiName: 'ContentDocument', objectLabel: 'ファイル' })
            );
            await flushPromises();
            findButton(element, 'アップロード').click();
            await flushPromises();
            getModalRoot()
                .querySelector('lightning-file-upload')
                .dispatchEvent(new CustomEvent('uploadfinished', { detail: { files: [{ name: 'sample.pdf' }] } }));
        }
        await flushPromises();
        await flushPromises();
        expect(changed).toHaveBeenCalledTimes(1);
        expect(toast.mock.calls.map(([event]) => event.detail.variant)).toEqual(['success']);
        expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
            '再取得'
        );
        expect(getModal()).toBeNull();
    });
});

/** フォームで参照する項目権限と既定のレコードタイプを配信する */
function emitObjectInfo(fieldOverrides = {}, defaultRecordTypeId = '012000000000000AAA', recordTypeInfos) {
    getObjectInfo.emit({
        recordTypeInfos,
        defaultRecordTypeId,
        fields: {
            Name: createFieldInfo(),
            Industry: createFieldInfo(),
            FirstName: createFieldInfo(),
            LastName: createFieldInfo(),
            Company: createFieldInfo(),
            StageName: createFieldInfo(),
            CloseDate: createFieldInfo(),
            Custom_Text__c: createFieldInfo({ custom: true }),
            ...fieldOverrides
        }
    });
}

/** 対象モードとレコードタイプが一致したフォームにレイアウトを配信する */
function emitLayout({ objectApiName = 'Account', mode, recordTypeId, fields = ['Name', 'Industry'], sections } = {}) {
    const layoutSections = (sections ?? [{ heading: '基本情報', fields }]).map((section) => ({
        heading: section.heading,
        layoutRows: [
            {
                layoutItems: section.fields.map((field) => ({
                    editableForNew: true,
                    editableForUpdate: true,
                    required: true,
                    layoutComponents: [
                        {
                            apiName: field,
                            componentType: 'Field'
                        }
                    ]
                }))
            }
        ]
    }));

    for (const targetMode of mode ? [mode] : ['Create', 'Edit']) {
        getLayout.emit(
            {
                layouts: {
                    [objectApiName]: {
                        Full: {
                            [targetMode]: { sections: layoutSections }
                        }
                    }
                }
            },
            (config) => config.mode === targetMode && (!recordTypeId || config.recordTypeId === recordTypeId)
        );
    }
}

/** 項目ごとに編集可否を上書きできる標準の定義を作成する */
function createFieldInfo(overrides = {}) {
    return {
        custom: false,
        createable: true,
        updateable: true,
        ...overrides
    };
}

/**
 * レコードフォームを開ける状態のコンポーネントを生成する
 */
async function createRecordFormReadyComponent() {
    const element = createComponent();
    searchRecords.emit(searchResponse);
    await flushPromises();
    emitObjectInfo();
    emitLayout();
    await flushPromises();
    return element;
}

/**
 * 新規レコードフォームを開く
 */
async function openNewRecordForm(element) {
    await flushPromises();
    findButton(element, '新規').click();
    await flushPromises();
}

/**
 * フォームに表示された項目名を取得する
 */
function getInputFieldNames() {
    return getInputFields().map((field) => field.fieldName);
}

/**
 * フォームの入力項目を取得する
 */
function getInputFields() {
    return Array.from(getModalRoot().querySelectorAll('lightning-input-field'));
}

describe('レイアウト切替の連続編集', () => {
    beforeEach(() => mockModalOpen());
    afterEach(() => {
        document.body.replaceChildren();
        jest.clearAllMocks();
        jest.restoreAllMocks();
    });
    it.each([false, true])('既定レイアウトの先行応答=%sでも対象の項目だけを編集する', async (respondBeforeOpen) => {
        const defaultTypeId = '012000000000001AAA';
        const masterTypeId = '012000000000000AAA';
        const records = [
            { ...searchResponse.records[0], recordTypeId: null },
            { ...searchResponse.records[0], id: '001xx000003DGbZAAW', recordTypeId: defaultTypeId }
        ];
        const element = createComponent();
        searchRecords.emit({ ...searchResponse, records });
        await flushPromises();
        emitObjectInfo(
            {
                Type: { custom: false, createable: true, updateable: true },
                Rating: { custom: false, createable: true, updateable: true }
            },
            defaultTypeId
        );
        await flushPromises();
        emitLayout({ recordTypeId: defaultTypeId, fields: ['Name', 'Rating'] });
        await flushPromises();
        /**
         * 編集操作を行う
         */
        const edit = (row) =>
            element.shadowRoot
                .querySelector('lightning-datatable')
                .dispatchEvent(new CustomEvent('rowaction', { detail: { action: { name: 'edit' }, row } }));
        edit(records[0]);
        await flushPromises();
        emitLayout({ mode: 'Edit', recordTypeId: masterTypeId, fields: ['Name', 'Type'] });
        await flushPromises();
        await flushPromises();
        expect(getInputFieldNames()).toContain('Type');
        getModal().close();
        await flushPromises();
        await flushPromises();
        if (respondBeforeOpen) {
            emitLayout({ mode: 'Edit', recordTypeId: defaultTypeId, fields: ['Name', 'Rating'] });
            await flushPromises();
        }
        edit(records[1]);
        await flushPromises();
        await flushPromises();
        expect(getModal() !== null).toBe(respondBeforeOpen);
        if (!respondBeforeOpen) {
            emitLayout({ mode: 'Edit', recordTypeId: defaultTypeId, fields: ['Name', 'Rating'] });
            await flushPromises();
            await flushPromises();
        }
        expect(getModal()).toHaveProperty('recordTypeId', defaultTypeId);
        expect(getInputFieldNames()).toContain('Rating');
        expect(getInputFieldNames()).not.toContain('Type');
        expect(getInputFields().find((field) => field.fieldName === 'Rating').required).toBe(true);
        await expect(element).toBeAccessible();
    });
});
