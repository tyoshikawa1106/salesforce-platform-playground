import { createElement } from 'lwc';
import { getLayout } from 'lightning/uiLayoutApi';
import { getRecord } from 'lightning/uiRecordApi';
import { getObjectInfo } from 'lightning/uiObjectInfoApi';
import { getRelatedListRecords } from 'lightning/uiRelatedListApi';
import CaseRelatedCaseList from 'c/caseRelatedCaseList';

const mockGenerateUrl = jest.fn();

jest.mock('lightning/navigation', () => {
    const GenerateUrl = Symbol('GenerateUrl');
    /**
     * ナビゲーションをテスト用の実装に置き換える
     */
    const NavigationMixin = (Base) => class extends Base {
        /**
         * テスト用の遷移先 URL を生成する
         */
        [GenerateUrl](pageReference) {
            return mockGenerateUrl(pageReference);
        }
    };
    NavigationMixin.GenerateUrl = GenerateUrl;
    return { NavigationMixin };
});

const CASE_RECORD_ID = '500000000000001AAA';
const CONTACT_RECORD_ID = '003000000000001AAA';
const ACCOUNT_RECORD_ID = '001000000000001AAA';

/**
 * 保留中の Promise の完了を待つ
 */
const flushPromises = async () => {
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
};

const caseFields = {
    Subject: { label: 'Issue summary' },
    Status: { label: 'Status' },
    Type: { label: 'Case type' },
    CreatedDate: { label: 'Opened on' },
    ClosedDate: { label: 'Closed on' },
    AccountId: { label: 'Company' },
    ContactId: { label: 'Contact' }
};

/**
 * テスト用のレイアウトを通知する
 */
const emitLayout = (fields) => {
    const layoutItems = Object.entries(fields).map(([apiName, { label }]) => ({
        label,
        layoutComponents: [{ componentType: 'Field', apiName }]
    }));
    getLayout.emit({ sections: [{ layoutRows: [{ layoutItems }] }] });
};

/**
 * テスト対象のコンポーネントを生成する
 */
const createComponent = () => {
    const element = createElement('c-case-related-case-list', {
        is: CaseRelatedCaseList
    });
    element.recordId = CASE_RECORD_ID;
    document.body.appendChild(element);
    getObjectInfo.emit({ defaultRecordTypeId: '012000000000000AAA' });
    emitLayout(caseFields);
    return element;
};

/**
 * テスト用のケースを生成する
 */
const createCaseRecord = ({
    contactId = CONTACT_RECORD_ID,
    accountId = ACCOUNT_RECORD_ID,
    caseNumber = '00001000',
    subject = '現在の問い合わせ',
    status = '対応中',
    caseType = '質問',
    createdDate = '2026-07-18T01:30:00.000Z',
    closedDate = null,
    accountName = 'サンプル取引先',
    contactName = '山田 太郎'
} = {}) => ({
    apiName: 'Case',
    fields: {
        Id: { value: CASE_RECORD_ID },
        ContactId: { value: contactId },
        AccountId: { value: accountId },
        CaseNumber: { value: caseNumber },
        Subject: { value: subject },
        Status: { value: status },
        Type: { value: caseType },
        CreatedDate: { value: createdDate },
        ClosedDate: { value: closedDate },
        Account: {
            value: accountId
                ? {
                      apiName: 'Account',
                      fields: { Name: { value: accountName } }
                  }
                : null
        },
        Contact: {
            value: contactId
                ? {
                      apiName: 'Contact',
                      fields: { Name: { value: contactName } }
                  }
                : null
        }
    },
    id: CASE_RECORD_ID
});

/**
 * 関連ケースのテストデータを生成する
 */
const createRelatedCase = ({
    id,
    caseNumber,
    subject = 'ログイン方法を確認したい',
    status = '新規',
    caseType = '問題',
    accountId = ACCOUNT_RECORD_ID,
    accountName = '関連取引先',
    contactId = CONTACT_RECORD_ID,
    contactName = '佐藤 花子',
    createdDate = '2026-07-17T01:30:00.000Z',
    closedDate = '2026-07-19T01:30:00.000Z'
}) => ({
    apiName: 'Case',
    fields: {
        CaseNumber: { value: caseNumber },
        Subject: { value: subject },
        Status: { value: status },
        Type: { value: caseType },
        AccountId: { value: accountId },
        Account: {
            value: {
                apiName: 'Account',
                fields: { Name: { value: accountName } }
            }
        },
        ContactId: { value: contactId },
        Contact: {
            value: {
                apiName: 'Contact',
                fields: { Name: { value: contactName } }
            }
        },
        CreatedDate: { value: createdDate },
        ClosedDate: { value: closedDate }
    },
    id
});

/**
 * 関連ケースの一覧を通知する
 */
const emitRelatedCases = (parentRecordId, records) => {
    getRelatedListRecords.emit(
        {
            count: records.length,
            currentPageToken: null,
            nextPageToken: null,
            records
        },
        (config) => config.parentRecordId === parentRecordId
    );
};

/**
 * タブに含まれる要素を取得する
 */
const getTabElements = (tab) =>
    tab.shadowRoot
        .querySelector('slot')
        .assignedElements({ flatten: true });

/**
 * タブに表示されたタイルを取得する
 */
const getTabTiles = (tab) =>
    getTabElements(tab).flatMap((element) => [
        ...(element.matches('.c-case-tile') ? [element] : []),
        ...element.querySelectorAll('.c-case-tile')
    ]);

/**
 * タイルのケース番号を取得する
 */
const getTileCaseNumber = (tile) => tile.querySelector('h3').textContent.trim();

/**
 * タイルに表示されたケースのリンクを取得する
 */
const getTileCaseLink = (tile) => tile.querySelector('h3 a');

/**
 * ラベルに対応する詳細リンクを取得する
 */
const getTileDetailLink = (tile, label) =>
    [...tile.querySelectorAll('.slds-tile__detail a')].find(
        (link) => link.textContent.trim() === label
    );

/**
 * タブの表示テキストを取得する
 */
const getTabText = (tab) =>
    getTabElements(tab)
        .map((element) => element.textContent)
        .join(' ');

describe('c-case-related-case-list', () => {
    it.each([
        [CONTACT_RECORD_ID, ACCOUNT_RECORD_ID],
        [ACCOUNT_RECORD_ID, CONTACT_RECORD_ID]
    ])('関連先%sの診断は別の関連先が成功しても残し、同じ取得の復旧時に消す', async (failedId, otherId) => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        getRelatedListRecords.emitError(
            { body: { message: '取得失敗' }, status: 500 },
            (config) => config.parentRecordId === failedId
        );
        await flushPromises();
        emitRelatedCases(otherId, []);
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).not.toBeNull();

        emitRelatedCases(failedId, []);
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
    });

    it.each([
        [CONTACT_RECORD_ID, 'contactId', 'accountId'],
        [ACCOUNT_RECORD_ID, 'accountId', 'contactId']
    ])('同一ケースで関連先%sを外したときだけ取得診断を消す', async (failedId, target, other) => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        getRelatedListRecords.emitError(
            { body: { message: '取得失敗' }, status: 500 },
            (config) => config.parentRecordId === failedId
        );
        await flushPromises();
        getRecord.emit(createCaseRecord({ [other]: null }));
        await flushPromises();
        const dom = element.shadowRoot;
        const operation = target === 'contactId' ? 'wiredContactCases' : 'wiredAccountCases';
        expect(dom.querySelector('[data-client-error]').textContent).toContain(operation);
        getRecord.emit(createCaseRecord({ [other]: null, [target]: null }));
        await flushPromises();
        expect(dom.querySelector('[data-client-error]')).toBeNull();
        expect(dom.textContent).not.toContain('の問い合わせを読み込めませんでした');
    });

    it('同じ画面でgetRecordの取得が復旧したら診断表示を解除する', async () => {
        const element = createComponent();
        await flushPromises();
        getRecord.error({ message: '取得失敗' });
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).not.toBeNull();

        getRecord.emit(createCaseRecord());
        await flushPromises();
        expect(element.shadowRoot.querySelector('lightning-tab')).not.toBeNull();
        expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
    });

    it('次のケースを受信するまで旧ケースのカードを表示しない', async () => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        emitRelatedCases(CONTACT_RECORD_ID, [createRelatedCase({id:'500000000000002AAA',caseNumber:'PREVIOUS-RELATED-CASE'})]);
        await flushPromises();
        element.recordId = '500000000000099AAA';
        await flushPromises();
        expect(getRecord.getLastConfig().recordId).toBe(element.recordId);
        expect(element.shadowRoot.querySelector('lightning-tab')).toBeNull();
        expect(element.shadowRoot.querySelector('lightning-spinner')).not.toBeNull();
    });

    beforeEach(() => {
        mockGenerateUrl.mockReset().mockResolvedValue('https://www.example.com');
    });

    it.each([
        ['contactId', CONTACT_RECORD_ID, '003000000000002AAA', 0],
        ['accountId', ACCOUNT_RECORD_ID, '001000000000002AAA', 1]
    ])('keeps the latest %s cards when older URL generation finishes last', async (field, oldParent, newParent, tabIndex) => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        let finishOldRequest;
        const oldUrls = new Promise((resolve) => {
            finishOldRequest = resolve;
        });
        mockGenerateUrl.mockImplementation((page) => (
            page.attributes.recordId === '500000000000002AAA' ? oldUrls : Promise.resolve('https://www.example.com')
        ));
        emitRelatedCases(oldParent, [createRelatedCase({ id: '500000000000002AAA', caseNumber: 'OLD-CASE' })]);
        await flushPromises();

        getRecord.emit(createCaseRecord({ [field]: newParent }));
        await flushPromises();
        emitRelatedCases(newParent, [createRelatedCase({ id: '500000000000003AAA', caseNumber: 'NEW-CASE' })]);
        await flushPromises();
        finishOldRequest('https://www.example.com/old');
        await flushPromises();
        const tab = element.shadowRoot.querySelectorAll('lightning-tab')[tabIndex];
        expect(getTabText(tab)).toContain('NEW-CASE');
        expect(getTabText(tab)).not.toContain('OLD-CASE');
    });

    it.each([0, 1])('does not replace a newer related-list error with pending cards in tab %s', async (tabIndex) => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        let finishOldRequest;
        mockGenerateUrl.mockReturnValue(new Promise((resolve) => {
            finishOldRequest = resolve;
        }));
        emitRelatedCases(CONTACT_RECORD_ID, [createRelatedCase({ id: '500000000000002AAA', caseNumber: 'OLD-CASE' })]);
        emitRelatedCases(ACCOUNT_RECORD_ID, [createRelatedCase({ id: '500000000000002AAA', caseNumber: 'OLD-CASE' })]);
        await flushPromises();
        getRelatedListRecords.error();
        await flushPromises();
        finishOldRequest('https://www.example.com/old');
        await flushPromises();
        const tab = element.shadowRoot.querySelectorAll('lightning-tab')[tabIndex];
        expect(getTabText(tab)).not.toContain('OLD-CASE');
        tab.dispatchEvent(new CustomEvent('active'));
        await flushPromises();
        const card = element.shadowRoot.querySelector('lightning-card');
        const alert = [...card.children].find((child) => child.matches('[role="alert"]:not([data-client-error])'));
        expect(alert.textContent).toContain(tabIndex ? '会社の問い合わせ' : '顧客の問い合わせ');
        expect(tab.querySelector('[role="alert"]')).toBeNull();
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('renders contact and account cases in separate tabs', async () => {
        const element = createComponent();
        await flushPromises();

        expect(
            element.shadowRoot.querySelector('lightning-spinner')
        ).not.toBeNull();
        expect(element.shadowRoot.querySelector('lightning-tabset')).toBeNull();

        getRecord.emit(createCaseRecord());
        await flushPromises();
        expect(getRelatedListRecords.getLastConfig()).toEqual(
            expect.objectContaining({
                pageSize: 20,
                parentRecordId: ACCOUNT_RECORD_ID,
                relatedListId: 'Cases',
                fields: ['Case.CaseNumber', 'Case.CreatedDate'],
                optionalFields: [
                    'Case.Subject',
                    'Case.Status',
                    'Case.Type',
                    'Case.ClosedDate',
                    'Case.AccountId',
                    'Case.Account.Name',
                    'Case.ContactId',
                    'Case.Contact.Name'
                ],
                sortBy: ['-Case.CreatedDate']
            })
        );
        emitRelatedCases(CONTACT_RECORD_ID, [
            createRelatedCase({
                id: CASE_RECORD_ID,
                caseNumber: '00001000'
            }),
            createRelatedCase({
                id: '500000000000002AAA',
                caseNumber: '00001001'
            }),
            createRelatedCase({
                id: '500000000000003AAA',
                caseNumber: '00001002'
            })
        ]);
        emitRelatedCases(ACCOUNT_RECORD_ID, [
            createRelatedCase({
                id: '500000000000004AAA',
                caseNumber: '00002001',
                subject: '契約内容を確認したい'
            })
        ]);
        await flushPromises();

        const tabs = element.shadowRoot.querySelectorAll('lightning-tab');
        const tabset = element.shadowRoot.querySelector('lightning-tabset');
        const contactTiles = getTabTiles(tabs[0]);
        const accountTiles = getTabTiles(tabs[1]);
        const tiles = [...contactTiles, ...accountTiles];

        expect(tabset.variant).toBe('standard');
        expect([...tabs].map((tab) => tab.label)).toEqual(['顧客', '会社']);
        expect([...tiles].map(getTileCaseNumber)).toEqual([
            '00001000',
            '00001001',
            '00001002',
            '00001000',
            '00002001'
        ]);
        expect(getTileCaseLink(contactTiles[0])).toBeNull();
        expect(getTileCaseLink(accountTiles[0])).toBeNull();
        expect(
            [...contactTiles.slice(1), ...accountTiles.slice(1)].every(
                (tile) => {
                    const link = getTileCaseLink(tile);

                    return (
                        link?.getAttribute('href') ===
                            'https://www.example.com' &&
                        link.target === '_blank' &&
                        link.rel === 'noopener'
                    );
                }
            )
        ).toBe(true);
        expect(getTabText(tabs[1])).toContain('契約内容を確認したい');
        const expectedDetails = {
            [caseFields.Subject.label]: '契約内容を確認したい',
            [caseFields.Status.label]: '新規',
            [caseFields.Type.label]: '問題',
            [caseFields.CreatedDate.label]: '2026-07-17T01:30:00.000Z',
            [caseFields.ClosedDate.label]: '2026-07-19T01:30:00.000Z',
            [caseFields.AccountId.label]: '関連取引先',
            [caseFields.ContactId.label]: '佐藤 花子'
        };
        for (const tile of tiles) {
            const labels = [...tile.querySelectorAll('dl dt')];
            expect(labels.map((label) => label.textContent)).toEqual(Object.keys(expectedDetails));
            expect(tile.querySelectorAll('dt + dd')).toHaveLength(labels.length);
        }
        for (const label of accountTiles[1].querySelectorAll('dt')) {
            const field = label.nextElementSibling;
            const dateTime = field.querySelector('lightning-formatted-date-time');
            expect(dateTime ? dateTime.value : field.textContent.trim()).toBe(expectedDetails[label.textContent]);
        }
        expect(
            getTileDetailLink(accountTiles[1], '関連取引先')
        ).toEqual(
            expect.objectContaining({ target: '_blank', rel: 'noopener' })
        );
        expect(
            getTileDetailLink(accountTiles[1], '佐藤 花子')
        ).toEqual(
            expect.objectContaining({ target: '_blank', rel: 'noopener' })
        );
        expect(
            [...element.shadowRoot.querySelectorAll('h3 + lightning-badge')].map(
                (badge) => badge.label
            )
        ).toEqual(['現在のケース', '現在のケース']);
        expect(
            tiles.flatMap((tile) => [
                ...tile.querySelectorAll('lightning-formatted-date-time')
            ])
        ).toHaveLength(8);
        await expect(element).toBeAccessible();
    });

    it('項目ラベルの変更を反映し、定義を参照できない項目は値とともに隠す', async () => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        emitRelatedCases(CONTACT_RECORD_ID, []);
        await flushPromises();
        expect(getLayout.getLastConfig()).toMatchObject({ recordTypeId: '012000000000000AAA', mode: 'View', layoutType: 'Full' });
        getRecord.emit({ ...createCaseRecord(), recordTypeId: '012000000000001AAA' });
        await flushPromises();
        expect(getLayout.getLastConfig().recordTypeId).toBe('012000000000001AAA');
        emitLayout({ Subject: { label: 'Inquiry title' } });
        await flushPromises();

        const [card] = getTabTiles(element.shadowRoot.querySelector('lightning-tab'));
        expect([...card.querySelectorAll('dt')].map((term) => term.textContent)).toEqual(['Inquiry title']);
        expect(card.querySelector('dd').textContent.trim()).toBe('現在の問い合わせ');
        getLayout.error();
        await flushPromises();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('項目情報を読み込めませんでした');
    });

    it.each([
        [CASE_RECORD_ID, CASE_RECORD_ID],
        [CASE_RECORD_ID.slice(0, 15), CASE_RECORD_ID],
        [CASE_RECORD_ID, CASE_RECORD_ID.slice(0, 15)]
    ])('表示中ケース %s と関連ケース %s が同一ならリンクなしで1件だけ表示する', async (recordId, relatedId) => {
        const element = createComponent();
        element.recordId = recordId;

        getRecord.emit(createCaseRecord());
        await flushPromises();
        emitRelatedCases(CONTACT_RECORD_ID, [
            createRelatedCase({
                id: relatedId,
                caseNumber: '00001000'
            })
        ]);
        await flushPromises();

        const contactTab = element.shadowRoot.querySelectorAll('lightning-tab')[0];

        const tiles = getTabTiles(contactTab);

        expect(tiles).toHaveLength(1);
        expect(getTileCaseNumber(tiles[0])).toBe('00001000');
        expect(getTileCaseLink(tiles[0])).toBeNull();
        expect(tiles[0].querySelector('lightning-badge').label).toBe(
            '現在のケース'
        );
        expect(getTabText(contactTab)).not.toContain(
            'この顧客の問い合わせはありません。'
        );
        await expect(element).toBeAccessible();
    });

    it('includes the current case and limits each tab to twenty cases by created date', async () => {
        const element = createComponent();
        const relatedCases = Array.from({ length: 21 }, (_, index) =>
            createRelatedCase({
                id: `50000000000001${index}AAA`,
                caseNumber: `000030${String(index).padStart(2, '0')}`,
                createdDate: `2026-07-${String(31 - index).padStart(2, '0')}T01:30:00.000Z`
            })
        );

        getRecord.emit(
            createCaseRecord({ createdDate: '2026-06-01T01:30:00.000Z' })
        );
        await flushPromises();
        emitRelatedCases(CONTACT_RECORD_ID, relatedCases);
        await flushPromises();

        const contactTab = element.shadowRoot.querySelectorAll('lightning-tab')[0];

        expect(getTabTiles(contactTab)).toHaveLength(20);
        expect([...getTabTiles(contactTab)].map(getTileCaseNumber)).toEqual([
            '00003000',
            '00003001',
            '00003002',
            '00003003',
            '00003004',
            '00003005',
            '00003006',
            '00003007',
            '00003008',
            '00003009',
            '00003010',
            '00003011',
            '00003012',
            '00003013',
            '00003014',
            '00003015',
            '00003016',
            '00003017',
            '00003018',
            '00001000'
        ]);
    });

    it('renders missing-parent messages without requesting related records', async () => {
        const element = createComponent();

        getRecord.emit(createCaseRecord({ contactId: null, accountId: null }));
        await flushPromises();

        expect(element.shadowRoot.textContent).toContain(
            'このケースには取引先責任者が設定されていません。'
        );
        expect(element.shadowRoot.textContent).toContain(
            'このケースには取引先が設定されていません。'
        );
        expect(element.shadowRoot.querySelectorAll('lightning-spinner')).toHaveLength(
            0
        );
        await expect(element).toBeAccessible();
    });

    it('renders the current case and an account error independently', async () => {
        const element = createComponent();

        getRecord.emit(createCaseRecord());
        await flushPromises();
        emitRelatedCases(CONTACT_RECORD_ID, []);
        getRelatedListRecords.emitError(
            { body: { message: 'Related list failed' }, status: 500 },
            (config) => config.parentRecordId === ACCOUNT_RECORD_ID
        );
        await flushPromises();

        const contactTab = element.shadowRoot.querySelectorAll('lightning-tab')[0];

        expect(getTabTiles(contactTab)).toHaveLength(1);
        expect(getTileCaseLink(getTabTiles(contactTab)[0])).toBeNull();
        expect(element.shadowRoot.textContent).not.toContain('会社の問い合わせを読み込めませんでした。');
        element.shadowRoot.querySelectorAll('lightning-tab')[1].dispatchEvent(new CustomEvent('active'));
        await flushPromises();
        expect(element.shadowRoot.textContent).toContain(
            '会社の問い合わせを読み込めませんでした。'
        );
        expect(
            element.shadowRoot.querySelectorAll('[role="alert"]:not([data-client-error])')
        ).toHaveLength(1);
        await expect(element).toBeAccessible();
    });

    it.each([0, 1])('同じ関連先の別ケースへ移動しても現在ケースを再生成する: %s', async (tabIndex) => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        const nextId = '500000000000002AAA';
        const records = [createCaseRecord(), createRelatedCase({ id: nextId, caseNumber: 'NEXT' })];
        emitRelatedCases(CONTACT_RECORD_ID, records);
        emitRelatedCases(ACCOUNT_RECORD_ID, records);
        await flushPromises();
        element.recordId = nextId;
        getRecord.emit({ ...createCaseRecord({ caseNumber: 'NEXT', subject: '移動後の最新件名' }), id: nextId });
        await flushPromises();
        const tab = element.shadowRoot.querySelectorAll('lightning-tab')[tabIndex];
        const tiles = getTabTiles(tab);
        expect(getTabText(tab)).toContain('移動後の最新件名');
        const current = tiles.find(tile => tile.querySelector('lightning-badge'));
        expect(getTileCaseNumber(current)).toBe('NEXT');
        expect(getTileCaseLink(current)).toBeNull();
        expect(getTileCaseLink(tiles.find(tile => getTileCaseNumber(tile) === '00001000'))).not.toBeNull();
    });

    it('関連先を変更しない件名更新でも保持した一覧の現在ケースを更新する', async () => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        emitRelatedCases(CONTACT_RECORD_ID, []);
        await flushPromises();
        getRecord.emit(createCaseRecord({ subject: '変更後の件名' }));
        await flushPromises();
        const tab = element.shadowRoot.querySelectorAll('lightning-tab')[0];
        expect(getTabText(tab)).toContain('変更後の件名');
        expect(getTabText(tab)).not.toContain('現在の問い合わせ');
    });


    it.each(['Account', 'Contact'])('関連する%sのURL生成失敗を表示し、復旧時に解除する', async (type) => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        const row = createRelatedCase({ id: '500000000000002AAA', caseNumber: 'CASE-URL' });
        mockGenerateUrl.mockImplementation(page => (page.attributes.objectApiName === type
            ? Promise.reject(new Error('offline')) : Promise.resolve('/record')));
        emitRelatedCases(CONTACT_RECORD_ID, [row]);
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).not.toBeNull();
        expect(getTabText(element.shadowRoot.querySelector('lightning-tab'))).toContain('CASE-URL');
        mockGenerateUrl.mockResolvedValue('/record');
        emitRelatedCases(CONTACT_RECORD_ID, [row]);
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
    });

    it('同じケースを再取得した後に届く古いURL生成エラーを無視する', async () => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        const row = createRelatedCase({ id: '500000000000002AAA', caseNumber: 'CASE-URL' });
        let fail;
        const pending = new Promise((resolve, reject) => { fail = reject; });
        mockGenerateUrl.mockImplementation(page => (page.attributes.objectApiName === 'Case'
            ? pending : Promise.resolve('/record')));
        emitRelatedCases(CONTACT_RECORD_ID, [row]);
        await flushPromises();
        mockGenerateUrl.mockResolvedValue('/record');
        emitRelatedCases(CONTACT_RECORD_ID, [row]);
        await flushPromises();
        fail(new Error('offline'));
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
    });
});

describe('処理場所付きエラー表示', () => {
    afterEach(() => {
        document.body.replaceChildren();
        jest.restoreAllMocks();
    });
    it('取得失敗の案内と診断の処理位置を表示する', async () => {
        const log = jest.spyOn(console, 'error').mockImplementation(() => {});

        const element = createElement('c-caseRelatedCaseList', { is: CaseRelatedCaseList });
        document.body.appendChild(element);
        await Promise.resolve();
        getRecord.error({ message: 'private-value' });
        await flushPromises();
        const alert = element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])');
        expect(alert.textContent).toContain('関連する問い合わせを読み込めませんでした。');
        expect(element.shadowRoot.querySelector('lightning-tabset')).toBeNull();
        const panel = element.shadowRoot.querySelector('[data-client-error]');
        expect(panel.textContent).toContain('caseRelatedCaseList.js / wiredCase');
        expect(JSON.stringify(log.mock.calls)).not.toContain('private-value');
        expect(panel.querySelector('button, lightning-button, lightning-button-icon')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-client-error-dismiss]')).toBeNull();
        expect(element.isConnected).toBe(true);
        await expect(element).toBeAccessible();
    });
});
