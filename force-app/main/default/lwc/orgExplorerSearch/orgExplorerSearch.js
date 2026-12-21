import { LightningElement, api } from 'lwc';
/**
 * 組織図の起点検索
 */
export default class OrgExplorerSearch extends LightningElement {
    // 親から受け取った参照可能な候補
    @api results = [];
    // 検索対象の階層モード
    @api mode = 'ROLE';
    // 候補の続きがある場合は絞り込みを案内
    @api hasMore = false;
    // 入力値を親と同期
    @api term = '';
    // 確定した起点の ID と表示名
    @api selectedTarget = null;
    // 候補の取得後の空状態を区別
    @api searched = false;
    // 最新の候補要求の状態を表示
    @api loading = false;
    // フォーカスのある間だけ候補を開く。
    _open = false;
    // DOMフォーカスは入力へ残して候補を移動
    _activeIndex = -1;
    // キーで移動した候補は描画後にスクロール
    _scrollActive = false;

    /**
     * 起点検索の項目ラベル
     */
    get lookupLabel() {
        // 上司はユーザーの氏名で選択する。
        return this.mode === 'MANAGER' ? '表示上司' : '表示ロール';
    }
    /**
     * 検索対象のオブジェクト API 名
     */
    get lookupObjectApiName() {
        // 上司はユーザー、ロールはユーザーロールの定義を参照する。
        return this.mode === 'MANAGER' ? 'User' : 'UserRole';
    }
    /**
     * 検索欄のプレースホルダー
     */
    get lookupPlaceholder() {
        // 検索対象をロールと混同させない。
        return this.mode === 'MANAGER' ? '上司を検索…' : 'ロールを検索…';
    }
    /**
     * 選択解除ボタンのラベル
     */
    get clearLabel() {
        // 既存のロール用ラベルを維持する。
        return `${this.lookupLabel}の選択を解除`;
    }
    /**
     * 候補リストのラベル
     */
    get candidatesLabel() {
        // モードに関係なくキーボード操作を共用する。
        return `${this.lookupLabel}の候補`;
    }
    /**
     * 検索対象の表示名
     */
    get entityLabel() {
        // 上司候補をロールと読み上げない。
        return this.mode === 'MANAGER' ? '上司' : 'ロール';
    }
    /**
     * 検索アイコンのラベル
     */
    get searchLabel() {
        // 入力欄とアイコンで検索対象を一致させる。
        return `${this.entityLabel}検索`;
    }
    /**
     * 候補の読み込み表示
     */
    get loadingLabel() {
        // 検索対象に対応する説明にする。
        return `${this.entityLabel}候補を検索中…`;
    }
    /**
     * 候補がない場合の案内
     */
    get emptyLabel() {
        // 上司検索の空結果とロール検索を区別する。
        return `一致する${this.entityLabel}はありません。`;
    }
    /**
     * 候補の絞り込み案内
     */
    get moreLabel() {
        // 上司は氏名、ロールは名称で絞り込みを促す。
        return this.mode === 'MANAGER'
            ? '氏名をさらに入力して候補を絞ってください。'
            : 'ロール名をさらに入力して候補を絞ってください。';
    }
    /**
     * 起点検索のヘルプ
     */
    get lookupHelp() {
        // 初期値をログインユーザーに固定しない。
        return this.mode === 'MANAGER'
            ? '選択すると配下の上司を、未指定の場合はすべての上司を表示します。空欄では上位階層から最大20人、入力時は氏名前方一致で候補を表示します。'
            : '選択すると配下を、未指定の場合はすべてのロールを表示します。空欄でクリックすると最上位の候補、入力すると前方一致の候補を表示します。';
    }
    /**
     * 選択候補へのスクロール
     */
    renderedCallback() {
        // キーボード操作時だけ選択候補を表示領域へ収める。
        if (this._scrollActive) {
            // 表示位置を継続して変更しない。
            this._scrollActive = false;
            // ドロップダウン内の選択候補だけをスクロールする。
            this.template
                .querySelector('[role="option"][aria-selected="true"]')
                ?.scrollIntoView?.({ block: 'nearest' });
        }
    }

    /**
     * 検索語の変更通知
     */
    handleChange(event) {
        // 入力変更では以前の候補をキーボードで選択しない。
        this._activeIndex = -1;
        // 新しい候補が届いたときにドロップダウンを開く。
        this._open = true;
        // 入力途中では表示範囲を確定せず候補だけを絞り込む。
        this.dispatchEvent(new CustomEvent('searchchange', { detail: { value: event.target.value } }));
    }

    /**
     * 入力時の候補表示
     */
    handleInputFocus() {
        // 未入力でも上位ロールの候補を取得
        this._open = true;
        // 検索の実行管理は親へ委ねる。
        this.dispatchEvent(new CustomEvent('lookupopen'));
    }

    /**
     * 選択済みの検索欄の展開
     */
    handleSelectedOpen() {
        // 別候補の選択まで現在の名称を維持
        this._open = true;
        // 選択済み名称では絞らず上位から候補を取得
        this.dispatchEvent(new CustomEvent('lookupopen', { detail: { browse: true } }));
    }

    /**
     * 検索欄からのフォーカス移動
     */
    handleBlur(event) {
        // 候補内の操作ではドロップダウンを閉じない。
        if (event.relatedTarget && event.currentTarget.contains(event.relatedTarget))
            // 候補内のフォーカス移動では一覧を維持
            return;
        // 画面の別の操作に候補が重ならないようにする。
        this._open = false;
        // 次回の候補操作を未選択から始める。
        this._activeIndex = -1;
    }

    /**
     * 候補選択時のフォーカス維持
     */
    handleOptionMouseDown(event) {
        // 選択は後続のclickだけで確定
        event.preventDefault();
    }

    /**
     * 候補のキー操作
     */
    handleKeyDown(event) {
        // IME変換中のキー操作は文字入力に任せ、候補の移動や確定に使用しない。
        if (event.isComposing)
            // 文字変換中の確定操作を入力欄へ委ねる
            return;
        // Deleteは選択を解除し、Escapeは候補だけを閉じる。
        if (event.key === 'Delete' && this.selectedTarget) {
            // クリックと同じ解除通知を使い、既存の候補を閉じる
            event.preventDefault();
            // 親の選択状態と起点をまとめて解除
            this.handleClear(event);
        } else if (event.key === 'Escape') {
            // 候補を閉じても検索欄の入力内容を維持
            event.preventDefault();
            // 検索候補を閉じる
            this._open = false;
            // キーで選択していた候補を解除
            this._activeIndex = -1;
        } else if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
            // 入力の標準動作と候補移動を重複させない。
            event.preventDefault();
            // 閉じた候補も矢印操作で開く。
            this._open = true;
            // 候補のない状態では選択位置を作らない。
            if (!this.results.length)
                // 空の検索結果での選択を防止
                return;
            // 再描画後に選択候補を表示範囲へ収める。
            this._scrollActive = true;
            // 上方向の初回操作は末尾、下方向は先頭へ移る。
            const step = event.key === 'ArrowDown' ? 1 : -1;
            // 候補内で循環し、範囲外のIDを選ばない。
            this._activeIndex =
                this._activeIndex < 0
                    ? step > 0
                        ? 0
                        : this.results.length - 1
                    : (this._activeIndex + step + this.results.length) % this.results.length;
        } else if (event.key === 'Enter' && this.showDropdown && this._activeIndex >= 0) {
            // Enterでは選択中の候補だけを確定
            event.preventDefault();
            // キーボードで指した可視候補を確定
            this.pickTarget(this.results[this._activeIndex]?.targetId);
        }
    }

    /**
     * 候補クリック時の選択
     */
    handlePick(event) {
        // 入力欄外の値を選択として扱わない。
        this.pickTarget(event.currentTarget.dataset.id);
    }

    /**
     * 起点候補の選択通知
     */
    pickTarget(targetId) {
        // 更新前の候補や不明なIDの操作を拒否
        if (!this.results.some((item) => item.targetId === targetId))
            // 最新の検索結果に含まれる候補だけを採用
            return;
        // 選択後は入力候補を閉じる。
        this._open = false;
        // 次の検索へ選択位置を引き継がない。
        this._activeIndex = -1;
        // 確定した候補の表示と検索は親へ委ねる。
        this.dispatchEvent(new CustomEvent('targetpick', { detail: { targetId } }));
    }

    /**
     * 選択の解除
     */
    handleClear(event) {
        // 解除後や取得中の候補が届いた後も自動では開かない。
        this._open = false;
        // 候補の選択位置を初期化
        this._activeIndex = -1;
        // 解除ボタンからフォーカスを外し、入力への自動移動を行わない。
        event.currentTarget.blur();
        // 解除を通知し、親で全ロールの表示へ切り替える。
        this.dispatchEvent(new CustomEvent('searchchange', { detail: { value: '' } }));
    }

    /**
     * 候補の表示データ
     */
    get options() {
        // 候補のIDと読み上げ対象を同じ値に揃える。
        return this.results.map((hit, index) => ({
            ...hit,
            domId: `role-option-${hit.targetId}`,
            selected: index === this._activeIndex,
            optionClass: `slds-media slds-listbox__option slds-listbox__option_entity${hit.description ? ' slds-listbox__option_has-meta' : ''}${index === this._activeIndex ? ' slds-has-focus' : ''}`
        }));
    }

    /**
     * 候補リストの表示条件
     */
    get showDropdown() {
        // 候補未取得の検索中は空のポップアップを作らず、取得済み候補は表示
        return this._open && (this.results.length > 0 || (this.searched && !this.loading));
    }

    /**
     * 検索欄コンテナの CSS クラス
     */
    get containerClass() {
        // 入力欄と選択済み表示を同じ幅に揃える。
        return `slds-combobox_container${this.selectedTarget ? ' slds-has-selection' : ''}`;
    }

    /**
     * コンボボックスの CSS クラス
     */
    get comboboxClass() {
        // 独自の枠線や候補ボタンを重ねない。
        return `slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click${this.showDropdown ? ' slds-is-open' : ''}`;
    }

    /**
     * 候補リスト ID
     */
    get listboxId() {
        // 閉じた候補を読み上げの対象にしない。
        return this.showDropdown ? 'role-options' : null;
    }

    /**
     * 選択中の候補 ID
     */
    get activeOptionId() {
        // 閉じた候補や更新前の位置を参照しない。
        return this.showDropdown && this.results[this._activeIndex]
            ? `role-option-${this.results[this._activeIndex].targetId}`
            : null;
    }

    /**
     * 検索候補の空判定
     */
    get empty() {
        // 読み込み途中を結果なしとして扱わない。
        return this.searched && !this.loading && this.results.length === 0;
    }
}
