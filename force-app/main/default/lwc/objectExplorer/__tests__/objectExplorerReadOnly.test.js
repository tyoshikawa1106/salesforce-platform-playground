import getApiAuthentication from '@salesforce/apex/ObjectExplorerController.getApiAuthentication';
import { createElement } from 'lwc';
import ObjectExplorer from 'c/objectExplorer';
import getObjectInfo from '@salesforce/apex/ObjectExplorerController.getObjectInfo';
import searchObjects from '@salesforce/apex/ObjectExplorerController.searchObjects';
import getClassifyData from '@salesforce/apex/ObjectExplorerController.getClassifyData';
import saveClassifyData from '@salesforce/apex/ObjectExplorerController.saveClassifyData';

jest.mock('@salesforce/apex/ObjectExplorerController.getObjectInfo', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ObjectExplorerController.searchObjects', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ObjectExplorerController.getClassifyData', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/ObjectExplorerController.saveClassifyData', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/userPermission/ViewSetup', () => ({ __esModule: true, default: true }), { virtual: true });
jest.mock('@salesforce/userPermission/ModifyDataClassification', () => ({ default: undefined }), { virtual: true });
jest.mock('@salesforce/userPermission/CustomizeApplication', () => ({ default: undefined }), { virtual: true });

jest.mock('@salesforce/apex/ObjectExplorerController.getApiAuthentication', () => ({ default: jest.fn() }), {
    virtual: true
});

/**
 * 非同期処理と画面の更新を待つ
 */
const flush = () => Array.from({ length: 30 }).reduce((p) => p.then(() => Promise.resolve()), Promise.resolve());
beforeEach(() => {
    jest.spyOn(console, 'error').mockImplementation(() => {});
    getApiAuthentication.mockResolvedValue({ status: 'AUTHENTICATED', message: '' });
    searchObjects.mockResolvedValue([{ apiName: 'Account', label: '取引先' }]);
});
afterEach(() => {
    document.body.replaceChildren();
    jest.clearAllMocks();
    jest.restoreAllMocks();
});
it('分類編集権限がなければ構造モードだけを表示し、分類設定への切替を拒否', async () => {
    getClassifyData.mockResolvedValue({
        rows: {
            Name: {
                editable: true,
                complianceGroup: 'PII',
                securityClassification: 'Restricted',
                businessStatus: 'Active',
                ownerId: '005000000000001AAA',
                ownerLabel: '分類所有者'
            }
        },
        options: {
            ComplianceGroup: [{ label: '個人情報', value: 'PII' }],
            SecurityClassification: [{ label: '制限', value: 'Restricted' }],
            BusinessStatus: [{ label: '使用中', value: 'Active' }]
        }
    });
    getObjectInfo.mockResolvedValue({
        apiName: 'Account',
        label: '取引先',
        fields: [{ apiName: 'Name', label: '名前', type: 'STRING', typeLabel: 'テキスト(255)', custom: false }],
        relations: []
    });
    const element = createElement('c-object-explorer', { is: ObjectExplorer });
    document.body.appendChild(element);
    await flush();
    expect(element.shadowRoot.querySelector('.c-mode').options.map((option) => option.value)).toEqual(['reference']);
    element.shadowRoot
        .querySelector('.c-mode')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'classify' } }));
    await flush();
    const lookup = element.shadowRoot.querySelector('c-object-explorer-lookup');
    lookup.dispatchEvent(new CustomEvent('lookupopen'));
    await flush();
    lookup.dispatchEvent(new CustomEvent('candidatepick', { detail: { apiName: 'Account' } }));
    await flush();
    expect(getObjectInfo).toHaveBeenCalledWith(expect.objectContaining({ mode: 'reference' }));
    expect(element.shadowRoot.querySelector('.c-save-bar')).toBeNull();
    expect(saveClassifyData).not.toHaveBeenCalled();
});

it('設定参照権限がなければ認証を開始せず操作を表示しない', async () => {
    let element;
    let authentication;
    const runtime = jest.requireActual('lwc');
    const adapter = jest.requireActual('lightning/uiObjectInfoApi');
    jest.doMock('lightning/uiObjectInfoApi', () => adapter);
    jest.doMock('lwc', () => runtime);
    jest.isolateModules(() => {
        require('@salesforce/userPermission/ViewSetup').default = undefined;
        authentication = require('@salesforce/apex/ObjectExplorerController.getApiAuthentication').default;
        element = createElement('c-object-explorer', { is: require('c/objectExplorer').default });
        document.body.appendChild(element);
    });
    await flush();
    expect(element.shadowRoot.textContent).toContain('設定・定義を参照');
    expect(element.shadowRoot.querySelector('.c-mode')).toBeNull();
    expect(element.shadowRoot.querySelector('c-object-explorer-lookup')).toBeNull();
    expect(element.shadowRoot.querySelector('lightning-spinner')).toBeNull();
    expect(authentication).not.toHaveBeenCalled();
});
