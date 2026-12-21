import { createElement } from 'lwc';
import { setImmediate } from 'timers';
import LightningConfirm from 'lightning/confirm';
import ExternalClientAppCredentialModal from 'c/externalClientAppCredentialModal';
import ExternalClientAppManager from 'c/externalClientAppManager';
import execute from '@salesforce/apex/ExternalClientAppManagerController.execute';
import getAuthentication from '@salesforce/apex/ExternalClientAppManagerController.getAuthentication';
import revokeAuthentication from '@salesforce/apex/ExternalClientAppManagerController.revokeAuthentication';
import getAuthenticationUrl from '@salesforce/apex/ExternalClientAppManagerController.getAuthenticationUrl';

jest.mock('@salesforce/apex/ExternalClientAppManagerController.execute', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/ExternalClientAppManagerController.getAuthentication', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/ExternalClientAppManagerController.getAuthenticationUrl', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/ExternalClientAppManagerController.revokeAuthentication', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('lightning/confirm', () => ({ __esModule: true, default: { open: jest.fn() } }), { virtual: true });
jest.mock('c/externalClientAppCredentialModal', () => ({ __esModule: true, default: { open: jest.fn() } }), {
    virtual: true
});
const apps = [{ id: '0xI000000000001', label: '対象', name: 'Target' }];
const stage = { id: 'new', state: 'active' };
/**
 * 非同期処理と画面の更新を待つ
 */
const flush = () => new Promise((resolve) => setImmediate(resolve));
/**
 * ラベルに対応するボタンを取得する
 */
const button = (element, label = '選択') =>
    [...element.shadowRoot.querySelectorAll('lightning-button')].find((item) => item.label === label);
/**
 * 呼び出されたアクションの順序を取得する
 */
const actions = () => execute.mock.calls.map(([r]) => r.input.action);
/**
 * テスト対象のコンポーネントを生成する
 */
async function createComponent(authentication = { status: 'AUTHENTICATED' }, component = ExternalClientAppManager) {
    getAuthentication.mockResolvedValue(authentication);
    getAuthenticationUrl.mockResolvedValue('/auth');
    ExternalClientAppCredentialModal.open.mockResolvedValue(apps[0].id);
    execute.mockResolvedValue({ stages: [] }).mockResolvedValueOnce({ applications: apps });
    const element = createElement('c-external-client-app-manager', { is: component });
    document.body.appendChild(element);
    await flush();
    return element;
}
/**
 * 対象を選択する
 */
async function select(element) {
    element.shadowRoot.querySelector('input[role="combobox"]').click();
    await flush();
    element.shadowRoot.querySelector('[role="option"]').click();
    await flush();
    execute.mockClear();
}
/**
 * 更新処理に使うテスト応答を設定する
 */
function updateResponses() {
    execute
        .mockResolvedValueOnce({ stages: [] })
        .mockResolvedValueOnce({ state: 'complete', stages: [stage] })
        .mockResolvedValueOnce({ state: 'complete', stages: [{ ...stage, state: 'rotated' }] });
}
describe('外部クライアントアプリ認証管理', () => {
    afterEach(() => {
        document.body.replaceChildren();
        jest.resetAllMocks();
    });
    it('isConnected と AbortSignal.timeout が公開されない環境でも本人確認から候補取得に進む', async () => {
        const timeout = Object.getOwnPropertyDescriptor(AbortSignal, 'timeout');
        try {
            Object.defineProperty(AbortSignal, 'timeout', { configurable: true, value: undefined });
            /**
             * 接続状態を制限した管理画面を再現する
             */
            class RestrictedManager extends ExternalClientAppManager {
                /**
                 * テストで指定する接続状態を返す
                 */
                get isConnected() {
                    return undefined;
                }
            }
            const element = await createComponent(undefined, RestrictedManager);
            expect(getAuthentication).toHaveBeenCalledTimes(1);
            expect(actions()).toEqual(['list']);
            expect(element.shadowRoot.querySelector('input[role="combobox"]')).not.toBeNull();
        } finally {
            if (timeout) Object.defineProperty(AbortSignal, 'timeout', timeout);
            else delete AbortSignal.timeout;
        }
    });
    it('入力時は取得済み候補の外もサーバーで再検索して選択できる', async () => {
        const element = await createComponent();
        const input = element.shadowRoot.querySelector('input[role="combobox"]');
        const candidates = Array.from({ length: 2 }, (_, index) => ({
            id: `app${index}`,
            label: `候補${index}`,
            name: `App${index}`
        }));
        execute.mockResolvedValueOnce({ applications: candidates });
        input.value = 'App';
        input.dispatchEvent(new CustomEvent('input'));
        await flush();
        expect(element.shadowRoot.querySelectorAll('[role="option"]')).toHaveLength(2);
        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
        const outside = { id: 'outside', label: '別の対象', name: 'Outside' };
        execute.mockResolvedValueOnce({ applications: [outside] });
        input.value = 'Outside';
        input.dispatchEvent(new CustomEvent('input'));
        await flush();
        expect(execute).toHaveBeenLastCalledWith({ input: { action: 'list', term: 'Outside' } });
        expect(element.shadowRoot.querySelectorAll('[role="option"]')).toHaveLength(1);
        expect(element.shadowRoot.querySelector('[role="option"]').textContent).toContain('別の対象');
        expect(element.shadowRoot.querySelector('[role="option"]').textContent).toContain('Outside');
        await expect(element).toBeAccessible();
        input.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown' }));
        await flush();
        expect(input.getAttribute('aria-activedescendant')).toBe(
            element.shadowRoot.querySelector('[role="option"]').id
        );
        execute.mockResolvedValueOnce({ stages: [] });
        const focus = jest.spyOn(HTMLElement.prototype, 'focus');
        input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter' }));
        await flush();
        expect(execute).toHaveBeenLastCalledWith({
            input: expect.objectContaining({ action: 'stages', appId: 'outside', confirmation: 'Outside' })
        });
        expect(element.shadowRoot.querySelector('input[role="combobox"]')).toBeNull();
        expect(element.shadowRoot.querySelector('[role="combobox"][aria-readonly="true"]').textContent.trim()).toBe(
            '別の対象'
        );
        expect(focus.mock.contexts).toContain(element.shadowRoot.querySelector('button[title="選択を解除"]'));
        focus.mockRestore();
        await expect(element).toBeAccessible();
        execute.mockResolvedValueOnce({ applications: [outside] }).mockResolvedValueOnce({ stages: [] });
        element.remove();
        document.body.appendChild(element);
        await flush();
        expect(execute.mock.calls.at(-2)[0]).toEqual({ input: { action: 'list', appId: 'outside' } });
        expect(element.shadowRoot.querySelector('[role="combobox"][aria-readonly="true"]').textContent.trim()).toBe(
            '別の対象'
        );
    });
    it.each([
        ['検索完了後', false],
        ['検索中', true]
    ])('%sに再接続しても入力語に一致する候補を再取得する', async (_, pending) => {
        const element = await createComponent();
        const outside = { id: 'outside', label: '別の対象', name: 'Outside' };
        let resolvePrevious;
        execute.mockImplementation(({ input }) =>
            Promise.resolve({
                applications: input.term === 'Outside' ? [outside] : apps
            })
        );
        if (pending) {
            execute.mockReturnValueOnce(
                new Promise((resolve) => {
                    resolvePrevious = resolve;
                })
            );
        }
        const input = element.shadowRoot.querySelector('input[role="combobox"]');
        input.value = 'Outside';
        input.dispatchEvent(new CustomEvent('input'));
        await flush();
        element.remove();
        document.body.appendChild(element);
        await flush();
        expect(execute).toHaveBeenLastCalledWith({ input: { action: 'list', term: 'Outside' } });
        const restoredInput = element.shadowRoot.querySelector('input[role="combobox"]');
        expect(restoredInput.value).toBe('Outside');
        restoredInput.click();
        await flush();
        if (pending) {
            resolvePrevious({ applications: apps });
            await flush();
        }
        const options = element.shadowRoot.querySelectorAll('[role="option"]');
        expect(options).toHaveLength(1);
        expect(options[0].querySelector('c-lookup-object-icon').objectApiName).toBe('ExternalClientApplication');
        expect(options[0].textContent).toContain('Outside');
        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
        await expect(element).toBeAccessible();
    });
    it('古い検索の成功や失敗は新しい候補を上書きしない', async () => {
        const element = await createComponent();
        const input = element.shadowRoot.querySelector('input[role="combobox"]');
        let resolveFirst;
        let rejectSecond;
        execute
            .mockReturnValueOnce(
                new Promise((resolve) => {
                    resolveFirst = resolve;
                })
            )
            .mockReturnValueOnce(
                new Promise((_, reject) => {
                    rejectSecond = reject;
                })
            )
            .mockResolvedValueOnce({ applications: [{ ...apps[0], label: '最新候補' }] });
        for (const term of ['a', 'ab', 'abc']) {
            input.value = term;
            input.dispatchEvent(new CustomEvent('input'));
        }
        await flush();
        resolveFirst({ applications: [{ ...apps[0], label: '古い候補' }] });
        rejectSecond(new Error('PRIVATE'));
        await flush();
        expect(element.shadowRoot.querySelector('[role="option"]').textContent).toContain('最新候補');
        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
        expect(input.disabled).toBe(false);
    });
    it('Escで検索を閉じた後の応答を捨て、クリックで検索し直す', async () => {
        const element = await createComponent();
        const input = element.shadowRoot.querySelector('input[role="combobox"]');
        let resolve;
        execute.mockReturnValueOnce(
            new Promise((done) => {
                resolve = done;
            })
        );
        input.value = 'Target';
        input.dispatchEvent(new CustomEvent('input'));
        input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
        await flush();
        resolve({ applications: apps });
        await flush();
        expect(element.shadowRoot.querySelector('[role="listbox"]')).toBeNull();
        execute.mockResolvedValueOnce({ applications: apps });
        input.click();
        await flush();
        expect(execute).toHaveBeenLastCalledWith({ input: { action: 'list', term: 'Target' } });
        expect(element.shadowRoot.querySelector('[role="option"]')).not.toBeNull();
    });
    it.each(['click', 'Delete'])(
        '%sで選択解除すると以前のOAuthログイン情報を消し、空の条件で候補を再取得する',
        async (method) => {
            const element = await createComponent();
            execute.mockResolvedValueOnce({ stages: [{ id: 'old', state: 'rotated' }] });
            await select(element);
            execute.mockResolvedValueOnce({ applications: apps });
            const clearButton = element.shadowRoot.querySelector('button[title="選択を解除"]');
            if (method === 'click') {
                clearButton.click();
            } else {
                element.shadowRoot
                    .querySelector('[role="combobox"][aria-readonly="true"]')
                    .dispatchEvent(new KeyboardEvent('keydown', { key: 'Delete', cancelable: true }));
            }
            // 入力要素の差し替えで blur が発生しても再検索は継続
            clearButton.dispatchEvent(new FocusEvent('focusout', { bubbles: true, relatedTarget: null }));
            await flush();
            expect(execute).toHaveBeenLastCalledWith({ input: { action: 'list', term: '' } });
            expect(button(element)).toBeUndefined();
            expect(button(element, '削除')).toBeUndefined();
            expect(element.shadowRoot.querySelector('[role="combobox"][aria-readonly="true"]')).toBeNull();
            expect(element.shadowRoot.querySelector('input[role="combobox"]').getAttribute('aria-expanded')).toBe(
                'true'
            );
            expect(element.shadowRoot.activeElement).toBe(element.shadowRoot.querySelector('input[role="combobox"]'));
            await expect(element).toBeAccessible();
        }
    );
    it('検索失敗と候補なしを区別し、再入力で復旧する', async () => {
        const element = await createComponent();
        const input = element.shadowRoot.querySelector('input[role="combobox"]');
        execute.mockRejectedValueOnce(new Error('PRIVATE'));
        input.value = 'Target';
        input.dispatchEvent(new CustomEvent('input'));
        await flush();
        expect(element.shadowRoot.querySelector('[role="alert"]')).not.toBeNull();
        expect(element.shadowRoot.textContent).not.toContain('候補がありません');
        expect(element.shadowRoot.textContent).not.toContain('PRIVATE');
        execute.mockResolvedValueOnce({ applications: [] });
        input.value = 'Absent';
        input.dispatchEvent(new CustomEvent('input'));
        await flush();
        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
        expect(element.shadowRoot.textContent).toContain('候補がありません');
    });
    it('生成と適用だけを実行し以前のOAuthログイン情報を表示する', async () => {
        const element = await createComponent();
        await select(element);
        LightningConfirm.open.mockResolvedValueOnce(true);
        updateResponses();
        button(element).click();
        button(element).click();
        await flush();
        expect(actions()).toEqual(['stages', 'generate', 'apply']);
        expect(ExternalClientAppCredentialModal.open).toHaveBeenCalledTimes(1);
        expect(element.shadowRoot.querySelector('lightning-input')).toBeNull();
        expect(button(element, '削除')).toHaveProperty('variant', 'destructive');
        expect(element.shadowRoot.textContent).toContain('適用済み');
        expect(element.shadowRoot.textContent).not.toContain('rotated');
        expect(element.shadowRoot.textContent).toContain('OAuthログイン情報');
        expect(element.shadowRoot.querySelector('table').style.width).toBe('704px');
        expect(element.shadowRoot.querySelectorAll('thead lightning-button-menu')).toHaveLength(3);
        expect(element.shadowRoot.querySelector('thead th:last-child lightning-button-menu')).toBeNull();
        await expect(element).toBeAccessible();
    });
    it.each(['rotated', 'expired', 'unknown'])('残存する%sは手動整理まで生成を止める', async (state) => {
        const element = await createComponent();
        const page = element.shadowRoot.querySelector('main');
        page.scrollIntoView = jest.fn();
        await select(element);
        execute.mockResolvedValueOnce({ stages: [{ id: 'old', state }, stage] });
        button(element).click();
        await flush();
        expect(page.scrollIntoView).toHaveBeenCalledTimes(1);
        expect(actions()).toEqual(['stages']);
        expect(ExternalClientAppCredentialModal.open).not.toHaveBeenCalled();
        expect(element.shadowRoot.textContent).toContain(
            state === 'unknown'
                ? '標準設定画面で状態を確認'
                : state === 'expired'
                  ? '期限切れのOAuthログイン情報'
                  : '手動で削除してから適用'
        );
        expect(element.shadowRoot.textContent).toContain('old');
        await expect(element).toBeAccessible();
    });
    it('未適用だけがある場合は自動削除して生成・適用する', async () => {
        const element = await createComponent();
        await select(element);
        const pending = { id: 'pending', state: 'active' };
        execute
            .mockResolvedValueOnce({ stages: [pending] })
            .mockResolvedValueOnce({ state: 'complete', stages: [] })
            .mockResolvedValueOnce({ state: 'complete', stages: [stage] })
            .mockResolvedValueOnce({ state: 'complete', stages: [{ ...stage, state: 'rotated' }] });
        button(element).click();
        await flush();
        expect(actions()).toEqual(['stages', 'deleteStage', 'generate', 'apply']);
        expect(execute.mock.calls[1][0].input).toMatchObject({ stageId: 'pending', stageState: 'active' });
        expect(LightningConfirm.open).not.toHaveBeenCalled();
    });
    it('未適用の削除中に旧認証が現れた場合も生成を止める', async () => {
        const element = await createComponent();
        await select(element);
        execute
            .mockResolvedValueOnce({ stages: [stage] })
            .mockResolvedValueOnce({ state: 'complete', stages: [{ id: 'other', state: 'rotated' }] });
        button(element).click();
        await flush();
        expect(actions()).toEqual(['stages', 'deleteStage']);
        expect(element.shadowRoot.textContent).toContain('手動で削除してから適用');
    });
    it.each([
        ['unknown', '標準設定画面で状態を確認', '削除'],
        ['expired', '期限切れ', '連携先'],
        ['active', 'アプリを選択し直して現在の状態を確認', '削除']
    ])('未適用削除後に%sが現れた場合は状態に合う案内で停止する', async (state, expected, excluded) => {
        const element = await createComponent();
        await select(element);
        execute
            .mockResolvedValueOnce({ stages: [stage] })
            .mockResolvedValueOnce({ state: 'complete', stages: [{ id: 'other', state }] });
        button(element).click();
        await flush();
        expect(actions()).toEqual(['stages', 'deleteStage']);
        const message = element.shadowRoot.querySelector('[role="alert"]').textContent;
        expect(message).toContain(expected);
        expect(message).not.toContain(excluded);
    });
    it.each(['generate', 'apply'])('%s結果が未確認なら再実行前の状態確認を案内する', async (phase) => {
        const element = await createComponent();
        await select(element);
        execute.mockImplementation(({ input }) => {
            if (input.action === 'stages') return Promise.resolve({ stages: [] });
            if (input.action === phase) return Promise.resolve({ state: 'unconfirmed' });
            return Promise.resolve({ state: 'complete', stages: [stage] });
        });
        button(element).click();
        await flush();
        expect(actions().at(-1)).toBe(phase);
        const message = element.shadowRoot.querySelector('[role="alert"]').textContent;
        expect(message).toContain('アプリを選択し直して現在の状態を確認');
        expect(message).toContain('状態を確認するまで再実行しない');
        expect(message).not.toContain('再実行してください');
    });
    it('未適用を一件に特定できない場合は自動削除も生成もしない', async () => {
        const element = await createComponent();
        await select(element);
        execute.mockResolvedValueOnce({ stages: [stage, { id: 'other', state: 'active' }] });
        button(element).click();
        await flush();
        expect(actions()).toEqual(['stages']);
    });
    it.each(['unconfirmed', 'remaining', 'rejected'])('未適用の自動削除が%sなら生成しない', async (state) => {
        const element = await createComponent();
        await select(element);
        execute.mockResolvedValueOnce({ stages: [stage] });
        if (state === 'rejected') {
            execute.mockRejectedValueOnce(new Error('PRIVATE'));
        } else {
            execute.mockResolvedValueOnce({ state: state === 'remaining' ? 'complete' : state, stages: [stage] });
        }
        button(element).click();
        await flush();
        expect(actions()).toEqual(['stages', 'deleteStage']);
        expect(element.shadowRoot.textContent).not.toContain('PRIVATE');
        expect(element.shadowRoot.textContent).toContain('未適用のOAuthログイン情報の削除');
    });
    it('画面を作り直してもAPIから以前のOAuthログイン情報を再取得する', async () => {
        const element = await createComponent();
        execute.mockResolvedValueOnce({
            stages: [{ id: 'persisted', state: 'rotated', expirationDate: '2030-01-01T00:00:00Z' }]
        });
        await select(element);
        expect(element.shadowRoot.textContent).toContain('persisted');
        element.remove();
        const reopened = await createComponent();
        execute.mockResolvedValueOnce({ stages: [{ id: 'persisted', state: 'rotated' }] });
        await select(reopened);
        expect(reopened.shadowRoot.textContent).toContain('persisted');
        expect(button(reopened, '削除')).toBeDefined();
    });
    it('手動削除は確認した行のIDと状態だけを送る', async () => {
        const element = await createComponent();
        execute.mockResolvedValueOnce({ stages: [{ id: 'old', state: 'rotated' }] });
        await select(element);
        LightningConfirm.open.mockResolvedValueOnce(true);
        execute.mockResolvedValueOnce({ state: 'complete', stages: [] });
        button(element, '削除').click();
        button(element, '削除').click();
        await flush();
        expect(actions()).toEqual(['deleteStage']);
        expect(execute.mock.calls[0][0].input).toMatchObject({
            stageId: 'old',
            stageState: 'rotated',
            confirmationId: apps[0].id
        });
        expect(element.shadowRoot.querySelector('section[aria-label="OAuthログイン情報"]')).toBeNull();
        await expect(element).toBeAccessible();
    });
    it('手動削除キャンセルではOAuthログイン情報を残す', async () => {
        const element = await createComponent();
        execute.mockResolvedValueOnce({ stages: [{ id: 'old', state: 'rotated' }] });
        await select(element);
        LightningConfirm.open.mockResolvedValueOnce(false);
        button(element, '削除').click();
        await flush();
        expect(execute).not.toHaveBeenCalled();
        expect(element.shadowRoot.textContent).toContain('old');
    });
    it.each(['unconfirmed', 'notStarted', 'remaining'])('削除の%sでは成功を通知せず再取得を促す', async (state) => {
        const element = await createComponent();
        execute.mockResolvedValueOnce({ stages: [{ id: 'old', state: 'rotated' }] });
        await select(element);
        const toast = jest.fn();
        element.addEventListener('lightning__showtoast', toast);
        LightningConfirm.open.mockResolvedValueOnce(true);
        execute.mockResolvedValueOnce({
            state: state === 'remaining' ? 'complete' : state,
            stages: [{ id: 'old', state: 'rotated' }]
        });
        button(element, '削除').click();
        await flush();
        expect(toast).not.toHaveBeenCalled();
        expect(element.shadowRoot.textContent).toContain('アプリを選択し直して現在の状態');
        expect(button(element, '削除')).toBeUndefined();
    });
    it('取得失敗を空一覧として表示しない', async () => {
        const element = await createComponent();
        execute.mockRejectedValueOnce(new Error('PRIVATE'));
        await select(element);
        expect(element.shadowRoot.textContent).not.toContain('PRIVATE');
        expect(element.shadowRoot.textContent).not.toContain('ステージに残っているOAuthログイン情報はありません');
        expect(button(element, '削除')).toBeUndefined();
    });
    it('適用失敗後の再実行では未適用を自動削除してやり直す', async () => {
        const element = await createComponent();
        await select(element);
        LightningConfirm.open.mockResolvedValue(true);
        execute
            .mockResolvedValueOnce({ stages: [] })
            .mockResolvedValueOnce({ state: 'complete', stages: [stage] })
            .mockRejectedValueOnce(new Error('PRIVATE'));
        button(element).click();
        await flush();
        expect(actions()).toEqual(['stages', 'generate', 'apply']);
        execute.mockClear();
        execute
            .mockResolvedValueOnce({ stages: [stage] })
            .mockResolvedValueOnce({ state: 'complete', stages: [] })
            .mockResolvedValueOnce({ state: 'complete', stages: [stage] })
            .mockResolvedValueOnce({ state: 'complete', stages: [{ ...stage, state: 'rotated' }] });
        button(element).click();
        await flush();
        expect(actions()).toEqual(['stages', 'deleteStage', 'generate', 'apply']);
        expect(element.shadowRoot.textContent).not.toContain('PRIVATE');
    });
    it.each(['stages', 'confirmation', 'deleteStage', 'generate', 'apply'])(
        '%s待機中の離脱後は後続要求と成功通知を出さない',
        async (phase) => {
            const element = await createComponent();
            await select(element);
            let resolve;
            const pending = new Promise((done) => {
                resolve = done;
            });
            const results = {
                stages: { stages: phase === 'deleteStage' ? [stage] : [] },
                deleteStage: { state: 'complete', stages: [] },
                generate: { state: 'complete', stages: [stage] },
                apply: { state: 'complete', stages: [{ ...stage, state: 'rotated' }] }
            };
            execute.mockImplementation(({ input }) => {
                return input.action === phase ? pending : Promise.resolve(results[input.action]);
            });
            if (phase === 'confirmation') ExternalClientAppCredentialModal.open.mockReturnValueOnce(pending);
            const toast = jest.fn();
            element.addEventListener('lightning__showtoast', toast);
            button(element).click();
            await flush();
            const beforeRemoval = actions();
            element.remove();
            resolve(phase === 'confirmation' ? apps[0].id : results[phase]);
            await flush();
            expect(actions()).toEqual(beforeRemoval);
            expect(toast).not.toHaveBeenCalled();
        }
    );
    it('同じ画面を再接続しても離脱前の生成結果を適用しない', async () => {
        const element = await createComponent();
        await select(element);
        let resolve;
        const pending = new Promise((done) => {
            resolve = done;
        });
        execute.mockResolvedValueOnce({ stages: [] }).mockReturnValueOnce(pending);
        button(element).click();
        await flush();
        element.remove();
        execute.mockResolvedValueOnce({ applications: apps });
        document.body.appendChild(element);
        await flush();
        resolve({ state: 'complete', stages: [stage] });
        await flush();
        expect(actions()).not.toContain('apply');
    });
    it('送信済みの認証解除を待ち、最後の接続だけが再照会する', async () => {
        const element = await createComponent();
        let finish;
        LightningConfirm.open.mockResolvedValueOnce(true);
        revokeAuthentication.mockImplementationOnce(
            () =>
                new Promise((resolve) => {
                    finish = resolve;
                })
        );
        button(element, '認証解除').click();
        await flush();
        element.remove();
        document.body.appendChild(element);
        element.remove();
        document.body.appendChild(element);
        await flush();
        expect(getAuthentication).toHaveBeenCalledTimes(1);
        getAuthentication.mockResolvedValueOnce({ status: 'REQUIRED' });
        finish();
        await flush();
        expect(getAuthentication).toHaveBeenCalledTimes(2);
        expect(button(element, '認証解除')).toBeUndefined();
        expect(execute).toHaveBeenCalledTimes(1);
    });
    it('適用待機中に離脱して戻るとサーバーの適用済み状態を再取得する', async () => {
        const element = await createComponent();
        await select(element);
        let resolve;
        const pending = new Promise((done) => {
            resolve = done;
        });
        execute
            .mockResolvedValueOnce({ stages: [] })
            .mockResolvedValueOnce({ state: 'complete', stages: [stage] })
            .mockReturnValueOnce(pending);
        button(element).click();
        await flush();
        element.remove();
        execute
            .mockResolvedValueOnce({ applications: apps })
            .mockResolvedValueOnce({ stages: [{ ...stage, state: 'rotated' }] });
        document.body.appendChild(element);
        await flush();
        expect(actions()).toEqual(['stages', 'generate', 'apply']);
        resolve({ state: 'complete', stages: [{ ...stage, state: 'rotated' }] });
        await flush();
        expect(actions()).toEqual(['stages', 'generate', 'apply', 'list', 'stages']);
        const cells = [...element.shadowRoot.querySelectorAll('tbody td')].map((cell) => cell.textContent);
        expect(cells).toContain('適用済み');
        expect(cells).not.toContain('未適用');
        await expect(element).toBeAccessible();
    });
    it('復帰時に選択アプリが候補から消えた場合は選択を解除する', async () => {
        const element = await createComponent();
        execute.mockResolvedValueOnce({ stages: [{ ...stage, state: 'rotated' }] });
        await select(element);
        element.remove();
        execute.mockResolvedValueOnce({ applications: [] });
        document.body.appendChild(element);
        await flush();
        expect(actions()).toEqual(['list']);
        expect(element.shadowRoot.querySelector('input[role="combobox"]').value).toBe('');
        expect(button(element)).toBeUndefined();
        expect(button(element, '削除')).toBeUndefined();
    });
    it('復帰時の再取得に失敗しても離脱前の一覧を表示しない', async () => {
        const element = await createComponent();
        execute.mockResolvedValueOnce({ stages: [{ ...stage, state: 'rotated' }] });
        await select(element);
        element.remove();
        execute.mockResolvedValueOnce({ applications: apps }).mockRejectedValueOnce(new Error('PRIVATE'));
        document.body.appendChild(element);
        await flush();
        expect(actions()).toEqual(['list', 'stages']);
        expect(button(element, '削除')).toBeUndefined();
        expect(element.shadowRoot.querySelector('[role="alert"]')).not.toBeNull();
        expect(element.shadowRoot.textContent).not.toContain('PRIVATE');
    });
    it('手動削除の確認中に離脱した場合は削除しない', async () => {
        const element = await createComponent();
        execute.mockResolvedValueOnce({ stages: [{ id: 'old', state: 'rotated' }] });
        await select(element);
        let resolve;
        LightningConfirm.open.mockReturnValueOnce(
            new Promise((done) => {
                resolve = done;
            })
        );
        button(element, '削除').click();
        await flush();
        element.remove();
        resolve(true);
        await flush();
        expect(execute).not.toHaveBeenCalled();
    });
    it.each(['generate', 'apply', 'deleteStage'])('%sの変更前拒否は公開案内を表示して後続を停止する', async (phase) => {
        const element = await createComponent();
        await select(element);
        execute.mockImplementation(({ input }) => {
            if (input.action === phase)
                return Promise.resolve({ state: 'notStarted', message: '公開された設定確認案内' });
            if (input.action === 'stages') return Promise.resolve({ stages: phase === 'deleteStage' ? [stage] : [] });
            return Promise.resolve({ state: 'complete', stages: [stage] });
        });
        const toast = jest.fn();
        element.addEventListener('lightning__showtoast', toast);
        button(element).click();
        await flush();
        expect(element.shadowRoot.textContent).toContain('公開された設定確認案内');
        expect(element.shadowRoot.textContent).not.toContain('完了を確認できません');
        expect(actions().at(-1)).toBe(phase);
        expect(toast).not.toHaveBeenCalled();
    });
    it('手動削除の変更前拒否も公開案内を表示する', async () => {
        const element = await createComponent();
        execute.mockResolvedValueOnce({ stages: [{ id: 'old', state: 'rotated' }] });
        await select(element);
        LightningConfirm.open.mockResolvedValueOnce(true);
        execute.mockResolvedValueOnce({ state: 'notStarted', message: '公開された削除拒否案内' });
        button(element, '削除').click();
        await flush();
        expect(element.shadowRoot.textContent).toContain('公開された削除拒否案内');
        expect(element.shadowRoot.textContent).not.toContain('削除の完了を確認できません');
    });
    it('生成キャンセルは事前参照だけで変更を送らない', async () => {
        const element = await createComponent();
        await select(element);
        ExternalClientAppCredentialModal.open.mockResolvedValueOnce(null);
        button(element).click();
        await flush();
        expect(actions()).toEqual(['stages']);
    });
    it('空一覧ではセクションと再取得操作を表示しない', async () => {
        const element = await createComponent();
        await select(element);
        expect(element.shadowRoot.querySelector('section[aria-label="OAuthログイン情報"]')).toBeNull();
        expect(button(element, '再取得')).toBeUndefined();
        expect(element.shadowRoot.querySelector('button[title="選択を解除"]')).not.toBeNull();
    });
    it('未認証では標準認証リンクだけを表示する', async () => {
        const element = await createComponent({ status: 'REQUIRED', url: '/auth' });
        expect(element.shadowRoot.querySelector('a').getAttribute('href')).toBe('/auth');
        expect(element.shadowRoot.querySelector('input[role="combobox"]')).toBeNull();
    });
    it('接続確認不能でも有効な認証URLを表示する', async () => {
        const element = await createComponent({ status: 'UNAVAILABLE' });
        expect(element.shadowRoot.querySelector('.c-authentication a').getAttribute('href')).toBe('/auth');
        expect(element.shadowRoot.querySelector('input[role="combobox"]')).toBeNull();
        expect(button(element, '認証解除')).toBeUndefined();
        expect(execute).not.toHaveBeenCalled();
        expect(getAuthenticationUrl).toHaveBeenCalledTimes(1);
    });
    it('状態取得の例外後も認証URLを独立して取得する', async () => {
        getAuthentication.mockRejectedValueOnce(new Error('PRIVATE'));
        const element = await createComponent();
        expect(element.shadowRoot.querySelector('.c-authentication a')).not.toBeNull();
        expect(element.shadowRoot.textContent).not.toContain('PRIVATE');
        expect(element.shadowRoot.querySelector('input[role="combobox"]')).toBeNull();
        expect(execute).not.toHaveBeenCalled();
    });
    it('URL取得失敗後も個人設定で許可した接続をページを開き直すと確認できる', async () => {
        getAuthenticationUrl.mockRejectedValueOnce(new Error('PRIVATE'));
        const element = await createComponent({ status: 'UNAVAILABLE' });
        expect(element.shadowRoot.querySelector('.c-authentication a')).toBeNull();
        expect(button(element, '認証')).toBeUndefined();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain(
            'ExternalClientAppManager の認証開始URLを取得できませんでした'
        );
        expect(element.shadowRoot.querySelector('.c-authentication')).toBeNull();
        expect(element.shadowRoot.textContent).not.toContain('認証ボタンをクリック');
        expect(element.shadowRoot.textContent).not.toContain('PRIVATE');
        expect(execute).not.toHaveBeenCalled();
        getAuthentication.mockResolvedValueOnce({ status: 'AUTHENTICATED' });
        expect(button(element, '接続を再確認')).toBeUndefined();
        element.remove();
        document.body.appendChild(element);
        await flush();
        expect(getAuthentication).toHaveBeenCalledTimes(2);
        expect(getAuthenticationUrl).toHaveBeenCalledTimes(1);
        expect(actions()).toEqual(['list']);
        expect(element.shadowRoot.querySelector('input[role="combobox"]')).not.toBeNull();
    });
    it('確認中は状態を表示して認証や再確認の重複操作を防ぐ', async () => {
        getAuthentication.mockImplementationOnce(() => new Promise(() => {}));
        const element = await createComponent();
        expect(element.shadowRoot.textContent).toContain('認証状態を確認しています');
        expect(element.shadowRoot.querySelector('header lightning-spinner').variant).toBe('brand');
        expect(button(element, '認証')).toBeUndefined();
        expect(button(element, '接続を再確認')).toBeUndefined();
        expect(element.shadowRoot.querySelector('input[role="combobox"]')).toBeNull();
    });
    it.each(['認証状態の確認', '認証開始URLの取得'])('%sが30秒後に成功しても結果を表示する', async (step) => {
        jest.useFakeTimers({ doNotFake: ['setImmediate', 'nextTick'] });
        try {
            let finish;
            const pending = new Promise((resolve) => {
                finish = resolve;
            });
            const urlStep = step === '認証開始URLの取得';
            (urlStep ? getAuthenticationUrl : getAuthentication).mockReturnValueOnce(pending);
            const element = await createComponent({ status: 'REQUIRED' });
            expect(getAuthentication).toHaveBeenCalledTimes(1);
            jest.advanceTimersByTime(31000);
            await flush();
            expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
            finish(urlStep ? '/authenticate' : { status: 'AUTHENTICATED' });
            await flush();
            const authenticationLink = element.shadowRoot.querySelector('.c-authentication a');
            const applicationInput = element.shadowRoot.querySelector('input[role="combobox"]');
            expect(authenticationLink?.getAttribute('href')).toBe(urlStep ? '/authenticate' : undefined);
            expect(Boolean(applicationInput)).toBe(!urlStep);
        } finally {
            jest.useRealTimers();
        }
    });
    it('認証し直して戻った画面では接続を確認して操作を許可する', async () => {
        const before = await createComponent({ status: 'UNAVAILABLE' });
        expect(before.shadowRoot.querySelector('.c-authentication a')).not.toBeNull();
        before.remove();
        const after = await createComponent();
        expect(after.shadowRoot.querySelector('.c-authentication')).toBeNull();
        expect(after.shadowRoot.querySelector('input[role="combobox"]')).not.toBeNull();
        expect(button(after, '認証解除')).toBeDefined();
    });
});
