import { createElement } from 'lwc';
import Chart from 'c/loginHistoryChart';

afterEach(() => {
    document.body.replaceChildren();
});

it('keeps all login IDs selectable while rendering only a window of bars', async () => {
    const chart = createElement('c-login-history-chart', { is: Chart });
    const rows = Array.from({ length: 60000 }, (_, index) => ({
        label: String(index),
        count: 1,
        filter: { recordId: String(index) }
    }));
    chart.groups = [{ key: 'recordId', title: 'ID', rows }];
    document.body.appendChild(chart);
    await Promise.resolve();
    const area = chart.shadowRoot.querySelector('.c-chart-scroll');
    expect(area.getAttribute('role')).toBe('group');
    expect(area.tabIndex).toBe(0);
    expect(area.getAttribute('aria-label')).toBe('ID');
    expect(chart.shadowRoot.querySelector('h2').textContent.trim()).toBe('ID');
    const first = area.querySelectorAll('button');
    expect(first).toHaveLength(40);
    first.forEach((button, index) => {
        expect(button.dataset.id).toBe(`recordId-${index}`);
        expect(button.getAttribute('aria-label')).toBe(`${index} 1件`);
        expect(button.querySelector('.c-count').textContent).toBe('1');
        expect(button.disabled).toBe(false);
    });
    jest.spyOn(area.querySelector('.c-chart-row'), 'getBoundingClientRect').mockReturnValue({ height: 32 });
    area.scrollTop = 60000 * 32 - 300;
    area.dispatchEvent(new CustomEvent('scroll'));
    await Promise.resolve();
    expect(area.querySelectorAll('button')).toHaveLength(40);
    const last = area.querySelector('button[data-id="recordId-59999"]');
    expect(last.getAttribute('aria-label')).toBe('59999 1件');
    expect(last.querySelector('.c-count').textContent).toBe('1');
    const select = jest.fn();
    chart.addEventListener('selectfilter', select);
    last.click();
    expect(select.mock.calls[0][0].detail).toEqual({ recordId: '59999' });
});

it('集計が空のときは見出しと空の案内を表示し、選択ボタンを残さない', async () => {
    const chart = createElement('c-login-history-chart', { is: Chart });
    chart.groups = [{ key: 'recordId', title: 'ID', rows: [] }];
    document.body.appendChild(chart);
    const group = chart.shadowRoot.querySelector('section');
    expect(group.getAttribute('aria-label')).toBe('ID');
    expect(group.querySelector('h2').textContent.trim()).toBe('ID');
    expect(group.querySelector('p').textContent).toBe('集計対象の値がありません。');
    expect(group.querySelector('button')).toBeNull();
    await expect(chart).toBeAccessible();
});
