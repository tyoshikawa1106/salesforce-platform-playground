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
    await expect(chart).toBeAccessible();
    const area = chart.shadowRoot.querySelector('.c-chart-scroll');
    expect(area.querySelectorAll('button')).toHaveLength(40);
    jest.spyOn(area.querySelector('.c-chart-row'), 'getBoundingClientRect').mockReturnValue({ height: 32 });
    area.scrollTop = 60000 * 32 - 300;
    area.dispatchEvent(new CustomEvent('scroll'));
    await Promise.resolve();
    expect(area.querySelectorAll('button')).toHaveLength(40);
    const select = jest.fn();
    chart.addEventListener('selectfilter', select);
    area.querySelector('button[data-id="recordId-59999"]').click();
    expect(select.mock.calls[0][0].detail).toEqual({ recordId: '59999' });
});
