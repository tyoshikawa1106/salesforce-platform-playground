import { LightningElement, api } from 'lwc';

/**
 * 組織図カード
 */
export default class OrgExplorerCard extends LightningElement {
    @api node;

    /**
     * カードのメンバー有無
     */
    get hasMembers() {
        // 未集計とゼロ件のカードは通常の背景色を維持する。
        return Number.isInteger(this.node.memberCount) && this.node.memberCount > 0;
    }

    /**
     * カード押下時のドラッグ制御
     */
    handlePointerDown(event) {
        // 右クリックや複数指による操作では標準動作を変更しない。
        if (event.button !== 0 || event.isPrimary === false)
            // 主ポインター以外のドラッグ開始を無視
            return;
        // 背景へ開始イベントを渡さず、カード選択を図のドラッグと分離する。
        event.stopPropagation();
        // 標準フォーカスによる表示位置の移動を止める。
        event.preventDefault();
        // キーボード操作を続けられるよう、フォーカス自体は維持
        event.currentTarget.focus({ preventScroll: true });
    }

    /**
     * カードの選択通知
     */
    handleSelect() {
        // 可視ノードのキーだけを渡す。
        this.dispatchEvent(
            new CustomEvent('nodeselect', { detail: { key: this.node.key }, bubbles: true, composed: true })
        );
    }
}
