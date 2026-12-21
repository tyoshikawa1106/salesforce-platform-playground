import { errorNoticePreview } from 'c/salesforceApiUtils';
import { LightningElement, api } from 'lwc';
/**
 * 組織メンバーの詳細
 */
export default class OrgExplorerDetails extends LightningElement {
    /**
     * メンバー取得エラーの要約
     */
    get errorPreview() {
        // メンバー取得のエラーを要約
        return errorNoticePreview(this.error);
    }

    // 見出しの括弧内に選択対象を表示
    @api targetLabel = '';
    // ロール所属と上司配下の表示を切り替える。
    @api mode = 'ROLE';
    // 現在のページだけを表示
    @api rows = [];
    @api remaining = 0;
    /**
     * 追加表示の可否
     */
    get hasMore() {
        // 未表示のメンバーがあるか判定
        return this.remaining > 0;
    }
    /**
     * 表の末尾に近づいたら次の行を要求
     */
    requestMore() {
        // 続きがある場合だけ追加取得を要求
        if (this.hasMore)
            // 表示中のロールの続きの取得を親に依頼
            this.dispatchEvent(new CustomEvent('more'));
    }
    // 現在ページより前の取得件数を標準表の通し番号へ反映
    @api rowNumberOffset = 0;
    // サーバーで参照が許可された列だけを表示
    @api columns = [];
    // 取得中とゼロ件の案内を区別
    @api loading = false;
    // 失敗を対象ユーザーなしとして扱わない。
    @api error = '';
    /**
     * メンバー詳細の見出し
     */
    get heading() {
        // 選択したロール名または上司名を見出しへ補足する。
        return this.targetLabel ? `${this.listLabel} (${this.targetLabel})` : this.listLabel;
    }
    /**
     * メンバー一覧の表示名
     */
    get listLabel() {
        // 対象の種別によらずメンバーと表示する。
        return 'メンバー';
    }
    /**
     * メンバーがいない場合の案内
     */
    get emptyMessage() {
        // 表示条件の対象を明示する。
        return this.rowNumberOffset > 0
            ? 'このページに表示できるメンバーはいません。'
            : 'この条件で表示できるメンバーはいません。';
    }
    /**
     * メンバー選択の案内
     */
    get selectionMessage() {
        // 上司とロールで対象名称を切り替える。
        return this.mode === 'MANAGER' ? '組織図から上司を選択してください。' : '組織図からロールを選択してください。';
    }
    /**
     * メンバー行の有無
     */
    get hasRows() {
        // 親から渡された現在のページだけを確認する。
        return this.rows.length > 0;
    }
}
