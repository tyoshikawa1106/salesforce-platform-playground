import { createElement } from 'lwc';
import { getRecord } from 'lightning/uiRecordApi';
import { getRelatedListCount } from 'lightning/uiRelatedListApi';
import CaseContactProfile from 'c/caseContactProfile';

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
const CASE_ACCOUNT_RECORD_ID = '001000000000001AAA';

/**
 * 保留中の Promise の完了を待つ
 */
const flushPromises = async () => {
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
};

/**
 * テスト対象のコンポーネントを生成する
 */
const createComponent = () => {
    const element = createElement('c-case-contact-profile', {
        is: CaseContactProfile
    });
    element.recordId = CASE_RECORD_ID;
    document.body.appendChild(element);
    return element;
};

/**
 * ケースの件数を通知する
 */
const emitCaseCount = (parentRecordId, count, hasMore = false) => {
    getRelatedListCount.emit(
        { count, hasMore },
        (config) =>
            config.parentRecordId === parentRecordId &&
            config.relatedListId === 'Cases' &&
            config.maxCount === 1999
    );
};

/**
 * テスト用のケースを生成する
 */
const createCaseRecord = ({
    contactId = CONTACT_RECORD_ID,
    contactName = '山田 太郎',
    contactEmail = 'taro@example.com',
    contactPhone = '03-1234-5678',
    contactMobilePhone = '090-1234-5678',
    contactFax = '03-1234-5679',
    caseAccountId = CASE_ACCOUNT_RECORD_ID,
    caseCompanyName = 'ケース取引先株式会社',
    caseWebsite = 'https://case-account.example.com',
    contactAccountId = caseAccountId,
    contactCompanyName = '取引先責任者取引先株式会社',
    contactWebsite = 'https://contact-account.example.com',
    department = 'カスタマーサクセス部',
    title = '部長',
    suppliedName = 'Web 山田',
    suppliedEmail = 'web@example.com',
    suppliedPhone = '06-1234-5678',
    suppliedCompany = 'Web サンプル株式会社'
} = {}) => ({
    apiName: 'Case',
    fields: {
        ContactId: { value: contactId },
        AccountId: { value: caseAccountId },
        Account: {
            value: caseAccountId
                ? {
                      apiName: 'Account',
                      fields: {
                          Name: { value: caseCompanyName },
                          Website: { value: caseWebsite }
                      }
                  }
                : null
        },
        SuppliedName: { value: suppliedName },
        SuppliedEmail: { value: suppliedEmail },
        SuppliedPhone: { value: suppliedPhone },
        SuppliedCompany: { value: suppliedCompany },
        Contact: {
            value: contactId
                ? {
                      apiName: 'Contact',
                      fields: {
                          Name: { value: contactName },
                          Email: { value: contactEmail },
                          Phone: { value: contactPhone },
                          MobilePhone: { value: contactMobilePhone },
                          Fax: { value: contactFax },
                          Department: { value: department },
                          Title: { value: title },
                          AccountId: { value: contactAccountId },
                          Account: {
                              value: contactAccountId
                                  ? {
                                        apiName: 'Account',
                                        fields: {
                                            Name: { value: contactCompanyName },
                                            Website: { value: contactWebsite }
                                        }
                                    }
                                  : null
                          }
                      }
                  }
                : null
        }
    },
    id: CASE_RECORD_ID
});

describe('c-case-contact-profile', () => {
    it.each([
        [CONTACT_RECORD_ID, CASE_ACCOUNT_RECORD_ID],
        [CASE_ACCOUNT_RECORD_ID, CONTACT_RECORD_ID]
    ])('関連先%sの診断は別の関連先が成功しても残し、同じ取得の復旧時に消す', async (failedId, otherId) => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        getRelatedListCount.emitError(
            { body: { message: '取得失敗' }, status: 500 },
            (config) => config.parentRecordId === failedId
        );
        await flushPromises();
        emitCaseCount(otherId, 0);
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).not.toBeNull();

        emitCaseCount(failedId, 0);
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
    });

    it.each([
        [CONTACT_RECORD_ID, 'contactId', 'caseAccountId'],
        [CASE_ACCOUNT_RECORD_ID, 'caseAccountId', 'contactId']
    ])('同一ケースで関連先%sを外したときだけ取得診断を消す', async (failedId, target, other) => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        getRelatedListCount.emitError(
            { body: { message: '取得失敗' }, status: 500 },
            (config) => config.parentRecordId === failedId
        );
        await flushPromises();
        getRecord.emit(createCaseRecord({ [other]: null }));
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).not.toBeNull();
        getRecord.emit(createCaseRecord({ [other]: null, [target]: null }));
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
    });

    it('同じ画面でgetRecordの取得が復旧したら診断表示を解除する', async () => {
        const element = createComponent();
        await flushPromises();
        getRecord.error({ message: '取得失敗' });
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-client-error]')).not.toBeNull();

        getRecord.emit(createCaseRecord());
        await flushPromises();
        expect(mockGenerateUrl).toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
    });

    it('ケース切替直後は旧プロフィールとリンクを表示しない', async () => {
        const element = createComponent();
        getRecord.emit(createCaseRecord({contactName: 'previous-case-contact'}));
        await flushPromises();
        element.recordId = '500000000000099AAA';
        await flushPromises();
        expect(getRecord.getLastConfig().recordId).toBe(element.recordId);
        getRecord.emit(createCaseRecord({ contactName: 'previous-case-contact' }));
        await flushPromises();
        expect(element.shadowRoot.textContent).not.toContain('previous-case-contact');
        expect(element.shadowRoot.querySelector('a')).toBeNull();
        getRecord.emit({ ...createCaseRecord({ contactName: '新しい顧客' }), id: element.recordId });
        await flushPromises();
        expect(element.shadowRoot.textContent).toContain('新しい顧客');
    });

    beforeEach(() => {
        mockGenerateUrl.mockReset().mockImplementation((page) => Promise.resolve('/' + page.attributes.recordId));
    });

    it('removes old links while new parent URLs are pending and keeps them absent on failure', async () => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        expect(element.shadowRoot.querySelectorAll('a').length).toBe(2);

        let rejectUrls;
        mockGenerateUrl.mockReturnValue(new Promise((resolve, reject) => {
            rejectUrls = reject;
        }));
        getRecord.emit(createCaseRecord({
            contactId: '003000000000002AAA',
            contactName: '新しい顧客',
            caseAccountId: '001000000000002AAA',
            caseCompanyName: '新しい会社'
        }));
        await flushPromises();
        expect(element.shadowRoot.textContent).toContain('新しい顧客');
        expect(element.shadowRoot.textContent).toContain('新しい会社');
        expect(element.shadowRoot.querySelectorAll('a').length).toBe(0);

        rejectUrls(new Error('URL unavailable'));
        await flushPromises();
        expect(element.shadowRoot.querySelectorAll('a').length).toBe(0);
    });

    it('同じ親の再取得後に古いURL生成失敗で最新リンクを消さない', async () => {
        const element = createComponent();
        let fail;
        mockGenerateUrl.mockImplementationOnce(() => new Promise((resolve, reject) => {
            fail = reject;
        }));
        getRecord.emit(createCaseRecord());
        await flushPromises();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        expect(element.shadowRoot.querySelectorAll('a')).toHaveLength(2);
        fail(new Error('old'));
        await flushPromises();
        expect(element.shadowRoot.querySelectorAll('a')).toHaveLength(2);
        expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
    });

    it('片側のリンク失敗時はもう一方を維持し再取得成功で診断を消す', async () => {
        const element = createComponent();
        mockGenerateUrl.mockRejectedValueOnce(new Error('URL unavailable'));
        getRecord.emit(createCaseRecord());
        await flushPromises();
        expect(element.shadowRoot.querySelectorAll('a')).toHaveLength(1);
        expect(element.shadowRoot.querySelector('[data-client-error]')).not.toBeNull();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        expect(element.shadowRoot.querySelectorAll('a')).toHaveLength(2);
        expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
    });

    it('replaces cleared links only with the latest parent URLs', async () => {
        const element = createComponent();
        getRecord.emit(createCaseRecord());
        await flushPromises();
        const pending = [];
        mockGenerateUrl.mockImplementation((page) => new Promise((resolve) => {
            pending.push(() => resolve('/' + page.attributes.recordId));
        }));
        getRecord.emit(createCaseRecord({ contactId: '003000000000002AAA', caseAccountId: '001000000000002AAA' }));
        await flushPromises();
        expect(element.shadowRoot.querySelectorAll('a').length).toBe(0);
        pending.forEach((resolve) => resolve());
        await flushPromises();
        expect([...element.shadowRoot.querySelectorAll('a')].map((link) => link.getAttribute('href')).sort()).toEqual([
            '/001000000000002AAA', '/003000000000002AAA'
        ]);
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('renders the contact profile fields in a standard card', async () => {
        const element = createComponent();
        await flushPromises();

        expect(
            element.shadowRoot.querySelector('lightning-spinner')
        ).not.toBeNull();
        expect(element.shadowRoot.querySelector('dl')).toBeNull();

        getRecord.emit(createCaseRecord());
        await flushPromises();

        expect(element.shadowRoot.textContent).toContain('山田 太郎');
        expect(element.shadowRoot.textContent).toContain(
            'ケース取引先株式会社'
        );
        expect(element.shadowRoot.textContent).toContain(
            'カスタマーサクセス部'
        );
        expect(element.shadowRoot.textContent).not.toContain('取引先責任者取引先株式会社');
        expect(element.shadowRoot.textContent).toContain('部長');
        expect(
            element.shadowRoot.querySelector('lightning-formatted-email').value
        ).toBe('taro@example.com');
        expect(
            element.shadowRoot.querySelector('lightning-formatted-url').value
        ).toBe('https://case-account.example.com');
        expect(
            [
                ...element.shadowRoot.querySelectorAll(
                    'lightning-formatted-phone'
                )
            ].map((phone) => phone.value)
        ).toEqual([
            '03-1234-5678',
            '090-1234-5678',
            '03-1234-5679'
        ]);
        expect(element.shadowRoot.querySelector('lightning-card').iconName).toBe(
            'utility:profile_alt'
        );
        expect(element.shadowRoot.querySelector('article')).toBeNull();
        const recordLinks = [...element.shadowRoot.querySelectorAll('a')];
        const companyField = element.shadowRoot.querySelector(
            '.c-customer-card-field-full'
        );
        expect(recordLinks).toHaveLength(2);
        expect(
            recordLinks.every(
                (link) =>
                    link.target === '_blank' && link.rel === 'noopener'
            )
        ).toBe(true);
        expect(companyField.querySelector('dt').textContent).toBe('会社名');
        await expect(element).toBeAccessible();
    });

    it('renders Web-to-Case values without record links', async () => {
        const element = createComponent();

        getRecord.emit(
            createCaseRecord({
                contactId: null,
                caseAccountId: null,
                contactAccountId: null
            })
        );
        await flushPromises();

        expect(element.shadowRoot.textContent).toContain('Web 山田');
        expect(element.shadowRoot.textContent).toContain(
            'Web サンプル株式会社'
        );
        expect(
            element.shadowRoot.querySelector('lightning-formatted-email').value
        ).toBe('web@example.com');
        expect(
            element.shadowRoot.querySelector('lightning-formatted-phone').value
        ).toBe('06-1234-5678');
        expect(element.shadowRoot.querySelectorAll('a')).toHaveLength(0);
        expect(
            [
                ...element.shadowRoot.querySelectorAll(
                    '.c-customer-card-case-count'
                )
            ].map((caseCount) => caseCount.textContent.trim())
        ).toEqual(['-', '-']);
        await expect(element).toBeAccessible();
    });

    it('renders contact and account case counts', async () => {
        const element = createComponent();

        getRecord.emit(createCaseRecord());
        await flushPromises();
        emitCaseCount(CONTACT_RECORD_ID, 2);
        emitCaseCount(CASE_ACCOUNT_RECORD_ID, 5);
        await flushPromises();

        expect(element.shadowRoot.textContent).toContain(
            '顧客の問い合わせ件数'
        );
        expect(element.shadowRoot.textContent).toContain(
            '会社の問い合わせ件数'
        );
        expect(
            [
                ...element.shadowRoot.querySelectorAll(
                    'lightning-formatted-number'
                )
            ].map((caseCount) => caseCount.value)
        ).toEqual([2, 5]);
        await expect(element).toBeAccessible();
    });

    it('renders zero and an upper-bound indicator for case counts', async () => {
        const element = createComponent();

        getRecord.emit(createCaseRecord());
        await flushPromises();
        emitCaseCount(CONTACT_RECORD_ID, 1999, true);
        emitCaseCount(CASE_ACCOUNT_RECORD_ID, 0);
        await flushPromises();

        const caseCounts = [
            ...element.shadowRoot.querySelectorAll(
                '.c-customer-card-case-count'
            )
        ];
        expect(caseCounts[0].textContent.trim()).toBe('+');
        expect(caseCounts[0].querySelector('lightning-formatted-number').value).toBe(
            1999
        );
        expect(caseCounts[1].querySelector('lightning-formatted-number').value).toBe(
            0
        );
        await expect(element).toBeAccessible();
    });

    it('renders hyphens when related list counts cannot be loaded', async () => {
        const element = createComponent();

        getRecord.emit(createCaseRecord());
        await flushPromises();
        getRelatedListCount.emitError(
            { body: { message: 'Count failed' }, status: 500 },
            (config) => config.parentRecordId === CONTACT_RECORD_ID
        );
        getRelatedListCount.emitError(
            { body: { message: 'Count failed' }, status: 500 },
            (config) => config.parentRecordId === CASE_ACCOUNT_RECORD_ID
        );
        await flushPromises();

        expect(
            [
                ...element.shadowRoot.querySelectorAll(
                    '.c-customer-card-case-count'
                )
            ].map((caseCount) => caseCount.textContent.trim())
        ).toEqual(['-', '-']);
        await expect(element).toBeAccessible();
    });

    it('uses the contact account when the case has no account', async () => {
        const element = createComponent();

        getRecord.emit(
            createCaseRecord({
                caseAccountId: null,
                contactAccountId: '001000000000002AAA'
            })
        );
        await flushPromises();

        expect(element.shadowRoot.textContent).toContain(
            '取引先責任者取引先株式会社'
        );
        expect(
            element.shadowRoot.querySelector('lightning-formatted-url').value
        ).toBe('https://contact-account.example.com');
        expect(element.shadowRoot.querySelectorAll('a')).toHaveLength(2);
        await expect(element).toBeAccessible();
    });

    it('renders hyphens for unavailable optional fields', async () => {
        const element = createComponent();

        getRecord.emit(
            createCaseRecord({
                contactEmail: null,
                contactPhone: null,
                contactMobilePhone: null,
                contactFax: null,
                caseAccountId: null,
                contactAccountId: null,
                caseCompanyName: null,
                contactCompanyName: null,
                department: null,
                title: null,
                suppliedCompany: null,
                caseWebsite: null,
                contactWebsite: null
            })
        );
        await flushPromises();

        expect(element.shadowRoot.textContent.match(/-/g)).toHaveLength(10);
        await expect(element).toBeAccessible();
    });

});


describe('処理場所付きエラー表示', () => {
    afterEach(() => {
        document.body.replaceChildren();
        jest.restoreAllMocks();
    });
    it('取得失敗の案内と診断の処理位置を表示する', async () => {
        const log = jest.spyOn(console, 'error').mockImplementation(() => {});

        const element = createElement('c-caseContactProfile', { is: CaseContactProfile });
        document.body.appendChild(element);
        await Promise.resolve();
        getRecord.error({ message: 'private-value' });
        await flushPromises();
        const alert = element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])');
        expect(alert.textContent).toContain('取引先責任者のプロフィールを読み込めませんでした。');
        const panel = element.shadowRoot.querySelector('[data-client-error]');
        expect(panel.textContent).toContain('caseContactProfile.js / wiredCase');
        expect(JSON.stringify(log.mock.calls)).not.toContain('private-value');
        expect(panel.querySelector('button, lightning-button, lightning-button-icon')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-client-error-dismiss]')).toBeNull();
        expect(element.isConnected).toBe(true);
        await expect(element).toBeAccessible();
    });
});
