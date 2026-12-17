import { LightningElement, api } from 'lwc';

/**
 * オブジェクト選択ルックアップ
 */
export default class ObjectExplorerLookup extends LightningElement {
    @api selected;
    @api selectedLabel = '';
    @api term = '';
    @api disabled = false;
    @api loading = false;
    @api candidatesOpen = false;
    @api activeObjectOptionId;
    @api candidateView = { items: [], topStyle: '', bottomStyle: '' };
    @api candidateScrollTop = 0;
    @api candidateRowHeight = 0;
    appliedScrollTop;

    /** 選択済みルックアップの表示 */
    get selectedLookupClass() {
        // 操作できない間はSLDSの非活性表示を適用する。
        return 'slds-input_faux slds-combobox__input slds-combobox__input-value' + (this.disabled ? ' slds-is-disabled' : '');
    }

    /** 選択済みルックアップのフォーカス可否 */
    get selectedLookupTabIndex() {
        // 非活性時はクリックとTabのどちらでもフォーカスを受け取らない。
        return this.disabled ? null : 0;
    }

    /**
     * 選択候補へのスクロール
     */
    renderedCallback() {
        // 閉じた候補のDOMへ以前のスクロール反映状態を持ち越さない
        const list = this.template.querySelector('.c-option-scroll');
        // 表示中の候補だけを計測
        if (!list) {
            // 適用済みのスクロール位置を破棄
            this.appliedScrollTop = undefined;
            // 非表示の候補への位置調整を中止
            return;
        }
        // 行高をCSSで上書きせず、SLDSとブラウザの実測値を座標計算へ渡す
        const rowHeight = list.querySelector('[role="option"]')?.getBoundingClientRect().height;
        // 初回と行高が変わった時だけ仮想余白を更新
        if (rowHeight && rowHeight !== this.candidateRowHeight) {
            // 計測後の余白で確定した位置は次の描画で反映
            this.dispatchEvent(new CustomEvent('candidatescroll', { detail: { top: list.scrollTop, height: list.clientHeight, rowHeight } }));
            // 古い行高による位置を適用しない
            return;
        }
        // 親が指定した位置が変わった時だけスクロールを同期
        if (this.appliedScrollTop !== this.candidateScrollTop) {
            // 候補の仮想表示とDOMの位置を揃える
            list.scrollTop = this.candidateScrollTop;
            // 自然なスクロールを次の描画で戻さない
            this.appliedScrollTop = this.candidateScrollTop;
        }
    }

    /**
     * 検索欄へのフォーカス
     */
    @api focusSearchInput() {
        // 選択解除後に表示された検索欄へ入力位置を戻す。
        this.template.querySelector('input')?.focus();
    }

    /**
     * 検索語の変更通知
     */
    handleSearch(event) {
        // 取得処理は親の要求世代で制御
        this.dispatchEvent(new CustomEvent('searchchange', { detail: { value: event.target.value } }));
    }

    /**
     * 検索欄のクリック通知
     */
    handleSearchClick() {
        // フォーカス移動だけでは検索を開始しない
        this.dispatchEvent(new CustomEvent('lookupopen'));
    }

    /**
     * 候補のキー操作通知
     */
    handleSearchKey(event) {
        // IME変換中は候補を確定しない
        if (event.isComposing || this.disabled) {
            // 変換中と操作不可の入力を無視
            return;
        }
        // Deleteによる解除も親の未保存確認を経由する
        if (this.selected) {
            // 他のキーでは現在の選択を変更しない
            if (event.key === 'Delete') {
                // 削除キーの操作を対象オブジェクトの解除に限定
                event.preventDefault();
                // 選択済みオブジェクトを解除して検索を再開
                this.handleClearObject();
            }
            // 選択済みの名称から検索を開始しない
            return;
        }
        // 対応するキーだけブラウザ標準の移動を抑止
        if (['ArrowDown', 'ArrowUp', 'Enter', 'Escape'].includes(event.key)) {
            // 候補の操作中は入力カーソルの移動や送信を抑止
            event.preventDefault();
        }
        // 候補の現在の表示領域を取得
        const list = this.template.querySelector('.c-option-scroll');
        // DOMを親へ渡さず必要な座標だけを通知
        this.dispatchEvent(new CustomEvent('searchkey', { detail: { key: event.key, scrollTop: list?.scrollTop, height: list?.clientHeight } }));
    }

    /**
     * 候補オブジェクトの選択通知
     */
    handleCandidate(event) {
        // 表示した候補以外の入力は親でも検証
        this.dispatchEvent(new CustomEvent('candidatepick', { detail: { apiName: event.currentTarget.dataset.name } }));
    }

    /**
     * 選択解除の通知
     */
    handleClearObject() {
        // 破棄確認後にだけ親が選択状態を変更
        this.dispatchEvent(new CustomEvent('clear'));
    }

    /**
     * 検索欄を離れたときの通知
     */
    handleSearchBlur(event) {
        // 同じ候補内の移動は維持
        if (event.currentTarget.contains(event.relatedTarget)) {
            // 検索欄内の移動では候補を維持
            return;
        }
        // 未確定の候補を閉じる
        this.dispatchEvent(new CustomEvent('lookupclose'));
    }

    /**
     * 候補選択時のフォーカス維持
     */
    handleOptionMouseDown(event) {
        // スクロール領域全体の操作は妨げない
        if (event.target.closest('[role="option"]')) {
            // 候補を選び終える前に検索欄からフォーカスが外れるのを防止
            event.preventDefault();
        }
    }

    /**
     * 候補のスクロール位置通知
     */
    handleCandidateScroll(event) {
        // DOM要素はコンポーネントの外へ渡さない
        this.dispatchEvent(new CustomEvent('candidatescroll', { detail: { top: event.currentTarget.scrollTop, height: event.currentTarget.clientHeight } }));
    }

    /**
     * 検索欄コンテナの CSS クラス
     */
    get lookupContainerClass() {
        // 選択済みの表示スタイルを切り替え
        return `slds-combobox_container${this.selected ? ' slds-has-selection' : ''}`;
    }
    /**
     * コンボボックスの CSS クラス
     */
    get lookupComboboxClass() {
        // 展開状態に合わせて候補の表示を制御
        return `slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click${this.candidatesOpen ? ' slds-is-open' : ''}`;
    }
    /**
     * 候補リスト ID
     */
    get objectListboxId() {
        // 展開時だけ入力欄に候補一覧を関連付け
        return this.candidatesOpen ? 'object-options' : null;
    }
    /**
     * 表示範囲内の候補
     */
    get lookupOptions() {
        // 描画範囲の候補を返却
        return this.candidateView.items;
    }
    /**
     * 候補リスト上端の余白
     */
    get candidateTopStyle() {
        // 先頭側の省略行に必要な余白を設定
        return this.candidateView.topStyle;
    }
    /**
     * 候補リスト下端の余白
     */
    get candidateBottomStyle() {
        // 末尾側の省略行に必要な余白を設定
        return this.candidateView.bottomStyle;
    }
    /**
     * 候補の空判定
     */
    get noCandidates() {
        // 取得完了後に候補なしを判定
        return !this.loading && !this.candidateView.items.length;
    }
}