import { TableColumnsMixin, getApexMessage, errorNoticePreview, scrollToScreenStart } from 'c/salesforceApiUtils';
import { LightningElement } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import getAdditionalObjects from '@salesforce/apex/SandboxMaskingController.getAdditionalObjects';
import getAdditionalCount from '@salesforce/apex/SandboxMaskingController.getAdditionalCount';
import getFields from '@salesforce/apex/SandboxMaskingController.getFields';
import getPopulatedPreview from '@salesforce/apex/SandboxMaskingController.getPopulatedPreview';
import getPreview from '@salesforce/apex/SandboxMaskingController.getPreview';
import startRunWithFields from '@salesforce/apex/SandboxMaskingController.startRunWithFields';

import {
    createInitialTargets,
    createSectionGroups,
    additionalOptions,
    VISIBLE_FIELD_ROWS
} from './sandboxMaskingLogic';

/**
 * Sandbox マスキング
 */
export default class SandboxMasking extends TableColumnsMixin(LightningElement) {
    // ページ移動や絞り込み後も利用者の列設定を維持する。
    columnWidths = {};
    wrappedColumns = {};

    /** 対象オブジェクトと置換区分ごとに列操作を分離する。 */
    get tableTargets() {
        const definitions = [
            ['項目名', 160, 'label'],
            ['API参照名', 180, 'value'],
            ['置換方法', 280, 'method']
        ];
        return this.targets.map((target) => ({
            ...target,
            groups: target.groups.map((group) => ({
                ...group,
                sections: group.sections.map((section) => ({
                    ...section,
                    ...this.tableView(definitions, `${target.name}:${section.key}:`)
                }))
            }))
        }));
    }

    /**
     * マスキングエラーの要約
     */
    get errorPreview() {
        // Apexのエラーを画面に表示する行へ分解
        return errorNoticePreview(this.error);
    }

    // 今回の実行対象を画面順に保持
    targets = [];
    // 初期件数と検索で共有する追加候補
    choices = [];
    // 入力と選択済みの対象で絞り込んだ候補
    matches = [];
    // まとめて追加するまで保持するオブジェクト
    pending = [];
    // 現在のキーボード選択位置
    activeIndex = -1;
    // ルックアップに入力したAPI名またはラベル
    search = '';
    // 追加ボタンで展開する検索欄
    showObjectSearch = false;
    // 候補リストの展開状態
    pickerOpen = false;
    // 件数・項目取得中の操作ロック
    busy = false;
    // 画面全体に表示するエラー
    error = '';
    // ジョブ受付後の通知
    message = '';
    // 離脱前の要求から画面を更新しないための世代
    version = 0;
    // 実行確認の多重表示を防ぐ
    confirming = false;
    // 実行受付の多重送信を防ぐ
    submitting = false;
    // 応答欠落時は画面を開き直すまで再送しない
    acceptanceUnknown = false;
    // 受付中の離脱でのみ、再接続時に結果と入力を引き継ぐ
    restoreSubmission = false;
    // 項目表の行高の監視
    tableObserver;
    // プレビューを更新した直後だけ行高を計測する
    observeTablesAfterPreview = false;

    /**
     * 接続時の初期化
     */
    connectedCallback() {
        // 送信済みの受付結果と手動入力は再初期化で消さない
        if (this.restoreSubmission || this.acceptanceUnknown) {
            // 復帰時の受付状態確認を一度で終了
            this.restoreSubmission = false;
            // 再描画した表に高さ監視を付け直す
            this.observeTablesAfterPreview = true;
            // プレビュー描画後に監視を開始
            return;
        }
        // 現在の組織の定義・件数を取得
        this.initialize();
    }

    /**
     * 背景操作を制御し、必要なときだけ先頭5行の高さにスクロール領域を合わせる
     */
    renderedCallback() {
        // モーダルの開閉時だけ背景の操作可否を切り替える
        const background = this.refs.background;
        const blocked = this.showObjectSearch;
        if (background.hasAttribute('inert') !== blocked) {
            if (blocked) {
                background.setAttribute('inert', '');
            } else {
                background.removeAttribute('inert');
            }
        }
        // 通常の入力編集では行高を再計測しない
        if (!this.observeTablesAfterPreview) return;
        // 同じプレビューに対する監視の重複を防ぐ
        this.observeTablesAfterPreview = false;
        // 以前の表に対する監視を解除
        this.tableObserver?.disconnect();
        // 表示を5行に制限する表を抽出
        const tables = this.template.querySelectorAll('.c-table-scroll table');
        // 小さい表のみであれば監視不要
        if (!tables.length) return;
        // 表の幅の変化による行の折り返しに追従
        this.tableObserver = new ResizeObserver((entries) => {
            // 変更された表ごとに表示可能な高さを再計算
            for (const { target: table } of entries) {
                // 表示する最下行を取得
                const lastRow = table.tBodies[0].rows[VISIBLE_FIELD_ROWS - 1];
                // 見出しから最下行までの実寸を算出
                const height = lastRow.getBoundingClientRect().bottom - table.getBoundingClientRect().top;
                // 表のスクロール領域へ高さを適用
                table.parentElement.style.maxHeight = `${height}px`;
            }
        });
        // 対象表を監視に登録
        tables.forEach((table) => this.tableObserver.observe(table));
    }

    /**
     * 切断時の後処理
     */
    disconnectedCallback() {
        // 表の破棄後にドラッグ監視を残さない。
        this.cancelColumnDrag();
        // 以前の表に対する監視を解除
        this.tableObserver?.disconnect();
        // 照会と確認だけを無効にし、送信済みの受付は結果を待つ
        this.restoreSubmission = this.submitting;
        // 送信済みの受付がない場合だけ旧要求を失効させる
        if (!this.submitting)
            // 離脱前の参照結果を画面に反映しない
            this.version++;
        // 確認ダイアログによる操作ロックを解除
        this.confirming = false;
    }

    /**
     * マスキング画面の初期化
     */
    async initialize() {
        // 以前の接続で表示した対象を破棄
        this.targets = [];
        // 再接続した組織の候補を改めて取得する
        this.choices = [];
        // 以前の接続の未確定選択を消去
        this.pending = [];
        // 前の入力に対する絞り込み結果を消去
        this.matches = [];
        // 以前の候補の強調を解除
        this.activeIndex = -1;
        // 次の対象を入力できるよう検索欄を空にする
        this.search = '';
        // 最初は追加ボタンだけを表示
        this.showObjectSearch = false;
        // 候補リストを閉じる
        this.pickerOpen = false;
        // 対象件数・適用項目と手動欄の初期値を取得
        await this.request(
            () => this.loadInitialPreview(),
            ({ preview, choices }) => {
                // 更新後の項目表の高さを再計測
                this.observeTablesAfterPreview = true;
                // 組織定義を表示用のボックスに変換
                this.targets = createInitialTargets(preview);
                // 取得した追加候補を検索欄に反映
                this.choices = choices;
            }
        );
    }

    /** 既定・明示設定のフォームとデータがある追加対象をまとめて初期表示する */
    async loadInitialPreview() {
        // 再接続前の処理は次のページを要求しない
        const version = this.version;
        // 設定済みの対象と追加候補を並行取得
        const [configured, options] = await Promise.all([getPreview(), getAdditionalObjects()]);
        // 自動追加分を反映するため設定済みの対象を複製
        const preview = { ...configured };
        // 既に取得した明示設定の対象は再照会しない
        const names = options.map((option) => option.value).filter((name) => !Object.hasOwn(preview, name));
        // 対象の先頭から入力済み項目のプレビューを取得
        await this.loadPopulatedPages(names, 0, preview, version);
        // 同じ候補を以降のラベル・API名検索にも使用
        const choices = options.map(({ label, value }) => ({ label, value, displayLabel: `${label}（${value}）` }));
        // 表示用の対象と追加候補をまとめて返却
        return { preview, choices };
    }

    /** 同期SOQL枠に収まる20候補ずつ順番に照会する */
    async loadPopulatedPages(names, offset, preview, version) {
        // 全候補の取得後や条件変更後に照会を停止
        if (offset >= names.length || version !== this.version) return;
        // 次に照会する候補名を上限内で抽出
        const objectNames = names.slice(offset, offset + 20);
        // 候補に該当するレコードと項目を確認
        const page = await getPopulatedPreview({ objectNames });
        // 今回取得した対象の情報を既存のプレビューに統合
        Object.assign(preview, page);
        // 取得済みの対象を飛ばして残りのプレビューを取得
        await this.loadPopulatedPages(names, offset + objectNames.length, preview, version);
    }

    /**
     * マスキング操作の実行と結果反映
     */
    async request(operation, apply) {
        // この要求が完了時にも最新か照合する
        const version = ++this.version;
        // 処理中の二重操作を抑止
        this.busy = true;
        // 前の操作のエラーを消去
        this.error = '';
        // 前の操作の完了通知を消去
        this.message = '';
        // 参照と受付の失敗を画面で処理
        try {
            // 呼び出し元が指定した読取りまたは受付の結果を取得
            const result = await operation();
            // 離脱・再接続後の画面へ古い処理を反映しない
            if (version === this.version)
                // 成功結果を現在の画面へ反映
                apply(result);
        } catch (error) {
            // 離脱・再接続後の画面へ古い処理を反映しない
            if (version === this.version) {
                // サーバーのエラーを画面上で通知
                // 参照失敗や明示的な拒否では入力を保持して再試行を許可する
                const rejection = getApexMessage(error);
                this.acceptanceUnknown = this.submitting && !rejection;
                this.error = this.acceptanceUnknown
                    ? '受付結果が不明です。設定のApexジョブで実行状況を確認してから、画面を開き直してください。'
                    : rejection || '処理に失敗しました。実行状況と権限を確認してください。';
            }
        } finally {
            // 離脱・再接続後の画面へ古い処理を反映しない
            if (version === this.version)
                // 最新操作の完了後に再編集を許可
                this.busy = false;
        }
    }

    /** 対象取得と更新の読み上げ文言 */
    get spinnerLabel() {
        // 対象一覧のある画面では、操作中も入力内容を表示する。
        return this.targets.length === 0 ? '対象を読み込み中' : '処理中';
    }

    /** 表示中の全オブジェクトの件数 */
    get total() {
        // 現在表示している対象のレコード数を合計
        return this.targets.reduce((sum, target) => sum + target.count, 0);
    }

    /** 実行中または初期表示前の編集ロック */
    get editingDisabled() {
        // 確認・送信・受付完了時の入力を抑止
        return (
            !this.targets.length ||
            this.busy ||
            this.confirming ||
            this.submitting ||
            this.acceptanceUnknown ||
            Boolean(this.message)
        );
    }

    /** 絞り込み済みの選択肢にキーボード選択状態を反映する */
    get options() {
        // 候補を閉じている間は一覧を描画しない。
        if (!this.pickerOpen) return [];
        // 追加済みの対象を候補から外し、API名順に表示する。
        return this.matches.map((item, index) => ({
            ...item,
            id: 'mask-option-' + item.value,
            active: index === this.activeIndex,
            className:
                'slds-media slds-listbox__option slds-listbox__option_entity' +
                (index === this.activeIndex ? ' slds-has-focus' : '')
        }));
    }

    /** 候補の展開状態 */
    get pickerClass() {
        // SLDSの候補表示を展開状態と同期
        return (
            'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click' + (this.pickerOpen ? ' slds-is-open' : '')
        );
    }

    /** 入力欄に対応するリスト */
    get listboxId() {
        // 表示中だけ入力欄とリストを関連付ける
        return this.pickerOpen ? 'object-options' : null;
    }

    /** キーボードで選択中の項目 */
    get activeOptionId() {
        // 強調中の選択肢を入力欄へ関連付ける
        return this.activeIndex >= 0 ? 'mask-option-' + this.matches[this.activeIndex].value : null;
    }

    /** 候補欄の読み込み・失敗・空状態 */
    get pickerNotice() {
        // 一致する対象がない場合に案内
        return this.matches.length ? '' : '該当するオブジェクトがありません。';
    }

    /** 手動設定欄の編集を今回の実行内容に反映する */
    handleFieldChange(event) {
        // 編集された対象の入力欄を取得
        const input = event.target;
        // 以前の未入力エラーを解除
        input.setCustomValidity('');
        // 今回の操作を対象別の入力状態へ反映
        this.targets = this.targets.map((target) => {
            // 入力欄に対応したオブジェクトだけ更新
            if (target.name === input.dataset.object) {
                // 追加実行する項目の入力値を保持
                return { ...target, manualInput: input.value };
            }
            // 他の対象の入力と表示を保持
            return target;
        });
    }

    /** 選択中の読み込みエラーはモーダル内に表示 */
    get pageError() {
        // 閉じたページでのみ全体エラーを表示
        return !this.showObjectSearch && this.error;
    }

    /** オブジェクト選択モーダルのキーボード操作 */
    handleDialogKey(event) {
        // 検索候補を閉じた Esc と IME の変換操作は検索欄で完結させる
        if (event.defaultPrevented || event.isComposing) return;
        // 候補を閉じた状態の Esc で未確定の選択を破棄する
        if (event.key === 'Escape') {
            // 候補選択画面で処理する取消キーの既定動作を抑止
            event.preventDefault();
            // 利用者の操作に応じて検索欄の表示を切り替え
            this.toggleObjectSearch();
        } else if (event.key === 'Tab') {
            // 追加処理中はモーダル内の操作を一時停止
            if (this.editingDisabled) {
                // 追加処理中はモーダルの外へフォーカスを移さない
                event.preventDefault();
                // 標準のキー操作との重複を防止
                return;
            }
            // 現在操作できる最後のボタンを選ぶ
            const last = this.addDisabled ? this.refs.cancelButton : this.refs.confirmButton;
            // 先頭と末尾を越える Tab 移動をモーダル内に戻す
            if (event.shiftKey && event.target === this.refs.objectSearch) {
                // 逆方向の移動で検索欄から画面外へ出るのを防止
                event.preventDefault();
                // 逆方向の移動では最後の操作要素へ戻す
                last.focus();
            } else if (!event.shiftKey && event.target === last) {
                // 最後の要素から背景へフォーカスが移るのを防止
                event.preventDefault();
                // 末尾から先頭の検索欄へ移動
                this.refs.objectSearch.focus();
            }
        }
    }

    /** オブジェクト選択モーダルの開閉 */
    async toggleObjectSearch() {
        // 初期化や追加処理の間は検索欄を切り替えない。
        if (this.editingDisabled) return;
        // 追加ボタンで開き、キャンセルで選択を破棄する
        this.error = '';
        // モーダルの表示状態を切り替える
        this.showObjectSearch = !this.showObjectSearch;
        // 画面にある追加対象をフォームの表示順に編集する
        this.pending = this.showObjectSearch
            ? this.targets
                  .filter((target) => target.additional)
                  .map(({ name, label }) => ({ name, label, displayLabel: `${label}（${name}）` }))
            : [];
        // 再度開いたときは検索語を空にする。
        this.search = '';
        // 前回の選択位置と候補リストを閉じる。
        this.closePicker();
        // 検索欄の描画を待ってフォーカスする。
        await Promise.resolve();
        // 開くときは検索欄、閉じるときはヘッダーのボタンに戻す
        (this.refs.objectSearch ?? this.refs.addButton)?.focus();
    }

    /** 入力に一致する候補を開く */
    openPicker() {
        // 対象の追加・変更を許可する状態か確認
        if (this.editingDisabled) return;
        // 空欄や空白だけのときは、候補の取得・表示を行わない
        if (!this.search.trim()) {
            // 前回の検索候補を破棄
            this.matches = [];
            // 検索候補を消した後に選択画面を閉じる
            this.closePicker();
            // 候補を閉じた後の処理を中止
            return;
        }
        // 入力欄直下に候補リストを表示
        this.pickerOpen = true;
        // 選択済みと追加予定の対象を除いて絞り込み
        this.matches = additionalOptions(this.choices, this.targets, this.search, this.pending);
    }

    /** API名・ラベルで追加候補を絞り込む */
    searchObjects(event) {
        // API名・ラベルの検索語を更新
        this.search = event.target.value;
        // 以前の候補の強調を解除
        this.activeIndex = -1;
        // 現在の検索語で候補を開く
        this.openPicker();
    }

    /** ルックアップの外へ移動したら候補を閉じる */
    leavePicker(event) {
        // ルックアップ外へフォーカスが移ったらリストを閉じる
        if (!event.currentTarget.contains(event.relatedTarget)) this.closePicker();
    }

    /** 候補一覧を閉じる */
    closePicker() {
        // 入力欄だけを表示
        this.pickerOpen = false;
        // 以前の候補の強調を解除
        this.activeIndex = -1;
    }

    /** 候補のクリックが確定するまで入力欄にフォーカスを保つ */
    keepPickerFocus(event) {
        // 入力欄のフォーカスとキーボード操作を維持
        event.preventDefault();
    }

    /** クリックした候補を確定する */
    pickOption(event) {
        // クリックした候補のAPI名を受付
        this.selectObject(event.currentTarget.dataset.name);
    }

    /** 上下キーで移動し、Enterで追加、Escで閉じる */
    handlePickerKey(event) {
        // IME変換中・編集ロック中の確定を防ぐ
        if (event.isComposing || this.editingDisabled) return;
        // Escは候補を閉じて入力内容を保持
        if (event.key === 'Escape' && this.pickerOpen) {
            // 候補を閉じる最初の Esc ではダイアログを維持
            event.preventDefault();
            // 選択途中の強調と候補表示を解除
            this.closePicker();
            // 取消後の候補確定を防止
            return;
        }
        // 通常の文字入力はブラウザに委ねる
        if (!['ArrowDown', 'ArrowUp', 'Enter'].includes(event.key)) return;
        // 入力欄のフォーカスとキーボード操作を維持
        event.preventDefault();
        // 入力欄からキーボードで候補を展開
        if (!this.pickerOpen) {
            // 現在の検索語で候補を開く
            this.openPicker();
            // 展開したキーでの同時確定を防止
            return;
        }
        // 現在の入力に対応する候補を取得
        const options = this.matches;
        // 空の候補では移動や確定を行わない
        if (!options.length) return;
        // Enterで明示した候補を確定
        if (event.key === 'Enter') {
            // 強調した候補か単独候補を取得
            const choice = options[this.activeIndex] ?? (options.length === 1 ? options[0] : null);
            // 候補が一意に決まった場合だけ追加
            if (choice) this.selectObject(choice.value);
            // 候補の確定後は位置移動を省略
            return;
        }
        // 表示候補の末尾を取得
        const last = options.length - 1;
        // 移動先をリストの範囲に収める
        this.activeIndex =
            event.key === 'ArrowDown'
                ? Math.min(last, this.activeIndex + 1)
                : this.activeIndex < 0
                  ? last
                  : Math.max(0, this.activeIndex - 1);
        // 強調した候補をリストの表示範囲内に収める
        this.template
            .querySelector(`[data-name="${options[this.activeIndex].value}"][role="option"]`)
            ?.scrollIntoView?.({ block: 'nearest' });
    }

    /** 候補を選択し、次の検索に進む */
    selectObject(name) {
        // 操作中の候補だけを選択に加える
        const option = this.matches.find((item) => item.value === name);
        // 処理中の操作と表示外の候補を除外
        if (this.editingDisabled || !option) return;
        // 選んだ候補を選択順の末尾に追加する
        this.pending = [...this.pending, { name, label: option.label, displayLabel: option.displayLabel }];
        // 次の検索は入力のない状態から開始
        this.search = '';
        // 候補を閉じて入力欄の下にあるピルを表示
        this.closePicker();
    }

    /** ピルから選択を取り消す */
    removePending(event) {
        // 確定処理中は選択内容を維持
        if (this.editingDisabled) return;
        // 解除した API 名を再び選択可能にする
        this.pending = this.pending.filter((item) => item.name !== event.currentTarget.name);
        // 残りのピルを表示したままキーボードで検索を再開できるようにする
        this.refs.objectSearch.focus();
        // 操作元にフォーカスを戻して選択を終了
        this.closePicker();
    }

    /** 選択または並び順に変更があるときに確定できる */
    get addDisabled() {
        // 現在追加されている対象だけを抽出
        const current = this.targets.filter((target) => target.additional);
        // 編集可否と変更の有無から反映可否を判定
        return (
            this.editingDisabled ||
            (current.length === this.pending.length &&
                current.every((target, index) => target.name === this.pending[index].name))
        );
    }

    /** 新規対象の件数・自動項目を取得し、追加対象をピル順に反映 */
    async applyObjectSelection() {
        // 確定の連打と空の追加を防ぐ
        if (this.addDisabled) return;
        // フォームの読込中は候補一覧を閉じる
        this.closePicker();
        // 対象名から現在の選択内容を参照できるように整理
        const existing = new Map(this.targets.map((target) => [target.name, target]));
        // 全対象の読込に成功したときだけフォームを更新
        await this.request(
            () =>
                Promise.all(
                    this.pending.map(async ({ name, label }) => {
                        // 選択を維持した対象は編集済みの手動入力も引き継ぐ
                        if (existing.has(name)) return existing.get(name);
                        // 既存のプレビューと同じ権限・条件で対象ごとの情報を取得
                        const [count, fields] = await Promise.all([
                            getAdditionalCount({ objectName: name }),
                            getFields({ objectName: name })
                        ]);
                        // 自動項目がない場合だけ手動設定を必須にする
                        return {
                            name,
                            label,
                            count,
                            groups: createSectionGroups(fields, label),
                            additional: true,
                            removeLabel: `${label}を取り除く`,
                            manualRequired: !fields.length,
                            manualInput: ''
                        };
                    })
                ),
            (targets) => {
                // 更新後の項目表の高さを再計測
                this.observeTablesAfterPreview = true;
                // 既定対象の後ろに確定したピルと同じ順番で並べる
                this.targets = [...this.targets.filter((target) => !target.additional), ...targets];
                // 反映済みの選択を消去
                this.pending = [];
                // 確定した検索欄を閉じる
                this.showObjectSearch = false;
            }
        );
        // 再試行時は選択を維持し、成功時はヘッダーボタンへ戻る
        if (this.isConnected && !this.editingDisabled) (this.refs.objectSearch ?? this.refs.addButton)?.focus();
    }

    /** 今回の実行から追加対象と入力値を取り除く */
    removeObject(event) {
        // 対象の追加・変更を許可する状態か確認
        if (this.editingDisabled) return;
        // 既定対象を保持して該当する追加ボックスだけ削除
        this.targets = this.targets.filter(
            (target) => !target.additional || target.name !== event.currentTarget.dataset.name
        );
        // 前の操作のエラーを消去
        this.error = '';
    }

    /**
     * マスキング実行を無効にする条件
     */
    get runDisabled() {
        // 対象レコードがある場合に実行を許可
        return this.editingDisabled || this.showObjectSearch || !this.total;
    }

    /**
     * 現在画面にある対象から実行用の手動設定を読み取る
     * @returns {Object|null} オブジェクト別の入力、必須欄が空なら null
     */
    readManualFields() {
        // 今回の実行に渡すオブジェクト別入力を準備
        const fieldsByObject = {};
        // 現在の画面に残っている対象を順に確認
        for (const target of this.targets) {
            // 手動欄の前後の余白を除去
            const value = target.manualInput.trim();
            // 自動対象がない追加ボックスの空指定を検出
            if (target.manualRequired && !value.split(/[,\r\n]/).some((name) => name.trim())) {
                // エラーを表示する対象の入力欄を取得
                const input = this.template.querySelector(`lightning-textarea[data-object="${target.name}"]`);
                // 対象を空のまま送信できない理由を設定
                input.setCustomValidity('項目を指定するか、オブジェクトを取り除いてください。');
                // 項目名入力欄にエラーを表示
                input.reportValidity();
                // 修正が必要な欄にフォーカスを移動
                input.focus();
                // 未入力の対象があれば受付を中止
                return null;
            }
            // 自動項目だけを使う追加対象も送信に含める
            if (value || target.additional) {
                // オブジェクトAPI名に入力内容を対応付ける
                fieldsByObject[target.name] = value;
            }
        }
        // 画面で確定した対象だけを返す
        return fieldsByObject;
    }

    /**
     * 確認ダイアログで承認されたマスキングの実行
     */
    async handleRun() {
        // 実行可能な状態でのみ確認へ進む
        if (this.runDisabled)
            // 実行条件が整うまで受付を保留
            return;
        // 表示中の入力から今回の実行対象を確定
        const fieldsByObject = this.readManualFields();
        // 必須項目のエラーがある場合は確認を開かない
        if (!fieldsByObject) return;
        // 確認中の画面の切り替わりを検知
        const version = this.version;
        // 実行確認を開いている間の編集をロック
        this.confirming = true;
        // 確認ダイアログを閉じた後に操作ロックを解除
        try {
            // 元に戻せない更新の対象件数を確認
            const confirmed = await LightningConfirm.open({
                label: 'マスキングの実行確認',
                message: `一覧の${this.targets.length}オブジェクトの対象項目を置き換えます（現在 ${this.total}件）。元の値には戻せません。マスキングを実行しますか？`,
                theme: 'warning'
            });
            // 取消・切断後の確認からはジョブを開始しない
            if (confirmed !== true || version !== this.version)
                // キャンセルまたは画面更新前の確認結果を破棄
                return;
        } catch {
            // 離脱・再接続後の画面へ古い処理を反映しない
            if (version === this.version)
                // 確認に失敗したことを画面へ通知
                this.error = '確認画面を開けませんでした。もう一度お試しください。';
            // 確認できない場合は実行を中止
            return;
        } finally {
            // 離脱・再接続後の画面へ古い処理を反映しない
            if (version === this.version)
                // 確認ダイアログによる操作ロックを解除
                this.confirming = false;
        }
        // 受付結果が見えるよう画面先頭へ移動
        scrollToScreenStart(this.template.querySelector('main'));
        // ジョブ受付中の再送信を抑止
        this.submitting = true;
        // 送信後の失敗を含めて受付状態を管理
        try {
            // 検証済みの手動入力と追加対象をApexに送信
            await this.request(
                () => startRunWithFields({ fieldsByObject }),
                () => {
                    // 今回の操作を対象別の入力状態へ反映
                    this.targets = this.targets.map((target) => ({ ...target, manualInput: '' }));
                    // 受付完了と結果通知の方法を表示
                    this.message =
                        '実行を受け付けました。全対象の処理後に実行ユーザーのChatterフィードに結果を投稿します。';
                }
            );
        } finally {
            // ジョブ受付の待機状態を解除
            this.submitting = false;
        }
    }

    /** 画面内の処理中表示 */
    get showSpinner() {
        // 同時に動いている処理がすべて終了したら非表示にする。
        return !this.showObjectSearch && (this.busy || this.submitting);
    }
}