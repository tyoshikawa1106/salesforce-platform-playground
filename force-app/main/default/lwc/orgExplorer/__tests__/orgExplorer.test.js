import { createElement } from 'lwc';
import OrgExplorer from 'c/orgExplorer';
import OrgExplorerHierarchyModal from 'c/orgExplorerHierarchyModal';
jest.mock('c/orgExplorerHierarchyModal', () => ({ __esModule: true, default: { open: jest.fn() } }));
import getCapabilities from '@salesforce/apex/OrgExplorerController.getCapabilities';
import getPage from '@salesforce/apex/OrgExplorerController.getPage';
import searchRoles from '@salesforce/apex/OrgExplorerController.searchRoles';
import searchManagers from '@salesforce/apex/OrgExplorerController.searchManagers';
jest.mock('@salesforce/apex/OrgExplorerController.searchManagers', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/OrgExplorerController.getCapabilities', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/OrgExplorerController.getPage', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/OrgExplorerController.searchRoles', () => ({ default: jest.fn() }), { virtual: true });

/**
 * 組織図のカードは表示内容と選択状態をボタンの属性と照合する。
 */
async function checkAccessibility(element) {
    const root = element.shadowRoot;
    const diagram = root.querySelector('c-org-explorer-canvas');
    const rows = diagram?.model?.rows ?? [];
    if (rows.length === 0) {
        await expect(element).toBeAccessible();
        return;
    }

    const cards = diagram.shadowRoot.querySelectorAll('c-org-explorer-card');
    expect(cards).toHaveLength(rows.length);
    cards.forEach((card, index) => {
        const row = rows[index];
        const button = card.shadowRoot.querySelector('button');
        expect(button.type).toBe('button');
        expect(button.disabled).toBe(false);
        expect(button.querySelector('.c-name').textContent).toBe(row.label);
        expect(button.getAttribute('aria-pressed')).toBe(String(row.selected));
        const count = button.querySelector('.slds-text-body_small').textContent;
        expect(count).toBe(row.memberCountText);
        const name = [row.label, row.status, count, row.selected ? '選択中' : ''].filter(Boolean).join(' ');
        expect(button.getAttribute('aria-label')).toBe(name);
    });

    await expect(root.querySelector('header')).toBeAccessible();
    await expect(root.querySelector('.c-toolbar')).toBeAccessible();
    await expect(root.querySelector('c-org-explorer-details').closest('section')).toBeAccessible();
}

const rolePages = jest.fn();
const managerPages = jest.fn();
const mockGenerateUrl = jest.fn();
jest.mock('lightning/navigation', () => {
    const GenerateUrl = Symbol('GenerateUrl');
    /**
     * ナビゲーションをテスト用の実装に置き換える
     */
    const NavigationMixin = (Base) =>
        class extends Base {
            /**
             * テスト用の遷移先 URL を生成する
             */
            [GenerateUrl](reference) {
                return mockGenerateUrl(reference);
            }
        };
    NavigationMixin.GenerateUrl = GenerateUrl;
    return { NavigationMixin };
});
/**
 * 無効なユーザーの表示条件を変更する
 */
const changeInactive = (element) => {
    const toggle = element.shadowRoot.querySelector('[data-include-inactive]');
    toggle.checked = !toggle.checked;
    toggle.dispatchEvent(new CustomEvent('change'));
};
/**
 * 非同期処理と画面の更新を待つ
 */
const flush = () =>
    Array.from({ length: 25 }).reduce((chain) => chain.then(() => Promise.resolve()), Promise.resolve());
const user = {
    key: 'USER:self',
    recordId: 'self',
    kind: 'USER',
    label: '試験責任者',
    isActive: true,
    parentKey: '',
    titleState: 'EMPTY',
    departmentState: 'EMPTY'
};
const caps = {
    managerModeEnabled: true,
    roleModeEnabled: true,
    roleMembersEnabled: true,
    cardFieldLabels: { department: '所属組織', title: '職名', role: '割当ロール' }
};
const rootTarget = { key: 'ROLE:root', recordId: 'root', kind: 'ROLE', label: '本部', parentKey: '' };

/**
 * 上司の検索を開始して応答待ちの状態にする
 */
async function openPendingManagerLookup() {
    let resolveStructure;
    let rejectStructure;
    managerPages.mockImplementationOnce(
        () =>
            new Promise((resolve, reject) => {
                resolveStructure = resolve;
                rejectStructure = reject;
            })
    );
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    element.shadowRoot.querySelector('[data-mode="MANAGER"]').click();
    await flush();
    const lookup = element.shadowRoot.querySelector('c-org-explorer-search');
    lookup.dispatchEvent(new CustomEvent('lookupopen', { detail: { browse: true } }));
    await flush();
    return { element, lookup, resolveStructure, rejectStructure };
}
beforeEach(() => {
    getPage.mockImplementation((input) => (input.request.mode === 'MANAGER' ? managerPages(input) : rolePages(input)));
    mockGenerateUrl.mockImplementation((reference) => Promise.resolve(`/profile/${reference.attributes.recordId}`));
    getCapabilities.mockResolvedValue(caps);
    managerPages.mockResolvedValue({ nodes: [], hasMore: false });
    searchManagers.mockResolvedValue({ nodes: [], hasMore: false });
    rolePages.mockImplementation(({ request }) =>
        Promise.resolve({
            nodes:
                request.scope === 'ROLE_STRUCTURE'
                    ? [{ ...rootTarget, key: `ROLE:${request.parentId}`, recordId: request.parentId }]
                    : [],
            hasMore: false
        })
    );
    searchRoles.mockResolvedValue({ nodes: [{ recordId: 'root', label: '本部' }], hasMore: false });
});
afterEach(() => {
    while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
    jest.clearAllMocks();
    jest.useRealTimers();
});
it('ロール未選択では階層ボタンを無効にし、上司モードには表示しない', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    element.defaultRootRoleApiName = '';
    document.body.appendChild(element);
    await flush();
    expect(element.shadowRoot.querySelector('[data-role-hierarchy-toggle]').disabled).toBe(true);
    element.shadowRoot.querySelector('[data-mode="MANAGER"]').click();
    await flush();
    expect(element.shadowRoot.querySelector('[data-role-hierarchy-toggle]')).toBeNull();
});
it('再接続前のモーダル終了で新しいロール選択を解除しない', async () => {
    const child = { ...rootTarget, key: 'ROLE:child', recordId: 'child', label: '支部', parentKey: 'ROLE:root' };
    rolePages.mockResolvedValue({ nodes: [rootTarget, child], hasMore: false });
    let oldSelection;
    let newSelection;
    OrgExplorerHierarchyModal.open
        .mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    oldSelection = resolve;
                })
        )
        .mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    newSelection = resolve;
                })
        );
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    /**
     * 配下のノードを展開する
     */
    const open = () => element.shadowRoot.querySelector('[data-hierarchy-direction="children"]').click();
    open();
    element.remove();
    document.body.appendChild(element);
    await flush();
    open();
    oldSelection(child.key);
    await flush();
    expect(rolePages).not.toHaveBeenCalledWith({ request: expect.objectContaining({ parentId: 'child' }) });
    newSelection(child.key);
    await flush();
    expect(element.shadowRoot.querySelector('c-org-explorer-search').selectedTarget.targetId).toBe('child');
});

it('階層一覧で直下ロールを選択すると既存の起点・構造取得へ反映する', async () => {
    const child = { ...rootTarget, key: 'ROLE:child', recordId: 'child', label: '支部', parentKey: 'ROLE:root' };
    const grandchild = {
        ...child,
        key: 'ROLE:grandchild',
        recordId: 'grandchild',
        label: '係',
        parentKey: 'ROLE:child'
    };
    rolePages.mockResolvedValue({ nodes: [rootTarget, child, grandchild], hasMore: false });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    const toggle = element.shadowRoot.querySelector('[data-hierarchy-direction="children"]');
    expect(toggle.disabled).toBe(false);
    toggle.click();
    await flush();
    expect(OrgExplorerHierarchyModal.open).toHaveBeenCalledWith({
        size: 'small',
        label: '本部',
        hierarchy: expect.objectContaining({
            rootLabel: '本部',
            children: [expect.objectContaining({ key: 'ROLE:child' })]
        })
    });
    await checkAccessibility(element);
    OrgExplorerHierarchyModal.open.mockResolvedValueOnce('ROLE:child');
    toggle.click();
    await flush();
    expect(element.shadowRoot.querySelector('c-org-explorer-search').selectedTarget).toMatchObject({
        targetId: 'child',
        label: '支部'
    });
    expect(rolePages).toHaveBeenLastCalledWith({
        request: expect.objectContaining({ parentId: 'child', scope: 'ROLE_STRUCTURE' })
    });
    OrgExplorerHierarchyModal.open.mockResolvedValueOnce(undefined);
    toggle.click();
    await flush();
    expect(element.shadowRoot.querySelector('c-org-explorer-search').selectedTarget.targetId).toBe('child');
});

it('表示起点の外にある直属の親ロールを上位候補から選択できる', async () => {
    const parent = { ...rootTarget, key: 'ROLE:parent', recordId: 'parent', label: '上位本部' };
    const root = { ...rootTarget, parentKey: parent.key };
    rolePages.mockResolvedValue({ nodes: [parent, root], hasMore: false });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(element.shadowRoot.querySelector('c-org-explorer-canvas').model.rows.map((row) => row.key)).not.toContain(
        parent.key
    );
    OrgExplorerHierarchyModal.open.mockResolvedValueOnce(parent.key);
    element.shadowRoot.querySelector('[data-hierarchy-direction="parent"]').click();
    await flush();
    expect(OrgExplorerHierarchyModal.open).toHaveBeenCalledWith(
        expect.objectContaining({
            hierarchy: expect.objectContaining({
                listLabel: '上位ロール',
                children: [expect.objectContaining({ key: parent.key })]
            })
        })
    );
    expect(element.shadowRoot.querySelector('c-org-explorer-search').selectedTarget.targetId).toBe('parent');
});
it('メンバー見出しのロールを表示起点へ切り替え、同じ起点では無効にする', async () => {
    const child = { ...rootTarget, key: 'ROLE:child', recordId: 'child', label: '支部', parentKey: 'ROLE:root' };
    rolePages.mockResolvedValue({ nodes: [rootTarget, child], hasMore: false });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(element.shadowRoot.querySelector('lightning-button[slot="actions"]')).toBeNull();
    element.shadowRoot
        .querySelector('c-org-explorer-canvas')
        .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: child.key } }));
    await flush();
    const button = element.shadowRoot.querySelector('lightning-button[slot="actions"]');
    expect(button.label).toBe('このロールを中心に表示');
    expect(button.disabled).toBe(false);
    button.click();
    await flush();
    expect(element.shadowRoot.querySelector('c-org-explorer-search').selectedTarget.targetId).toBe('child');
    expect(rolePages).toHaveBeenLastCalledWith({
        request: expect.objectContaining({ parentId: 'child', scope: 'ROLE_STRUCTURE' })
    });
    element.shadowRoot
        .querySelector('c-org-explorer-canvas')
        .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: child.key } }));
    await flush();
    expect(element.shadowRoot.querySelector('lightning-button[slot="actions"]').disabled).toBe(true);
    await checkAccessibility(element);
});
it('指定した起点から始め、初期表示は有効ユーザーに絞り、チェックすると無効ユーザーも含める', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(getCapabilities).toHaveBeenCalledWith({ request: expect.any(String) });
    expect(rolePages).toHaveBeenCalledWith({
        request: expect.objectContaining({ includeInactive: false, scope: 'ROLE_STRUCTURE', parentId: 'root' })
    });
    const toggle = element.shadowRoot.querySelector('[data-include-inactive]');
    expect(toggle.checked).toBe(false);
    changeInactive(element);
    await flush();
    expect(rolePages).toHaveBeenLastCalledWith({ request: expect.objectContaining({ includeInactive: true }) });
    expect(element.shadowRoot.querySelector('.c-controls button').dataset.mode).toBe('ROLE');
    expect(element.shadowRoot.querySelector('[data-mode="ROLE"]').getAttribute('aria-pressed')).toBe('true');
    const toolbar = element.shadowRoot.querySelector('.c-chart .c-toolbar');
    expect(toolbar.querySelector('[data-action="fit"]')).not.toBeNull();
    expect(toolbar.querySelector('.c-role-lookup c-org-explorer-search')).not.toBeNull();
    expect(element.shadowRoot.querySelector('main > .search')).toBeNull();
    expect(element.shadowRoot.querySelector('c-org-explorer-details').targetLabel).toBe('');
    await checkAccessibility(element);
});
it('サーバー失敗を表示し、前の人物の詳細で補わない', async () => {
    getCapabilities.mockRejectedValue({
        body: { message: '参照権限が必要です。システム管理者にお問い合わせください。' }
    });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
        '参照権限'
    );
    expect(element.shadowRoot.querySelector('c-org-explorer-details').targetLabel).toBe('');
    expect(rolePages).not.toHaveBeenCalled();
});
it('候補の選択で指定した部分木へ自動で表示を切り替える', async () => {
    jest.useFakeTimers();
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    const search = element.shadowRoot.querySelector('c-org-explorer-search');
    search.dispatchEvent(new CustomEvent('searchchange', { detail: { value: '営業' } }));
    searchRoles.mockResolvedValue({ nodes: [{ recordId: 'sales', label: '営業部' }], hasMore: false });
    jest.advanceTimersByTime(300);
    await flush();
    search.dispatchEvent(new CustomEvent('targetpick', { detail: { targetId: 'sales' } }));
    await flush();
    const rows = element.shadowRoot.querySelector('c-org-explorer-canvas').model.rows;
    expect(rows.map((row) => row.key)).toEqual(['ROLE:sales']);
    expect(rows[0].depth).toBe(0);
    expect(rolePages).toHaveBeenLastCalledWith({
        request: expect.objectContaining({ scope: 'ROLE_STRUCTURE', parentId: 'sales' })
    });
    expect(rolePages.mock.calls.some(([input]) => input.request.scope === 'ROLE_ROOTS')).toBe(false);
});
it('表示条件変更前の遅延応答を反映しない', async () => {
    let resolveOld;
    rolePages.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                resolveOld = resolve;
            })
    );
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(element.shadowRoot.querySelectorAll('lightning-spinner')).toHaveLength(1);
    expect(element.shadowRoot.querySelector('header lightning-spinner').alternativeText).toBe('読み込み中…');
    changeInactive(element);
    await flush();
    expect(rolePages).toHaveBeenLastCalledWith({
        request: expect.objectContaining({ mode: 'ROLE', scope: 'ROLE_STRUCTURE', includeInactive: true })
    });
    resolveOld({ hasMore: false, nodes: [{ ...user, label: '古い対象' }] });
    await flush();
    expect(
        element.shadowRoot.querySelector('c-org-explorer-canvas').model.rows.some((row) => row.label === '古い対象')
    ).toBe(false);
});
it('表示条件を繰り返し変えても送信中のAPIは二つまでに抑える', async () => {
    let active = 0;
    let maximum = 0;
    const pending = [];
    rolePages.mockImplementation(({ request }) => {
        active += 1;
        maximum = Math.max(maximum, active);
        return new Promise((resolve) =>
            pending.push(() => {
                active -= 1;
                resolve(
                    request.scope === 'ROLE_STRUCTURE'
                        ? { nodes: [rootTarget], hasMore: false }
                        : { nodes: [], hasMore: false }
                );
            })
        );
    });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    changeInactive(element);
    await flush();
    changeInactive(element);
    await flush();
    expect(pending).toHaveLength(2);
    expect(maximum).toBe(2);
    pending.shift()();
    await flush();
    expect(maximum).toBeLessThanOrEqual(2);
    pending.shift()();
    await flush();
    while (pending.length) pending.shift()();
    await flush();
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])')).toBeNull();
});

it('トグル変更でも適用した起点を維持し、ロール候補を再検索しない', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    changeInactive(element);
    await flush();
    expect(searchRoles).toHaveBeenCalledTimes(1);
    expect(rolePages).toHaveBeenLastCalledWith({
        request: expect.objectContaining({ parentId: 'root', includeInactive: true })
    });
    expect(element.shadowRoot.querySelector('[title="更新"]')).toBeNull();
});
it('取得中はスピナーを表示し、取得完了で消す', async () => {
    let resolvePage;
    rolePages.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                resolvePage = resolve;
            })
    );
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(element.shadowRoot.querySelector('header lightning-spinner')).not.toBeNull();
    resolvePage({ nodes: [], hasMore: false });
    await flush();
    expect(element.shadowRoot.querySelector('header lightning-spinner')).toBeNull();
});
it('初期表示は全ロールだけを展開し、選択ロールのユーザーを前後ページで取得する', async () => {
    const root = { key: 'ROLE:root', recordId: 'root', kind: 'ROLE', label: '本部', parentKey: '' };
    const child = { key: 'ROLE:child', recordId: 'child', kind: 'ROLE', label: '営業部', parentKey: root.key };
    const first = { ...user, key: 'USER:first', recordId: 'first', parentKey: child.key };
    const second = { ...user, key: 'USER:second', recordId: 'second', parentKey: child.key };
    rolePages.mockImplementation(({ request }) => {
        let response = { nodes: [], hasMore: false };

        if (request.scope === 'ROLE_STRUCTURE') {
            response.nodes = [root, child];
            response.memberCounts = { child: 51 };
        }
        if (request.scope === 'ROLE_MEMBERS' && request.parentId === 'child') {
            response = request.startIndex
                ? { nodes: [second], hasMore: false, paginationCursor: { token: 'members' }, nextIndex: 52 }
                : { nodes: [first], hasMore: true, paginationCursor: { token: 'members' }, nextIndex: 51 };
            response.memberTotalCount = 51;
        }
        return Promise.resolve(response);
    });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await Array.from({ length: 10 }).reduce((chain) => chain.then(flush), Promise.resolve());
    expect(element.shadowRoot.querySelector('c-org-explorer-canvas').model.rows.map((row) => row.key)).toEqual([
        root.key,
        child.key
    ]);
    expect(rolePages.mock.calls.some(([input]) => input.request.scope === 'ROLE_MEMBERS')).toBe(false);
    expect(element.shadowRoot.querySelector('[data-member-pagination]')).toBeNull();
    element.shadowRoot
        .querySelector('c-org-explorer-canvas')
        .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: child.key } }));
    await flush();
    expect(element.shadowRoot.querySelector('c-org-explorer-details').rows[0].label).toContain(first.label);
    expect(element.shadowRoot.querySelector('[data-member-pagination] span').textContent).toBe('1 / 2ページ');
    expect(element.shadowRoot.querySelector('c-org-explorer-details').rowNumberOffset).toBe(0);
    element.shadowRoot.querySelector('[data-direction="next"]').click();
    await flush();
    expect(rolePages).toHaveBeenCalledWith({
        request: expect.objectContaining({
            scope: 'ROLE_MEMBERS',
            parentId: 'child',
            paginationCursor: { token: 'members' },
            startIndex: 51
        })
    });
    expect(element.shadowRoot.querySelector('c-org-explorer-details').rows[0].label).toContain(second.label);
    expect(element.shadowRoot.querySelector('c-org-explorer-details').rowNumberOffset).toBe(51);
    expect(element.shadowRoot.querySelector('[data-member-pagination] span').textContent).toBe('2 / 2ページ');
    const countBeforeSameSelection = rolePages.mock.calls.length;
    element.shadowRoot
        .querySelector('c-org-explorer-canvas')
        .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: child.key } }));
    await flush();
    expect(rolePages).toHaveBeenCalledTimes(countBeforeSameSelection);
    expect(element.shadowRoot.querySelector('[data-member-pagination] span').textContent).toBe('2 / 2ページ');
    element.shadowRoot.querySelector('[data-direction="previous"]').click();
    await flush();
    expect(rolePages).toHaveBeenLastCalledWith({
        request: expect.objectContaining({
            scope: 'ROLE_MEMBERS',
            parentId: 'child',
            startIndex: 0,
            paginationCursor: { token: 'members' }
        })
    });
    expect(element.shadowRoot.querySelector('c-org-explorer-canvas').model.rows).toHaveLength(2);
    expect(element.shadowRoot.querySelector('c-org-explorer-details').rowNumberOffset).toBe(0);
    expect(element.shadowRoot.querySelector('header lightning-spinner')).toBeNull();
    element.shadowRoot
        .querySelector('c-org-explorer-canvas')
        .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: root.key } }));
    await flush();
    expect(element.shadowRoot.querySelector('c-org-explorer-details').rows).toEqual([]);
    expect(element.shadowRoot.querySelector('[data-member-pagination]')).toBeNull();
    expect(element.shadowRoot.querySelector('[data-direction]')).toBeNull();
    await checkAccessibility(element);
});

it('200件を超えるロールも表示モデルから除外しない', async () => {
    const roots = Array.from({ length: 200 }, (_, index) => ({
        key: `ROLE:r${index}`,
        recordId: `r${index}`,
        kind: 'ROLE',
        label: `部門${index}`,
        parentKey: 'ROLE:root'
    }));
    rolePages.mockImplementation(({ request }) => {
        if (request.scope !== 'ROLE_STRUCTURE') return Promise.resolve({ nodes: [], hasMore: false });
        const start = Number(request.cursor || 0);
        const end = Math.min(roots.length, start + 1000);
        return Promise.resolve({
            nodes: [rootTarget, ...roots.slice(start, end)],
            hasMore: end < roots.length,
            nextCursor: end < roots.length ? String(end) : ''
        });
    });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(element.shadowRoot.querySelector('c-org-explorer-canvas').model.rows).toHaveLength(201);
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])')).toBeNull();
});
it.each(['', '   ', null, undefined])('初期ロール設定が空なら照会せず全ロールを表示する: %s', async (setting) => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    element.defaultRootRoleApiName = setting;
    document.body.appendChild(element);
    await flush();
    expect(searchRoles).not.toHaveBeenCalled();
    expect(rolePages).toHaveBeenCalledWith({
        request: expect.objectContaining({ parentId: null, scope: 'ROLE_STRUCTURE' })
    });
    expect(element.shadowRoot.querySelector('c-org-explorer-search').selectedTarget).toBeNull();
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])')).toBeNull();
    await checkAccessibility(element);
});
it('初期ロールが見つからなければ空欄で全ロールを表示し、再取得でも初期値を再照会しない', async () => {
    searchRoles.mockResolvedValue({ nodes: [], hasMore: false });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(rolePages).toHaveBeenCalledWith({ request: expect.objectContaining({ parentId: null }) });
    expect(element.shadowRoot.querySelector('c-org-explorer-search').selectedTarget).toBeNull();
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])')).toBeNull();
    changeInactive(element);
    await flush();
    expect(searchRoles).toHaveBeenCalledTimes(1);
});
it('初期ロールはAPI名の前後空白を除いて解決する', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    element.defaultRootRoleApiName = '  ExampleCompany  ';
    document.body.appendChild(element);
    await flush();
    expect(searchRoles).toHaveBeenCalledWith({
        request: expect.objectContaining({ developerName: 'ExampleCompany', term: '' })
    });
    expect(rolePages).toHaveBeenCalledWith({ request: expect.objectContaining({ parentId: 'root' }) });
});
it('初期ロールの照会失敗では全ロール取得へ進まずエラーを表示する', async () => {
    searchRoles.mockRejectedValue({ body: { message: '初期ロールの照会に失敗しました。' } });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(rolePages).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
        '照会に失敗'
    );
});
it('ズーム操作を表示し、等倍ボタンをキャンバスへ接続する', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(
        [...element.shadowRoot.querySelectorAll('.c-zoom [data-action]')].map(
            (button) => button.label || button.alternativeText
        )
    ).toEqual(['縮小', '拡大', '100%', '全体を表示']);
    const canvas = element.shadowRoot.querySelector('c-org-explorer-canvas');
    const reset = jest.spyOn(canvas, 'resetZoom');
    element.shadowRoot.querySelector('[data-action="reset"]').click();
    expect(reset).toHaveBeenCalledTimes(1);
});
it('未確定の名称では表示を切り替えず、選択必須エラーを出さない', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(searchRoles).toHaveBeenCalledWith({
        request: expect.objectContaining({ developerName: 'SampleCompany', term: '' })
    });
    const search = element.shadowRoot.querySelector('c-org-explorer-search');
    const calls = rolePages.mock.calls.length;
    search.dispatchEvent(new CustomEvent('searchchange', { detail: { value: '営業' } }));
    await flush();
    expect(rolePages).toHaveBeenCalledTimes(calls);
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])')).toBeNull();
});
it('入力変更後に完了した旧ロール候補を表示しない', async () => {
    jest.useFakeTimers();
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    let resolveOld;
    searchRoles.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                resolveOld = resolve;
            })
    );
    const search = element.shadowRoot.querySelector('c-org-explorer-search');
    search.dispatchEvent(new CustomEvent('searchchange', { detail: { value: '営業' } }));
    jest.advanceTimersByTime(300);
    await flush();
    search.dispatchEvent(new CustomEvent('searchchange', { detail: { value: '経理' } }));
    searchRoles.mockResolvedValue({ nodes: [{ recordId: 'accounting', label: '経理部' }], hasMore: false });
    jest.advanceTimersByTime(300);
    await flush();
    resolveOld({ nodes: [{ recordId: 'sales', label: '営業部' }], hasMore: false });
    await flush();
    expect(search.results.map((item) => item.targetId)).toEqual(['accounting']);
    expect(search.loading).toBe(false);
});
it('候補選択後に起点が参照できなくなった場合は配下を取得しない', async () => {
    rolePages.mockRejectedValue({ body: { message: '対象を表示できません。' } });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(rolePages).toHaveBeenCalledTimes(1);
    expect(element.shadowRoot.querySelector('c-org-explorer-canvas').model.rows).toHaveLength(0);
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
        '対象を表示できません'
    );
});
it('表示条件変更時に前の候補上限の案内を残さない', async () => {
    jest.useFakeTimers();
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    searchRoles.mockResolvedValue({ nodes: [{ recordId: 'sales', label: '営業部' }], hasMore: true });
    const search = element.shadowRoot.querySelector('c-org-explorer-search');
    search.dispatchEvent(new CustomEvent('searchchange', { detail: { value: '営業' } }));
    jest.advanceTimersByTime(300);
    await flush();
    expect(search.hasMore).toBe(true);
    changeInactive(element);
    await flush();
    expect(search.hasMore).toBe(false);
    expect(search.results).toEqual([]);
});
it('未入力で開くと最上位の候補だけを一回取得する', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    searchRoles.mockResolvedValue({
        nodes: [
            { recordId: 'company', label: '会社' },
            { recordId: 'ceo', label: 'CEO' }
        ],
        hasMore: false
    });
    const search = element.shadowRoot.querySelector('c-org-explorer-search');
    search.dispatchEvent(new CustomEvent('lookupopen', { detail: { browse: true } }));
    await Array.from({ length: 5 }).reduce((chain) => chain.then(flush), Promise.resolve());
    expect(search.results.map((item) => item.targetId)).toEqual(['company', 'ceo']);
    expect(searchRoles).toHaveBeenLastCalledWith({
        request: expect.objectContaining({ term: '' })
    });
    expect(searchRoles).toHaveBeenCalledTimes(2);
});
it('一文字目から前方一致で候補を取得する', async () => {
    jest.useFakeTimers();
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    searchRoles.mockResolvedValue({ nodes: [{ recordId: 'sales', label: '営業部' }], hasMore: false });
    const search = element.shadowRoot.querySelector('c-org-explorer-search');
    search.dispatchEvent(new CustomEvent('searchchange', { detail: { value: '営' } }));
    jest.advanceTimersByTime(300);
    await flush();
    expect(searchRoles).toHaveBeenLastCalledWith({ request: expect.objectContaining({ term: '営' }) });
    expect(search.results[0].targetId).toBe('sales');
});

it('ハイライトは初期オフで、再取得せずにオンとオフを切り替える', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    const toggle = element.shadowRoot.querySelector('[data-include-inactive]').nextElementSibling;
    const canvas = element.shadowRoot.querySelector('.c-canvas');
    expect(toggle.label).toBe('ハイライト');
    expect(toggle.checked).toBe(false);
    const calls = rolePages.mock.calls.length;
    const changeHighlight = async (checked) => {
        toggle.checked = checked;
        toggle.dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(canvas.dataset.highlight).toBe(String(checked));
        expect(rolePages).toHaveBeenCalledTimes(calls);
    };
    await changeHighlight(true);
    await changeHighlight(false);
    await checkAccessibility(element);
});

it('ロールの全階層を一回で取得してキャンバスへ渡す', async () => {
    const chain = Array.from({ length: 3 }, (_, i) => ({
        ...rootTarget,
        key: `ROLE:chain${i}`,
        recordId: `chain${i}`,
        label: `階層${i}`,
        parentKey: i === 0 ? '' : `ROLE:chain${i - 1}`
    }));
    searchRoles.mockResolvedValue({ nodes: [{ recordId: 'chain0', label: '階層0' }], hasMore: false });
    rolePages.mockResolvedValue({ nodes: chain, memberCounts: { chain0: 8 }, hasMore: false });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    const outline = element.shadowRoot.querySelector('c-org-explorer-canvas');
    expect(outline.model.rows).toHaveLength(3);
    expect(outline.model.rows[0].memberCountText).toBe('メンバー 8人');
    expect(rolePages).toHaveBeenCalledTimes(1);
    expect(element.shadowRoot.querySelector('c-org-explorer-outline')).toBeNull();
});
it('1000件境界を自動取得し、後のページにある起点へ接続して別の枝を除外する', async () => {
    let finish;
    const children = Array.from({ length: 1000 }, (_, i) => ({
        ...rootTarget,
        key: `ROLE:bulk${i}`,
        recordId: `bulk${i}`,
        parentKey: 'ROLE:root'
    }));
    rolePages
        .mockResolvedValueOnce({ nodes: children, hasMore: true, nextCursor: 'structure-next' })
        .mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    finish = resolve;
                })
        );
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(element.shadowRoot.querySelector('c-org-explorer-canvas').model.rows).toHaveLength(0);
    finish({ nodes: [rootTarget, { ...rootTarget, key: 'ROLE:outside', recordId: 'outside' }], hasMore: false });
    await flush();
    expect(rolePages).toHaveBeenCalledTimes(2);
    expect(rolePages).toHaveBeenLastCalledWith({
        request: expect.objectContaining({ scope: 'ROLE_STRUCTURE', cursor: 'structure-next' })
    });
    const rows = element.shadowRoot.querySelector('c-org-explorer-canvas').model.rows;
    expect(rows).toHaveLength(1001);
    expect(rows.some((row) => row.key === 'ROLE:outside')).toBe(false);
});
it('不正な構造カーソルを繰り返し取得しない', async () => {
    rolePages.mockResolvedValue({ nodes: [rootTarget], hasMore: true, nextCursor: 'repeat' });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(rolePages).toHaveBeenCalledTimes(2);
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
        '取得位置が不正'
    );
});

it('上司構造の不正な継続位置をロールと案内しない', async () => {
    managerPages.mockResolvedValue({ nodes: [user], hasMore: true, nextCursor: 'repeat' });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    element.shadowRoot.querySelector('[data-mode="MANAGER"]').click();
    await flush();
    expect(managerPages).toHaveBeenCalledTimes(2);
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
        '階層構造の続きの取得位置が不正'
    );
});

it.each(['ROLE', 'MANAGER'])('選択した表示対象が構造に存在しなければモードに合う案内を表示する: %s', async (mode) => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    if (mode === 'MANAGER') {
        element.shadowRoot.querySelector('[data-mode="MANAGER"]').click();
        await flush();
        searchManagers.mockResolvedValue({ nodes: [user], hasMore: false });
    } else {
        rolePages.mockResolvedValue({ nodes: [], hasMore: false });
    }
    const lookup = element.shadowRoot.querySelector('c-org-explorer-search');
    lookup.dispatchEvent(new CustomEvent('lookupopen', { detail: { browse: mode === 'ROLE' } }));
    if (mode === 'MANAGER') {
        // 氏名検索で選択した上司が、詳細取得時には見つからないケース
        lookup.term = '試験';
        lookup.dispatchEvent(new CustomEvent('searchchange', { detail: { value: '試験' } }));
        lookup.dispatchEvent(new CustomEvent('lookupopen'));
    }
    await flush();
    lookup.dispatchEvent(new CustomEvent('targetpick', { detail: { targetId: mode === 'ROLE' ? 'root' : 'self' } }));
    await flush();
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
        mode === 'MANAGER' ? '指定した上司を表示できません' : '指定したロールを表示できません'
    );
    await checkAccessibility(element);
});

it('空の起点で全ロールをページ取得し、表示条件変更でも全体検索を維持する', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    const other = { ...rootTarget, key: 'ROLE:other', recordId: 'other', label: '別会社', parentKey: '' };
    const child = { ...rootTarget, key: 'ROLE:child', recordId: 'child', label: '部門', parentKey: rootTarget.key };
    rolePages.mockImplementation(({ request }) =>
        Promise.resolve({
            nodes: request.cursor ? [other, child] : [rootTarget],
            hasMore: !request.cursor,
            nextCursor: request.cursor ? '' : 'all-next'
        })
    );
    const search = element.shadowRoot.querySelector('c-org-explorer-search');
    search.dispatchEvent(new CustomEvent('searchchange', { detail: { value: '  ' } }));
    await flush();
    expect(rolePages).toHaveBeenLastCalledWith({
        request: expect.objectContaining({ scope: 'ROLE_STRUCTURE', parentId: null, cursor: 'all-next' })
    });
    const rows = element.shadowRoot.querySelector('c-org-explorer-canvas').model.rows;
    expect(rows.map((row) => row.key)).toEqual(expect.arrayContaining([rootTarget.key, other.key, child.key]));
    expect(rows.find((row) => row.key === other.key).depth).toBe(0);
    expect(rows.find((row) => row.key === child.key).depth).toBe(1);
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])')).toBeNull();
    changeInactive(element);
    await flush();
    expect(rolePages).toHaveBeenLastCalledWith({
        request: expect.objectContaining({ parentId: null, includeInactive: true })
    });
});

it('候補選択の直後に解除した場合、遅れて届いた選択範囲で全体表示を上書きしない', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    const search = element.shadowRoot.querySelector('c-org-explorer-search');
    searchRoles.mockResolvedValue({ nodes: [{ recordId: 'sales', label: '営業部' }], hasMore: false });
    search.dispatchEvent(new CustomEvent('lookupopen', { detail: { browse: true } }));
    await flush();
    let resolveSelected;
    const other = { ...rootTarget, key: 'ROLE:other', recordId: 'other', label: '別会社' };
    rolePages.mockImplementation(({ request }) => {
        if (request.parentId === 'sales') {
            return new Promise((resolve) => {
                resolveSelected = resolve;
            });
        }
        return Promise.resolve({ nodes: [rootTarget, other], hasMore: false });
    });
    search.dispatchEvent(new CustomEvent('targetpick', { detail: { targetId: 'sales' } }));
    await flush();
    expect(resolveSelected).toBeDefined();
    search.dispatchEvent(new CustomEvent('searchchange', { detail: { value: '' } }));
    await flush();
    /**
     * 表示中のノードのキーを取得する
     */
    const currentKeys = () =>
        element.shadowRoot.querySelector('c-org-explorer-canvas').model.rows.map((row) => row.key);
    expect(currentKeys()).toEqual([rootTarget.key, other.key]);
    resolveSelected({ nodes: [{ ...rootTarget, key: 'ROLE:sales', recordId: 'sales' }], hasMore: false });
    await flush();
    expect(currentKeys()).toEqual([rootTarget.key, other.key]);
    expect(search.selectedTarget).toBeNull();
});

it('上司に切り替えて構造とメンバーを取得しロールの起点を復元する', async () => {
    const manager = {
        ...user,
        recordId: 'boss',
        key: 'USER:boss',
        label: '営業統括',
        title: '部長',
        titleState: 'VALUE'
    };
    const child = { ...user, recordId: 'child-manager', key: 'USER:child-manager', parentKey: manager.key };
    managerPages.mockImplementation(({ request }) =>
        Promise.resolve(
            request.scope === 'MANAGER_STRUCTURE'
                ? {
                      nodes: [manager, child],
                      memberCounts: { boss: 12, 'child-manager': 3 },
                      hasMore: false
                  }
                : {
                      nodes: [{ ...user, profileName: '標準ユーザー', roleName: '営業担当' }],
                      memberColumns: ['label', 'profileName', 'roleName'],
                      memberColumnLabels: { label: '氏名' },
                      hasMore: false
                  }
        )
    );
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    element.shadowRoot.querySelector('[data-mode="MANAGER"]').click();
    await flush();
    const canvas = element.shadowRoot.querySelector('c-org-explorer-canvas');
    expect(canvas.model.rows).toHaveLength(2);
    expect(canvas.model.rows[0].memberCountText).toBe('メンバー 12人');
    expect(canvas.model.rows[0].departmentLabel).toBe('所属組織');
    expect(canvas.model.rows[0].titleLabel).toBe('職名');
    expect(canvas.model.rows[0].roleLabel).toBe('割当ロール');
    expect(element.shadowRoot.querySelector('[data-mode="MANAGER"]').getAttribute('aria-pressed')).toBe('true');
    canvas.dispatchEvent(new CustomEvent('nodeselect', { detail: { key: manager.key } }));
    await flush();
    expect(managerPages).toHaveBeenLastCalledWith({
        request: expect.objectContaining({ scope: 'MANAGER_MEMBERS', parentId: 'boss', mode: 'MANAGER' })
    });
    expect(getPage).toHaveBeenLastCalledWith({
        request: expect.objectContaining({ scope: 'MANAGER_MEMBERS', parentId: 'boss', mode: 'MANAGER' })
    });
    expect(element.shadowRoot.querySelector('c-org-explorer-details').mode).toBe('MANAGER');
    expect(element.shadowRoot.querySelector('c-org-explorer-details').targetLabel).toBe('営業統括・部長');
    const details = element.shadowRoot.querySelector('c-org-explorer-details');
    expect(details.rows).toHaveLength(1);
    expect(details.rows[0].roleName).toBe('営業担当');
    expect(details.columns.map((column) => column.fieldName)).toEqual(['userUrl', 'profileName', 'roleName']);
    expect(details.columns[2].type).toBe('text');
    expect(details.columns[2].label).toBe('ロール');
    element.shadowRoot.querySelector('[data-mode="ROLE"]').click();
    await flush();
    expect(element.shadowRoot.querySelector('c-org-explorer-search').selectedTarget.targetId).toBe('root');
    expect(details.rows).toEqual([]);
    expect(details.columns).toEqual([]);
    await checkAccessibility(element);
});
it.each([
    ['ROLE', 203, 1, false, '1 / 1ページ'],
    ['ROLE', 1, 4001, true, '1 / 5ページ'],
    ['MANAGER', 203, 1, false, '1 / 1ページ'],
    ['MANAGER', 1, 4001, true, '1 / 5ページ']
])(
    '構造の人数が古くても一覧カーソルの件数で総ページ数を表示する: %s, %i → %i',
    async (mode, structureCount, totalCount, hasMore, label) => {
        const target = mode === 'ROLE' ? rootTarget : { ...user, key: 'USER:boss', recordId: 'boss' };
        const action = mode === 'ROLE' ? rolePages : managerPages;
        action.mockImplementation(({ request }) =>
            Promise.resolve(
                request.scope.endsWith('_STRUCTURE')
                    ? { nodes: [target], memberCounts: { [target.recordId]: structureCount } }
                    : { nodes: [user], memberTotalCount: totalCount, hasMore, nextIndex: hasMore ? 1000 : 0 }
            )
        );
        const element = createElement('c-org-explorer', { is: OrgExplorer });
        document.body.appendChild(element);
        await flush();
        if (mode === 'MANAGER') {
            element.shadowRoot.querySelector('[data-mode="MANAGER"]').click();
            await flush();
        }
        element.shadowRoot
            .querySelector('c-org-explorer-canvas')
            .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: target.key } }));
        await flush();
        expect(element.shadowRoot.querySelector('[data-member-pagination] span').textContent).toBe(label);
        expect(Boolean(element.shadowRoot.querySelector('[data-direction="next"]'))).toBe(hasMore);
        await checkAccessibility(element);
    }
);

it('上司参照権限がない場合は上司階層への切り替えを無効にする', async () => {
    getCapabilities.mockResolvedValue({ ...caps, managerModeEnabled: false });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(element.shadowRoot.querySelector('[data-mode="MANAGER"]').disabled).toBe(true);
    expect(managerPages).not.toHaveBeenCalled();
});
it('ロールの参照権限がなくても上司階層へ自動で切り替えない', async () => {
    getCapabilities.mockResolvedValue({ ...caps, roleModeEnabled: false });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(rolePages).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
        '参照権限'
    );
});

it('所属一覧の古い応答で選択ロール名とユーザーを上書きしない', async () => {
    const other = { ...rootTarget, key: 'ROLE:other', recordId: 'other', parentKey: rootTarget.key, label: '経理部' };
    let resolveOld;
    rolePages.mockImplementation(({ request }) => {
        if (request.scope === 'ROLE_STRUCTURE') return Promise.resolve({ nodes: [rootTarget, other] });
        if (request.parentId === 'root')
            return new Promise((resolve) => {
                resolveOld = resolve;
            });
        return Promise.resolve({
            nodes: [{ ...user, label: '現在のユーザー' }],
            memberColumns: ['label'],
            memberColumnLabels: { label: '氏名' }
        });
    });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    const canvas = element.shadowRoot.querySelector('c-org-explorer-canvas');
    canvas.dispatchEvent(new CustomEvent('nodeselect', { detail: { key: rootTarget.key } }));
    await flush();
    canvas.dispatchEvent(new CustomEvent('nodeselect', { detail: { key: other.key } }));
    await flush();
    resolveOld({
        nodes: [{ ...user, label: '古いユーザー' }],
        memberColumns: ['label', 'email'],
        memberColumnLabels: { label: '古い氏名', email: '古いメール' }
    });
    await flush();
    const list = element.shadowRoot.querySelector('c-org-explorer-details');
    expect(list.targetLabel).toBe('経理部');
    expect(list.rows[0].label).toBe('現在のユーザー');
    expect(list.columns.map((column) => column.fieldName)).toEqual(['userUrl']);
    expect(list.columns[0].label).toBe('氏名');
});
it('所属一覧取得の失敗をユーザーゼロ件と区別する', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    rolePages.mockRejectedValue({ body: { message: '所属ユーザーを参照できません。' } });
    element.shadowRoot
        .querySelector('c-org-explorer-canvas')
        .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: rootTarget.key } }));
    await flush();
    const list = element.shadowRoot.querySelector('c-org-explorer-details');
    expect(list.error).toBeTruthy();
    expect(list.loading).toBe(false);
    expect(list.rows).toEqual([]);
    expect(list.targetLabel).toBe(rootTarget.label);
});

it('氏名と上司を標準Userページへ対応させ、同じ上司のURLを重複生成しない', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    rolePages.mockResolvedValue({
        nodes: [
            { ...user, managerId: 'manager', managerName: '上司' },
            { ...user, recordId: 'other', managerId: 'manager', managerName: '上司' }
        ],
        memberColumns: ['label', 'managerName'],
        memberColumnLabels: { label: '利用者氏名', managerName: '直属上司' }
    });
    element.shadowRoot
        .querySelector('c-org-explorer-canvas')
        .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: rootTarget.key } }));
    await flush();
    expect(mockGenerateUrl).toHaveBeenCalledTimes(3);
    expect(mockGenerateUrl).toHaveBeenCalledWith({
        type: 'standard__recordPage',
        attributes: { recordId: 'manager', objectApiName: 'User', actionName: 'view' }
    });
    const list = element.shadowRoot.querySelector('c-org-explorer-details');
    expect(list.rows[0].userUrl).toBe('/profile/self');
    expect(list.rows[0].managerUrl).toBe('/profile/manager');
    expect(list.rows[1].managerUrl).toBe('/profile/manager');
    expect(list.columns.every((column) => column.typeAttributes.target === '_blank')).toBe(true);
    expect(list.columns.map((column) => column.label)).toEqual(['利用者氏名', 'マネージャー']);
});
it.each(['ROLE', 'MANAGER'])('URL生成に失敗した場合は取得中を終了して対象共通の案内を表示する: %s', async (mode) => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    if (mode === 'MANAGER') {
        managerPages.mockResolvedValue({ nodes: [user], hasMore: false });
        element.shadowRoot.querySelector('[data-mode="MANAGER"]').click();
        await flush();
    }
    rolePages.mockResolvedValue({
        nodes: [user],
        memberColumns: ['label'],
        memberColumnLabels: { label: '氏名' }
    });
    mockGenerateUrl.mockRejectedValue(new Error('内部エラー情報'));
    element.shadowRoot
        .querySelector('c-org-explorer-canvas')
        .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: mode === 'ROLE' ? rootTarget.key : user.key } }));
    await flush();
    const list = element.shadowRoot.querySelector('c-org-explorer-details');
    expect(list.error).toBe('メンバーのリンクを生成できませんでした。対象を選択し直してください。');
    expect(list.error).not.toContain('内部エラー情報');
    expect(list.loading).toBe(false);
    expect(list.rows).toEqual([]);
});

it('リンク生成を待つ間に別ロールへ移った場合は古い一覧を表示しない', async () => {
    const child = { ...rootTarget, key: 'ROLE:child', recordId: 'child', parentKey: rootTarget.key, label: '別部署' };
    rolePages.mockImplementation(({ request }) =>
        Promise.resolve({
            nodes: request.scope === 'ROLE_STRUCTURE' ? [rootTarget, child] : [{ ...user, recordId: request.parentId }],
            memberColumns: ['label'],
            memberColumnLabels: { label: '氏名' }
        })
    );
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    let finishOld;
    mockGenerateUrl.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                finishOld = resolve;
            })
    );
    const canvas = element.shadowRoot.querySelector('c-org-explorer-canvas');
    canvas.dispatchEvent(new CustomEvent('nodeselect', { detail: { key: rootTarget.key } }));
    await flush();
    canvas.dispatchEvent(new CustomEvent('nodeselect', { detail: { key: child.key } }));
    await flush();
    finishOld('/profile/root');
    await flush();
    const list = element.shadowRoot.querySelector('c-org-explorer-details');
    expect(list.targetLabel).toBe('別部署');
    expect(list.rows[0].userUrl).toBe('/profile/child');
    expect(list.loading).toBe(false);
});

it('同じ画面要素を再接続した後も構造を取得し直して操作できる', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    const calls = rolePages.mock.calls.length;
    element.remove();
    document.body.appendChild(element);
    await flush();
    expect(rolePages.mock.calls.length).toBeGreaterThan(calls);
    expect(element.shadowRoot.querySelector('c-org-explorer-canvas').model.rows).not.toHaveLength(0);
    expect(element.shadowRoot.querySelector('[role="status"]')).toBeNull();
});

it('上司の未入力候補は全ページの上位20人を通信せず表示し、氏名入力時だけ検索する', async () => {
    jest.useFakeTimers();
    const boss = {
        ...user,
        key: 'USER:boss',
        recordId: 'boss',
        label: '本社',
        parentKey: '',
        department: '本社部門',
        departmentState: 'VALUE',
        title: '代表',
        titleState: 'VALUE'
    };
    const children = Array.from({ length: 22 }, (_, i) => ({
        ...user,
        key: `USER:child${i}`,
        recordId: `child${i}`,
        label: `部門${String(i).padStart(2, '0')}`,
        parentKey: boss.key
    }));
    managerPages.mockImplementation(({ request }) =>
        Promise.resolve({
            nodes: request.cursor ? [boss] : children,
            hasMore: !request.cursor,
            nextCursor: request.cursor ? '' : 'manager-next'
        })
    );
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    element.shadowRoot.querySelector('[data-mode="MANAGER"]').click();
    await flush();
    const lookup = element.shadowRoot.querySelector('c-org-explorer-search');
    expect(lookup.selectedTarget).toBeNull();
    lookup.dispatchEvent(new CustomEvent('lookupopen', { detail: { browse: true } }));
    await flush();
    expect(lookup.results).toHaveLength(20);
    expect(lookup.results[0]).toEqual({ targetId: 'boss', label: '本社', description: '本社部門 • 代表' });
    expect(lookup.hasMore).toBe(true);
    expect(searchManagers).not.toHaveBeenCalled();
    expect(managerPages).toHaveBeenCalledTimes(2);
    lookup.dispatchEvent(new CustomEvent('targetpick', { detail: { targetId: 'child0' } }));
    await flush();
    lookup.dispatchEvent(new CustomEvent('lookupopen', { detail: { browse: true } }));
    await flush();
    expect(lookup.results[0].targetId).toBe('boss');
    expect(searchManagers).not.toHaveBeenCalled();
    managerPages.mockResolvedValue({ nodes: [boss, children[0]], hasMore: false });
    changeInactive(element);
    await flush();
    lookup.dispatchEvent(new CustomEvent('lookupopen', { detail: { browse: true } }));
    await flush();
    expect(lookup.results.map((item) => item.targetId)).toEqual(['boss', 'child0']);
    expect(lookup.hasMore).toBe(false);
    expect(searchManagers).not.toHaveBeenCalled();
    searchManagers.mockResolvedValue({ nodes: [{ ...boss, label: '部門長' }], hasMore: false });
    lookup.dispatchEvent(new CustomEvent('searchchange', { detail: { value: '部' } }));
    await jest.advanceTimersByTimeAsync(300);
    await flush();
    expect(searchManagers).toHaveBeenLastCalledWith({
        request: expect.objectContaining({ term: '部', activityFilter: 'ALL' })
    });
    expect(lookup.results[0].description).toBe('本社部門 • 代表');
    jest.useRealTimers();
    await checkAccessibility(element);
});

it('読み込み中に開いた未入力候補は全構造の取得完了後に表示する', async () => {
    const { element, lookup, resolveStructure } = await openPendingManagerLookup();
    expect(lookup.loading).toBe(true);
    expect(lookup.searched).toBe(false);
    expect(lookup.results).toEqual([]);
    let resolveNext;
    managerPages.mockImplementationOnce(
        () =>
            new Promise((resolve) => {
                resolveNext = resolve;
            })
    );
    const boss = { ...user, key: 'USER:boss', recordId: 'boss', label: '上位上司' };
    const child = { ...user, parentKey: boss.key };
    resolveStructure({ nodes: [child], hasMore: true, nextCursor: 'next' });
    await flush();
    expect(lookup.loading).toBe(true);
    expect(lookup.searched).toBe(false);
    expect(lookup.results).toEqual([]);
    resolveNext({ nodes: [boss], hasMore: false });
    await flush();
    expect(lookup.loading).toBe(false);
    expect(lookup.searched).toBe(true);
    expect(lookup.results.map((hit) => hit.targetId)).toEqual(['boss', user.recordId]);
    expect(managerPages).toHaveBeenCalledTimes(2);
    expect(searchManagers).not.toHaveBeenCalled();
    await checkAccessibility(element);
});

it('構造待機中に氏名を入力したら後着の未入力候補で検索結果を上書きしない', async () => {
    jest.useFakeTimers();
    const { lookup, resolveStructure } = await openPendingManagerLookup();
    searchManagers.mockResolvedValue({ nodes: [{ ...user, label: '検索対象' }], hasMore: false });
    lookup.dispatchEvent(new CustomEvent('searchchange', { detail: { value: '検索' } }));
    await jest.advanceTimersByTimeAsync(300);
    await flush();
    expect(lookup.results.map((hit) => hit.label)).toEqual(['検索対象']);
    resolveStructure({ nodes: [{ ...user, label: '上位候補' }], hasMore: false });
    await flush();
    expect(lookup.results.map((hit) => hit.label)).toEqual(['検索対象']);
    expect(lookup.loading).toBe(false);
    expect(searchManagers).toHaveBeenCalledTimes(1);
});

it.each(['mode', 'clear', 'inactive'])('構造待機中の%s操作で古い候補を破棄する', async (action) => {
    const { element, lookup, resolveStructure } = await openPendingManagerLookup();
    if (action === 'mode') element.shadowRoot.querySelector('[data-mode="ROLE"]').click();
    else if (action === 'clear') lookup.dispatchEvent(new CustomEvent('searchchange', { detail: { value: '' } }));
    else changeInactive(element);
    await flush();
    resolveStructure({ nodes: [{ ...user, label: '古い上司' }], hasMore: false });
    await flush();
    expect(lookup.results).toEqual([]);
    expect(lookup.searched).toBe(false);
    expect(lookup.loading).toBe(false);
    expect(searchManagers).not.toHaveBeenCalled();
});

it('構造取得失敗を候補なしと誤表示せず検索中状態を終了する', async () => {
    const { element, lookup, rejectStructure } = await openPendingManagerLookup();
    rejectStructure({ body: { message: '構造を取得できません。' } });
    await flush();
    expect(lookup.results).toEqual([]);
    expect(lookup.searched).toBe(false);
    expect(lookup.loading).toBe(false);
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
        '構造を取得できません'
    );
});

it('構造取得が成功して上司がゼロ件の場合だけ候補なしを確定する', async () => {
    const { lookup, resolveStructure } = await openPendingManagerLookup();
    resolveStructure({ nodes: [], hasMore: false });
    await flush();
    expect(lookup.results).toEqual([]);
    expect(lookup.searched).toBe(true);
    expect(lookup.loading).toBe(false);
});

it('カード選択と所属一覧のページ移動で配置済みの接続線と座標を再計算しない', async () => {
    const child = { ...rootTarget, key: 'ROLE:child', recordId: 'child', label: '部門', parentKey: rootTarget.key };
    rolePages.mockImplementation(({ request }) =>
        Promise.resolve(
            request.scope === 'ROLE_STRUCTURE'
                ? { nodes: [rootTarget, child], hasMore: false }
                : { nodes: [user], hasMore: true, paginationCursor: { token: 'direct' }, nextIndex: 50 }
        )
    );
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    const canvas = element.shadowRoot.querySelector('c-org-explorer-canvas');
    const before = canvas.model;
    canvas.dispatchEvent(new CustomEvent('nodeselect', { detail: { key: child.key } }));
    await flush();
    expect(canvas.model.edges).toBe(before.edges);
    expect(canvas.model.rows.map((row) => row.style)).toEqual(before.rows.map((row) => row.style));
    expect(canvas.model.rows.find((row) => row.key === child.key).selected).toBe(true);
    expect(element.shadowRoot.querySelector('c-org-explorer-details').rows).toHaveLength(1);
    expect(rolePages.mock.calls.filter(([{ request }]) => request.scope === 'ROLE_STRUCTURE')).toHaveLength(1);
    element.shadowRoot.querySelector('[data-direction="next"]').click();
    await flush();
    expect(canvas.model.edges).toBe(before.edges);
    await checkAccessibility(element);
});

it('同じカードの取得中クリックは照会を増やさず、失敗後の再選択で復旧する', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    let complete;
    rolePages.mockImplementation(
        () =>
            new Promise((resolve, reject) => {
                complete = reject;
            })
    );
    const canvas = element.shadowRoot.querySelector('c-org-explorer-canvas');
    /**
     * 対象を選択する
     */
    const select = () => canvas.dispatchEvent(new CustomEvent('nodeselect', { detail: { key: rootTarget.key } }));
    select();
    await flush();
    const count = rolePages.mock.calls.length;
    select();
    await flush();
    expect(rolePages).toHaveBeenCalledTimes(count);
    complete({ body: { message: '所属一覧の一時的な失敗' } });
    await flush();
    const details = element.shadowRoot.querySelector('c-org-explorer-details');
    expect(details.error).toContain('一時的な失敗');
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])')).toBeNull();
    rolePages.mockResolvedValue({ nodes: [user], memberColumns: ['label'], hasMore: false });
    select();
    await flush();
    expect(rolePages).toHaveBeenCalledTimes(count + 1);
    expect(details.error).toBe('');
    expect(details.rows).toHaveLength(1);
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])')).toBeNull();
});

it.each([
    ['ROLE', 'response'],
    ['ROLE', 'network'],
    ['MANAGER', 'response'],
    ['MANAGER', 'network']
])('%s候補の再検索が%sで失敗したら旧候補を破棄し、成功時に復旧する', async (mode, failure) => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    element.defaultRootRoleApiName = '';
    document.body.appendChild(element);
    await flush();
    element.shadowRoot.querySelector(`[data-mode="${mode}"]`).click();
    await flush();
    const lookup = element.shadowRoot.querySelector('c-org-explorer-search');
    const input = lookup.shadowRoot.querySelector('input');
    const search = mode === 'ROLE' ? searchRoles : searchManagers;
    search.mockResolvedValueOnce({ nodes: [{ recordId: 'previous', label: '候補A' }], hasMore: true });
    input.value = '候補';
    input.dispatchEvent(new CustomEvent('input'));
    input.click();
    await flush();
    expect(lookup.shadowRoot.querySelector('[data-id="previous"]')).not.toBeNull();
    expect(lookup.hasMore).toBe(true);
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
    if (failure === 'network') search.mockRejectedValueOnce(new Error('一時的な通信エラー'));
    else search.mockRejectedValueOnce({ body: { message: '参照権限なし' } });
    input.click();
    await flush();
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
        failure === 'network' ? '通信に失敗' : '参照権限なし'
    );
    expect(lookup.results).toEqual([]);
    expect(lookup.hasMore).toBe(false);
    expect(lookup.searched).toBe(false);
    expect(lookup.loading).toBe(false);
    expect(lookup.shadowRoot.querySelector('[role="listbox"]')).toBeNull();
    const pageCalls = getPage.mock.calls.length;
    lookup.dispatchEvent(new CustomEvent('targetpick', { detail: { targetId: 'previous' } }));
    await flush();
    expect(getPage).toHaveBeenCalledTimes(pageCalls);
    search.mockResolvedValueOnce({ nodes: [{ recordId: 'current', label: '候補B' }], hasMore: false });
    input.click();
    await flush();
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])')).toBeNull();
    expect(lookup.results.map((hit) => hit.targetId)).toEqual(['current']);
    expect(lookup.shadowRoot.querySelector('[data-id="current"]')).not.toBeNull();
    expect(lookup.loading).toBe(false);
    await checkAccessibility(element);
});

it('前の入力の失敗が遅れて届いても新しい入力の候補を破棄しない', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    element.defaultRootRoleApiName = '';
    document.body.appendChild(element);
    await flush();
    const lookup = element.shadowRoot.querySelector('c-org-explorer-search');
    const input = lookup.shadowRoot.querySelector('input');
    let rejectPrevious;
    searchRoles.mockImplementationOnce(
        () =>
            new Promise((resolve, reject) => {
                rejectPrevious = reject;
            })
    );
    input.value = '前';
    input.dispatchEvent(new CustomEvent('input'));
    input.click();
    await flush();
    searchRoles.mockResolvedValueOnce({ nodes: [{ recordId: 'current', label: '新候補' }], hasMore: true });
    input.value = '新';
    input.dispatchEvent(new CustomEvent('input'));
    input.click();
    await flush();
    rejectPrevious(new Error('古い要求の通信エラー'));
    await flush();
    expect(lookup.results.map((hit) => hit.targetId)).toEqual(['current']);
    expect(lookup.hasMore).toBe(true);
    expect(lookup.searched).toBe(true);
    expect(lookup.loading).toBe(false);
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])')).toBeNull();
});

it('候補検索が成功しても構造取得の失敗は消さない', async () => {
    rolePages.mockRejectedValue({ body: { message: '構造取得に失敗' } });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    const lookup = element.shadowRoot.querySelector('c-org-explorer-search');
    lookup.dispatchEvent(new CustomEvent('lookupopen', { detail: { browse: true } }));
    await flush();
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
        '構造取得に失敗'
    );
    searchRoles.mockRejectedValueOnce({ body: { message: '候補取得に失敗' } });
    lookup.dispatchEvent(new CustomEvent('lookupopen', { detail: { browse: true } }));
    await flush();
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])').textContent).toContain(
        '構造取得に失敗'
    );
});

it('標準カーソル失効時は古い一覧を消し、同じカードの再選択で先頭から取得し直す', async () => {
    const cursor = { token: 'standard-members' };
    rolePages.mockImplementation(({ request }) => {
        if (request.scope === 'ROLE_STRUCTURE') return Promise.resolve({ nodes: [rootTarget] });
        if (request.startIndex > 0) return Promise.reject({ body: { message: 'ページを再取得してください。' } });
        return Promise.resolve({ nodes: [user], paginationCursor: cursor, nextIndex: 53, hasMore: true });
    });
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    /**
     * 対象を選択する
     */
    const select = () =>
        element.shadowRoot
            .querySelector('c-org-explorer-canvas')
            .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: rootTarget.key } }));
    select();
    await flush();
    element.shadowRoot.querySelector('[data-direction="next"]').click();
    await flush();
    const details = element.shadowRoot.querySelector('c-org-explorer-details');
    expect(details.rows).toEqual([]);
    expect(details.error).toContain('再取得');
    expect(element.shadowRoot.querySelector('[data-member-pagination]')).toBeNull();
    select();
    await flush();
    expect(rolePages).toHaveBeenLastCalledWith({
        request: expect.objectContaining({ scope: 'ROLE_MEMBERS', startIndex: 0, paginationCursor: null })
    });
    expect(details.rows).toHaveLength(1);
    expect(details.error).toBe('');
    await checkAccessibility(element);
});

it('標準カーソルの上限案内は成功した一覧だけに表示し、条件変更で破棄する', async () => {
    rolePages.mockImplementation(({ request }) =>
        Promise.resolve(
            request.scope === 'ROLE_STRUCTURE'
                ? { nodes: [rootTarget] }
                : {
                      nodes: [user],
                      hasMore: false,
                      paginationCursor: { token: 'limited' },
                      memberNotice: '一覧は最大100,000件まで表示します。'
                  }
        )
    );
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    element.shadowRoot
        .querySelector('c-org-explorer-canvas')
        .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: rootTarget.key } }));
    await flush();
    expect(element.shadowRoot.querySelector('.c-panel > p[role="status"]').textContent).toContain('100,000件');
    changeInactive(element);
    await flush();
    expect(element.shadowRoot.querySelector('.c-panel > p[role="status"]')).toBeNull();
    expect(element.shadowRoot.querySelector('c-org-explorer-details').rows).toEqual([]);
});

it('所属一覧の通信失敗をリンク生成失敗と誤表示せず、内部情報も公開しない', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    rolePages.mockRejectedValueOnce(new Error('内部の通信詳細'));
    element.shadowRoot
        .querySelector('c-org-explorer-canvas')
        .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: rootTarget.key } }));
    await flush();
    const details = element.shadowRoot.querySelector('c-org-explorer-details');
    expect(details.error).toContain('所属ユーザーを取得できませんでした');
    expect(details.error).not.toContain('リンク');
    expect(details.error).not.toContain('内部の通信詳細');
    expect(details.rows).toEqual([]);
    expect(element.shadowRoot.querySelector('[role="alert"]:not([data-client-error])')).toBeNull();
    await checkAccessibility(element);
});

describe('処理場所付きエラー表示', () => {
    afterEach(() => {
        document.body.replaceChildren();
        jest.restoreAllMocks();
    });
    it('失敗した取得元を表示し、診断を閉じるボタンを表示しない', async () => {
        const log = jest.spyOn(console, 'error').mockImplementation(() => {});
        getCapabilities.mockRejectedValueOnce(new Error('private-value'));
        const element = createElement('c-orgExplorer', { is: OrgExplorer });
        document.body.appendChild(element);
        await Promise.resolve();

        await Array.from({ length: 35 }).reduce((pending) => pending.then(() => Promise.resolve()), Promise.resolve());
        const panel = element.shadowRoot.querySelector('[data-client-error]');
        expect(panel.textContent).toContain('orgExplorer.js / loadContext');
        expect(JSON.stringify(log.mock.calls)).not.toContain('private-value');
        expect(panel.querySelector('button, lightning-button, lightning-button-icon')).toBeNull();
        expect(element.shadowRoot.querySelector('[data-client-error-dismiss]')).toBeNull();
        expect(element.isConnected).toBe(true);
        await checkAccessibility(element);
    });
});

it('子の描画例外を親の境界で受け止め、画面内へ表示する', async () => {
    const log = jest.spyOn(console, 'error').mockImplementation(() => {});
    try {
        const element = createElement('c-org-explorer', { is: OrgExplorer });
        document.body.appendChild(element);
        await flush();
        element.shadowRoot.querySelector('c-org-explorer-canvas').model = null;
        await flush();
        const details = element.shadowRoot.querySelector('[data-client-error]');
        expect(details.querySelector('[data-error-location]').textContent.replace('処理場所：', '')).toBe(
            'orgExplorer.js / 描画データの検証 / model-validation'
        );
        expect(details.querySelector('[data-error-code]').textContent.replace('エラーコード：', '')).toBe(
            'ORG-JS-MODEL'
        );
        expect(details.querySelector('[data-error-reason]').textContent.replace('理由：', '')).toContain('rowsは配列');
        expect(details.querySelector('[data-error-type]').textContent.replace('エラー種別：', '')).toBe('TypeError');
        expect(element.shadowRoot.querySelector('h1')).not.toBeNull();
    } finally {
        log.mockRestore();
    }
});
it('子のフレーム失敗通知は固定の処理名で安全に表示する', async () => {
    const log = jest.spyOn(console, 'error').mockImplementation(() => {});
    try {
        const element = createElement('c-org-explorer', { is: OrgExplorer });
        document.body.appendChild(element);
        await flush();
        element.shadowRoot.querySelector('c-org-explorer-canvas').dispatchEvent(
            new CustomEvent('clienterror', {
                detail: { errorType: 'TypeError', frames: ['https://private.example/orgExplorerCanvas.js:10:3'] }
            })
        );
        await flush();
        expect(element.shadowRoot.querySelector('[data-client-error]').textContent).toContain(
            'orgExplorerCanvas.handlePointerMove'
        );
        expect(JSON.stringify(log.mock.calls)).not.toContain('private.example');
    } finally {
        log.mockRestore();
    }
});

it('子のドラッグ開始エラーを移動描画エラーへ置き換えず処理名を表示する', async () => {
    const log = jest.spyOn(console, 'error').mockImplementation(() => {});
    try {
        const element = createElement('c-org-explorer', { is: OrgExplorer });
        document.body.appendChild(element);
        await flush();
        element.shadowRoot.querySelector('c-org-explorer-canvas').dispatchEvent(
            new CustomEvent('clienterror', {
                detail: {
                    location: 'orgExplorerCanvas.js / handlePointerDown / pointer-event',
                    errorType: 'TypeError',
                    frames: []
                }
            })
        );
        await flush();
        expect(element.shadowRoot.querySelector('[data-client-error]').textContent).toContain(
            'orgExplorer.js / ドラッグ開始 / pointer-event'
        );
        await checkAccessibility(element);
    } finally {
        log.mockRestore();
    }
});

it('子からの未知コードや自由文を診断理由とログへ採用しない', async () => {
    const log = jest.spyOn(console, 'error').mockImplementation(() => {});
    try {
        const element = createElement('c-org-explorer', { is: OrgExplorer });
        document.body.appendChild(element);
        await flush();
        element.shadowRoot.querySelector('c-org-explorer-canvas').dispatchEvent(
            new CustomEvent('clienterror', {
                detail: {
                    location: 'orgExplorerCanvas.js / handlePointerDown / pointer-event',
                    code: 'PRIVATE_CODE',
                    reason: 'PRIVATE_VALUE',
                    errorType: 'TypeError',
                    frames: []
                }
            })
        );
        await flush();
        const details = element.shadowRoot.querySelector('[data-client-error]');
        expect(details.querySelector('[data-error-code]').textContent.replace('エラーコード：', '')).toBe(
            'ORG-JS-UNEXPECTED'
        );
        expect(details.textContent).not.toContain('PRIVATE');
        expect(JSON.stringify(log.mock.calls)).not.toContain('PRIVATE');
    } finally {
        log.mockRestore();
    }
});

it('正常時は診断を生成せず、同じ子の失敗が続いても診断は1件だけ表示する', async () => {
    const log = jest.spyOn(console, 'error').mockImplementation(() => {});
    try {
        const element = createElement('c-org-explorer', { is: OrgExplorer });
        document.body.appendChild(element);
        await flush();
        expect(element.shadowRoot.querySelector('[data-client-error]')).toBeNull();
        expect(log).not.toHaveBeenCalled();
        const canvas = element.shadowRoot.querySelector('c-org-explorer-canvas');
        /**
         * エラーイベントを通知する
         */
        const fail = () =>
            canvas.dispatchEvent(
                new CustomEvent('clienterror', {
                    detail: {
                        location: 'orgExplorerCanvas.js / handlePointerDown / pointer-event',
                        code: 'ORG-JS-DOM-TARGET',
                        errorType: 'TypeError',
                        frames: ['canvas.js:1:2']
                    }
                })
            );
        fail();
        await flush();
        fail();
        await flush();
        expect(log).not.toHaveBeenCalled();
        const panel = element.shadowRoot.querySelector('[data-client-error]');
        expect(panel.textContent).toContain('ORG-JS-DOM-TARGET');
        expect(panel.textContent).not.toContain('canvas.js:1:2');
        await checkAccessibility(element);
        expect(element.shadowRoot.querySelectorAll('[data-client-error]')).toHaveLength(1);
    } finally {
        log.mockRestore();
    }
});

it('ロールの続きが消えたときは不完全な組織図を表示しない', async () => {
    rolePages.mockImplementation(({ request }) =>
        Promise.resolve(
            request.cursor
                ? { nodes: [], hasMore: false }
                : { nodes: [rootTarget], hasMore: true, nextCursor: 'next-role' }
        )
    );
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    expect(element.shadowRoot.textContent).toContain(
        '続きのロールを取得できませんでした。表示条件を切り替えて再取得してください。'
    );
    expect(element.shadowRoot.querySelector('c-org-explorer-canvas')?.model?.rows ?? []).toHaveLength(0);
});

it('メンバーの続きが空でも前のページに戻れる', async () => {
    rolePages.mockImplementation(({ request }) =>
        Promise.resolve(
            request.scope === 'ROLE_STRUCTURE'
                ? { nodes: [rootTarget], hasMore: false }
                : {
                      nodes: request.startIndex ? [] : [user],
                      hasMore: !request.startIndex,
                      paginationCursor: 'members',
                      nextIndex: request.startIndex ? 51 : 50,
                      memberTotalCount: 51
                  }
        )
    );
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    element.shadowRoot
        .querySelector('c-org-explorer-canvas')
        .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: rootTarget.key } }));
    await flush();
    element.shadowRoot.querySelector('[data-direction="next"]').click();
    await flush();
    const details = element.shadowRoot.querySelector('c-org-explorer-details');
    expect(details.shadowRoot.textContent).toContain('このページに表示できるメンバーはいません。');
    element.shadowRoot.querySelector('[data-direction="previous"]').click();
    await flush();
    expect(details.rows).toHaveLength(1);
});

it('メンバーは50行ずつ追加し、同じページの追加表示で再照会しない', async () => {
    const nodes = Array.from({ length: 51 }, (_, i) => ({ ...user, recordId: 'member' + i }));
    rolePages.mockImplementation(({ request }) =>
        Promise.resolve(
            request.scope === 'ROLE_STRUCTURE'
                ? { nodes: [rootTarget], memberCounts: { root: 51 } }
                : { nodes, memberTotalCount: 51, hasMore: false }
        )
    );
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    element.shadowRoot
        .querySelector('c-org-explorer-canvas')
        .dispatchEvent(new CustomEvent('nodeselect', { detail: { key: rootTarget.key } }));
    await flush();
    const details = element.shadowRoot.querySelector('c-org-explorer-details');
    expect(details.rows).toHaveLength(50);
    const calls = rolePages.mock.calls.length;
    const table = details.shadowRoot.querySelector('c-org-explorer-datatable');
    table.dispatchEvent(new CustomEvent('loadmore'));
    table.dispatchEvent(new CustomEvent('loadmore'));
    await flush();
    expect(details.rows).toHaveLength(51);
    expect(details.rows[50].recordId).toBe('member50');
    expect(rolePages).toHaveBeenCalledTimes(calls);
});

it('一覧の高さから本文上部だけを差し引き、非表示中は前回の計測値を保つ', async () => {
    const element = createElement('c-org-explorer', { is: OrgExplorer });
    document.body.appendChild(element);
    await flush();
    const main = element.shadowRoot.querySelector('main');
    const rects = jest.spyOn(main, 'getClientRects').mockReturnValue([{}]);
    const box = jest.spyOn(main, 'getBoundingClientRect').mockReturnValue({ top: 137.5 });
    window.dispatchEvent(new CustomEvent('resize'));
    expect(main.style.getPropertyValue('--c-table-page-inset')).toBe('138px');
    rects.mockReturnValue([]);
    window.dispatchEvent(new CustomEvent('resize'));
    expect(main.style.getPropertyValue('--c-table-page-inset')).toBe('138px');
    rects.mockReturnValue([{}]);
    box.mockReturnValue({ top: 112 });
    window.dispatchEvent(new CustomEvent('resize'));
    expect(main.style.getPropertyValue('--c-table-page-inset')).toBe('112px');
    element.remove();
    box.mockClear();
    window.dispatchEvent(new CustomEvent('resize'));
    expect(box).not.toHaveBeenCalled();
});
