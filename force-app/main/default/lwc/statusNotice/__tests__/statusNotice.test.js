import { createElement } from 'lwc';
import StatusNotice from 'c/statusNotice';

afterEach(() => {
    document.body.replaceChildren();
});

it.each([
    ['案内', false, false, 'slds-theme_info', 'utility:info'],
    ['受付成功', true, false, 'slds-theme_success', 'utility:success'],
    ['処理中', false, true, 'slds-theme_info', null]
])('%sのSLDSテーマとアイコンを表示する', async (label, success, loading, theme, icon) => {
    const notice = createElement('c-status-notice', { is: StatusNotice });
    notice.setAttribute('role', 'status');
    notice.success = success;
    notice.loading = loading;
    notice.appendChild(document.createTextNode(label));
    document.body.appendChild(notice);
    const root = notice.shadowRoot;
    expect(root.querySelector('.slds-scoped-notification').classList.contains(theme)).toBe(true);
    expect(root.querySelector('lightning-icon')?.iconName ?? null).toBe(icon);
    expect(Boolean(root.querySelector('lightning-spinner'))).toBe(loading);
    await expect(notice).toBeAccessible();
});
