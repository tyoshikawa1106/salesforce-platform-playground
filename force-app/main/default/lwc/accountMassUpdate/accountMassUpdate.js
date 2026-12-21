import { TableColumnsMixin, getApexMessage, errorNoticePreview, scrollToScreenStart } from 'c/salesforceApiUtils';
import { shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';
import { clientErrorDetails } from './accountMassUpdateLogic';
import { LightningElement, wire } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import { getPicklistValuesByRecordType } from 'lightning/uiObjectInfoApi';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import TIME_ZONE from '@salesforce/i18n/timeZone';
import ACCOUNT_OBJECT from '@salesforce/schema/Account';
import searchAccounts from '@salesforce/apex/AccountMassUpdateController.searchAccounts';
import saveAccounts from '@salesforce/apex/AccountMassUpdateController.saveAccounts';
import {
    MASTER_RECORD_TYPE_ID,
    applyEdit,
    buildRows,
    buildSaveRequest,
    retainFailedChanges,
    validateSearch
} from './accountMassUpdateLogic';

/**
 * 取引先の一括更新
 */
export default class AccountMassUpdate extends TableColumnsMixin(LightningElement) {
    // ページ移動や絞り込み後も利用者の列設定を維持する。
    columnWidths = {};
    wrappedColumns = {};

    /** 表示列と列ごとの設定 */
    get table() {
        return this.tableView([
            ['取引先名', 220, 'name'],
            ['所有者', 240],
            ['業種', 200],
            ['種別', 180],
            ['評価', 160],
            ['作成日時', 180, 'created'],
            ['最終更新日時', 180, 'modified'],
            ['状態', 220, 'status']
        ]);
    }

    /**
     * 一括更新エラーの要約
     */
    get errorMessagePreview() {
        // 利用者向けのエラーを通知欄に収まる長さで返す
        return errorNoticePreview(this.errorMessage);
    }

    // 直近の画面エラー
    clientError;

    /**
     * 画面エラーの記録
     */
    reportClientError(error, operation, phase) {
        // 例外から処理箇所とエラー種別を取得
        const details = clientErrorDetails(error, operation, phase);
        // 直前と同じ診断なら表示を維持
        if (!shouldUpdateDiagnostic(this.clientError, details))
            // 同一診断の再描画を省略
            return;
        // 今回のエラーを画面に反映
        this.clientError = details;
    }

    /**
     * 子コンポーネントのエラー通知
     */
    errorCallback(error) {
        // 子コンポーネントの例外を画面に記録
        this.reportClientError(error, 'errorCallback', 'child-component');
    }

    // 日付範囲の解釈と一覧の日時表示を同じ利用者設定へ揃える
    timeZone = TIME_ZONE;
    // 入力中の条件は現在の検索結果の条件から分離
    filters = { searchTerm: '', startDate: '', endDate: '' };
    // ページ移動では実行済みの検索条件を利用
    appliedFilters = {};
    // 元の値を取消と競合確認の基準として保持
    records = [];
    // 未保存の変更だけを行IDで管理
    changes = {};
    // 行単位のエラーを表示
    errors = {};
    // 権限と表示用の行を保持
    editableFields = [];
    // 入力・権限を合成した表示行を保持
    rows = [];
    // レコードタイプごとの選択肢を再利用
    picklists = {};
    // 同じ検索内の無限再試行を防ぎ、次の検索では再取得
    failedPicklistTypes = new Set();
    // 現在取得中の選択肢のレコードタイプ
    activeRecordTypeId;
    // 前ページへ戻るため検索境界の履歴を保持
    anchors = [null];
    // 先頭ページを初期位置に設定
    pageIndex = 0;
    // 保存後に末尾行が見えなくなってもページ境界を保持
    nextAnchor = null;
    // 未検索時には次ページへ進ませない
    hasNext = false;
    // 最後に取得に成功したページが0件だった場合だけ案内する
    pageConfirmedEmpty = false;
    // 検索・保存・確認中の重複操作を防止
    busy = false;
    // 検索とページ移動の確認・取得を同じ要求として追跡する。
    navigationRequest;

    /**
     * 画面離脱時の検索と移動確認の無効化
     */
    disconnectedCallback() {
        // 表の破棄後にドラッグ監視を残さない。
        this.cancelColumnDrag();
        // 検索またはページ移動が所有するロックだけを解放
        if (this.navigationRequest)
            // 離脱前の移動待ちを解除
            this.finishNavigation();
    }

    /**
     * ページ移動ロックの解除
     */
    finishNavigation() {
        // 前の要求に画面更新を許可しない。
        this.navigationRequest = undefined;
        // 次の検索・編集操作を許可
        this.busy = false;
        // 一覧の入力可否を現在の状態へ揃える。
        this.refreshRows();
    }

    // 画面全体のエラーを保持
    errorMessage = '';
    // 保存処理の結果を案内
    message = '';
    // 所有者候補を有効なユーザーに限定
    ownerFilter = { criteria: [{ fieldPath: 'IsActive', operator: 'eq', value: true }] };

    /**
     * 選択リスト値の反映
     */
    @wire(getPicklistValuesByRecordType, { objectApiName: ACCOUNT_OBJECT, recordTypeId: '$activeRecordTypeId' })
    handlePicklists({ data, error }) {
        // 操作中の例外を画面で通知
        try {
            // 選択肢は取得中のレコードタイプへ対応させる
            if (data || error) {
                // 選択肢を取得できない項目を読取専用にする
                if (error) {
                    // 失敗を成功キャッシュに混ぜず、この検索内だけ再試行を止める
                    this.failedPicklistTypes.add(this.activeRecordTypeId);
                    // Salesforceから返った失敗の取得元を診断表示
                    this.reportClientError(error, 'handlePicklists', 'wire');
                    // 選択肢が不明な項目を編集できない理由を表示
                    this.errorMessage =
                        '一部の選択肢を取得できませんでした。該当する項目は編集できません。再検索して取得し直してください。';
                } else {
                    // 取得に成功したタイプの選択肢だけを再利用
                    this.picklists = { ...this.picklists, [this.activeRecordTypeId]: data.picklistFieldValues || {} };
                    // 後から成功応答が届いたタイプを失敗対象から外す
                    this.failedPicklistTypes.delete(this.activeRecordTypeId);
                }
                // 同一画面の別レコードタイプを順番に取得
                this.loadNextPicklist();
            }
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'handlePicklists', 'wire');
        }
    }

    /**
     * ページ移動を無効にする条件
     */
    get navigationDisabled() {
        // 選択肢の応答を別ページへ誤適用しないよう取得中の移動を抑止
        return this.busy || Boolean(this.activeRecordTypeId);
    }

    /**
     * 編集済みレコードの件数
     */
    get changeCount() {
        // 件数表示と保存操作に同じ変更集合を使用
        return Object.keys(this.changes).length;
    }

    /**
     * 保存ボタンを無効にする条件
     */
    get saveDisabled() {
        // 保存中と変更なしの場合は保存・取消を抑止
        return this.navigationDisabled || this.changeCount === 0;
    }

    /**
     * 前のページへ移動できない条件
     */
    get previousDisabled() {
        // 検索中または先頭ページでは戻れない
        return this.navigationDisabled || this.pageIndex === 0;
    }

    /**
     * 次のページへ移動できない条件
     */
    get nextDisabled() {
        // 検索中または最終ページでは進めない
        return this.navigationDisabled || !this.hasNext;
    }

    /**
     * 現在のページ番号
     */
    get pageNumber() {
        // 画面上は一から始まるページ番号を表示
        return this.pageIndex + 1;
    }

    /**
     * ページ送りの表示判定
     */
    get showPagination() {
        // 保存や削除で現在のページが空になっても移動先があれば操作を残す
        return this.records.length > 0 || this.pageIndex > 0 || this.hasNext;
    }

    /**
     * 保存結果のエラー表示判定
     */
    get hasSaveFailures() {
        // 行ごとの失敗が一件でもあれば注意を表示
        return Object.values(this.errors).some(Boolean);
    }

    /**
     * 検索結果が空の場合の案内
     */
    get emptyMessage() {
        // 途中ページの空結果を検索範囲全体の0件と区別
        if (this.pageIndex === 0 && this.hasNext) {
            // 空のページでも後続の検索結果へ案内
            return 'このページに表示できる法人取引先はありません。次のページへ進めます。';
        }
        // 先頭の該当なしと前ページに戻れる状態を区別
        return this.pageIndex > 0
            ? 'このページに表示できる法人取引先はありません。前のページへ戻れます。'
            : '条件に一致する法人取引先はありません。';
    }

    /**
     * 検索結果が空かの判定
     */
    get emptyResult() {
        // 正常に0件と確認し、保存に失敗して保持した行もない場合だけ案内
        return this.pageConfirmedEmpty && !this.errorMessage && !this.busy && this.records.length === 0;
    }

    /**
     * 検索条件の入力
     */
    handleFilter(event) {
        // 操作中の例外を画面で通知
        try {
            // 条件変更だけでは現在の入力内容を破棄しない
            this.filters = { ...this.filters, [event.target.name]: event.target.value };
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'handleFilter', 'ui-event');
        }
    }

    /**
     * 一覧の編集内容の反映
     */
    handleEdit(event) {
        // 操作中の例外を画面で通知
        try {
            // 処理中に遅れて届いたイベントを無視
            if (this.busy) {
                // 進行中の操作を優先して重複要求を抑止
                return;
            }
            // 行と項目をイベント発生元から特定
            const { id, field } = event.target.dataset;
            // 所有者検索と選択リストの値形式を揃える
            const value = field === 'OwnerId' ? event.detail.recordId : event.detail.value;
            // 権限がない項目のイベントを反映しない
            if (!this.editableFields.includes(field)) {
                // 編集対象外の項目を更新候補に含めない
                return;
            }
            // 元の値との差分だけを保持
            this.changes = applyEdit(this.records, this.changes, id, field, value);
            // 編集し直した行の古いエラーを解除
            this.errors = { ...this.errors, [id]: '' };
            // 前の保存結果の案内を解除
            this.message = '';
            // 入力値と変更状態を一覧へ反映
            this.refreshRows();
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'handleEdit', 'ui-event');
        }
    }

    /**
     * 入力条件を使った検索
     */
    async handleSearch() {
        // 操作中の例外を画面で通知
        try {
            // 処理中の連打を抑止
            if (this.navigationDisabled) {
                // 処理中のページ移動を抑止
                return;
            }
            // 入力要素の妥当性と期間の前後関係を確認
            const valid = [...this.template.querySelectorAll('[data-search]')].reduce((result, input) => {
                // 入力エラーの表示と真偽値の取得を分ける
                input.reportValidity();
                // reportValidityの戻り値に依存しない
                return input.checkValidity() && result;
            }, true);
            // 無効な条件で既存の変更を破棄しない
            const validationError = validateSearch(this.filters);
            // 入力検証と画面エラーの両方を確認
            if (!valid || validationError) {
                this.clientError = undefined;
                this.message = '';
                this.errorMessage = validationError;
                // エラーを修正するまで現在の一覧を維持
                return;
            }
            // 破棄確認から先頭ページの取得までを同じ要求で管理する。
            await this.navigate(0, null, { ...this.filters }, true);
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'handleSearch', 'ui-event');
        }
    }

    /**
     * ページ移動
     */
    async handlePage(event) {
        // 操作中の例外を画面で通知
        try {
            // 処理中はページ境界を変更しない
            if (this.navigationDisabled) {
                // 処理中のページ移動を抑止
                return;
            }
            // 前後のボタンから目的ページを決定
            const next = event.target.name === 'next';
            // 境界外の操作を拒否
            if ((next && !this.hasNext) || (!next && this.pageIndex === 0)) {
                // 先頭と末尾を越える取得を防止
                return;
            }
            // ページ移動先は確認を開始したときの境界に固定
            const target = this.pageIndex + (next ? 1 : -1);
            // 前後のページ境界と適用済み条件を引き継ぐ。
            await this.navigate(target, next ? this.nextAnchor : this.anchors[target], this.appliedFilters, false);
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'handlePage', 'ui-event');
        }
    }

    /**
     * 未保存の変更確認とページ移動
     */
    async navigate(target, anchor, filters, searching) {
        // 同じ条件で再実行した場合も以前の応答を識別
        const request = Symbol();
        // この要求だけが画面とロックを更新できる。
        this.navigationRequest = request;
        // 確認中と取得中の操作を止める。
        this.busy = true;
        // 一覧の入力可否を更新
        this.refreshRows();
        // 現在の結果は取得成功まで保持
        try {
            // 入力を破棄する場合だけ確認
            if (this.changeCount) {
                // 検索とページ移動の目的を確認文に示す。
                const message = searching
                    ? '未保存の変更を破棄して再検索しますか？'
                    : '未保存の変更を破棄してページを移動しますか？';
                // キャンセルと古い画面の同意からは照会しない。
                const confirmed = await LightningConfirm.open({
                    message,
                    label: '変更の破棄を確認',
                    variant: 'header'
                });
                // 現在の画面で確認できた場合だけ取得へ進む。
                if (!confirmed || request !== this.navigationRequest)
                    // キャンセル済みまたは失効した移動を中止
                    return;
            }
            // 検索中に離脱した場合も応答を反映しない。
            // 新しいページを取得するまで0件とは確定できない
            this.pageConfirmedEmpty = false;
            // 前回の処理の診断を解除
            this.clientError = undefined;
            this.errorMessage = '';
            this.message = '';
            // 確定条件とページ境界を使って移動先を取得
            await this.fetchPage(target, anchor, filters, request);
        } catch (error) {
            // 以前の画面に属する失敗を現在のエラーにしない。
            if (request !== this.navigationRequest)
                // 後から受け付けたページ移動を優先
                return;
            // 診断用に操作を区別
            this.reportClientError(error, searching ? 'handleSearch' : 'handlePage', 'processing');
            // 未保存の変更を維持して再操作を案内する。
            this.errorMessage = searching
                ? '検索できませんでした。条件と権限を確認して再実行してください。'
                : 'ページを取得できませんでした。再実行してください。';
        } finally {
            // 古い確認や照会の終了では新しい操作を解放しない。
            if (request === this.navigationRequest)
                // ページ移動の完了後に操作を再開
                this.finishNavigation();
        }
    }

    /**
     * 編集内容の取り消し
     */
    handleCancel() {
        // 操作中の例外を画面で通知
        try {
            // 保存中は取消しない
            if (this.busy) {
                // 進行中の操作を優先して重複要求を抑止
                return;
            }
            // 検索時の元データへ戻す
            this.changes = {};
            // 元の値へ戻る行の保存エラーを解除
            this.errors = {};
            // 前の保存結果の案内を解除
            this.message = '';
            // 入力値と変更状態を一覧へ反映
            this.refreshRows();
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'handleCancel', 'ui-event');
        }
    }

    /**
     * 入力内容の保存
     */
    async handleSave() {
        // 操作中の例外を画面で通知
        try {
            // 空更新と二重保存を防止
            if (this.saveDisabled) {
                // 保存条件が整うまで変更を送信しない
                return;
            }
            // 所有者や選択欄の入力エラーを表示
            const valid = [...this.template.querySelectorAll('[data-field]')].reduce((result, input) => {
                // 入力エラーの表示と真偽値の取得を分ける
                input.reportValidity();
                // reportValidityの戻り値に依存しない
                return input.checkValidity() && result;
            }, true);
            // 入力が正しいときだけサーバーへ送る
            if (!valid) {
                // 入力欄のエラーを残して修正を待つ
                return;
            }
            // 処理後の案内が見えるよう画面先頭へ移動
            scrollToScreenStart(this.template.querySelector('main'));
            // 保存中の編集を止める
            this.busy = true;
            // 前の操作のエラーを解除
            this.errorMessage = '';
            // 前回の処理の診断を解除
            this.clientError = undefined;
            // 前の保存結果の案内を解除
            this.message = '';
            // 入力値と変更状態を一覧へ反映
            this.refreshRows();
            // 保存要求から結果反映までの例外を処理
            try {
                // 変更項目と検索時の日時を送信
                const request = buildSaveRequest(this.records, this.changes);
                // 一回の要求で最大200件を保存
                const result = await saveAccounts(request);
                // サーバー側の検証拒否を画面へ表示
                if (result.errorMessage) {
                    // サーバーで判定した拒否理由を表示
                    this.errorMessage = result.errorMessage;
                    // 失敗理由を表示したまま後続操作を中止
                    return;
                }
                // 成功した行を再保存しないよう即座に除外
                this.changes = retainFailedChanges(this.changes, result.successIds);
                // 失敗した行へ保存結果を対応
                this.errors = result.errors || {};
                // 成功と失敗は該当する件数だけを案内
                const savedCount = result.successIds.length;
                // 行ごとのエラーから保存失敗件数を集計
                const failedCount = Object.keys(this.errors).length;
                // 保存済みの件数だけを成功通知に反映
                this.message = savedCount ? `${savedCount}件を保存しました。` : '';
                // 一部または全件の保存に失敗した場合を判定
                if (failedCount) {
                    // 保存できなかった行の確認先を追記
                    this.message += `${failedCount}件を保存できませんでした。一覧の「状態」を確認してください。`;
                }
                // 保存と再取得の失敗を区別して案内
                await this.refreshAfterSave(result.successIds);
            } catch (error) {
                // 例外本文を記録せず、失敗した処理だけを通知
                if (!getApexMessage(error))
                    // 保存処理の例外を診断欄に記録
                    this.reportClientError(error, 'handleSave', 'processing');
                // 不確実な応答では入力を保持し再検索を案内
                this.errorMessage = getApexMessage(
                    error,
                    '保存結果を確認できませんでした。再検索して現在の値を確認してください。'
                );
            } finally {
                // 部分失敗でも残りの編集を再開
                this.busy = false;
                // 入力値と変更状態を一覧へ反映
                this.refreshRows();
            }
        } catch (boundaryError) {
            // 処理名とエラー種別を記録
            this.reportClientError(boundaryError, 'handleSave', 'ui-event');
        }
    }

    /**
     * 保存後の一覧再取得
     */
    async refreshAfterSave(successIds) {
        // 保存済み行は再取得成功前に編集可能な古い行として残さない
        const saved = new Set(successIds);
        // 再取得で行が消えても元の表示上限と順序を保持
        const pageRecords = this.records;
        // 失敗行は再取得でアクセス不能になっても入力とともに残す
        const failedRecords = this.records.filter((record) => !saved.has(record.Id));
        // 保存前の値で再編集できないよう表示を更新
        this.records = failedRecords;
        // 保存後の表示更新の失敗を保存自体の失敗と区別
        try {
            // 標準画面のキャッシュにも更新を通知
            await notifyRecordUpdateAvailable(successIds.map((recordId) => ({ recordId })));
            // 保存後の実値を現在ページの条件で再取得
            const anchor = this.anchors[this.pageIndex];
            // 元の検索条件とページ境界を再使用
            const request = this.searchRequest(this.appliedFilters, anchor);
            // 再照会の対象を表示中の取引先に限定
            request.request.pageIds = pageRecords.map((record) => record.Id);
            // 保存後の値をサーバーから取得
            const result = await searchAccounts(request);
            // 権限変化による失敗も保存成功とは分けて扱う
            if (result.errorMessage) {
                // 再取得の失敗理由を一覧の復旧処理へ伝達
                throw new Error(result.errorMessage);
            }
            // 競合を再保存で上書きしないよう失敗行の元バージョンを維持
            const failedMap = new Map(
                failedRecords.filter((record) => this.changes[record.Id]).map((record) => [record.Id, record])
            );
            // 保存前のページの順序と件数を維持して再取得値を反映
            const freshMap = new Map(result.records.map((record) => [record.Id, record]));
            // 失敗行は元の値、その他は取得できた最新値を採用
            this.records = pageRecords
                .map((record) => failedMap.get(record.Id) || freshMap.get(record.Id))
                .filter(Boolean);
            // ID指定の再取得では後続行を照会しないため、元の境界と次ページ判定を維持
            this.pageConfirmedEmpty = result.records.length === 0;
            // 最新の項目更新権限を反映
            this.editableFields = result.editableFields;
            // 表示する行のレコードタイプ別選択肢を準備
            this.loadNextPicklist();
        } catch (caughtError) {
            // 処理名とエラー種別を記録
            this.reportClientError(caughtError, 'refreshAfterSave', 'processing');
            // 成功行の変更を復元せず再取得だけを案内
            this.errorMessage =
                '保存処理は完了しましたが一覧の再取得に失敗しました。未保存の行を確認後、再検索してください。';
            // 不完全な再取得結果で次ページへ進ませない
            this.hasNext = false;
        }
    }

    /**
     * 指定ページの取得
     */
    async fetchPage(target, anchor, filters, request) {
        // 日付の空文字をApexで許容するnullへ変換して検索
        const result = await searchAccounts(this.searchRequest(filters, anchor));
        // 現在の画面が開始した検索だけで一覧や未保存入力を更新
        if (request !== this.navigationRequest)
            // 後から受け付けたページ移動を優先
            return;
        // 権限や条件のエラーでは表示中の入力を破棄しない
        if (result.errorMessage) {
            // サーバーで判定した拒否理由を表示
            this.errorMessage = result.errorMessage;
            // 失敗理由を表示したまま後続操作を中止
            return;
        }
        // 応答成功後にページ状態をまとめて置き換え
        this.records = result.records;
        // 表示と別に末尾のページ境界を保持
        const last = result.records[result.records.length - 1];
        // 末尾行の日時とIDを次ページの起点にする
        this.nextAnchor = last ? { afterCreated: last.CreatedDate, afterId: last.Id } : null;
        // 最新の項目更新権限を反映
        this.editableFields = result.editableFields;
        // 取得結果の次ページ有無を反映
        this.hasNext = result.hasNext;
        // 取得が成功したページを現在位置にする
        this.pageIndex = target;
        // 現在位置までのページ境界だけを保持
        this.anchors = target === 0 ? [null] : [...this.anchors.slice(0, target), anchor];
        // 今回取得した条件をページ移動用に確定
        this.appliedFilters = { ...filters };
        // 表示中の未保存の変更を破棄
        this.changes = {};
        // 元の値へ戻る行の保存エラーを解除
        this.errors = {};
        // 前の操作のエラーを解除
        this.errorMessage = '';
        // 前の保存結果の案内を解除
        this.message = '';
        // 正常応答の件数を表示判定に使う
        this.pageConfirmedEmpty = result.records.length === 0;
        // 検索成功後だけ失敗した選択肢の再取得を許可
        this.failedPicklistTypes.clear();
        // 表示する行のレコードタイプ別選択肢を準備
        this.loadNextPicklist();
    }

    /**
     * 検索要求の組み立て
     */
    searchRequest(filters, anchor) {
        // Apexの検索Wrapperへ条件とページ境界を対応
        return {
            request: {
                searchTerm: filters.searchTerm || '',
                startDate: filters.startDate || null,
                endDate: filters.endDate || null,
                afterCreated: anchor?.afterCreated || null,
                afterId: anchor?.afterId || null
            }
        };
    }

    /**
     * 次の選択リストの読み込み
     */
    loadNextPicklist() {
        // 未指定の既存行はMasterとして、現在の結果に必要な選択肢だけを問い合わせ
        const next = this.records
            .map((record) => record.RecordTypeId || MASTER_RECORD_TYPE_ID)
            .find((id) => id && !Object.hasOwn(this.picklists, id) && !this.failedPicklistTypes.has(id));
        // 取得済みの型を再取得しない
        this.activeRecordTypeId = next;
        // 入力値と変更状態を一覧へ反映
        this.refreshRows();
    }

    /**
     * 表示行の再生成
     */
    refreshRows() {
        // 変更経路を共通化してハイライトと入力値の不整合を防止
        this.rows = buildRows(this.records, this.changes, this.errors, this.editableFields, this.picklists, this.busy);
    }
}
