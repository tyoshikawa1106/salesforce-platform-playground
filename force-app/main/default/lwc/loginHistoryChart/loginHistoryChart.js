import { api, LightningElement } from 'lwc';

// 一度に描画する行数を制限
const WINDOW_SIZE = 40;
// 上方向への移動に備えて先行描画
const WINDOW_BUFFER = 8;
// 目盛りと件数を同じ表記に統一
const NUMBER_FORMAT = new Intl.NumberFormat('ja-JP');

/**
 * ログイン履歴の集計グラフ
 */
export default class LoginHistoryChart extends LightningElement {
    // 初回入力まではグラフを表示しない
    charts = [];
    // 描画行から親に返す条件を引く
    selections = new Map();

    /**
     * グラフの集計グループ
     */
    @api
    get groups() {
        // 親が設定した分類を返す
        return this.loginGroups;
    }

    /**
     * グラフ用グループの組み立て
     */
    set groups(groups) {
        // 次の結果に切り替える前に以前の絞り込み先を破棄
        this.selections = new Map();
        // 親画面で確定した分類順と行順を維持
        this.loginGroups = groups || [];
        // 各分類の先頭から表示
        this.charts = this.loginGroups.map((group) => {
            // スクロール中も軸を固定するため全行の最大値を使用
            const peak = group.rows.reduce((value, row) => Math.max(value, row.count), 0);
            // 最初の表示範囲を生成
            return this.loginChart(group, peak, 0);
        });
    }

    /**
     * ログイン件数グラフの組み立て
     */
    loginChart(group, peak, start) {
        // 描画上限を超える場合だけ仮想化
        const virtual = group.rows.length > WINDOW_SIZE;
        // 描画する範囲だけを切り出す
        const rows = virtual ? group.rows.slice(start, start + WINDOW_SIZE) : group.rows;
        // 通し番号で検索条件を識別
        const chart = this.makeChart(group.key, group.title, rows, peak, start);
        // 仮想化した分類のスクロール領域を確保
        if (virtual) {
            // 表示範囲の重複更新を防ぐ
            chart.start = start;
            // 再描画でも同じ軸を使用
            chart.peak = peak;
            // 仮想化した行の高さを統一
            chart.scrollClass = 'c-chart-scroll c-window';
            // 描画範囲より前の高さを補う
            chart.before = 'height:calc(' + start + ' * var(--slds-g-sizing-9, 2rem))';
            // 残りの行の高さを補う
            chart.after =
                'height:calc(' + (group.rows.length - start - rows.length) + ' * var(--slds-g-sizing-9, 2rem))';
        }
        // 表示範囲の情報を含めて返す
        return chart;
    }

    /**
     * グラフのスクロール位置の反映
     */
    scrollChart(event) {
        // 操作されたスクロール領域を取得
        const area = event.currentTarget;
        // 親からの表示順で分類を特定
        const index = Number(area.dataset.index);
        // 現在の描画位置を参照
        const chart = this.charts[index];
        // 全件表示中は再描画しない
        if (chart.start == null)
            // 表示範囲が未確定のグラフは移動しない
            return;
        // 実際の行高でスクロール位置を換算
        const height = area.querySelector('.c-chart-row')?.getBoundingClientRect().height;
        // 非表示で行高がない場合は位置を維持
        if (!height)
            // 高さの確定後に表示範囲を計算
            return;
        // 切り出し前の全行を参照
        const group = this.loginGroups[index];
        // 上下端を超えない範囲で描画開始位置を決定
        const start = Math.max(
            0,
            Math.min(group.rows.length - WINDOW_SIZE, Math.floor(area.scrollTop / height) - WINDOW_BUFFER)
        );
        // 同じ範囲の再描画を省略
        if (start === chart.start)
            // 表示範囲が同じなら再描画を省略
            return;
        // 描画対象外になった行の選択情報を解放
        for (const row of chart.rows) this.selections.delete(row.id);
        // 対象外のグラフを維持
        const charts = [...this.charts];
        // 移動した分類だけ再生成
        charts[index] = this.loginChart(group, chart.peak, start);
        // 新しい範囲を描画
        this.charts = charts;
    }

    /**
     * 集計結果からグラフの表示データを作成
     */
    makeChart(key, title, rows, peak, start) {
        // 四区間に収まる目盛り幅を求める
        const step = Math.max(1, Math.ceil(peak / 4));
        // 棒の長さの基準値を決定
        const max = step * 4;
        // 目盛りと各行をテンプレートへ渡す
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
                // 分類内で一意の行を識別
                const id = key + '-' + (start + index);
                // 表示と読み上げで件数表記を統一
                const formattedCount = NUMBER_FORMAT.format(row.count);
                // 選択可能な行だけ条件を保持
                if (row.filter) {
                    // ボタンから検索条件を参照できるようにする
                    this.selections.set(id, row.filter);
                }
                // 件数に比例した棒と操作ラベルを組み立てる
                return {
                    label: row.label,
                    tooltip: row.label,
                    id,
                    formattedCount,
                    buttonLabel: row.label + ' ' + formattedCount + '件',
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
