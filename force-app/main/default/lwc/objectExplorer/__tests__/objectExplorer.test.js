import { setImmediate } from 'node:timers';
import revokeApiAuthentication from '@salesforce/apex/ObjectExplorerController.revokeApiAuthentication';
import getApiAuthentication from '@salesforce/apex/ObjectExplorerController.getApiAuthentication';
import getApiAuthenticationUrl from '@salesforce/apex/ObjectExplorerController.getApiAuthenticationUrl';
import { createElement } from 'lwc';
import ObjectExplorer from 'c/objectExplorer';
import getObjectInfo from '@salesforce/apex/ObjectExplorerController.getObjectInfo';
import searchObjects from '@salesforce/apex/ObjectExplorerController.searchObjects';
import getFieldAudit from '@salesforce/apex/ObjectExplorerController.getFieldAudit';
import getClassifyData from '@salesforce/apex/ObjectExplorerController.getClassifyData';
import saveClassifyData from '@salesforce/apex/ObjectExplorerController.saveClassifyData';
import LightningConfirm from 'lightning/confirm';
import CsvExportModal from 'c/csvExportModal';
import searchClassifyOwners from '@salesforce/apex/ObjectExplorerController.searchClassifyOwners';
import * as objectExplorerLogic from '../objectExplorerLogic';

jest.mock('@salesforce/apex/ObjectExplorerController.getObjectInfo', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ObjectExplorerController.searchObjects', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ObjectExplorerController.getFieldAudit', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ObjectExplorerController.getClassifyData', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/ObjectExplorerController.searchClassifyOwners', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/ObjectExplorerController.resolveClassifyOwners', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/ObjectExplorerController.saveClassifyData', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/userPermission/ViewSetup', () => ({ __esModule: true, default: true }), { virtual: true });
jest.mock('@salesforce/userPermission/ModifyDataClassification', () => ({ __esModule: true, default: false }), {
    virtual: true
});
jest.mock('@salesforce/userPermission/CustomizeApplication', () => ({ __esModule: true, default: true }), {
    virtual: true
});
jest.mock('c/csvExportModal', () => ({ __esModule: true, default: { open: jest.fn() } }));
jest.mock('lightning/confirm', () => ({ __esModule: true, default: { open: jest.fn() } }));

jest.mock('@salesforce/apex/ObjectExplorerController.getApiAuthentication', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/ObjectExplorerController.getApiAuthenticationUrl', () => ({ default: jest.fn() }), {
    virtual: true
});

jest.mock('@salesforce/apex/ObjectExplorerController.revokeApiAuthentication', () => ({ default: jest.fn() }), {
    virtual: true
});

/**
 * 非同期処理と画面の更新を待つ
 */
const flush = () => Array.from({ length: 30 }).reduce((p) => p.then(() => Promise.resolve()), Promise.resolve());
const objectInfo = {
    apiName: 'Account',
    label: '取引先',
    fields: [{ apiName: 'Name', label: '名前', type: 'STRING', typeLabel: 'テキスト(255)', custom: false }],
    relations: []
};
const classify = {
    rows: {
        Name: {
            editable: true,
            complianceGroup: '',
            securityClassification: '',
            businessStatus: '',
            ownerId: '',
            ownerLabel: '未設定'
        }
    },
    options: { ComplianceGroup: [], SecurityClassification: [], BusinessStatus: [{ label: '使用中', value: 'Active' }] }
};

/**
 * テスト対象のコンポーネントを生成する
 */
function createComponent() {
    const element = createElement('c-object-explorer', { is: ObjectExplorer });
    document.body.appendChild(element);
    return element;
}
/**
 * 取引先を選択する
 */
async function pickAccount(element) {
    element.shadowRoot.querySelector('c-object-explorer-lookup').dispatchEvent(new CustomEvent('lookupopen'));
    await flush();
    element.shadowRoot
        .querySelector('c-object-explorer-lookup')
        .dispatchEvent(new CustomEvent('candidatepick', { detail: { apiName: 'Account' } }));
    await flush();
}
/**
 * 分類の編集操作を行う
 */
async function editClassify(element) {
    await flush();
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    await pickAccount(element);
    element.shadowRoot
        .querySelector('[data-property="businessStatus"]')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'Active' } }));
    await flush();
}
beforeEach(() => {
    jest.spyOn(console, 'error').mockImplementation(() => {});
    require('@salesforce/userPermission/ModifyDataClassification').default = false;
    require('@salesforce/userPermission/CustomizeApplication').default = true;
    global.ResizeObserver = class {
        /**
         * サイズ変更の監視開始を再現する
         */
        observe() {}
        /**
         * サイズ変更の監視終了を再現する
         */
        disconnect() {}
    };
    getApiAuthentication.mockResolvedValue({ status: 'AUTHENTICATED', message: '' });
    getApiAuthenticationUrl.mockResolvedValue('https://example.my.salesforce.com/auth');
    searchObjects.mockResolvedValue([{ apiName: 'Account', label: '取引先' }]);
    getObjectInfo.mockResolvedValue(objectInfo);
    getClassifyData.mockResolvedValue(classify);
    LightningConfirm.open.mockResolvedValue(true);
    revokeApiAuthentication.mockResolvedValue(undefined);
});
afterEach(() => {
    document.body.replaceChildren();
    jest.clearAllMocks();
    jest.restoreAllMocks();
});
it('未選択の初期表示では照会せず、候補選択後に同じ対象を表示する', async () => {
    const element = createComponent();
    await flush();
    expect(getObjectInfo).not.toHaveBeenCalled();
    await pickAccount(element);
    expect(getObjectInfo).toHaveBeenCalledWith({ objectName: 'Account', mode: 'reference' });
    expect(getFieldAudit).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('c-object-explorer-lookup').selectedLabel).toBe('取引先');
    expect(element.shadowRoot.querySelector('.c-detail-title').textContent).toContain('取引先');
    await expect(element).toBeAccessible();
});
it('構造取得中は図の中央で待機し、監査情報より先に関連図を表示して検索できる', async () => {
    let finishStructure;
    let finishAudit;
    getObjectInfo.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finishStructure = resolve;
            })
    );
    getFieldAudit.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finishAudit = resolve;
            })
    );
    const element = createComponent();
    await flush();
    await pickAccount(element);
    const screen = element.shadowRoot;
    const viewport = screen.querySelector('.c-viewport');
    expect(viewport.querySelector('lightning-spinner').alternativeText).toBe('参照元と参照先を読み込み中');
    expect(screen.querySelector('header lightning-spinner')).toBeNull();
    expect(viewport.getAttribute('aria-busy')).toBe('true');
    finishStructure({
        ...objectInfo,
        fields: [{ apiName: 'Flag__c', label: 'フラグ', type: 'BOOLEAN', custom: true }],
        relations: [
            {
                apiName: 'Contact',
                label: '取引先責任者',
                direction: 'IN',
                key: 'IN:Contact',
                links: [{ field: 'AccountId', label: '取引先', polymorphic: false }]
            },
            {
                apiName: 'User',
                label: 'ユーザー',
                direction: 'OUT',
                key: 'OUT:User',
                links: [{ field: 'OwnerId', label: '所有者' }]
            }
        ]
    });
    await flush();
    expect(viewport.querySelector('lightning-spinner')).toBeNull();
    expect(viewport.getAttribute('aria-busy')).toBe('false');
    expect(viewport.querySelector('[data-name="Contact"]').disabled).toBe(true);
    expect(viewport.querySelector('[data-name="User"]')).not.toBeNull();
    expect(screen.querySelector('.c-detail-title')).toBeNull();
    expect(screen.textContent).toContain('データ分類を読み込み中');
    const search = viewport.querySelector('lightning-input');
    search.value = '該当なし';
    search.dispatchEvent(new CustomEvent('change'));
    await flush();
    expect(viewport.querySelector('[data-name="Contact"]')).toBeNull();
    finishAudit({ Flag__c: { createdDate: '2025-02-01T12:00:00Z', createdByName: '作成担当' } });
    await flush();
    expect(screen.querySelector('tbody').textContent).toContain('作成担当');
    expect(viewport.querySelector('[data-name="User"]').disabled).toBe(false);
    expect(viewport.querySelector('[data-name="Contact"]')).toBeNull();
    expect(screen.querySelector('lightning-spinner')).toBeNull();
    expect(getObjectInfo).toHaveBeenCalledTimes(1);
    await expect(element).toBeAccessible();
});

it('関連図の先行表示中に離脱した場合は古い分類応答で再接続後の項目一覧を上書きしない', async () => {
    let finish;
    getClassifyData.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finish = resolve;
            })
    );
    const element = createComponent();
    await flush();
    await pickAccount(element);
    expect(element.shadowRoot.querySelector('[data-key="root"]')).not.toBeNull();
    element.remove();
    document.body.appendChild(element);
    await flush();
    expect(element.shadowRoot.querySelector('[data-key="root"]')).toBeNull();
    getObjectInfo.mockResolvedValueOnce({ ...objectInfo, label: '再取得後の取引先' });
    await pickAccount(element);
    finish(classify);
    await flush();
    expect(element.shadowRoot.querySelector('.c-detail-title').textContent).toContain('再取得後の取引先');
    expect(element.shadowRoot.querySelector('lightning-spinner')).toBeNull();
});

it.each(['分類', '監査', '監査形式'])('再接続後の新しい構造に古い%sの失敗を表示しない', async (kind) => {
    let finish;
    const request = kind === '分類' ? getClassifyData : getFieldAudit;
    if (kind !== '分類') {
        getObjectInfo.mockResolvedValueOnce({ ...objectInfo, fields: [{ ...objectInfo.fields[0], custom: true }] });
    }
    request.mockImplementationOnce(
        () =>
            new Promise((resolve, reject) => {
                finish = () => (kind === '監査形式' ? resolve(null) : reject(new Error('旧要求')));
            })
    );
    const element = createComponent();
    await flush();
    await pickAccount(element);
    expect(request).toHaveBeenCalledTimes(1);
    element.remove();
    document.body.appendChild(element);
    await flush();
    getObjectInfo.mockResolvedValueOnce({ ...objectInfo, label: '再取得後の取引先' });
    await pickAccount(element);
    finish();
    await flush();
    expect(element.shadowRoot.querySelector('.c-detail-title').textContent).toContain('再取得後の取引先');
    expect(element.shadowRoot.querySelector('.c-client-error')).toBeNull();
});

it('離脱前の候補を再接続後に反映せず新しい検索を許可する', async () => {
    const element = createComponent();
    await flush();
    let finish;
    searchObjects.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finish = resolve;
            })
    );
    element.shadowRoot
        .querySelector('c-object-explorer-lookup')
        .dispatchEvent(new CustomEvent('searchchange', { detail: { value: 'old' } }));
    element.remove();
    document.body.appendChild(element);
    await flush();
    finish([{ apiName: 'Contact', label: '古い候補' }]);
    await flush();
    const lookup = element.shadowRoot.querySelector('c-object-explorer-lookup');
    expect(lookup.candidateView.items).toHaveLength(0);
    lookup.dispatchEvent(new CustomEvent('searchchange', { detail: { value: 'new' } }));
    await flush();
    expect(lookup.candidateView.items.map((item) => item.value)).toEqual(['Account']);
});
it.each([true, false])('再接続前の構造取得の成否を新しい探索に反映しない 成功=%s', async (success) => {
    let finish;
    getObjectInfo.mockImplementationOnce(
        () =>
            new Promise((resolve, reject) => {
                finish = () => (success ? resolve(objectInfo) : reject({ body: { message: '以前の失敗' } }));
            })
    );
    const element = createComponent();
    await flush();
    await pickAccount(element);
    element.remove();
    document.body.appendChild(element);
    await flush();
    finish();
    await flush();
    expect(getClassifyData).not.toHaveBeenCalled();
    expect(element.shadowRoot.textContent).not.toContain('以前の失敗');
    expect(element.shadowRoot.querySelector('.c-detail-title')).toBeNull();
    await pickAccount(element);
    expect(getObjectInfo).toHaveBeenCalledTimes(2);
    expect(element.shadowRoot.querySelector('.c-detail-title').textContent).toContain('取引先');
});

it('送信済みの分類保存が終わるまで同じ対象を取り直さない', async () => {
    const element = createComponent();
    await editClassify(element);
    let finish;
    saveClassifyData.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finish = resolve;
            })
    );
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    element.remove();
    document.body.appendChild(element);
    await flush();
    element.shadowRoot.querySelector('c-object-explorer-lookup').dispatchEvent(new CustomEvent('clear'));
    await flush();
    await pickAccount(element);
    expect(getObjectInfo).toHaveBeenCalledTimes(1);
    finish([]);
    await flush();
    expect(getObjectInfo).toHaveBeenCalledTimes(2);
    expect(getClassifyData).toHaveBeenCalledTimes(2);
    expect(saveClassifyData).toHaveBeenCalledTimes(1);
});

it('古い検索応答で最新の候補を上書きしない', async () => {
    const element = createComponent();
    await flush();
    let finish;
    searchObjects.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finish = resolve;
            })
    );
    const lookup = element.shadowRoot.querySelector('c-object-explorer-lookup');
    lookup.dispatchEvent(new CustomEvent('searchchange', { detail: { value: 'old' } }));
    lookup.dispatchEvent(new CustomEvent('searchchange', { detail: { value: 'new' } }));
    await flush();
    finish([{ apiName: 'Contact', label: '古い候補' }]);
    await flush();
    expect(lookup.candidateView.items.map((item) => item.value)).toEqual(['Account']);
});
it('取得失敗では前の対象を戻さずエラーを表示する', async () => {
    const element = createComponent();
    await flush();
    getObjectInfo.mockRejectedValueOnce({ body: { message: '参照できません' } });
    await pickAccount(element);
    expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('参照できません');
    expect(element.shadowRoot.querySelector('.c-detail-title')).toBeNull();
    await expect(element).toBeAccessible();
    expect(element.shadowRoot.querySelector('.c-client-error').textContent).toContain('loadRoot');
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    expect(element.shadowRoot.querySelector('.c-mode').value).toBe('classify');
    expect(element.shadowRoot.querySelector('.c-client-error')).toBeNull();
});
it('分類保存の確認中から操作を止め、確定した変更だけを送信する', async () => {
    const element = createComponent();
    await flush();
    await editClassify(element);
    let confirm;
    LightningConfirm.open.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                confirm = resolve;
            })
    );
    saveClassifyData.mockResolvedValueOnce([
        {
            apiName: 'Name',
            success: true,
            latest: { businessStatus: 'Active' },
            owner: { value: '', label: '未設定' },
            message: ''
        }
    ]);
    const save = element.shadowRoot.querySelector('.c-save-bar lightning-button');
    save.click();
    await flush();
    expect(save.disabled).toBe(true);
    expect(saveClassifyData).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('[data-save-progress]')).toBeNull();
    confirm(true);
    await flush();
    const request = saveClassifyData.mock.calls[0][0];
    expect(request.objectName).toBe('Account');
    expect(JSON.parse(request.changesJson)).toEqual([
        {
            apiName: 'Name',
            original: { complianceGroup: '', securityClassification: '', businessStatus: '', ownerId: '' },
            draft: { complianceGroup: '', securityClassification: '', businessStatus: 'Active', ownerId: '' }
        }
    ]);
    expect(element.shadowRoot.textContent).toContain('1項目のデータ分類を保存しました');
    expect(element.shadowRoot.querySelector('[data-save-progress]')).toBeNull();
    expect(save.disabled).toBe(true);
});
it('保存失敗では変更を保持して再操作できる', async () => {
    const element = createComponent();
    await flush();
    await editClassify(element);
    saveClassifyData.mockResolvedValueOnce([{ apiName: 'Name', success: false, message: '編集中に変更されました' }]);
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    expect(element.shadowRoot.textContent).toContain('編集中に変更されました');
    expect(element.shadowRoot.querySelector('[data-property="businessStatus"]').value).toBe('Active');
    expect(element.shadowRoot.querySelector('.c-save-bar lightning-button').disabled).toBe(false);
});
it('メール型への絞り込み後も機密度と利用状況を同じ項目へ保持する', async () => {
    getObjectInfo.mockResolvedValueOnce({
        ...objectInfo,
        fields: [
            ...objectInfo.fields,
            { apiName: 'Email__c', label: 'メール', type: 'EMAIL', typeLabel: 'メール', custom: true }
        ]
    });
    getClassifyData.mockResolvedValueOnce({
        rows: { ...classify.rows, Email__c: { ...classify.rows.Name } },
        options: { ...classify.options, SecurityClassification: [{ label: '機密', value: 'Confidential' }] }
    });
    const element = createComponent();
    await flush();
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    await pickAccount(element);
    const filter = element.shadowRoot.querySelector('.c-filters lightning-combobox');
    filter.dispatchEvent(new CustomEvent('change', { detail: { value: 'メール' } }));
    await flush();
    for (const [key, value] of [
        ['securityClassification', 'Confidential'],
        ['businessStatus', 'Active']
    ]) {
        const input = element.shadowRoot.querySelector(`[data-field="Email__c"][data-property="${key}"]`);
        input.dispatchEvent(new CustomEvent('change', { detail: { value } }));
    }
    await flush();
    for (const [key, value] of [
        ['securityClassification', 'Confidential'],
        ['businessStatus', 'Active']
    ]) {
        expect(element.shadowRoot.querySelector(`[data-field="Email__c"][data-property="${key}"]`).value).toBe(value);
    }
    filter.dispatchEvent(new CustomEvent('change', { detail: { value: '' } }));
    await flush();
    expect(
        element.shadowRoot.querySelector('[data-field="Email__c"][data-property="securityClassification"]').value
    ).toBe('Confidential');
    expect(element.shadowRoot.querySelector('[data-field="Email__c"][data-property="businessStatus"]').value).toBe(
        'Active'
    );
    expect(
        element.shadowRoot.querySelector('[data-field="Name"][data-property="businessStatus"]').value
    ).toBeUndefined();
});
it.each(['Delete', '解除ボタン'])('%sで対象を解除すると新しい検索欄にフォーカスが戻る', async (operation) => {
    const element = createComponent();
    await flush();
    await pickAccount(element);
    const lookup = element.shadowRoot.querySelector('c-object-explorer-lookup');
    const input = lookup.shadowRoot.querySelector('[role="combobox"]');
    input.focus();
    if (operation === 'Delete') {
        input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Delete', cancelable: true }));
    } else {
        lookup.shadowRoot.querySelector('button[aria-label="対象オブジェクトの選択を解除"]').click();
    }
    await flush();
    const search = lookup.shadowRoot.querySelector('input:not([readonly])');
    expect(lookup.shadowRoot.activeElement).toBe(search);
    expect(search.getAttribute('aria-expanded')).toBe('false');
});

it('表示モード変更に伴う対象解除では検索欄へフォーカスを移さない', async () => {
    const element = createComponent();
    await flush();
    await pickAccount(element);
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    const lookup = element.shadowRoot.querySelector('c-object-explorer-lookup');
    const search = lookup.shadowRoot.querySelector('input:not([readonly])');
    expect(lookup.shadowRoot.activeElement).not.toBe(search);
});

it('破棄確認のキャンセルでは対象と分類の入力を維持する', async () => {
    const element = createComponent();
    await flush();
    await editClassify(element);
    LightningConfirm.open.mockResolvedValueOnce(false);
    element.shadowRoot.querySelector('c-object-explorer-lookup').dispatchEvent(new CustomEvent('clear'));
    await flush();
    expect(element.shadowRoot.querySelector('c-object-explorer-lookup').selectedLabel).toBe('取引先');
    expect(element.shadowRoot.querySelector('[data-property="businessStatus"]').value).toBe('Active');
});

it.each([
    [true, false, true],
    [false, true, true],
    [false, false, false]
])('分類変更=%s、カスタマイズ=%sで編集表示=%s', async (modify, customize, editable) => {
    let element;
    const lwcRuntime = jest.requireActual('lwc');
    const objectInfoAdapter = jest.requireActual('lightning/uiObjectInfoApi');
    jest.doMock('lightning/uiObjectInfoApi', () => objectInfoAdapter);
    jest.doMock('lwc', () => lwcRuntime);
    jest.isolateModules(() => {
        require('@salesforce/userPermission/ModifyDataClassification').default = modify;
        require('@salesforce/userPermission/CustomizeApplication').default = customize;
        require('@salesforce/apex/ObjectExplorerController.searchObjects').default.mockResolvedValue([
            { apiName: 'Account', label: '取引先' }
        ]);
        require('@salesforce/apex/ObjectExplorerController.getObjectInfo').default.mockResolvedValue(objectInfo);
        require('@salesforce/apex/ObjectExplorerController.getClassifyData').default.mockResolvedValue(classify);
        const component = require('c/objectExplorer').default;
        element = require('lwc').createElement('c-object-explorer', { is: component });
        document.body.appendChild(element);
    });
    await flush();
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    await pickAccount(element);
    expect(Boolean(element.shadowRoot.querySelector('[data-property="businessStatus"]'))).toBe(editable);
    await expect(element).toBeAccessible();
});

it.each([
    undefined,
    function () {
        throw new DOMException('unavailable', 'SecurityError');
    }
])('サイズ監視APIが使えなくても表示・幅変更・監視解除ができる (%p)', async (observer) => {
    global.ResizeObserver = observer;
    const add = jest.spyOn(window, 'addEventListener');
    const remove = jest.spyOn(window, 'removeEventListener');
    const element = createComponent();
    await flush();
    await pickAccount(element);
    expect(element.shadowRoot.querySelector('.c-detail-title').textContent).toContain('取引先');
    const registrationsBeforeResize = add.mock.calls.filter(([type]) => type === 'resize');
    const viewport = element.shadowRoot.querySelector('.c-viewport');
    let width = 900;
    Object.defineProperty(viewport, 'clientWidth', { get: () => width, configurable: true });
    window.dispatchEvent(new CustomEvent('resize'));
    await flush();
    expect(element.shadowRoot.querySelector('.c-card-grid-narrow')).not.toBeNull();
    width = 1400;
    window.dispatchEvent(new CustomEvent('resize'));
    await flush();
    expect(element.shadowRoot.querySelector('.c-card-grid-narrow')).toBeNull();
    const listeners = add.mock.calls.filter(([type]) => type === 'resize');
    expect(listeners).toHaveLength(registrationsBeforeResize.length);
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    expect(remove).toHaveBeenCalledWith('resize', listeners[listeners.length - 1][1]);
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'reference' } }));
    await flush();
    const renewed = add.mock.calls.filter(([type]) => type === 'resize');
    expect(renewed).toHaveLength(listeners.length + 1);
    element.remove();
    expect(remove).toHaveBeenCalledWith('resize', renewed[renewed.length - 1][1]);
});
it('対応環境では要素のサイズ変更を監視し画面破棄時に解除する', async () => {
    let notify;
    const observe = jest.fn();
    const disconnect = jest.fn();
    global.ResizeObserver = jest.fn((callback) => {
        notify = callback;
        return { observe, disconnect };
    });
    const add = jest.spyOn(window, 'addEventListener');
    const element = createComponent();
    await flush();
    await pickAccount(element);
    expect(observe).toHaveBeenCalledWith(element.shadowRoot.querySelector('.c-viewport'));
    notify([{ contentRect: { width: 900 } }]);
    await flush();
    expect(element.shadowRoot.querySelector('.c-card-grid-narrow')).not.toBeNull();
    notify([{ contentRect: { width: 1400 } }]);
    await flush();
    expect(element.shadowRoot.querySelector('.c-card-grid-narrow')).toBeNull();
    // ウインドウの監視は表の上部余白用だけで、図の幅は要素の監視を使う。
    expect(add.mock.calls.filter(([type]) => type === 'resize')).toHaveLength(1);
    element.remove();
    expect(disconnect).toHaveBeenCalled();
});

it('サイズ監視の登録が拒否されても監視を解放してウィンドウの幅変更で表示を継続する', async () => {
    const disconnect = jest.fn();
    global.ResizeObserver = jest.fn(() => ({
        /**
         * サイズ変更の監視開始を再現する
         */
        observe() {
            throw new TypeError('The provided value is not of type Element');
        },
        disconnect
    }));
    const add = jest.spyOn(window, 'addEventListener');
    const remove = jest.spyOn(window, 'removeEventListener');
    const element = createComponent();
    await flush();
    await pickAccount(element);
    expect(element.shadowRoot.querySelector('.c-detail-title').textContent).toContain('取引先');
    expect(element.shadowRoot.querySelector('.c-client-error')).toBeNull();
    expect(disconnect).toHaveBeenCalledTimes(global.ResizeObserver.mock.calls.length);
    const registrations = add.mock.calls.filter(([type]) => type === 'resize');
    const viewport = element.shadowRoot.querySelector('.c-viewport');
    Object.defineProperty(viewport, 'clientWidth', { value: 900, configurable: true });
    window.dispatchEvent(new CustomEvent('resize'));
    await flush();
    expect(element.shadowRoot.querySelector('.c-card-grid-narrow')).not.toBeNull();
    const listeners = add.mock.calls.filter(([type]) => type === 'resize');
    expect(listeners).toHaveLength(registrations.length);
    element.remove();
    expect(remove).toHaveBeenCalledWith('resize', listeners[listeners.length - 1][1]);
});

it('接続状態のDOMプロパティが未公開でも保存確認を表示する', async () => {
    /**
     * 接続状態を取得できない実行環境を再現する
     */
    class LegacyObjectExplorer extends ObjectExplorer {
        /**
         * テストで指定する接続状態を返す
         */
        get isConnected() {
            return undefined;
        }
    }
    const element = createElement('c-object-explorer', { is: LegacyObjectExplorer });
    document.body.appendChild(element);
    await editClassify(element);
    LightningConfirm.open.mockResolvedValueOnce(false);
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    expect(LightningConfirm.open).toHaveBeenCalledWith(
        expect.objectContaining({ label: '保存の確認', message: '1項目のデータ分類を保存しますか？' })
    );
    expect(saveClassifyData).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('.c-save-bar lightning-button').disabled).toBe(false);
});
it('保存確認を待つ間に画面を閉じた場合は保存しない', async () => {
    const element = createComponent();
    await flush();
    await editClassify(element);
    let confirm;
    LightningConfirm.open.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                confirm = resolve;
            })
    );
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    element.remove();
    confirm(true);
    await flush();
    expect(saveClassifyData).not.toHaveBeenCalled();
});

it('保存内容の準備でJS例外が起きても未実行を表示して再操作できる', async () => {
    const element = createComponent();
    await flush();
    await editClassify(element);
    const log = jest.spyOn(console, 'error').mockImplementation(() => {});
    jest.spyOn(objectExplorerLogic, 'classifyChanges').mockImplementationOnce(() => {
        throw new TypeError('sensitive input');
    });
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    const alerts = element.shadowRoot.querySelectorAll('[role="alert"]');
    expect(alerts).toHaveLength(1);
    expect(alerts[0].querySelector('.c-client-error')).not.toBeNull();
    expect(alerts[0].textContent).toContain('保存内容の準備に失敗しました（TypeError）。保存は実行していません。');
    expect(LightningConfirm.open).not.toHaveBeenCalled();
    expect(saveClassifyData).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('.c-save-bar lightning-button').disabled).toBe(false);
    expect(JSON.stringify(log.mock.calls)).not.toContain('sensitive input');
});
it('保存確認の表示失敗を保存APIの失敗と区別してロックを解除する', async () => {
    const element = createComponent();
    await flush();
    await editClassify(element);
    const log = jest.spyOn(console, 'error').mockImplementation(() => {});
    LightningConfirm.open.mockRejectedValueOnce(new TypeError('sensitive modal detail'));
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    expect(element.shadowRoot.textContent).toContain(
        '保存確認画面の表示に失敗しました（TypeError）。保存は実行していません。'
    );
    expect(saveClassifyData).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('.c-save-bar lightning-button').disabled).toBe(false);
    expect(JSON.stringify(log.mock.calls)).not.toContain('sensitive modal detail');
});

it('両モードで種別の絞り込みを表示せず標準とカスタムを同じ候補で検索する', async () => {
    searchObjects.mockResolvedValue([
        { apiName: 'Account', label: '取引先' },
        { apiName: 'ExplorerProbe__c', label: '検証対象' }
    ]);
    const element = createComponent();
    await flush();
    expect(
        [...element.shadowRoot.querySelectorAll('lightning-radio-group')].map((control) => control.label)
    ).not.toContain('種別');
    expect([...element.shadowRoot.querySelectorAll('lightning-radio-group')].map((control) => control.label)).toContain(
        '参照元の種類'
    );
    const lookup = element.shadowRoot.querySelector('c-object-explorer-lookup');
    lookup.dispatchEvent(new CustomEvent('lookupopen'));
    await flush();
    expect(searchObjects).toHaveBeenLastCalledWith({ term: '' });
    expect(lookup.candidateView.items.map((item) => item.value)).toEqual(['Account', 'ExplorerProbe__c']);
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    expect(
        [...element.shadowRoot.querySelectorAll('lightning-radio-group')].map((control) => control.label)
    ).not.toContain('種別');
    expect(
        [...element.shadowRoot.querySelectorAll('lightning-radio-group')].map((control) => control.label)
    ).not.toContain('参照元の種類');
    lookup.dispatchEvent(new CustomEvent('searchchange', { detail: { value: 'Probe' } }));
    await flush();
    expect(searchObjects).toHaveBeenLastCalledWith({ term: 'Probe' });
});

it('画面イベントのJS例外は標準エラーページへ伝播させず場所を表示する', async () => {
    const element = createComponent();
    await flush();
    const lookup = element.shadowRoot.querySelector('c-object-explorer-lookup');
    lookup.dispatchEvent(new CustomEvent('searchchange', { detail: null }));
    await flush();
    const alert = element.shadowRoot.querySelector('.c-client-error');
    expect(alert.textContent).toContain('objectExplorer.js / handleSearch / ui-event');
    expect(alert.textContent).toContain('TypeError');
    expect(element.shadowRoot.querySelector('h1').textContent).toBe('オブジェクトエクスプローラー');
    expect(searchObjects).not.toHaveBeenCalled();
});
it('オブジェクト構造で説明・ヘルプテキストを項目ごとに表示する', async () => {
    const audit = {
        createdDate: '2025-02-01T12:00:00Z',
        createdByName: '作成担当',
        createdById: '005000000000001',
        lastModifiedDate: '2025-08-01T00:00:00Z',
        lastModifiedByName: '更新担当'
    };
    getClassifyData.mockResolvedValueOnce({
        rows: {
            Flag__c: {
                complianceGroup: 'PII',
                securityClassification: 'Restricted',
                businessStatus: 'Active',
                ownerId: '005000000000001AAA'
            }
        }
    });
    getFieldAudit.mockResolvedValueOnce({ Flag__c: audit });
    const flag = {
        apiName: 'Flag__c',
        label: '独自項目',
        type: 'BOOLEAN',
        custom: true,
        historyTracked: true,
        description: '利用可否を示します。\n2行目\n3行目\n4行目',
        help: '利用する場合は\nチェックしてください。'
    };
    getObjectInfo.mockResolvedValue({ ...objectInfo, fields: [...objectInfo.fields, flag] });
    const element = createComponent();
    await flush();
    await pickAccount(element);
    const headers = [...element.shadowRoot.querySelectorAll('thead th')].map((cell) => cell.textContent);
    expect(headers.slice(3)).toEqual([
        'カスタム',
        '項目変更履歴',
        '説明',
        'ヘルプテキスト',
        'コンプライアンス分類',
        'データ機密度',
        '項目の利用状況',
        'データ所有者ID',
        '作成日',
        '作成者',
        '最終更新日',
        '最終更新者'
    ]);
    const rows = [...element.shadowRoot.querySelectorAll('tbody tr')];
    const texts = (apiName) =>
        [...rows.find((row) => row.cells[1].textContent === apiName).cells].slice(5, 7).map((cell) => cell.textContent);
    expect(texts('Name')).toEqual(['—', '—']);
    expect(texts('Flag__c')).toEqual([flag.description, flag.help]);
    const cells = rows.find((row) => row.cells[1].textContent === 'Flag__c').cells;
    expect([...cells].slice(7, 11).map((cell) => cell.textContent)).toEqual([
        'PII',
        'Restricted',
        'Active',
        '005000000000001AAA'
    ]);
    expect(cells[11].textContent).toMatch(/2025/);
    expect(cells[11].textContent).not.toContain(audit.createdByName);
    expect(cells[12].textContent).toBe(audit.createdByName);
    expect(cells[12].querySelector('a').getAttribute('href')).toBe('/lightning/r/User/005000000000001/view');
    expect(cells[13].textContent).toMatch(/2025/);
    expect(cells[14].textContent).toBe(audit.lastModifiedByName);
    expect(cells[14].querySelector('a')).toBeNull();
    expect(
        [...rows.find((row) => row.cells[1].textContent === 'Name').cells].slice(11).map((cell) => cell.textContent)
    ).toEqual(['—', '—', '—', '—']);
    const descriptionMenu = element.shadowRoot.querySelector('thead lightning-button-menu[data-key="description"]');
    expect(descriptionMenu.querySelector('lightning-menu-item').checked).toBe(true);
    expect(cells[5].querySelector('.c-field-text')).not.toBeNull();
    expect(cells[6].querySelector('.c-field-text')).not.toBeNull();
    expect(cells[5].dataset.wrap).toBe('true');
    expect(cells[5].classList.contains('slds-cell-wrap')).toBe(true);
    expect(cells[5].textContent.split('\n')).toHaveLength(4);
    expect(cells[6].dataset.wrap).toBe('true');
    descriptionMenu.dispatchEvent(new CustomEvent('select', { detail: { value: 'clip' } }));
    await flush();
    expect(cells[5].dataset.wrap).toBe('false');
    expect(cells[5].textContent).toBe(flag.description);
    expect(cells[6].dataset.wrap).toBe('true');
    descriptionMenu.dispatchEvent(new CustomEvent('select', { detail: { value: 'wrap' } }));
    await flush();
    expect(cells[5].dataset.wrap).toBe('true');
    expect(cells[4].querySelector('lightning-icon').alternativeText).toBe('項目変更履歴の対象');
    const filters = [...element.shadowRoot.querySelectorAll('.c-field-filter lightning-input')];
    expect(filters.map((input) => input.label)).toEqual(['標準', 'カスタム', '項目変更履歴']);
    expect(filters.every((input) => !input.checked)).toBe(true);
    const [standard, custom, filter] = filters;
    const toggle = async (input) => {
        input.checked = !input.checked;
        input.dispatchEvent(new CustomEvent('change'));
        await flush();
    };
    const names = () => [...element.shadowRoot.querySelectorAll('tbody tr')].map((row) => row.cells[1]?.textContent);
    await toggle(standard);
    expect(names()).toContain('Name');
    expect(names()).not.toContain('Flag__c');
    await toggle(custom);
    expect(names()).toHaveLength(rows.length);
    await toggle(standard);
    expect(names()).toEqual(['Flag__c']);
    await toggle(custom);
    expect(names()).toHaveLength(rows.length);
    await toggle(standard);
    await toggle(filter);
    expect(names()).not.toContain('Flag__c');
    await toggle(standard);
    expect(names()).toEqual(['Flag__c']);
    await toggle(filter);
    expect(filter.label).toBe('項目変更履歴');
    expect(filter.variant).toBe('label-hidden');
    expect(filter.closest('.slds-form-element').textContent.trim()).toBe('項目変更履歴');
    filter.checked = true;
    filter.dispatchEvent(new CustomEvent('change'));
    await flush();
    expect([...element.shadowRoot.querySelectorAll('tbody tr')].map((row) => row.cells[1].textContent)).toEqual([
        'Flag__c'
    ]);
    filter.checked = false;
    filter.dispatchEvent(new CustomEvent('change'));
    await flush();
    expect(element.shadowRoot.querySelectorAll('tbody tr')).toHaveLength(rows.length);
});

it.each(['reference', 'classify'])('カスタム列は枠なしのチェックを表示する（%s）', async (mode) => {
    getObjectInfo.mockResolvedValue({
        ...objectInfo,
        fields: [...objectInfo.fields, { apiName: 'Flag__c', label: '独自項目', type: 'BOOLEAN', custom: true }]
    });
    getClassifyData.mockResolvedValue({ ...classify, rows: { ...classify.rows, Flag__c: { ...classify.rows.Name } } });
    const element = createComponent();
    await flush();
    if (mode === 'classify') {
        await flush();
        element.shadowRoot
            .querySelector('.c-mode')
            .dispatchEvent(new CustomEvent('change', { detail: { value: mode } }));
        await flush();
    }
    await pickAccount(element);
    const icons = [...element.shadowRoot.querySelectorAll('tbody lightning-icon')].filter(
        (icon) => icon.iconName === 'utility:check'
    );
    expect(icons).toHaveLength(1);
    expect(icons[0].alternativeText).toBe('カスタム項目');
    expect(element.shadowRoot.querySelector('tbody lightning-input[type="checkbox"]')).toBeNull();
    expect(element.shadowRoot.querySelector('tbody').textContent).toContain('標準項目');
    await expect(element).toBeAccessible();
});

it('所有者の空欄クリック・空白入力では検索せず、文字入力後だけ検索する', async () => {
    searchClassifyOwners.mockResolvedValue([]);
    const element = createComponent();
    await flush();
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    await pickAccount(element);
    const input = element.shadowRoot.querySelector('input[data-field="Name"]');
    expect(input.placeholder).toBe('');
    expect(input.parentElement.querySelector('lightning-icon.c-search-icon').alternativeText).toBe('検索');
    input.click();
    input.value = ' 　';
    input.dispatchEvent(new CustomEvent('input'));
    await flush();
    expect(searchClassifyOwners).not.toHaveBeenCalled();
    input.value = '検索氏名';
    input.dispatchEvent(new CustomEvent('input'));
    await flush();
    expect(searchClassifyOwners).toHaveBeenCalledWith({ term: '検索氏名' });
    searchClassifyOwners.mockClear();
    const current = element.shadowRoot.querySelector('input[data-field="Name"]');
    current.value = '';
    current.dispatchEvent(new CustomEvent('input'));
    await flush();
    expect(searchClassifyOwners).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('.c-owner-options')).toBeNull();
});

it('分類は編集不可・未取得を一覧から除外し、件数を揃える', async () => {
    getObjectInfo.mockResolvedValue({
        ...objectInfo,
        fields: [
            ...objectInfo.fields,
            { apiName: 'ReadOnly__c', label: '編集不可', type: 'BOOLEAN' },
            { apiName: 'Unavailable__c', label: '未取得', type: 'BOOLEAN' }
        ]
    });
    getClassifyData.mockResolvedValue({ ...classify, rows: { ...classify.rows, ReadOnly__c: { editable: false } } });
    const element = createComponent();
    await flush();
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    await pickAccount(element);
    expect(element.shadowRoot.querySelector('tbody').textContent).toContain('Name');
    expect(element.shadowRoot.querySelector('tbody').textContent).not.toContain('ReadOnly__c');
    expect(element.shadowRoot.querySelector('tbody').textContent).not.toContain('Unavailable__c');
    expect(element.shadowRoot.textContent).toContain('1項目');
});

/**
 * エクスポートボタンを取得する
 */
function exportButton(element) {
    return [...element.shadowRoot.querySelectorAll('lightning-button')].find(
        (button) => button.label === 'CSVダウンロード'
    );
}

it('構造CSVの取得に失敗した場合は同じモーダルで再試行できる', async () => {
    const element = createComponent();
    await flush();
    await pickAccount(element);
    let finish;
    CsvExportModal.open.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finish = resolve;
            })
    );
    exportButton(element).click();
    const { buildFile, exportSubject } = CsvExportModal.open.mock.calls[0][0];
    expect(exportSubject).toContain('項目定義 全1件');
    getClassifyData.mockRejectedValueOnce(new Error('分類取得失敗'));
    await expect(buildFile(undefined, () => true, jest.fn())).rejects.toThrow('データ分類を取得できませんでした');
    await flush();
    expect(element.shadowRoot.querySelector('.c-client-error').textContent).toContain('handleExportCsv');
    const progress = jest.fn();
    await buildFile(undefined, () => true, progress);
    expect(progress.mock.calls).toEqual([[0], [1]]);
    finish(false);
    await flush();
    expect(element.shadowRoot.querySelector('.c-client-error')).toBeNull();
});

it.each(['reference', 'classify'])('確認・進捗とCSVの明細数が一致し、離脱時にURLを解放する（%s）', async (mode) => {
    const fields = [
        ...Array.from({ length: 53 }, (_, i) => ({ ...objectInfo.fields[0], apiName: 'Match' + i })),
        { ...objectInfo.fields[0], apiName: 'OtherName' },
        { ...objectInfo.fields[0], apiName: 'MatchOtherType', type: 'EMAIL', typeLabel: 'メール' }
    ];
    getObjectInfo.mockResolvedValue({ ...objectInfo, fields });
    getClassifyData.mockResolvedValue({
        ...classify,
        rows: Object.fromEntries(fields.map((field, i) => [field.apiName, { ...classify.rows.Name, editable: i >= 3 }]))
    });
    const createUrl = URL.createObjectURL;
    const revokeUrl = URL.revokeObjectURL;
    URL.createObjectURL = jest.fn(() => 'blob:test');
    URL.revokeObjectURL = jest.fn();
    const click = jest.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});
    try {
        const element = createComponent();
        await flush();
        if (mode === 'classify') {
            element.shadowRoot
                .querySelector('.c-mode')
                .dispatchEvent(new CustomEvent('change', { detail: { value: mode } }));
            await flush();
        }
        await pickAccount(element);
        const search = element.shadowRoot.querySelector('.c-field-search');
        search.value = 'match';
        search.dispatchEvent(new CustomEvent('change'));
        const type =
            element.shadowRoot.querySelector('lightning-combobox[name="type"]') ||
            [...element.shadowRoot.querySelectorAll('lightning-combobox')].find((input) => input.name === 'type');
        type.dispatchEvent(new CustomEvent('change', { detail: { value: 'テキスト' } }));
        await flush();
        const count = mode === 'reference' ? 53 : 50;
        CsvExportModal.open.mockResolvedValueOnce(false);
        exportButton(element).click();
        await flush();
        expect(URL.createObjectURL).not.toHaveBeenCalled();
        let finish;
        CsvExportModal.open.mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    finish = resolve;
                })
        );
        exportButton(element).click();
        exportButton(element).click();
        expect(CsvExportModal.open).toHaveBeenCalledTimes(2);
        const { buildFile, exportSubject } = CsvExportModal.open.mock.calls[1][0];
        expect(exportSubject).toContain('全' + count + '件');
        const progress = jest.fn();
        await buildFile(undefined, () => true, progress);
        expect(progress.mock.calls.flat()).toEqual(mode === 'reference' ? [0, 25, 50, 53] : [0, 25, 50]);
        finish(true);
        await flush();
        expect(click.mock.instances[0]).toBe(element.shadowRoot.querySelector('[data-download]'));
        expect(click.mock.instances[0].download).toMatch(
            new RegExp('^Account-' + (mode === 'reference' ? 'fields' : 'classify') + '_\\d{17}\\.csv$')
        );
        expect(URL.createObjectURL).toHaveBeenCalledTimes(1);
        const text = await new Promise((resolve) => {
            const reader = new FileReader();
            reader.onload = () => resolve(reader.result);
            reader.readAsText(URL.createObjectURL.mock.calls[0][0]);
        });
        expect(text.split('\r\n')).toHaveLength(count + 1);
        expect(text).not.toMatch(/OtherName|MatchOtherType/);
        element.remove();
        expect(URL.revokeObjectURL).toHaveBeenCalledWith('blob:test');
    } finally {
        URL.createObjectURL = createUrl;
        URL.revokeObjectURL = revokeUrl;
    }
});

it('途中キャンセルと再接続の後は、古いモーダルから出力しない', async () => {
    const fields = Array.from({ length: 51 }, (_, index) => ({ ...objectInfo.fields[0], apiName: 'F' + index }));
    getObjectInfo.mockResolvedValue({ ...objectInfo, fields });
    const element = createComponent();
    await flush();
    await pickAccount(element);
    let finish;
    CsvExportModal.open.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finish = resolve;
            })
    );
    exportButton(element).click();
    const { buildFile, ownerSignal } = CsvExportModal.open.mock.calls[0][0];
    let open = true;
    const progress = jest.fn((count) => {
        open = count < 25;
    });
    await buildFile(undefined, () => open, progress);
    expect(progress.mock.calls).toEqual([[0], [25]]);
    element.remove();
    document.body.appendChild(element);
    expect(ownerSignal.aborted).toBe(true);
    getClassifyData.mockClear();
    await buildFile(undefined, () => true, progress);
    expect(getClassifyData).not.toHaveBeenCalled();
    const download = jest.spyOn(HTMLAnchorElement.prototype, 'click');
    finish(true);
    await flush();
    expect(download).not.toHaveBeenCalled();
});

it.each(['reference', 'classify'])('0件時の案内は一覧の全列に広がる（%s）', async (mode) => {
    const element = createComponent();
    await flush();
    if (mode === 'classify') {
        await flush();
        element.shadowRoot
            .querySelector('.c-mode')
            .dispatchEvent(new CustomEvent('change', { detail: { value: mode } }));
        await flush();
    }
    await pickAccount(element);
    const search = element.shadowRoot.querySelector('.c-field-search');
    search.value = '一致しない項目';
    search.dispatchEvent(new CustomEvent('change'));
    await flush();
    const headers = element.shadowRoot.querySelectorAll('thead th');
    const empty = element.shadowRoot.querySelector('tbody td[colspan]');
    expect(headers).toHaveLength(mode === 'reference' ? 15 : 8);
    expect(empty.colSpan).toBe(headers.length);
    const handles = element.shadowRoot.querySelectorAll('thead [role="separator"]');
    expect(handles).toHaveLength(headers.length);
    const width = parseFloat(headers[0].style.width);
    const adjacent = headers[1].style.width;
    handles[0].dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowRight' }));
    await flush();
    expect(parseFloat(headers[0].style.width)).toBe(width + 16);
    expect(headers[1].style.width).toBe(adjacent);
    expect(handles[0].getAttribute('aria-valuenow')).toBe(String(width + 16));
    handles[0].dispatchEvent(new MouseEvent('pointerdown', { button: 0, clientX: 100 }));
    window.dispatchEvent(new MouseEvent('pointermove', { clientX: 124 }));
    expect(parseFloat(headers[0].style.width)).toBe(width + 40);
    window.dispatchEvent(new MouseEvent('pointerup', { clientX: 140 }));
    await flush();
    expect(parseFloat(headers[0].style.width)).toBe(width + 56);
    expect(headers[1].style.width).toBe(adjacent);
    expect(empty.textContent).toContain('条件に一致する項目がありません');
    await expect(element).toBeAccessible();
});

it.each(['監査', '分類'])('%sの取得失敗後に同じカードの再取得が成功したら診断を消す', async (kind) => {
    getObjectInfo.mockResolvedValue({ ...objectInfo, fields: [{ ...objectInfo.fields[0], custom: true }] });
    const request = kind === '監査' ? getFieldAudit : getClassifyData;
    request.mockRejectedValueOnce(new Error('取得失敗'));
    getFieldAudit.mockResolvedValueOnce({});
    if (kind === '分類') getFieldAudit.mockResolvedValueOnce({});
    const element = createComponent();
    await flush();
    await pickAccount(element);
    const dom = element.shadowRoot;
    expect(dom.querySelector('.c-client-error').textContent).toContain(
        kind === '監査' ? 'field-audit' : 'readStructureClassification'
    );
    dom.querySelector('.c-detail-title').scrollIntoView = jest.fn();
    dom.querySelector('.c-origin-column button').click();
    await flush();
    expect(request).toHaveBeenCalledTimes(2);
    expect(dom.querySelector('.c-client-error')).toBeNull();
});

it('データ分類設定で取得失敗後に対象を解除したら診断を消す', async () => {
    const element = createComponent();
    await flush();
    const dom = element.shadowRoot;
    dom.querySelector('.c-mode').dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    getClassifyData.mockRejectedValueOnce(new Error('取得失敗'));
    await pickAccount(element);
    expect(dom.querySelector('.c-client-error').textContent).toContain('loadClassifyData');
    dom.querySelector('c-object-explorer-lookup').dispatchEvent(new CustomEvent('clear'));
    await flush();
    expect(dom.querySelector('.c-client-error')).toBeNull();
});

it('関連カードの取得失敗後に参照元の種類を変更したら起点に戻して診断を消す', async () => {
    getObjectInfo.mockResolvedValueOnce({
        ...objectInfo,
        relations: [
            {
                apiName: 'Contact',
                label: '取引先責任者',
                direction: 'IN',
                key: 'IN:Contact',
                links: [{ field: 'AccountId', label: '取引先', polymorphic: false }]
            }
        ]
    });
    const element = createComponent();
    await flush();
    await pickAccount(element);
    const dom = element.shadowRoot;
    getObjectInfo.mockRejectedValueOnce(new Error('取得失敗'));
    dom.querySelector('[data-name="Contact"]').click();
    await flush();
    expect(dom.querySelector('.c-client-error').textContent).toContain('handleCard');
    dom.querySelector('lightning-radio-group:not(.c-mode)').dispatchEvent(
        new CustomEvent('change', { detail: { value: 'polymorphic' } })
    );
    await flush();
    expect(dom.querySelector('[data-name="Contact"]')).toBeNull();
    expect(dom.querySelector('.c-client-error')).toBeNull();
    expect(dom.textContent).not.toContain('詳細を取得できませんでした');
});

it('分類の取得失敗後に対象を解除したら診断を消す', async () => {
    getClassifyData.mockRejectedValueOnce(new Error('取得失敗'));
    const element = createComponent();
    await flush();
    await pickAccount(element);
    const dom = element.shadowRoot;
    expect(dom.querySelector('.c-client-error').textContent).toContain('readStructureClassification');
    dom.querySelector('c-object-explorer-lookup').dispatchEvent(new CustomEvent('clear'));
    await flush();
    expect(dom.querySelector('.c-origin-column button')).toBeNull();
    expect(dom.querySelector('.c-client-error')).toBeNull();
});

it('監査情報の取得失敗は項目一覧を開く前から理由を表示して構造の閲覧を継続する', async () => {
    getObjectInfo.mockResolvedValueOnce({ ...objectInfo, fields: [{ ...objectInfo.fields[0], custom: true }] });
    getFieldAudit.mockRejectedValueOnce({ body: { message: 'API接続・接続先組織の確認：HTTP 401' } });
    const element = createComponent();
    await flush();
    await pickAccount(element);
    const alert = element.shadowRoot.querySelector('.c-client-error');
    expect(alert.textContent).toContain('readObjectInfo / field-audit');
    expect(alert.textContent).toContain('理由：API接続・接続先組織の確認：HTTP 401');
    expect(element.shadowRoot.querySelector('.c-detail-title')).not.toBeNull();
    await expect(element).toBeAccessible();
});

it('保存失敗の詳細は項目一覧の検索で行が非表示になっても残す', async () => {
    const element = createComponent();
    await flush();
    await editClassify(element);
    saveClassifyData.mockResolvedValueOnce([
        { apiName: 'Name', success: false, message: 'API接続・接続先組織の確認：HTTP 403' }
    ]);
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    const search = element.shadowRoot.querySelector('.c-field-search');
    search.value = '存在しない項目';
    search.dispatchEvent(new CustomEvent('change'));
    await flush();
    expect(element.shadowRoot.querySelectorAll('tbody [data-property="businessStatus"]')).toHaveLength(0);
    const detail = element.shadowRoot.querySelector('[aria-label="保存失敗の詳細"]');
    expect(detail.textContent).toContain('名前（Name）：API接続・接続先組織の確認：HTTP 403');
    await expect(element).toBeAccessible();
});

it('監査APIの成功後に表示データの加工が失敗した場合は認証失敗と区別する', async () => {
    getObjectInfo.mockResolvedValueOnce({ ...objectInfo, fields: [{ ...objectInfo.fields[0], custom: true }] });
    getFieldAudit.mockResolvedValueOnce(null);
    const element = createComponent();
    await flush();
    await pickAccount(element);
    const alert = element.shadowRoot.querySelector('.c-client-error');
    expect(alert.textContent).toContain('readObjectInfo / field-audit-view');
    expect(alert.textContent).toContain('TypeError');
    expect(alert.textContent).toContain('API応答の項目監査情報がオブジェクト形式ではありません');
    expect(alert.textContent).toContain('OE-JS-AUDIT-DATA');
    expect(alert.textContent).not.toContain('API連携設定と権限を確認');
});

it.each(['OE-AUTH-401', 'OE-IDENTITY-MISMATCH'])(
    'APIの固定コード %s は画面に表示し、公開メッセージ本文はログに含めない',
    async (code) => {
        const message = `API接続：[${code}] API接続を確認できませんでした。`;
        getObjectInfo.mockResolvedValueOnce({ ...objectInfo, fields: [{ ...objectInfo.fields[0], custom: true }] });
        getFieldAudit.mockRejectedValueOnce({ body: { message } });
        const element = createComponent();
        await flush();
        await pickAccount(element);
        expect(element.shadowRoot.querySelector('.c-client-error').textContent).toContain('エラーコード：' + code);
        expect(console.error).not.toHaveBeenCalled();
    }
);

/** 表示モードを切り替える */
async function switchMode(element, value = 'classify') {
    element.shadowRoot.querySelector('.c-mode').dispatchEvent(new CustomEvent('change', { detail: { value } }));
    await flush();
}
it('未認証でも構造を表示し、データ分類だけに認証案内を表示する', async () => {
    getApiAuthentication.mockResolvedValueOnce({ status: 'REQUIRED', message: 'API認証してください。' });
    const element = createComponent();
    await flush();
    expect(element.shadowRoot.querySelector('.c-authentication')).toBeNull();
    getObjectInfo.mockResolvedValueOnce({
        ...objectInfo,
        fields: objectInfo.fields.map((field) => ({ ...field, custom: true }))
    });
    await pickAccount(element);
    expect(element.shadowRoot.querySelector('.c-detail-title').textContent).toContain('取引先');
    expect(getFieldAudit).not.toHaveBeenCalled();
    await switchMode(element);
    expect(element.shadowRoot.querySelector('c-object-explorer-lookup')).toBeNull();
    expect(element.shadowRoot.textContent).toContain('API認証してください。');
    const link = element.shadowRoot.querySelector('.c-authentication a');
    expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
    expect(link.textContent).toBe('認証');
    expect(element.shadowRoot.querySelector('.c-authentication lightning-button')).toBeNull();
    expect(link.target).toBe('_self');
    expect(getApiAuthenticationUrl).toHaveBeenCalledTimes(1);
    await switchMode(element, 'reference');
    expect(element.shadowRoot.querySelector('.c-authentication')).toBeNull();
    expect(element.shadowRoot.querySelector('.c-mode').disabled).toBe(false);
    expect(
        element.shadowRoot.querySelector('c-object-explorer-lookup').shadowRoot.querySelector('input').disabled
    ).toBe(false);
    expect(element.shadowRoot.querySelector('.c-viewport')).not.toBeNull();
    expect(element.shadowRoot.querySelector('lightning-spinner')).toBeNull();
    expect(element.shadowRoot.querySelector('[data-authentication-revoke]')).toBeNull();
});
it('権限不足の案内を維持して認証をやり直す導線を表示する', async () => {
    getApiAuthentication.mockResolvedValueOnce({
        status: 'NO_ACCESS',
        message: 'システム管理者にお問い合わせください。'
    });
    const element = createComponent();
    await flush();
    await switchMode(element);
    expect(element.shadowRoot.querySelector('.c-authentication a')).not.toBeNull();
    expect(getApiAuthenticationUrl).toHaveBeenCalledTimes(1);
    expect(element.shadowRoot.querySelector('[role="alert"].slds-theme_error').textContent).toContain('管理者');
});
it('認証状態の確認失敗では例外本文を表示しない', async () => {
    getApiAuthentication.mockRejectedValueOnce(new Error('PRIVATE_VALUE'));
    const element = createComponent();
    await flush();
    await switchMode(element);
    expect(element.shadowRoot.textContent).not.toContain('PRIVATE_VALUE');
    expect(element.shadowRoot.querySelector('.c-authentication a')).not.toBeNull();
    expect(element.shadowRoot.querySelector('[role="alert"].slds-theme_error').textContent).toContain('認証をやり直す');
});
it('同じタブの認証から戻って画面が再生成されたら認証状態を確認する', async () => {
    getApiAuthentication.mockResolvedValueOnce({ status: 'REQUIRED', message: '認証してください。' });
    const before = createComponent();
    await flush();
    await switchMode(before);
    expect(before.shadowRoot.querySelector('.c-authentication a').target).toBe('_self');
    before.remove();
    getApiAuthentication.mockResolvedValueOnce({ status: 'AUTHENTICATED', message: '' });
    const after = createComponent();
    await flush();
    expect(getApiAuthentication).toHaveBeenCalledTimes(2);
    expect(after.shadowRoot.querySelector('.c-authentication')).toBeNull();
    expect(after.shadowRoot.querySelector('.c-mode')).not.toBeNull();
    expect(after.shadowRoot.querySelector('c-object-explorer-lookup')).not.toBeNull();
});
it('認証確認中も構造を操作でき、分類では確認完了を待つ', async () => {
    let finish;
    getApiAuthentication.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finish = resolve;
            })
    );
    const element = createComponent();
    await flush();
    const screen = element.shadowRoot;
    const controls = () =>
        Array.from(screen.querySelectorAll('lightning-radio-group, c-object-explorer-lookup')).map(
            (control) => control.disabled
        );
    expect(controls()).toEqual([false, false, false]);
    expect(screen.querySelector('c-object-explorer-lookup').shadowRoot.querySelector('input').disabled).toBe(false);
    expect(screen.querySelector('.c-viewport')).not.toBeNull();
    expect(screen.textContent).toContain('対象オブジェクトを選択してください');
    await switchMode(element);
    expect(screen.querySelector('c-object-explorer-lookup')).toBeNull();
    expect(screen.textContent).toContain('認証状態を確認しています');
    expect(screen.querySelector('.slds-assistive-text[role="status"]').textContent).toContain(
        '認証状態を確認しています'
    );
    finish({ status: 'AUTHENTICATED' });
    await flush();
    await switchMode(element, 'reference');
    expect(controls()).toEqual([false, false, false]);
    expect(screen.textContent).toContain('対象オブジェクトを選択してください');
});

it.each(['status', 'url', 'unavailable'])(
    '認証の %s が応答しない場合は再読み込みを案内し、遅延した応答を採用しない',
    async (step) => {
        const clock = new AbortController();
        const original = Object.getOwnPropertyDescriptor(AbortSignal, 'timeout');
        Object.defineProperty(AbortSignal, 'timeout', { configurable: true, value: () => clock.signal });
        let finish;
        const pending = new Promise((resolve) => {
            finish = resolve;
        });
        if (step === 'status') getApiAuthentication.mockReturnValueOnce(pending);
        else {
            getApiAuthentication.mockResolvedValueOnce(
                step === 'unavailable' ? { status: 'UNAVAILABLE', message: 'HTTP 403' } : { status: 'REQUIRED' }
            );
            getApiAuthenticationUrl.mockReturnValueOnce(pending);
        }
        try {
            const element = createComponent();
            await flush();
            await switchMode(element);
            expect(element.shadowRoot.querySelector('.c-authentication a')).toBeNull();
            clock.abort();
            await flush();
            expect(element.shadowRoot.textContent).toContain('ページを再読み込み');
            expect(element.shadowRoot.textContent.includes('HTTP 403')).toBe(step === 'unavailable');
            finish(step === 'status' ? { status: 'AUTHENTICATED' } : '/expired');
            await flush();
            expect(element.shadowRoot.querySelector('.c-mode')).not.toBeNull();
            expect(element.shadowRoot.querySelector('.c-authentication a')).toBeNull();
        } finally {
            if (original) Object.defineProperty(AbortSignal, 'timeout', original);
            else delete AbortSignal.timeout;
        }
    }
);

it('再接続前の解除確認は送信せず、新しい解除確認のロックを維持する', async () => {
    const element = createComponent();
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
    /**
     * 認証解除の操作要素を取得する
     */
    const revoke = () => element.shadowRoot.querySelector('[data-authentication-revoke]');
    revoke().click();
    await flush();
    element.remove();
    document.body.appendChild(element);
    await flush();
    revoke().click();
    oldConfirm(true);
    await flush();
    expect(revokeApiAuthentication).not.toHaveBeenCalled();
    expect(revoke().disabled).toBe(true);
    newConfirm(false);
    await flush();
    expect(revoke().disabled).toBe(false);
});

it('送信済みの認証解除は再接続後も完了を待ってから状態を照会する', async () => {
    const element = createComponent();
    await flush();
    let finish;
    revokeApiAuthentication.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finish = resolve;
            })
    );
    element.shadowRoot.querySelector('[data-authentication-revoke]').click();
    await flush();
    element.remove();
    document.body.appendChild(element);
    await flush();
    expect(getApiAuthentication).toHaveBeenCalledTimes(1);
    expect(element.shadowRoot.querySelector('.c-mode').disabled).toBe(true);
    getApiAuthentication.mockResolvedValueOnce({ status: 'REQUIRED', message: '認証してください。' });
    finish();
    await flush();
    expect(getApiAuthentication).toHaveBeenCalledTimes(2);
    expect(revokeApiAuthentication).toHaveBeenCalledTimes(1);
    expect(element.shadowRoot.querySelector('.c-authentication')).toBeNull();
    await switchMode(element);
    expect(element.shadowRoot.querySelector('.c-authentication a')).not.toBeNull();
});

it('編集破棄の確認失敗後に再度確認して取り消すと、入力を維持して診断を消す', async () => {
    const element = createComponent();
    await editClassify(element);
    const mode = element.shadowRoot.querySelector('.c-mode');
    LightningConfirm.open.mockRejectedValueOnce(new Error('確認失敗')).mockResolvedValueOnce(false);
    mode.dispatchEvent(new CustomEvent('change', { detail: { value: 'reference' } }));
    await flush();
    expect(element.shadowRoot.querySelector('.c-client-error').textContent).toContain('confirmDiscard');
    mode.dispatchEvent(new CustomEvent('change', { detail: { value: 'reference' } }));
    await flush();
    expect(element.shadowRoot.querySelector('[data-property="businessStatus"]').value).toBe('Active');
    expect(element.shadowRoot.querySelector('.c-client-error')).toBeNull();
});

it('再接続前の破棄確認で分類入力やモードを変更しない', async () => {
    const element = createComponent();
    await editClassify(element);
    let confirm;
    LightningConfirm.open.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                confirm = resolve;
            })
    );
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'reference' } }));
    await flush();
    element.remove();
    document.body.appendChild(element);
    await flush();
    confirm(true);
    await flush();
    expect(element.shadowRoot.querySelector('.c-mode').value).toBe('classify');
    expect(element.shadowRoot.querySelector('[data-property="businessStatus"]').value).toBe('Active');
});

it.each([
    ['classify.csv', 'Account,Name,,,,\n"未閉鎖', '3行目：閉じていない引用符があります。'],
    ['classify.csv', 'Account,Na"me,,,,', '2行目：引用符の位置が不正です。'],
    ['classify.csv', '"Account"x,Name,,,,', '2行目：引用符の後に区切り以外の文字があります。'],
    ['classify.txt', '', '5MiB以下のUTF-8 CSVファイルを選択してください。']
])('分類CSVの形式エラーで入力を保持し、該当する行と理由を表示する（%s %s）', async (name, rows, reason) => {
    const element = createComponent();
    await editClassify(element);
    const input = element.shadowRoot.querySelector('.c-csv-import lightning-input');
    const csv =
        'ObjectApiName,FieldApiName,ComplianceGroup,SecurityClassification,BusinessStatus,BusinessOwnerId\n' + rows;
    Object.defineProperty(input, 'files', { value: [new File([csv], name)] });
    input.dispatchEvent(new CustomEvent('change'));
    await new Promise((resolve) => {
        const observer = new MutationObserver(() => {
            if (element.shadowRoot.querySelector('[aria-label="CSVの検証エラー"]')) {
                observer.disconnect();
                resolve();
            }
        });
        observer.observe(element.shadowRoot, { childList: true, subtree: true });
    });
    expect(element.shadowRoot.querySelector('[aria-label="CSVの検証エラー"] li').textContent).toBe(reason);
    expect(element.shadowRoot.querySelector('[data-property="businessStatus"]').value).toBe('Active');
    expect(saveClassifyData).not.toHaveBeenCalled();
});

it.each([5, 6])('分類CSVのエラー%d件でもヘッダー直下の通知は先頭5件まで表示する', async (count) => {
    const element = createComponent();
    await flush();
    await editClassify(element);
    const input = element.shadowRoot.querySelector('.c-csv-import lightning-input');
    const header = 'ObjectApiName,FieldApiName,ComplianceGroup,SecurityClassification,BusinessStatus,BusinessOwnerId';
    const csv = [header, ...Array(count).fill('Contact,Name,,,,')].join('\n');
    Object.defineProperty(input, 'files', { value: [new File([csv], 'classify.csv')] });
    input.dispatchEvent(new CustomEvent('change'));
    await new Promise((resolve) => {
        const observer = new MutationObserver(() => {
            if (element.shadowRoot.querySelector('[aria-label="CSVの検証エラー"]')) {
                observer.disconnect();
                resolve();
            }
        });
        observer.observe(element.shadowRoot, { childList: true, subtree: true });
    });
    const alerts = element.shadowRoot.querySelectorAll('[role="alert"]');
    expect(alerts).toHaveLength(1);
    expect(alerts[0].previousElementSibling.tagName).toBe('HEADER');
    expect(alerts[0].textContent).toContain('CSVにエラーがあります。');
    expect([...alerts[0].querySelectorAll('li')].map((row) => row.textContent)).toEqual(
        [2, 3, 4, 5, 6].map((line) => `${line}行目：選択中のオブジェクトとObjectApiNameが一致しません。`)
    );
    expect(alerts[0].textContent.includes('全6件のうち先頭5件を表示しています。')).toBe(count === 6);
    await expect(element).toBeAccessible();
});

it('CSV再取込では前回の読取例外を解除し、今回の形式エラーだけを残す', async () => {
    const element = createComponent();
    await editClassify(element);
    const input = element.shadowRoot.querySelector('.c-csv-import lightning-input');
    jest.spyOn(FileReader.prototype, 'readAsText').mockImplementationOnce(() => {
        throw new Error('読取失敗');
    });
    Object.defineProperty(input, 'files', { configurable: true, value: [new File([], 'classify.csv')] });
    input.dispatchEvent(new CustomEvent('change'));
    await flush();
    expect(element.shadowRoot.querySelector('.c-client-error').textContent).toContain('handleImportCsv');
    Object.defineProperty(input, 'files', { value: [new File([], 'classify.txt')] });
    input.dispatchEvent(new CustomEvent('change'));
    await flush();
    expect(element.shadowRoot.textContent).toContain('5MiB以下のUTF-8 CSVファイルを選択してください。');
    expect(element.shadowRoot.querySelector('.c-client-error')).toBeNull();
});

it('画面離脱でCSVの取込確認を中断して未保存入力を維持する', async () => {
    const element = createComponent();
    await editClassify(element);
    let confirm;
    const confirming = new Promise((resolve) => {
        LightningConfirm.open.mockImplementationOnce(() => {
            resolve();
            return new Promise((finish) => {
                confirm = finish;
            });
        });
    });
    const csv =
        'ObjectApiName,FieldApiName,ComplianceGroup,SecurityClassification,BusinessStatus,BusinessOwnerId\nAccount,Name,,,,';
    const input = element.shadowRoot.querySelector('.c-csv-import lightning-input');
    Object.defineProperty(input, 'files', { value: [new File([csv], 'classify.csv')] });
    input.dispatchEvent(new CustomEvent('change'));
    await confirming;
    element.remove();
    document.body.appendChild(element);
    await flush();
    confirm(true);
    await flush();
    expect(element.shadowRoot.querySelector('[data-property="businessStatus"]').value).toBe('Active');
    expect(element.shadowRoot.querySelector('.c-csv-import lightning-input').disabled).toBe(false);
    expect(element.shadowRoot.textContent).not.toContain('CSVから1項目');
    expect(saveClassifyData).not.toHaveBeenCalled();
});

it('認証解除をキャンセルした場合は認証情報と未保存入力を保持する', async () => {
    const element = createComponent();
    await editClassify(element);
    const page = element.shadowRoot.querySelector('main');
    page.scrollIntoView = jest.fn();
    LightningConfirm.open.mockResolvedValueOnce(false);
    element.shadowRoot.querySelector('[data-authentication-revoke]').click();
    await flush();
    expect(LightningConfirm.open).toHaveBeenCalledWith(
        expect.objectContaining({ message: expect.stringContaining('未保存') })
    );
    expect(page.scrollIntoView).not.toHaveBeenCalled();
    expect(revokeApiAuthentication).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('[data-property="businessStatus"]').value).toBe('Active');
    expect(element.shadowRoot.querySelector('[data-authentication-revoke]').disabled).toBe(false);
});
it('認証解除を確認した場合だけ解除して構造に戻る', async () => {
    const element = createComponent();
    await editClassify(element);
    const page = element.shadowRoot.querySelector('main');
    page.scrollIntoView = jest.fn();
    let confirm;
    LightningConfirm.open.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                confirm = resolve;
            })
    );
    element.shadowRoot.querySelector('[data-authentication-revoke]').click();
    await flush();
    expect(element.shadowRoot.querySelector('[data-authentication-revoke]').disabled).toBe(true);
    expect(revokeApiAuthentication).not.toHaveBeenCalled();
    getApiAuthentication.mockResolvedValueOnce({
        status: 'REQUIRED',
        message: 'Salesforce APIを使用します。認証ボタンをクリックしてください。'
    });
    confirm(true);
    await flush();
    expect(page.scrollIntoView).toHaveBeenCalledTimes(1);
    expect(revokeApiAuthentication).toHaveBeenCalledTimes(1);
    expect(element.shadowRoot.querySelector('[data-authentication-revoke]')).toBeNull();
    expect(element.shadowRoot.querySelector('.c-mode').disabled).toBe(false);
    expect(element.shadowRoot.querySelector('.c-mode').value).toBe('reference');
    expect(element.shadowRoot.querySelector('c-object-explorer-lookup').selected).toBeFalsy();
    expect(element.shadowRoot.querySelector('[data-property="businessStatus"]')).toBeNull();
    expect(element.shadowRoot.querySelector('.c-viewport')).not.toBeNull();
    expect(element.shadowRoot.querySelector('.c-authentication')).toBeNull();
    await switchMode(element);
    expect(element.shadowRoot.querySelector('.c-authentication a').textContent).toBe('認証');
});
it('認証解除の結果が不明なら内部例外を出さず操作を止める', async () => {
    const element = createComponent();
    await flush();
    revokeApiAuthentication.mockRejectedValueOnce(new Error('PRIVATE_VALUE'));
    element.shadowRoot.querySelector('[data-authentication-revoke]').click();
    await flush();
    expect(element.shadowRoot.textContent).not.toContain('PRIVATE_VALUE');
    await switchMode(element);
    expect(element.shadowRoot.textContent).toContain('解除結果を確認できません');
    expect(element.shadowRoot.querySelector('section.slds-box')).toBeNull();
    expect(element.shadowRoot.querySelector('.c-authentication a')).toBeNull();
});
it('解除確認の表示に失敗した場合は認証と入力を維持する', async () => {
    const element = createComponent();
    await editClassify(element);
    LightningConfirm.open.mockRejectedValueOnce(new Error('PRIVATE_VALUE'));
    element.shadowRoot.querySelector('[data-authentication-revoke]').click();
    await flush();
    expect(revokeApiAuthentication).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('[data-property="businessStatus"]').value).toBe('Active');
    expect(element.shadowRoot.querySelector('[data-authentication-revoke]').disabled).toBe(false);
    expect(element.shadowRoot.textContent).not.toContain('解除結果を確認できません');
    expect(element.shadowRoot.textContent).not.toContain('PRIVATE_VALUE');
    expect(element.shadowRoot.querySelector('.c-client-error').textContent).toContain('handleApiAuthenticationRevoke');
    LightningConfirm.open.mockResolvedValueOnce(false);
    element.shadowRoot.querySelector('[data-authentication-revoke]').click();
    await flush();
    expect(revokeApiAuthentication).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('.c-client-error')).toBeNull();
});

it('確認後の保存中だけヘッダー直下の進捗通知を表示し、拒否後は解除して入力を保持する', async () => {
    const element = createComponent();
    await flush();
    await editClassify(element);
    const start = element.shadowRoot.querySelector('main');
    start.scrollIntoView = jest.fn();
    let confirm;
    let complete;
    LightningConfirm.open.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                confirm = resolve;
            })
    );
    saveClassifyData.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                complete = resolve;
            })
    );
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    expect(element.shadowRoot.querySelector('[data-save-progress]')).toBeNull();
    expect(saveClassifyData).not.toHaveBeenCalled();
    expect(start.scrollIntoView).not.toHaveBeenCalled();
    confirm(true);
    await flush();
    const progress = element.shadowRoot.querySelector('[data-save-progress]');
    expect(start.scrollIntoView).toHaveBeenCalledTimes(1);
    expect(progress.textContent).toContain('保存しています…');
    expect(progress.previousElementSibling.querySelector('lightning-spinner')).not.toBeNull();
    expect(progress.textContent).toContain('0 / 1項目');
    expect(element.shadowRoot.textContent).not.toContain('分類を変更すると行がハイライト');
    await expect(element).toBeAccessible();
    expect(saveClassifyData).toHaveBeenCalledTimes(1);
    complete([{ apiName: 'Name', success: false, message: '更新拒否' }]);
    await flush();
    expect(element.shadowRoot.querySelector('[data-save-progress]')).toBeNull();
    expect(element.shadowRoot.querySelector('[data-property="businessStatus"]').value).toBe('Active');
    expect(element.shadowRoot.querySelector('.c-save-bar lightning-button').disabled).toBe(false);
});

it('保存をキャンセルした場合はAPIを呼ばず、診断も進捗も表示しない', async () => {
    const element = createComponent();
    await flush();
    await editClassify(element);
    LightningConfirm.open.mockResolvedValueOnce(false);
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    expect(saveClassifyData).not.toHaveBeenCalled();
    expect(console.error).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('.c-client-error')).toBeNull();
    expect(element.shadowRoot.querySelector('[data-save-progress]')).toBeNull();
    expect(element.shadowRoot.textContent).not.toContain('保存の確認画面を開いています');
    expect(element.shadowRoot.textContent).toContain('保存をキャンセルしました');
    expect(element.shadowRoot.querySelector('.c-save-bar lightning-button').disabled).toBe(false);
});

it('保存要求が例外で失敗してもヘッダー直下の進捗通知と操作ロックを解除する', async () => {
    const element = createComponent();
    await flush();
    await editClassify(element);
    let fail;
    jest.spyOn(console, 'error').mockImplementation(() => {});
    saveClassifyData.mockImplementationOnce(
        () =>
            new Promise((resolve, reject) => {
                fail = reject;
            })
    );
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    expect(element.shadowRoot.querySelector('[data-save-progress]')).not.toBeNull();
    fail({ body: { message: 'API応答を確認できませんでした' } });
    await flush();
    expect(element.shadowRoot.querySelector('[data-save-progress]')).toBeNull();
    expect(element.shadowRoot.querySelector('.c-save-bar lightning-button').disabled).toBe(false);
    expect(element.shadowRoot.querySelector('[data-property="businessStatus"]').value).toBe('Active');
    expect(element.shadowRoot.textContent).toContain('処理を中断しました');
});

it('1001行のCSVを10項目ずつ順に保存し、部分失敗だけを再保存対象に残す', async () => {
    const fields = Array.from({ length: 1001 }, (_, index) => ({
        apiName: `Field${index}__c`,
        label: `項目${index}`,
        type: 'STRING',
        custom: true
    }));
    const rows = Object.fromEntries(fields.map((field) => [field.apiName, { ...classify.rows.Name }]));
    getObjectInfo.mockResolvedValue({ ...objectInfo, fields });
    getClassifyData.mockResolvedValue({ ...classify, rows });
    let finishRead;
    const originalReader = global.FileReader;
    global.FileReader = class {
        /**
         * テキストファイルの読み込みを再現する
         */
        readAsText() {
            this.result =
                'ObjectApiName,FieldApiName,ComplianceGroup,SecurityClassification,BusinessStatus,BusinessOwnerId\n' +
                fields.map((field) => `Account,${field.apiName},,,Active,`).join('\n');
            finishRead = () => this.onload();
        }
    };
    try {
        const element = createComponent();
        await flush();
        element.shadowRoot
            .querySelector('.c-mode')
            .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
        await flush();
        await pickAccount(element);
        const input = element.shadowRoot.querySelector('.c-csv-import lightning-input');
        Object.defineProperty(input, 'files', { value: [{ name: 'classify.csv', size: 100000 }], configurable: true });
        input.dispatchEvent(new CustomEvent('change'));
        await flush();
        const csvNotice = element.shadowRoot.querySelector('p[role="status"]');
        expect(csvNotice.textContent).toContain('CSVを確認しています');
        expect(csvNotice.classList.contains('slds-theme_info')).toBe(false);
        finishRead();
        await flush();
        expect(element.shadowRoot.querySelector('.slds-theme_info[role="status"]')).not.toBeNull();
        let finishFirst;
        /**
         * 変更要求に対応するテスト結果を組み立てる
         */
        const resultsFor = (request) =>
            JSON.parse(request.changesJson).map((change) => {
                return change.apiName === 'Field1000__c'
                    ? { apiName: change.apiName, success: false, message: '更新拒否' }
                    : {
                          apiName: change.apiName,
                          success: true,
                          latest: change.draft,
                          owner: { value: '', label: '未設定' }
                      };
            });
        saveClassifyData.mockImplementation((request) => Promise.resolve(resultsFor(request)));
        saveClassifyData.mockImplementationOnce(
            (request) =>
                new Promise((resolve) => {
                    finishFirst = () => resolve(resultsFor(request));
                })
        );
        const initialChecks = getApiAuthentication.mock.calls.length;
        element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
        await flush();
        expect(getApiAuthentication).toHaveBeenCalledTimes(initialChecks);
        expect(saveClassifyData).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelector('[data-save-progress]')).not.toBeNull();
        finishFirst();
        // 保存後の Promise と再描画の完了を待つ
        await new Promise(setImmediate);
        expect(saveClassifyData).toHaveBeenCalledTimes(101);
        expect(getApiAuthentication).toHaveBeenCalledTimes(initialChecks);
        const sent = saveClassifyData.mock.calls.flatMap(([request]) => JSON.parse(request.changesJson));
        expect(sent.map((change) => change.apiName)).toEqual(fields.map((field) => field.apiName));
        expect(saveClassifyData.mock.calls.every(([request]) => JSON.parse(request.changesJson).length <= 10)).toBe(
            true
        );
        expect(element.shadowRoot.textContent).toContain('保存結果：成功1000件・失敗1件');
        expect(element.shadowRoot.querySelector('[data-save-progress]')).toBeNull();
        saveClassifyData.mockClear();
        element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
        await flush();
        expect(getApiAuthentication).toHaveBeenCalledTimes(initialChecks);
        expect(JSON.parse(saveClassifyData.mock.calls[0][0].changesJson).map((change) => change.apiName)).toEqual([
            'Field1000__c'
        ]);
    } finally {
        global.FileReader = originalReader;
    }
});

it('保存要求で本人確認が拒否されたら再送しない', async () => {
    const element = createComponent();
    await editClassify(element);
    saveClassifyData.mockRejectedValueOnce({
        body: { message: '保存要求の検証：[OE-IDENTITY-MISMATCH] API認証の組織またはユーザーが一致しません。' }
    });
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    expect(saveClassifyData).toHaveBeenCalledTimes(1);
    expect(element.shadowRoot.textContent).toContain('処理を中断しました');
    expect(element.shadowRoot.querySelector('.c-client-error').textContent).toContain(
        'エラーコード：OE-IDENTITY-MISMATCH'
    );
    expect(element.shadowRoot.querySelector('[data-save-progress]')).toBeNull();
});

it('確認不能でも構造を利用でき、分類では認証リンクを表示する', async () => {
    getApiAuthentication.mockResolvedValueOnce({ status: 'UNAVAILABLE', message: '接続を確認できません。' });
    const element = createComponent();
    expect(element.shadowRoot.querySelector('.c-authentication')).toBeNull();
    await pickAccount(element);
    expect(element.shadowRoot.querySelector('.c-detail-title').textContent).toContain('取引先');
    expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
    expect(element.shadowRoot.textContent).not.toContain('接続を確認できません。');
    await switchMode(element);
    expect(element.shadowRoot.textContent).toContain('接続を確認できません。');
    expect(element.shadowRoot.querySelector('.c-authentication a')).not.toBeNull();
    expect(element.shadowRoot.querySelector('.c-mode')).not.toBeNull();
    expect(element.shadowRoot.querySelector('[data-authentication-revoke]')).toBeNull();
    expect(element.shadowRoot.querySelector('c-object-explorer-lookup')).toBeNull();
});
it('組織URLの検証に失敗した場合は接続先を案内しリンクを表示しない', async () => {
    getApiAuthentication.mockResolvedValueOnce({ status: 'REQUIRED' });
    getApiAuthenticationUrl.mockRejectedValueOnce({ body: { message: '[OE-AUTH-URL] PRIVATE' } });
    const element = createComponent();
    await flush();
    await switchMode(element);
    expect(element.shadowRoot.textContent).toContain('My Domain');
    expect(element.shadowRoot.textContent).not.toContain('PRIVATE');
    expect(element.shadowRoot.querySelector('.c-authentication a')).toBeNull();
});
it('URL取得失敗でも最初の拒否理由を残し、ページを開き直したときに認証状態を照合する', async () => {
    getApiAuthentication.mockResolvedValueOnce({ status: 'UNAVAILABLE', message: 'HTTP 403' });
    getApiAuthenticationUrl.mockRejectedValueOnce(new Error('PRIVATE'));
    const element = createComponent();
    await flush();
    await switchMode(element);
    expect(element.shadowRoot.querySelector('.c-authentication a')).toBeNull();
    const alert = element.shadowRoot.querySelector('[role="alert"].slds-theme_error');
    expect(alert.querySelector('lightning-icon').iconName).toBe('utility:error');
    expect(alert.textContent).toContain('SalesforceApiUserPrincipal');
    expect(element.shadowRoot.querySelector('.c-authentication')).toBeNull();
    expect(element.shadowRoot.textContent).toContain('HTTP 403');
    expect(element.shadowRoot.textContent).toContain('API認証を開始できません');
    expect(element.shadowRoot.textContent).not.toContain('PRIVATE');
    expect(element.shadowRoot.querySelector('.c-mode')).not.toBeNull();
    getApiAuthentication.mockResolvedValueOnce({ status: 'AUTHENTICATED' });
    element.remove();
    document.body.appendChild(element);
    await flush();
    expect(getApiAuthentication).toHaveBeenCalledTimes(2);
    expect(getApiAuthenticationUrl).toHaveBeenCalledTimes(1);
    expect(element.shadowRoot.querySelector('.c-mode')).not.toBeNull();
});

it.each([
    [false, false],
    [true, false],
    [true, true]
])('分類保存中の離脱=%s・応答失敗=%sで古い処理を継続しない', async (detach, rejectFirst) => {
    const names = [
        'Name',
        'Phone',
        'Fax',
        'Website',
        'Industry',
        'Type',
        'Rating',
        'Description',
        'AccountNumber',
        'AnnualRevenue',
        'NumberOfEmployees'
    ];
    getObjectInfo.mockResolvedValueOnce({
        ...objectInfo,
        fields: names.map((apiName) => ({ apiName, label: apiName, type: 'STRING', custom: false }))
    });
    getClassifyData.mockResolvedValueOnce({
        ...classify,
        rows: Object.fromEntries(names.map((name) => [name, { ...classify.rows.Name }]))
    });
    const element = createComponent();
    await flush();
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    await pickAccount(element);
    for (const input of element.shadowRoot.querySelectorAll('[data-property="businessStatus"]')) {
        input.dispatchEvent(new CustomEvent('change', { detail: { value: 'Active' } }));
    }
    await flush();
    let finishFirst;
    /**
     * 変更要求に対応するテスト結果を組み立てる
     */
    const resultsFor = (request) =>
        JSON.parse(request.changesJson).map((change) => ({
            apiName: change.apiName,
            success: true,
            latest: { ...change.draft },
            owner: { value: '', label: '未設定' },
            message: ''
        }));
    saveClassifyData.mockImplementationOnce(
        (request) =>
            new Promise((resolve, reject) => {
                finishFirst = () => {
                    if (rejectFirst) reject(new Error('Old save'));
                    else resolve(resultsFor(request));
                };
            })
    );
    saveClassifyData.mockImplementation((request) => Promise.resolve(resultsFor(request)));
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    expect(saveClassifyData).toHaveBeenCalledTimes(1);
    expect(JSON.parse(saveClassifyData.mock.calls[0][0].changesJson)).toHaveLength(10);
    if (detach) {
        element.remove();
        document.body.appendChild(element);
        await flush();
    }
    finishFirst();
    await flush();
    expect(saveClassifyData).toHaveBeenCalledTimes(detach ? 1 : 2);
    expect(element.shadowRoot.textContent.includes('後続の保存を中断しました')).toBe(detach);
    expect(element.shadowRoot.querySelector('.c-save-bar lightning-button').disabled).toBe(true);
    expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
});

it.each(['resolve', 'reject'])('再接続前の保存確認の%sで新しい確認のロックを解除しない', async (settlement) => {
    const element = createComponent();
    await editClassify(element);
    let finishOld;
    let confirmNew;
    LightningConfirm.open.mockImplementationOnce(
        () =>
            new Promise((resolve, reject) => {
                finishOld = () => {
                    if (settlement === 'resolve') resolve(true);
                    else reject(new Error('Old confirmation'));
                };
            })
    );
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    element.remove();
    document.body.appendChild(element);
    await flush();
    LightningConfirm.open.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                confirmNew = resolve;
            })
    );
    element.shadowRoot.querySelector('.c-save-bar lightning-button').click();
    await flush();
    finishOld();
    await flush();
    expect(saveClassifyData).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('.c-save-bar lightning-button').disabled).toBe(true);
    expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
    saveClassifyData.mockResolvedValueOnce([
        {
            apiName: 'Name',
            success: true,
            latest: { businessStatus: 'Active' },
            owner: { value: '', label: '未設定' },
            message: ''
        }
    ]);
    confirmNew(true);
    await flush();
    expect(saveClassifyData).toHaveBeenCalledTimes(1);
    expect(element.shadowRoot.textContent).toContain('1項目のデータ分類を保存しました');
});

it('キー移動後の端数を含むスクロール通知で候補を解除せずEnterで確定する', async () => {
    searchObjects.mockResolvedValue(
        Array.from({ length: 10 }, (_, index) => ({
            apiName: index === 6 ? 'Account' : `Object${index}`,
            label: `対象${index}`
        }))
    );
    const element = createComponent();
    await flush();
    const lookup = element.shadowRoot.querySelector('c-object-explorer-lookup');
    lookup.dispatchEvent(new CustomEvent('lookupopen'));
    await flush();
    lookup.dispatchEvent(new CustomEvent('candidatescroll', { detail: { top: 0, height: 210, rowHeight: 41.996 } }));
    await flush();
    await Array.from({ length: 7 }).reduce(async (previous) => {
        await previous;
        lookup.dispatchEvent(
            new CustomEvent('searchkey', {
                detail: { key: 'ArrowDown', height: 210, scrollTop: lookup.candidateScrollTop }
            })
        );
        await flush();
    }, Promise.resolve());
    expect(lookup.candidateScrollTop).toBeCloseTo(83.972);
    lookup.dispatchEvent(new CustomEvent('candidatescroll', { detail: { top: 83.75, height: 210 } }));
    await flush();
    expect(lookup.candidateView.items.find((item) => item.selected)?.value).toBe('Account');
    lookup.dispatchEvent(new CustomEvent('searchkey', { detail: { key: 'Enter' } }));
    await flush();
    expect(getObjectInfo).toHaveBeenCalledWith({ objectName: 'Account', mode: 'reference' });
});

it('手動スクロールで表示枠から離れた候補はEnterで確定しない', async () => {
    searchObjects.mockResolvedValue([
        { apiName: 'Account', label: '取引先' },
        { apiName: 'Contact', label: '取引先責任者' }
    ]);
    const element = createComponent();
    await flush();
    const lookup = element.shadowRoot.querySelector('c-object-explorer-lookup');
    lookup.dispatchEvent(new CustomEvent('lookupopen'));
    await flush();
    lookup.dispatchEvent(new CustomEvent('candidatescroll', { detail: { top: 0, height: 42, rowHeight: 42 } }));
    lookup.dispatchEvent(new CustomEvent('searchkey', { detail: { key: 'ArrowDown', height: 42, scrollTop: 0 } }));
    await flush();
    lookup.dispatchEvent(new CustomEvent('candidatescroll', { detail: { top: 42, height: 42 } }));
    await flush();
    expect(lookup.candidateView.items.some((item) => item.selected)).toBe(false);
    lookup.dispatchEvent(new CustomEvent('searchkey', { detail: { key: 'Enter' } }));
    await flush();
    expect(getObjectInfo).not.toHaveBeenCalled();
});

it('所有者候補の診断は別の項目で維持し、同じ項目で0件に復旧したときに解除する', async () => {
    getObjectInfo.mockResolvedValueOnce({
        ...objectInfo,
        fields: [...objectInfo.fields, { ...objectInfo.fields[0], apiName: 'Phone', label: '電話' }]
    });
    getClassifyData.mockResolvedValueOnce({
        ...classify,
        rows: { ...classify.rows, Phone: { ...classify.rows.Name } }
    });
    const element = createComponent();
    await editClassify(element);
    const input = element.shadowRoot.querySelector('input[data-field="Name"]');
    searchClassifyOwners
        .mockRejectedValueOnce(new Error('取得失敗'))
        .mockResolvedValueOnce([])
        .mockResolvedValueOnce([]);
    input.value = '検索';
    input.dispatchEvent(new CustomEvent('input'));
    await flush();
    expect(element.shadowRoot.querySelector('.c-client-error').textContent).toContain('searchOwnerCandidates');
    const other = element.shadowRoot.querySelector('input[data-field="Phone"]');
    other.value = '別の候補';
    other.dispatchEvent(new CustomEvent('input'));
    await flush();
    expect(element.shadowRoot.querySelector('.c-client-error').textContent).toContain('searchOwnerCandidates');
    input.dispatchEvent(new CustomEvent('click'));
    await flush();
    expect(element.shadowRoot.querySelector('.c-owner-options').textContent).toContain('候補がありません');
    expect(element.shadowRoot.querySelector('.c-client-error')).toBeNull();
});

it('所有者検索中と結果なしを分け、古い応答で検索中表示を解除しない', async () => {
    const element = createComponent();
    await flush();
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    await pickAccount(element);
    let resolveFirst;
    let resolveSecond;
    searchClassifyOwners
        .mockReturnValueOnce(
            new Promise((resolve) => {
                resolveFirst = resolve;
            })
        )
        .mockReturnValueOnce(
            new Promise((resolve) => {
                resolveSecond = resolve;
            })
        );
    const input = element.shadowRoot.querySelector('input[data-field="Name"]');
    input.value = '検索';
    input.dispatchEvent(new CustomEvent('input'));
    await flush();
    expect(element.shadowRoot.querySelector('.c-owner-options').textContent).toContain('候補を検索中');
    expect(element.shadowRoot.querySelector('.c-owner-options').textContent).not.toContain('候補がありません');
    input.value = '検索語';
    input.dispatchEvent(new CustomEvent('input'));
    await flush();
    resolveFirst([]);
    await flush();
    expect(element.shadowRoot.querySelector('.c-owner-options').textContent).toContain('候補を検索中');
    resolveSecond([]);
    await flush();
    expect(element.shadowRoot.querySelector('.c-owner-options').textContent).toContain('候補がありません');
    expect(element.shadowRoot.querySelector('.c-owner-options').textContent).not.toContain('候補を検索中');
    await expect(element).toBeAccessible();
});

it.each([
    ['005000000000001', 'User'],
    ['00G000000000001', 'Group']
])('所有者候補の種別を保ち、選択済み値をDeleteで解除できる: %s', async (value, objectName) => {
    searchClassifyOwners.mockResolvedValue([{ value, label: '所有者候補', description: '種別' }]);
    const element = createComponent();
    await flush();
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    await pickAccount(element);
    const search = element.shadowRoot.querySelector('input[data-field="Name"]');
    search.value = '所有者';
    search.dispatchEvent(new CustomEvent('input'));
    await flush();
    const option = element.shadowRoot.querySelector('.c-owner-options [role="option"]');
    expect(option.querySelector('c-lookup-object-icon').objectApiName).toBe(objectName);
    option.click();
    await flush();
    const selected = element.shadowRoot.querySelector('[data-field="Name"][aria-readonly="true"]');
    expect(selected.textContent.trim()).toBe('所有者候補');
    expect(selected.parentElement.querySelector('c-lookup-object-icon').objectApiName).toBe(objectName);
    selected.dispatchEvent(new KeyboardEvent('keydown', { key: 'Delete', isComposing: true }));
    await flush();
    expect(element.shadowRoot.querySelector('[data-field="Name"][aria-readonly="true"]')).not.toBeNull();
    selected.dispatchEvent(new KeyboardEvent('keydown', { key: 'Delete', cancelable: true }));
    await flush();
    expect(element.shadowRoot.querySelector('input[data-field="Name"]').value).toBe('');
    expect(element.shadowRoot.querySelector('input[data-field="Name"]').readOnly).toBe(false);
    expect(saveClassifyData).not.toHaveBeenCalled();
});

it.each(['Delete', '解除ボタン'])('%sで所有者を解除すると同じ行の検索欄にフォーカスが戻る', async (operation) => {
    const secondField = { ...objectInfo.fields[0], apiName: 'Phone', label: 'B' };
    getObjectInfo.mockResolvedValue({ ...objectInfo, fields: [{ ...objectInfo.fields[0], label: 'A' }, secondField] });
    getClassifyData.mockResolvedValue({
        ...classify,
        rows: {
            ...classify.rows,
            Phone: { ...classify.rows.Name, ownerId: '005000000000001', ownerLabel: '所有者' }
        }
    });
    const element = createComponent();
    await flush();
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    await pickAccount(element);
    const lookups = element.shadowRoot.querySelectorAll('.c-owner-lookup');
    expect(lookups).toHaveLength(2);
    const row = lookups[1];
    expect(row.dataset.field).toBe('Phone');
    const selected = row.querySelector('[role="combobox"][aria-readonly="true"]');
    if (operation === 'Delete') {
        selected.focus();
        selected.dispatchEvent(new KeyboardEvent('keydown', { key: 'Delete', cancelable: true }));
    } else {
        row.querySelector('button[aria-label="データ所有者の選択を解除"]').click();
    }
    await flush();
    const input = row.querySelector('input:not([readonly])');
    expect(element.shadowRoot.activeElement).toBe(input);
    expect(input.value).toBe('');
    expect(searchClassifyOwners).not.toHaveBeenCalled();
});

it('複数選択ダイアログは選択値を維持してEscapeで閉じ、再度開ける', async () => {
    getClassifyData.mockResolvedValue({
        ...classify,
        options: { ...classify.options, ComplianceGroup: ['GDPR', 'PII'].map((value) => ({ value, label: value })) }
    });
    const element = createComponent();
    await editClassify(element);
    const toggle = element.shadowRoot.querySelector('button[aria-label="コンプライアンス分類"]');
    toggle.click();
    await flush();
    expect(toggle.getAttribute('aria-expanded')).toBe('true');
    const group = element.shadowRoot.querySelector('lightning-checkbox-group');
    group.dispatchEvent(new CustomEvent('change', { detail: { value: ['GDPR', 'PII'] } }));
    await flush();
    toggle.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
    await flush();
    expect(element.shadowRoot.querySelector('[role="dialog"]')).toBeNull();
    toggle.click();
    await flush();
    expect(element.shadowRoot.querySelector('lightning-checkbox-group').value).toEqual(['GDPR', 'PII']);
    await expect(element).toBeAccessible();
});

it('候補の取得失敗と0件を区別し、再試行後は案内を解除する', async () => {
    const element = createComponent();
    await flush();
    const lookup = element.shadowRoot.querySelector('c-object-explorer-lookup');
    searchObjects.mockRejectedValueOnce(new Error('failed'));
    lookup.dispatchEvent(new CustomEvent('lookupopen'));
    await flush();
    expect(element.shadowRoot.textContent).toContain(
        'オブジェクト候補を取得できませんでした。もう一度お試しください。'
    );
    expect(lookup.shadowRoot.textContent).not.toContain('候補がありません。');
    lookup.dispatchEvent(new CustomEvent('searchchange', { detail: { value: 'Account' } }));
    await flush();
    expect(lookup.candidateView.items.length).toBe(1);
    expect(element.shadowRoot.textContent).not.toContain(
        'オブジェクト候補を取得できませんでした。もう一度お試しください。'
    );
});

it.each(['reference', 'classify'])('項目一覧の追加表示と1,000件のページ境界 %s', async (mode) => {
    const fields = Array.from({ length: 1001 }, (_, i) => ({
        ...objectInfo.fields[0],
        apiName: 'Field' + i,
        label: '項目' + i
    }));
    getObjectInfo.mockResolvedValue({ ...objectInfo, fields });
    getClassifyData.mockResolvedValue({
        ...classify,
        rows: Object.fromEntries(fields.map((field) => [field.apiName, classify.rows.Name]))
    });
    const element = createComponent();
    await flush();
    const root = element.shadowRoot;
    if (mode === 'classify') {
        root.querySelector('.c-mode').dispatchEvent(new CustomEvent('change', { detail: { value: mode } }));
        await flush();
    }
    await pickAccount(element);
    const table = root.querySelector('.c-table-scroll');
    expect(table.querySelectorAll('tbody tr')).toHaveLength(50);
    table.scrollTop = 900;
    table.dispatchEvent(new CustomEvent('scroll'));
    await flush();
    expect(table.querySelectorAll('tbody tr')).toHaveLength(100);
    root.querySelector('[data-step="1"]').click();
    await flush();
    expect(table.scrollTop).toBe(0);
    expect(table.querySelectorAll('tbody tr')).toHaveLength(1);
    expect(root.querySelector('[data-step="1"]')).toBeNull();
    root.querySelector('[data-step="-1"]').click();
    await flush();
    expect(table.querySelectorAll('tbody tr')).toHaveLength(50);
});

it('分類設定でもスクロール量を除いた本文上端を使い、構造モードに戻っても維持する', async () => {
    const element = createComponent();
    await flush();
    const root = element.shadowRoot;
    const main = root.querySelector('main');
    jest.spyOn(main, 'getClientRects').mockReturnValue([{}]);
    jest.spyOn(main, 'getBoundingClientRect').mockReturnValue({ top: -220 });
    const original = window.scrollY;
    try {
        window.scrollY = 356;
        root.querySelector('.c-mode').dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
        await flush();
        expect(main.style.getPropertyValue('--c-table-page-inset')).toBe('136px');
        root.querySelector('.c-mode').dispatchEvent(new CustomEvent('change', { detail: { value: 'reference' } }));
        await flush();
        expect(main.style.getPropertyValue('--c-table-page-inset')).toBe('136px');
    } finally {
        window.scrollY = original;
    }
});

it('列メニューで指定した列だけを折り返し、切り詰めに戻せる', async () => {
    const element = createComponent();
    await flush();
    await pickAccount(element);
    const root = element.shadowRoot;
    const menu = root.querySelector('thead lightning-button-menu[data-key="apiName"]');
    const checks = () => [...menu.querySelectorAll('lightning-menu-item')].map((item) => item.checked);
    expect(checks()).toEqual([false, true]);
    menu.dispatchEvent(new CustomEvent('select', { detail: { value: 'wrap' } }));
    await flush();
    expect(checks()).toEqual([true, false]);
    expect(root.querySelector('tbody td').dataset.wrap).toBe('true');
    expect(root.querySelector('tbody th').dataset.wrap).not.toBe('true');
    menu.dispatchEvent(new CustomEvent('select', { detail: { value: 'clip' } }));
    await flush();
    expect(checks()).toEqual([false, true]);
    expect(root.querySelector('tbody td').dataset.wrap).toBe('false');
});
