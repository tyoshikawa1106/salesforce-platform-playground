import { createElement } from 'lwc';
import StatusNotice from 'c/statusNotice';

afterEach(() => {
    document.body.replaceChildren();
});

it.each([
    ['案内', false, 'slds-theme_info', 'utility:info'],
    ['受付成功', true, 'slds-theme_success', 'utility:success']
])('%sのSLDSテーマとアイコンを表示する', async (label, success, theme, icon) => {
    const notice = createElement('c-status-notice', { is: StatusNotice });
    notice.setAttribute('role', 'status');
    notice.success = success;
    notice.appendChild(document.createTextNode(label));
    document.body.appendChild(notice);
    const root = notice.shadowRoot;
    expect(root.querySelector('.slds-scoped-notification').classList.contains(theme)).toBe(true);
    expect(root.querySelector('lightning-icon')?.iconName ?? null).toBe(icon);
    expect(root.querySelector('lightning-spinner')).toBeNull();
    await expect(notice).toBeAccessible();
});


it('処理中は背景のない本文とブランド色のスピナーを表示する', async () => {
    const notice = createElement('c-status-notice', { is: StatusNotice });
    notice.loading = true;
    notice.setAttribute('role', 'status');
    notice.appendChild(document.createTextNode('ユーザーを保存中です。'));
    document.body.appendChild(notice);
    expect(notice.shadowRoot.querySelector('.slds-scoped-notification')).toBeNull();
    expect(notice.shadowRoot.querySelector('lightning-spinner').variant).toBe('brand');
    await expect(notice).toBeAccessible();
});
