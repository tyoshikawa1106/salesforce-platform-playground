import { api, LightningElement } from 'lwc';

const WINDOW_SIZE = 40;
const WINDOW_BUFFER = 8;
const WEEKDAYS = ['日', '月', '火', '水', '木', '金', '土'];
const NUMBER_FORMAT = new Intl.NumberFormat('ja-JP');

function accumulate(groups, key, label, filter, count) {
    // 空欄の件数も保持し、実際に「-」という値がある場合は区別する。
    const hasValue = Boolean(key?.trim() && label?.trim());
    const groupKey = hasValue ? key : null;
    const group = groups.get(groupKey);
    if (group) {
        group.count += count;
    } else {
        groups.set(groupKey, {
            key: groupKey,
            label: hasValue ? label : '-',
            filter: hasValue ? filter : null,
            count
        });
    }
}

function rank(groups) {
    return [...groups.values()].sort((a, b) => b.count - a.count || a.label.localeCompare(b.label));
}

export default class SetupAuditTrailChart extends LightningElement {
    charts = [];
    selections = new Map();
    values = [];

    @api
    get buckets() {
        return this.values;
    }

    set buckets(values) {
        this.values = values || [];
        this.updateCharts();
    }

    updateCharts() {
        const users = new Map();
        const loginNames = new Map();
        const actions = new Map();
        const sections = new Map();
        const dates = new Map();
        const namespaces = new Map();
        const delegates = new Map();
        this.selections = new Map();
        for (const bucket of this.values) {
            const { userId, userName, loginName, action, section, day, count, namespacePrefix, delegateUser } = bucket;
            if (userId && loginName) {
                loginNames.set(userId, loginName);
            }
            // 選択時に検索欄へ引き継ぐ氏名がなければログイン名を使う。
            const userLabel = userName || loginName;
            // 棒の表示と履歴側の選択ラベルに同じ名前を使う。
            accumulate(users, userId, userLabel, { userId, userName: userLabel }, count);
            accumulate(actions, action, action, { action }, count);
            accumulate(sections, section, section, { section }, count);
            accumulate(dates, day, day, { day }, count);
            // 名前空間と代理ユーザーは値がある履歴だけを集計する。
            if (namespacePrefix?.trim()) {
                accumulate(namespaces, namespacePrefix, namespacePrefix, null, count);
            }
            if (delegateUser?.trim()) {
                accumulate(delegates, delegateUser, delegateUser, null, count);
            }
        }
        const days = [...dates.values()].sort((a, b) => b.label.localeCompare(a.label));
        this.charts = [
            this.makeChart('users', 'ユーザー', rank(users), row => {
                // 同姓同名でも、棒にフォーカスした状態で対象ユーザーを識別できるようにする。
                const identity = loginNames.get(row.key) || row.key;
                return {
                    tooltip: identity || row.label,
                    buttonName: identity && identity !== row.label ? row.label + '（' + identity + '）' : row.label
                };
            }),
            this.makeChart('namespaces', '名前空間プレフィックス', rank(namespaces)),
            this.makeChart('actions', 'アクション', rank(actions)),
            this.makeChart('sections', 'セクション', rank(sections)),
            this.makeChart('days', '日付', days, row => {
                // 集計日の曜日がブラウザーのタイムゾーンで変わらないようにする。
                const weekday = new Date(row.label + 'T00:00:00Z').getUTCDay();
                return {
                    weekday: WEEKDAYS[weekday],
                    weekdayClass: weekday === 6 ? 'c-saturday' : weekday === 0 ? 'c-sunday' : ''
                };
            }),
            this.makeChart('delegates', '代理ユーザー', rank(delegates))
        ];
    }

    // ログイン履歴は分類別に集計済みの行を同じ棒グラフに表示する。
    @api
    get groups() {
        return this.loginGroups;
    }

    set groups(groups) {
        // 次の結果に切り替える前に以前の絞り込み先を破棄する。
        this.selections = new Map();
        // 親画面で確定した分類順と行順を維持する。
        this.loginGroups = groups || [];
        this.charts = this.loginGroups.map(group => {
            const peak = group.rows.reduce((value, row) => Math.max(value, row.count), 0);
            return this.loginChart(group, peak, 0);
        });
    }

    loginChart(group, peak, start) {
        const virtual = group.rows.length > WINDOW_SIZE;
        const rows = virtual ? group.rows.slice(start, start + WINDOW_SIZE) : group.rows;
        const chart = this.makeChart(group.key, group.title, rows, undefined, peak, start);
        if (virtual) {
            chart.start = start;
            chart.peak = peak;
            chart.scrollClass = 'c-chart-scroll c-window';
            chart.before = 'height:calc(' + start + ' * var(--slds-g-sizing-9, 2rem))';
            chart.after = 'height:calc(' + (group.rows.length - start - rows.length) + ' * var(--slds-g-sizing-9, 2rem))';
        }
        return chart;
    }

    scrollChart(event) {
        const area = event.currentTarget;
        const index = Number(area.dataset.index);
        const chart = this.charts[index];
        if (chart.start == null) return;
        const height = area.querySelector('.c-chart-row')?.getBoundingClientRect().height;
        if (!height) return;
        const group = this.loginGroups[index];
        const start = Math.max(0, Math.min(group.rows.length - WINDOW_SIZE, Math.floor(area.scrollTop / height) - WINDOW_BUFFER));
        if (start === chart.start) return;
        for (const row of chart.rows) this.selections.delete(row.id);
        const charts = [...this.charts];
        charts[index] = this.loginChart(group, chart.peak, start);
        this.charts = charts;
    }

    makeChart(key, title, rows, describeRow = () => ({}), knownPeak, start = 0) {
        // 最大件数を覆うように整数の間隔で目盛りを作る。
        const peak = knownPeak ?? rows.reduce((value, row) => Math.max(value, row.count), 0);
        const step = Math.max(1, Math.ceil(peak / 4));
        const max = step * 4;
        return {
            key,
            title,
            scrollClass: 'c-chart-scroll',
            hasRows: rows.length > 0,
            // 最長の件数が最大の棒の右にも収まるよう、全行で同じ余白を使う。
            countSpace: '--c-count-space:' + NUMBER_FORMAT.format(peak).length + 'ch',
            ticks: Array.from({ length: 5 }, (_, index) => ({
                key: index,
                label: NUMBER_FORMAT.format(index * step)
            })),
            rows: rows.map((row, index) => {
                const id = key + '-' + (start + index);
                const formattedCount = NUMBER_FORMAT.format(row.count);
                if (row.filter) {
                    this.selections.set(id, row.filter);
                }
                const description = describeRow(row);
                return {
                    label: row.label,
                    tooltip: row.label,
                    ...description,
                    id,
                    formattedCount,
                    buttonLabel: (description.buttonName ?? row.label) + ' ' + formattedCount + '件',
                    style: 'width:' + (100 * row.count / max) + '%',
                    disabled: !row.filter
                };
            })
        };
    }

    // 選択した棒の条件を履歴一覧へ渡す。
    selectSegment(event) {
        const filter = this.selections.get(event.currentTarget.dataset.id);
        this.dispatchEvent(new CustomEvent('selectfilter', { detail: filter }));
    }
}