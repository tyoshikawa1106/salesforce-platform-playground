import { createElement } from 'lwc';
import Chart from 'c/setupAuditTrailChart';

afterEach(() => {
    document.body.replaceChildren();
});

it('shows the username only in the tooltip and preserves chart blank rules', async () => {
    const chart = createElement('c-setup-audit-trail-chart', { is: Chart });
    chart.buckets = [
        {
            userId: '005000000000001',
            userName: '山田 太郎',
            loginName: 'viewer@example.com',
            action: 'changedApexClass',
            section: 'Apex クラス',
            day: '2026-11-15',
            count: 2
        },
        { userId: '005000000000001', userName: '山田 太郎', day: '2026-11-14', count: 3 },
        { count: 4 }
    ];
    document.body.appendChild(chart);
    await Promise.resolve();
    const [users, namespaces, actions, sections, dates, delegates] = chart.shadowRoot.querySelectorAll('section');
    for (const group of [users, actions, sections, dates]) {
        const area = group.querySelector('.c-chart-scroll');
        expect(area.getAttribute('role')).toBe('group');
        expect(area.tabIndex).toBe(0);
        expect(area.getAttribute('aria-label')).toBe(group.querySelector('h2').textContent.trim());
        const buttons = area.querySelectorAll('button');
        expect(buttons.length).toBeGreaterThan(0);
        for (const button of buttons) {
            const count = button.querySelector('.c-count').textContent;
            expect(count).toMatch(/^\d+$/);
            const name = button.getAttribute('aria-label');
            const row = button.closest('.c-chart-row');
            const label = row.querySelector('.slds-truncate span').firstChild.textContent.trim();
            expect(name).toContain(label);
            expect(name.endsWith(` ${count}件`)).toBe(true);
        }
    }
    const user = users.querySelector('[title="viewer@example.com"]');
    expect(user.textContent.trim()).toBe('山田 太郎');
    expect(users.textContent).not.toContain('viewer@example.com');
    expect(users.querySelector('button[aria-label="- 4件"]').disabled).toBe(true);
    expect(actions.querySelector('button[aria-label="changedApexClass 2件"]').disabled).toBe(false);
    expect(actions.querySelector('button[aria-label="- 7件"]')).not.toBeNull();
    expect(sections.querySelector('button[aria-label="Apex クラス 2件"]')).not.toBeNull();
    expect(dates.querySelector('button[aria-label="- 4件"]')).not.toBeNull();
    expect(namespaces.textContent).toContain('集計対象の値がありません。');
    expect(delegates.textContent).toContain('集計対象の値がありません。');

    const onSelect = jest.fn();
    chart.addEventListener('selectfilter', onSelect);
    users.querySelector('button[aria-label="山田 太郎（viewer@example.com） 5件"]').click();
    expect(onSelect.mock.calls[0][0].detail).toEqual({ userId: '005000000000001', userName: '山田 太郎' });
});

it('keeps a rare action selectable independently of the width of its bar', async () => {
    const chart = createElement('c-setup-audit-trail-chart', { is: Chart });
    chart.buckets = [
        { action: 'frequent', count: 199999 },
        { action: 'rare', count: 1 }
    ];
    document.body.appendChild(chart);
    await Promise.resolve();
    const button = chart.shadowRoot.querySelector('button[aria-label="rare 1件"]');
    expect(button.style.width).toBe('');
    const bar = button.querySelector('.c-bar-fill');
    expect(parseFloat(bar.style.width)).toBeLessThan(0.01);
    expect(bar.nextElementSibling.textContent).toBe('1');
    expect(chart.shadowRoot.querySelector('button[aria-label="frequent 199,999件"] .c-count').textContent).toBe(
        '199,999'
    );
    const select = jest.fn();
    chart.addEventListener('selectfilter', select);
    button.click();
    expect(select.mock.calls[0][0].detail).toEqual({ action: 'rare' });
});

it('distinguishes equally frequent users with the same name when choosing a bar', async () => {
    const chart = createElement('c-setup-audit-trail-chart', { is: Chart });
    chart.buckets = [
        { userId: 'first', userName: '同名', loginName: 'first@example.com', count: 1 },
        { userId: 'second', userName: '同名', count: 1 }
    ];
    document.body.appendChild(chart);
    await Promise.resolve();
    const select = jest.fn();
    chart.addEventListener('selectfilter', select);
    const users = chart.shadowRoot.querySelector('section');
    users.querySelector('button[aria-label="同名（first@example.com） 1件"]').click();
    users.querySelector('button[aria-label="同名（second） 1件"]').click();
    expect(select.mock.calls.map(([event]) => event.detail.userId)).toEqual(['first', 'second']);
});

it('集計が空のときも各グラフの領域名と表示見出しが一致する', async () => {
    const chart = createElement('c-setup-audit-trail-chart', { is: Chart });
    chart.buckets = [];
    document.body.appendChild(chart);
    const groups = chart.shadowRoot.querySelectorAll('section');
    expect(groups).toHaveLength(6);
    for (const group of groups) {
        const title = group.querySelector('h2').textContent.trim();
        expect(title).not.toBe('');
        expect(group.getAttribute('aria-label')).toBe(title);
        expect(group.querySelector('button')).toBeNull();
    }
    await expect(chart).toBeAccessible();
});
