import { api } from 'lwc';
import LightningModal from 'lightning/modal';

/**
 * ロール階層の選択ダイアログ
 */
export default class OrgExplorerHierarchyModal extends LightningModal {
    // 親で可視性と直下条件を確認済みの表示モデルを受け取る。
    @api hierarchy;

    /**
     * ロールの選択
     */
    handleSelect(event) {
        // 選択ボタンと表示モデルを同じキーで照合
        const key = event.currentTarget.dataset.key;
        // 一覧にないキーは選択結果として採用しない。
        if (this.hierarchy.children.some((child) => child.key === key))
            // 選択されたロールのキーを呼び出し元に返却
            this.close(key);
    }

    /**
     * 階層ダイアログの終了
     */
    handleClose() {
        // キャンセル結果を親へ返す。
        this.close();
    }
}
