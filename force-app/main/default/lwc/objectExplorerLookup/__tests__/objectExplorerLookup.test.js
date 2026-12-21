import { createElement } from 'lwc';
import ObjectExplorerLookup from 'c/objectExplorerLookup';

/**
 * 参照検索用のコンポーネントを生成する
 */
function createLookup() {
    const element = createElement('c-object-explorer-lookup', { is: ObjectExplorerLookup });
    document.body.appendChild(element);
    return element;
}
/**
 * 非同期処理と画面の更新を待つ
 */
const flush = () => Promise.resolve();
afterEach(() => {
    document.body.replaceChildren();
    jest.restoreAllMocks();
});
it('検索と候補選択を値だけのイベントで親へ通知する', async () => {
    const element = createLookup();
    const change = jest.fn();
    const pick = jest.fn();
    element.addEventListener('searchchange', change);
    element.addEventListener('candidatepick', pick);
    const input = element.shadowRoot.querySelector('input');
    input.value = '取引先';
    input.dispatchEvent(new CustomEvent('input'));
    expect(change.mock.calls[0][0].detail).toEqual({ value: '取引先' });
    element.candidatesOpen = true;
    element.candidateView = {
        items: [{ value: 'Account', label: '取引先', domId: 'account-option', position: 1, total: 1, selected: true }],
        topStyle: '',
        bottomStyle: ''
    };
    element.activeObjectOptionId = 'account-option';
    await flush();
    const option = element.shadowRoot.querySelector('[role="option"]');
    expect(option.querySelector('c-lookup-object-icon').objectApiName).toBe('Account');
    option.click();
    expect(pick.mock.calls[0][0].detail).toEqual({ apiName: 'Account' });
    await expect(element).toBeAccessible();
});
it('IME変換中は確定せず、キー移動にはDOMの座標だけを通知する', () => {
    const element = createLookup();
    const keys = jest.fn();
    element.addEventListener('searchkey', keys);
    const input = element.shadowRoot.querySelector('input');
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', isComposing: true }));
    expect(keys).not.toHaveBeenCalled();
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown', cancelable: true }));
    expect(keys.mock.calls[0][0].detail).toMatchObject({ key: 'ArrowDown' });
    expect(keys.mock.calls[0][0].detail).not.toHaveProperty('target');
});
it('選択済みでは検索せず、解除要求だけを親へ通知する', async () => {
    const element = createLookup();
    element.selected = { apiName: 'Account' };
    element.selectedLabel = '取引先';
    const clear = jest.fn();
    element.addEventListener('clear', clear);
    await flush();
    expect(element.shadowRoot.querySelector('input')).toBeNull();
    expect(element.shadowRoot.querySelector('[role="combobox"]').textContent.trim()).toBe('取引先');
    element.shadowRoot.querySelector('button[aria-label="対象オブジェクトの選択を解除"]').click();
    expect(clear).toHaveBeenCalledTimes(1);
    await expect(element).toBeAccessible();
});

it('SLDSの自然な行高を親へ通知し、親のスクロール位置を適用する', async () => {
    const element = createLookup();
    const scroll = jest.fn();
    element.addEventListener('candidatescroll', scroll);
    jest.spyOn(Element.prototype, 'getBoundingClientRect').mockReturnValue({ height: 41.996 });
    element.candidatesOpen = true;
    element.candidateView = {
        items: [{ value: 'Account', label: '取引先', domId: 'account-option', position: 1, total: 1 }],
        topStyle: '',
        bottomStyle: ''
    };
    await flush();
    expect(scroll.mock.calls[0][0].detail.rowHeight).toBe(41.996);
    element.candidateRowHeight = 41.996;
    element.candidateScrollTop = 83.972;
    element.candidateView = { ...element.candidateView };
    await flush();
    expect(element.shadowRoot.querySelector('[role="listbox"]').scrollTop).toBe(83.972);
    expect(scroll).toHaveBeenCalledTimes(1);
});

it('選択済みのDeleteだけが解除を要求し、IME変換中と無効時は値を維持する', async () => {
    const element = createLookup();
    element.selected = { apiName: 'Account' };
    const clear = jest.fn();
    const search = jest.fn();
    element.addEventListener('clear', clear);
    element.addEventListener('searchkey', search);
    await flush();
    const input = element.shadowRoot.querySelector('[role="combobox"]');
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Delete', isComposing: true }));
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Backspace' }));
    expect(clear).not.toHaveBeenCalled();
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Delete', cancelable: true }));
    expect(clear).toHaveBeenCalledTimes(1);
    expect(search).not.toHaveBeenCalled();
    element.disabled = true;
    await flush();
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Delete' }));
    expect(clear).toHaveBeenCalledTimes(1);
});
