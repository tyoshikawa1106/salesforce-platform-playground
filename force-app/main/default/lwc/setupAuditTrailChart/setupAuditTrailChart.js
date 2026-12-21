import { api, LightningElement } from 'lwc';

// 日付バーに日本語の曜日を添える
const WEEKDAYS = ['日', '月', '火', '水', '木', '金', '土'];
// 目盛りと件数を同じ表記に統一
const NUMBER_FORMAT = new Intl.NumberFormat('ja-JP');

/**
 * グループごとの件数の加算
 */
function accumulate(groups, key, label, filter, count) {
    // 空欄の件数も保持し、実際に「-」という値がある場合は区別
    const hasValue = Boolean(key?.trim() && label?.trim());
    // 空欄は一つのグループにまとめる
    const groupKey = hasValue ? key : null;
    // 同じ値の既存集計を検索
    const group = groups.get(groupKey);
    // 登録済みの分類は件数だけを更新
    if (group) {
        // 同じ分類の件数を累積
        group.count += count;
    } else {
        // 表示名と絞り込み条件を初回に確定
        groups.set(groupKey, {
            key: groupKey,
            label: hasValue ? label : '-',
            filter: hasValue ? filter : null,
            count
        });
    }
}

/**
 * 件数順のグループ一覧
 */
function rank(groups) {
    // 同数の場合は表示名順に並べる
    return [...groups.values()].sort((a, b) => b.count - a.count || a.label.localeCompare(b.label));
}

/**
 * 設定変更履歴の集計グラフ
 */
export default class SetupAuditTrailChart extends LightningElement {
    // 初回入力まではグラフを表示しない
    charts = [];
    // 描画行から親に返す条件を引く
    selections = new Map();
    // 集計元を表示データとは別に保持
    values = [];

    /**
     * グラフの集計区分の取得
     */
    @api
    get buckets() {
        // 親が指定した集計を返す
        return this.values;
    }

    /**
     * グラフの集計区分の設定
     */
    set buckets(values) {
        // 未指定の場合は空の集計に戻す
        this.values = values || [];
        // 変更後の値から全グラフを再計算
        this.updateCharts();
    }

    /**
     * 集計結果からグラフの表示を更新
     */
    updateCharts() {
        // 同姓同名でも利用者別に集計
        const users = new Map();
        // ユーザーを補足するログイン名を管理
        const loginNames = new Map();
        // 操作ごとの集計先を用意
        const actions = new Map();
        // セクションごとの集計先を用意
        const sections = new Map();
        // 日ごとの集計先を用意
        const dates = new Map();
        // 名前空間ごとの集計先を用意
        const namespaces = new Map();
        // 代理ユーザーごとの集計先を用意
        const delegates = new Map();
        // 以前の行の絞り込み条件を破棄
        this.selections = new Map();
        // 履歴を一度走査して各区分に反映
        for (const bucket of this.values) {
            // 各区分の識別値と件数を取り出す
            const { userId, userName, loginName, action, section, day, count, namespacePrefix, delegateUser } = bucket;
            // 利用者とログイン名を関連付けられる場合だけ保持
            if (userId && loginName) {
                // ツールチップから同名の利用者を区別
                loginNames.set(userId, loginName);
            }
            // 選択時に検索欄へ引き継ぐ氏名がなければログイン名を使う。
            const userLabel = userName || loginName;
            // 棒の表示と履歴側の選択ラベルに同じ名前を使う。
            accumulate(users, userId, userLabel, { userId, userName: userLabel }, count);
            // アクションの検索条件と件数を登録
            accumulate(actions, action, action, { action }, count);
            // セクションの検索条件と件数を登録
            accumulate(sections, section, section, { section }, count);
            // 日付の検索条件と件数を登録
            accumulate(dates, day, day, { day }, count);
            // 名前空間と代理ユーザーは値がある履歴だけを集計
            if (namespacePrefix?.trim()) {
                // 名前空間は表示専用として加算
                accumulate(namespaces, namespacePrefix, namespacePrefix, null, count);
            }
            // 代理操作の履歴だけを対象にする
            if (delegateUser?.trim()) {
                // 代理ユーザーは表示専用として加算
                accumulate(delegates, delegateUser, delegateUser, null, count);
            }
        }
        // 新しい日付から表示
        const days = [...dates.values()].sort((a, b) => b.label.localeCompare(a.label));
        // 画面の表示順に六つのグラフを構築
        this.charts = [
            this.makeChart('users', 'ユーザー', rank(users), (row) => {
                // 同姓同名でも、棒にフォーカスした状態で対象ユーザーを識別できるようにする。
                const identity = loginNames.get(row.key) || row.key;
                // 表示名とユーザー識別用の補足を分離
                return {
                    tooltip: identity || row.label,
                    buttonName: identity && identity !== row.label ? row.label + '（' + identity + '）' : row.label
                };
            }),
            this.makeChart('namespaces', '名前空間プレフィックス', rank(namespaces)),
            this.makeChart('actions', 'アクション', rank(actions)),
            this.makeChart('sections', 'セクション', rank(sections)),
            this.makeChart('days', '日付', days, (row) => {
                // 集計日の曜日がブラウザーのタイムゾーンで変わらないようにする。
                const weekday = new Date(row.label + 'T00:00:00Z').getUTCDay();
                // 週末の色と曜日を日付に付加
                return {
                    weekday: WEEKDAYS[weekday],
                    weekdayClass: weekday === 6 ? 'c-saturday' : weekday === 0 ? 'c-sunday' : ''
                };
            }),
            this.makeChart('delegates', '代理ユーザー', rank(delegates))
        ];
    }

    /**
     * 集計結果からグラフの表示データを作成
     */
    makeChart(key, title, rows, describeRow = () => ({})) {
        // 最大件数を覆うように整数の間隔で目盛りを作る。
        const peak = rows.reduce((value, row) => Math.max(value, row.count), 0);
        // 四区間に収まる目盛り幅を求める
        const step = Math.max(1, Math.ceil(peak / 4));
        // 棒の長さの基準値を決定
        const max = step * 4;
        // 目盛りと各行をテンプレートへ渡す
        return {
            key,
            title,
            hasRows: rows.length > 0,
            // 最長の件数が最大の棒の右にも収まるよう、全行で同じ余白を使う。
            countSpace: '--c-count-space:' + NUMBER_FORMAT.format(peak).length + 'ch',
            ticks: Array.from({ length: 5 }, (_, index) => ({
                key: index,
                label: NUMBER_FORMAT.format(index * step)
            })),
            rows: rows.map((row, index) => {
                // 分類内で一意の行を識別
                const id = key + '-' + index;
                // 表示と読み上げで件数表記を統一
                const formattedCount = NUMBER_FORMAT.format(row.count);
                // 選択可能な行だけ条件を保持
                if (row.filter) {
                    // ボタンから検索条件を参照できるようにする
                    this.selections.set(id, row.filter);
                }
                // 分類固有の表示情報を取得
                const description = describeRow(row);
                // 件数に比例した棒と操作ラベルを組み立てる
                return {
                    label: row.label,
                    tooltip: row.label,
                    ...description,
                    id,
                    formattedCount,
                    buttonLabel: (description.buttonName ?? row.label) + ' ' + formattedCount + '件',
                    style: 'width:' + (100 * row.count) / max + '%',
                    disabled: !row.filter
                };
            })
        };
    }

    /**
     * グラフからの履歴絞り込み
     */
    selectSegment(event) {
        // 選択した棒に対応する検索条件を取得
        const filter = this.selections.get(event.currentTarget.dataset.id);
        // 親画面に履歴の絞り込みを依頼
        this.dispatchEvent(new CustomEvent('selectfilter', { detail: filter }));
    }
}
