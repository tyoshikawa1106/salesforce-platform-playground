import { getApexMessage, scrollToScreenStart } from 'c/salesforceApiUtils';
import { LightningElement, wire } from 'lwc';
import { getPicklistValuesByRecordType } from 'lightning/uiObjectInfoApi';
import USER_OBJECT from '@salesforce/schema/User';
import CURRENT_USER_ID from '@salesforce/user/Id';
import getSourceProfileIds from '@salesforce/apex/UserCreateAssistantController.getSourceProfileIds';
import getForm from '@salesforce/apex/UserCreateAssistantController.getForm';
import saveUser from '@salesforce/apex/UserCreateAssistantController.saveUser';
import {
    buildConfirmationSections,
    buildErrorNotice,
    buildFieldLines,
    buildPanel,
    getDraftValue,
    initialTargetValues
} from './userCreateAssistantLogic';

// 個別の指定がない選択肢の取得に使うマスタータイプ
const MASTER_RECORD_TYPE_ID = '012000000000000AAA';
// 利用権限の拒否を識別する案内の先頭部分
const ACCESS_ERROR_PREFIX = '利用権限の確認：';
// 連動条件を解決できない場合に再取得を案内
const DEPENDENCY_ERROR = '連動選択リストの候補を取得できませんでした。もう一度お試しください。';
// 結果不明時に二重作成を避ける確認手順
const UNKNOWN_SAVE_RESULT =
    '作成結果を確認できません。再実行する前に、設定の［ユーザー］で入力したユーザー名を確認してください。';

/**
 * ユーザー作成アシスタント
 */
export default class UserCreateAssistant extends LightningElement {
    // 同姓同名の利用者をユーザー名でも検索
    matchingInfo = { primaryField: { fieldPath: 'Name' }, additionalFields: [{ fieldPath: 'Username' }] };
    // Apex の保存条件と同じ社内プロファイルで検索
    sourceProfileIds;
    // 初期取得の失敗と権限不足を画面に通知
    profileError;
    // 離脱前に開始した権限確認の結果を破棄
    profileRequest = 0;

    /**
     * コピー元ユーザーの選択条件
     */
    get sourceFilter() {
        // 外部ユーザーおよび取引先責任者に紐づくユーザーを候補から除く
        return {
            criteria: [
                { fieldPath: 'ContactId', operator: 'eq', value: null },
                { fieldPath: 'ProfileId', operator: 'in', value: this.sourceProfileIds }
            ]
        };
    }

    /**
     * コピー元ユーザーの選択を無効にする条件
     */
    get sourcePickerDisabled() {
        // 検索条件が確定するまで、または保存中は選択を止める
        return !this.sourceProfileIds?.length || this.saving;
    }

    /**
     * コピー元プロファイルの取得
     */
    async loadSourceProfiles() {
        // 画面の接続時に現在の権限で検索条件を取得
        const request = ++this.profileRequest;
        // 以前のコピー元プロファイルを破棄
        this.sourceProfileIds = undefined;
        // 権限確認時のエラーを解除
        this.profileError = undefined;
        // ユーザー選択に必要な条件の取得失敗を処理
        try {
            // コピー元として使えるプロファイルを照会
            const profiles = await getSourceProfileIds();
            // 古い接続の結果でフォームを開かない
            if (request !== this.profileRequest)
                // 選択変更前のプロファイル情報を破棄
                return;
            // 取得した範囲に候補を限定
            this.sourceProfileIds = profiles;
            // 再接続時は保持した入力値でフォームを復元し、中断した取得だけを再開する
            if (this.panels)
                // 再接続先の権限で入力パネルを再構成
                this.rebuildPanels();
            // コピー元が未取得で保存中でもない場合を判定
            else if (this.sourceId && this.loading && !this.fields.length && !this.saving)
                // 選択済みのユーザー情報を再取得
                this.loadSource();
        } catch (error) {
            // 古いプロファイル照会の応答を除外
            if (request !== this.profileRequest)
                // 選択変更前のプロファイル情報を破棄
                return;
            // 権限不足以外の取得失敗を区別
            if (!this.handleAccessDenial(error))
                // コピー元の条件を取得できない場合に再試行を案内
                this.profileError = 'コピー元の検索条件を取得できませんでした。もう一度お試しください。';
        }
    }

    /**
     * アクセス拒否時の画面状態の反映
     */
    handleAccessDenial(error) {
        // 実行中に権限を失った場合も、入力中のユーザー情報を画面から取り除く
        const message = getApexMessage(error);
        // 権限確認に由来するエラーを識別
        if (!message?.startsWith(ACCESS_ERROR_PREFIX))
            // 権限以外の失敗は呼び出し元の処理に委ねる
            return false;
        // 権限確認前のプロファイル応答を無効化
        this.profileRequest += 1;
        // 権限を失った候補の利用を停止
        this.sourceProfileIds = undefined;
        // 現在のコピー元を解除
        this.sourceId = undefined;
        // コピー元の未保存の値を破棄
        this.sourceDraft = {};
        // 作成予定の入力値を破棄
        this.targetDraft = {};
        // 以前の作成結果へのリンクを解除
        this.createdUrl = undefined;
        // 選択したコピー元の項目値を取得
        this.loadSource();
        // 権限判定用の接頭辞を除いて表示
        this.profileError = message.slice(ACCESS_ERROR_PREFIX.length);
        // 権限エラーの処理済みを通知
        return true;
    }

    // 候補の氏名にユーザー名を併記
    displayInfo = { primaryField: 'Name', additionalFields: ['Username'] };
    // 現在の参照元を識別
    sourceId;
    originalProfileId;
    originalRoleId;
    // 取得時の値を編集前の基準として保持
    fields = [];
    // 読み込みの前後で別の対象に切り替わったことを検出
    generation = 0;
    // 左右で共有する見出し・項目順・2列の組み合わせ
    fieldLines;
    // 利用者の選択以外の入力を読み込み完了後に表示
    panels;
    // 元側の変更と新規側の入力を別々に記録
    sourceDraft = {};
    // 新規側の初期値とその後の編集を保持
    targetDraft = {};
    // コピー元の編集は明示的に選択した場合だけ許可
    deactivateSource = false;
    // 直接割り当てとグループの両方を初期選択
    copyPermissionSets = true;
    // グループだけを独立して除外できるようにする
    copyPermissionSetGroups = true;
    // 新規ユーザーにはパスワードリセットメールを送る設定で開始
    sendResetEmail = true;
    // 読み込み中に空のフォームを表示しない
    loading = false;
    // DML が完了するまで二重送信と対象切り替えを禁止
    saving = false;
    // 確認時点の項目と値をモーダルの行に表示
    confirmationSections;
    // 入力に影響を与えずエラーを表示
    errorMessage;
    // 編集を再開したら入力検証の通知を閉じる
    inputError = false;
    // 作成後に参照可能な新規ユーザーへのリンク
    createdUrl;

    /**
     * 接続時の初期化
     */
    connectedCallback() {
        // フォームを表示する前に利用権限を確認
        this.loadSourceProfiles();
    }

    /**
     * 確認画面の表示中は背景への入力とフォーカス移動を防ぐ
     */
    renderedCallback() {
        // モーダルの開閉時だけ背景の操作可否を切り替える
        const background = this.refs.background;
        const blocked = Boolean(this.confirmationSections);
        if (background.hasAttribute('inert') !== blocked) {
            if (blocked) {
                background.setAttribute('inert', '');
            } else {
                background.removeAttribute('inert');
            }
        }
    }

    /**
     * 切断時の後処理
     */
    disconnectedCallback() {
        // 接続時の権限確認を無効にする
        this.profileRequest += 1;
        // 画面を離れる前に発行した読み込みの応答を無効化
        this.generation += 1;
        // 再接続後は新しい確認操作から開始
        this.closeConfirmation();
    }

    /**
     * コピー元ユーザーの切り替え
     */
    handleSourceChange(event) {
        // 送信済みの作成要求が終わるまでその対象を維持
        if (this.saving)
            // 保存中の入力状態を保護
            return;
        // 選択解除時は未入力画面に戻し、別の利用者の情報を残さない
        this.sourceId = event.detail.recordId || undefined;
        // 対象を変更したら前の元側編集を破棄
        this.sourceDraft = {};
        // 新しい対象からは独立した新規入力を開始
        this.targetDraft = {};
        // 元ユーザーを変更しない初期状態へ戻す
        this.deactivateSource = false;
        // 新規作成ごとに直接割り当ての引き継ぎを有効化
        this.copyPermissionSets = true;
        // グループ引き継ぎも初期状態に戻す
        this.copyPermissionSetGroups = true;
        // パスワード再設定メールの送信を初期選択
        this.sendResetEmail = true;
        // 前回の完了通知を閉じる
        this.createdUrl = undefined;
        // 選択中のユーザーに応じて参照元を表示
        this.loadSource();
    }

    // 連動選択肢を取得するレコードタイプ
    dependencyRecordTypeId;

    /**
     * ユーザー作成に必要な選択肢の取得
     */
    @wire(getPicklistValuesByRecordType, { objectApiName: USER_OBJECT, recordTypeId: '$dependencyRecordTypeId' })
    loadDependencies({ data, error }) {
        // 連動項目の取得対象と応答の有無を確認
        if (!this.dependencyRecordTypeId || (!data && !error))
            // レコードタイプと選択肢の応答がそろうまで待機
            return;
        // レコードタイプ別の選択肢を取得
        const dependencies = data?.picklistFieldValues;
        // 必要な制御項目と連動情報がそろったか確認
        if (!dependencies || this.fields.some((field) => field.controllerName && !dependencies[field.apiName])) {
            // 古い選択条件での確定を防止
            this.closeConfirmation();
            // 失敗した連動項目の取得を停止
            this.dependencyRecordTypeId = undefined;
            // 項目読込中の表示を解除
            this.loading = false;
            // 保存中はフォームをロックしたまま、保存結果を待つ
            if (this.saving)
                // 保存中の入力状態を保護
                return;
            // 候補未確定の入力欄を破棄
            this.panels = undefined;
            // 有効な候補を取得できなかった理由を通知
            this.showError(DEPENDENCY_ERROR);
            // 不完全な選択肢での入力を防止
            return;
        }
        // 制御項目のある欄に連動情報を付加
        this.fields = this.fields.map((field) => {
            // 制御項目がある場合だけ連動情報を追加して返す。
            return field.controllerName ? { ...field, dependency: dependencies[field.apiName] } : field;
        });
        // 連動条件に合わせて入力項目を再構成
        this.rebuildPanels();
        // 連動候補の準備完了を反映
        this.loading = false;
        // 確認中の候補変更で再選択が必要か判定
        if (this.confirmationSections && this.reportInvalidChoices())
            // 候補更新前の確認内容を破棄
            this.closeConfirmation();
    }

    /**
     * コピー元ユーザー情報の取得
     */
    async loadSource() {
        // この読み込みに固有の世代を確定
        const request = ++this.generation;
        // コピー元が変わったら前の確認を破棄
        this.closeConfirmation();
        // 前のユーザーの項目を直ちに画面から消す
        this.panels = undefined;
        // 以前の項目配置を破棄
        this.fieldLines = undefined;
        // 古い項目定義を保持しない
        this.fields = [];
        // 古いレコードタイプの応答を無効化
        this.dependencyRecordTypeId = undefined;
        // 対象が変わったら以前のエラーを閉じる
        this.errorMessage = undefined;
        // 未選択なら読み込みを終了
        this.loading = Boolean(this.sourceId);
        // 対象が確定した場合だけ問い合わせる
        if (!this.sourceId)
            // 引き継ぎ元が決まるまで照会を保留
            return;
        // コピー元の取得失敗を入力画面で処理
        try {
            // 型やアクセス権をコピー元と同じ応答で取得
            const form = await getForm({ sourceId: this.sourceId });
            // 対象切替や画面離脱前の応答を破棄
            if (request !== this.generation)
                // 旧ユーザーの応答を入力欄へ反映しない
                return;
            // フィールド定義をフォームの基準値として保存
            this.fields = form.fields;
            this.originalProfileId = form.originalProfileId;
            this.originalRoleId = form.originalRoleId;
            // コピー元の後続編集から独立した初期値を保存時にも使用
            this.targetDraft = initialTargetValues(this.fields);
            // 対象が確定した時点で両側の項目を構築
            if (this.fields.some((field) => field.controllerName)) {
                // User はマスターレコードタイプの選択肢を使用
                this.dependencyRecordTypeId = MASTER_RECORD_TYPE_ID;
            } else {
                // 取得した項目値から編集欄を構成
                this.rebuildPanels();
            }
        } catch (error) {
            // 別のユーザーに対する失敗を表示しない
            if (request === this.generation && !this.handleAccessDenial(error))
                // コピー元を読み込めない場合に理由を表示
                this.showError(getApexMessage(error) || 'コピー元ユーザーを読み込めませんでした。');
        } finally {
            // 現在の要求の完了時だけ読み込み表示を終了
            if (request === this.generation && !this.dependencyRecordTypeId)
                // コピー元の読み込み状態を解除
                this.loading = false;
        }
    }

    /**
     * 入力パネルの再構成
     */
    rebuildPanels() {
        // コピー元や項目定義が変わったときに共通の行配置を確定
        this.fieldLines = buildFieldLines(this.fields);
        // コピー元と作成先の入力欄を構成
        this.panels = [this.buildFormPanel('source'), this.buildFormPanel('target')];
    }

    /**
     * 相手側の最新値と照合した入力パネル
     */
    buildFormPanel(side) {
        // 無効化を選択したコピー元も、新規側の入力値と比較する
        return side === 'source'
            ? buildPanel(this.fieldLines, side, this.sourceDraft, this.deactivateSource, this.targetDraft)
            : buildPanel(this.fieldLines, side, this.targetDraft, false, this.sourceDraft);
    }

    /**
     * 入力パネルの表示配置
     */
    get gridStyle() {
        // 左右のボックスで同じグリッド行を共有し、入力形式が違っても項目を揃える
        return '--user-create-rows:' + (1 + (this.panels?.[0].rows.length || 0));
    }

    /**
     * ログインユーザーをコピー元に指定したかの判定
     */
    get isCurrentUserSource() {
        // ピッカーとログインユーザーの ID を15桁・18桁のどちらでも照合
        return this.sourceId?.slice(0, 15) === CURRENT_USER_ID.slice(0, 15);
    }

    /**
     * 無効化操作の可否
     */
    get disableDeactivation() {
        // 本人の無効化と、保存中の選択変更を防ぐ
        return this.isCurrentUserSource || this.saving;
    }

    /**
     * 作成オプションの変更
     */
    handleOptionChange(event) {
        // 保存中はすでに送信した条件を維持
        if (this.saving)
            // 保存中の入力状態を保護
            return;
        // オプションに対応する状態だけを更新
        const { name, checked } = event.target;
        // 無効化を解除するときは元側の未保存変更も取り消す
        if (name === 'deactivateSource') {
            // ログインユーザーの項目は常に参照専用に保つ
            if (this.isCurrentUserSource)
                // 操作中の本人を無効化候補から除外
                return;
            // 元側の表示モードを切り替える
            this.deactivateSource = checked;
            // 入力エラーの再検証が必要か確認
            if (this.inputError)
                // 前の失敗表示を解除して次の結果に備える
                this.errorMessage = undefined;
            // 編集を取り消して選択時の値へ戻す
            if (!checked)
                // 選択変更前のコピー元の修正値を破棄
                this.sourceDraft = {};
            // コピー元の未保存変更を取り消した場合も、新規側の一致表示を再判定
            this.panels = [this.buildFormPanel('source'), this.buildFormPanel('target')];
        } else if (name === 'copyPermissionSets') {
            // 個別に割り当てた権限セットの引き継ぎを選択
            this.copyPermissionSets = checked;
        } else if (name === 'sendResetEmail') {
            // メール送信の選択を保存条件に反映
            this.sendResetEmail = checked;
        } else if (name === 'copyPermissionSetGroups') {
            // 権限セットグループの引き継ぎを選択
            this.copyPermissionSetGroups = checked;
        }
    }

    /**
     * 参照候補取得エラーの表示
     */
    handleLookupError(event) {
        // 標準ピッカーが対象オブジェクトの情報を扱えない場合に ID 入力へ切り替える
        if (!['ERR_RP002', 'ERR_RP003'].includes(event.detail?.error?.errorCode))
            // 対象外の検索エラーは標準処理に委ねる
            return;
        // 同じ参照先を持つ項目に同じ入力方法を適用
        const objectName = event.currentTarget.objectApiName;
        // 型の異なる項目や別オブジェクトの検索は維持
        this.fields = this.fields.map((field) => {
            // 同じ参照先の項目だけ ID 入力に切り替えて返す。
            return field.referenceTo === objectName ? { ...field, referenceIdInput: true } : field;
        });
        // 切り替え時に左右の入力内容を保持
        this.rebuildPanels();
    }

    /**
     * 入力項目の変更
     */
    handleFieldChange(event) {
        // 変更元の入力欄を特定
        const { side, name } = event.currentTarget.dataset;
        // 基本コンポーネントごとの値を選択解除も含めて受け取る
        const value =
            event.currentTarget.type === 'checkbox'
                ? event.currentTarget.checked
                : event.detail && 'recordId' in event.detail
                  ? event.detail.recordId
                  : (event.detail?.value ?? event.currentTarget.value);
        // 最新の入力だけを保存要求に反映
        const draft = side === 'source' ? this.sourceDraft : this.targetDraft;
        // 同じ値に戻した元側項目を更新対象から外す
        const field = this.fields.find((item) => item.apiName === name);
        // 編集可否の切替後に届いた不要な入力を除外
        if (this.saving || (side === 'source' && !this.deactivateSource) || !field)
            // 変更対象外の入力を保存候補に反映しない
            return;
        // 編集を始めたら保存時の入力通知を閉じ、各欄に現在の理由を表示
        if (this.inputError)
            // 前の失敗表示を解除して次の結果に備える
            this.errorMessage = undefined;
        // 選択リストなどの表示形式をサーバー保存形式に変換
        const normalized = getDraftValue(value);
        // 最初の値と同じ元側項目の不要な更新を防ぐ
        if (side === 'source' && String(field.value ?? '') === String(normalized ?? '')) {
            // 差分だけをサーバーに送信
            delete draft[name];
        } else {
            // 入力を失敗後の再試行にも使えるよう保持
            draft[name] = normalized;
        }
        // 選択候補は変更した側で、一意項目の一致は編集可能な両側で更新
        const refreshChoices =
            field.type === 'picklist' ||
            field.type === 'multipicklist' ||
            this.fields.some((item) => item.controllerName === name);
        // 選択肢と必須条件の再評価を判定
        const refreshEdited = refreshChoices || field.required;
        // 重複判定または表示更新が必要な項目を判定
        if (field.compareUnique || refreshEdited)
            // コピー先と元の編集内容をパネルごとに配置
            this.panels = [
                (field.compareUnique && this.deactivateSource) || (side === 'source' && refreshEdited)
                    ? this.buildFormPanel('source')
                    : this.panels[0],
                field.compareUnique || side === 'target' ? this.buildFormPanel('target') : this.panels[1]
            ];
    }

    /**
     * 画面に表示するエラー
     */
    get displayedError() {
        // 権限と入力の状態に合うエラー案内を生成
        return buildErrorNotice(this.sourceProfileIds ? this.errorMessage : this.profileError);
    }

    /**
     * 利用権限の確認状態
     */
    get checkingAccess() {
        // 権限確認が未完了か判定
        return !this.sourceProfileIds && !this.profileError;
    }

    /**
     * 保存操作の表示名
     */
    get saveLabel() {
        // 無効化を伴う操作は保存前にボタンでも明示
        return this.deactivateSource ? 'コピー元を無効化してユーザーを作成' : 'ユーザーを作成';
    }

    /**
     * 保存処理の進行状況
     */
    get progressMessage() {
        // 表示中の処理に対応する通知を一つだけ返す
        if (this.saving && !this.errorMessage)
            // 保存終了までの待機を案内
            return 'ユーザーを保存中です。';
        // 利用権限の確認中か判定
        if (this.checkingAccess)
            // 権限確認中の待機を案内
            return '利用権限を確認しています。';
        // 権限確認後に読込状況を案内
        return this.sourceProfileIds && this.loading ? 'ユーザー情報を読み込み中です。' : '';
    }

    /**
     * エラーの見出し
     */
    get errorHeading() {
        // 権限未確認と保存結果不明を通常の失敗と区別
        if (!this.sourceProfileIds || this.errorMessage?.includes(UNKNOWN_SAVE_RESULT))
            // 対象の操作を特定できない場合は個別の見出しを省略
            return undefined;
        // 失敗した操作に応じた見出しを表示
        return this.panels ? 'ユーザーを作成できませんでした' : 'コピー元ユーザーを読み込めませんでした';
    }

    /**
     * 入力エラーの表示
     */
    async showError(message, inputError = false) {
        // 入力修正が必要な状態を記録
        this.inputError = inputError;
        // エラーを描画してから見出し直下の通知へ移動
        this.errorMessage = message;
        // エラー要約が描画されるまで待機
        await Promise.resolve();
        // 同じエラーを表示中の画面だけに案内
        if (this.errorMessage === message && this.isConnected) {
            // スクロール前にエラー要約へ読み上げ位置を移動
            this.refs?.errorSummary?.focus({ preventScroll: true });
            // 入力不備の案内が見える位置に調整
            scrollToScreenStart(this.refs?.background);
        }
    }

    /**
     * 保存確定時の一意項目の照合
     */
    get matchingFieldReasons() {
        // 各項目の理由は新規側の行から一度ずつ通知する
        return this.panels
            .find((panel) => panel.side === 'target')
            .rows.flatMap((line) =>
                line.cells
                    .filter((cell) => cell.matchingUnique)
                    .map(
                        (cell) => '新規ユーザーの「' + cell.label + '」がコピー元と同じです。別の値を入力してください。'
                    )
            );
    }

    /**
     * 選択内容の検証結果の表示
     */
    reportInvalidChoices() {
        // 両方の入力欄から無効な選択項目を抽出
        const invalidChoices = this.panels.flatMap((panel) =>
            panel.rows.flatMap((line) =>
                line.cells.filter((cell) => cell.invalidChoice).map((cell) => panel.label + 'の「' + cell.label + '」')
            )
        );
        // 選択し直す必要があるか確認
        if (invalidChoices.length) {
            // 選択し直す必要がある項目をまとめて案内
            this.showError(
                invalidChoices
                    .map((label) => label + ' に選択対象外の値があります。選び直すか解除してください。')
                    .join('\n')
            );
            // 再選択が必要な項目をまとめて案内
            return true;
        }
        // 選択候補に問題がないことを通知
        return false;
    }

    /**
     * 入力内容の保存
     */
    handleSave() {
        // 入力コンポーネントの検証や確認表示の例外を無反応にしない。
        this.reviewSave().catch(() => {
            // 確認内容を解除して編集に戻る
            this.confirmationSections = undefined;
            // 確認に失敗した場合は未送信であることを明示
            this.showError('入力内容を確認できませんでした。ユーザーの作成は開始していません。');
        });
    }

    /**
     * 保存前の確認
     */
    async reviewSave() {
        // 二重送信や未選択状態での作成を抑止
        if (this.saving || this.confirmationSections || !this.panels)
            // 編集中のパネルが利用可能な場合だけ確認へ進む
            return;
        // 入力モデルから未入力の必須欄を特定し、標準検証と同じ通知で案内
        const missing = new Set(
            this.panels.flatMap((panel) =>
                panel.rows.flatMap((line) =>
                    line.cells.filter((cell) => cell.missingRequired).map((cell) => panel.side + '.' + cell.name)
                )
            )
        );
        // 必須・入力形式の問題をすべての編集欄に表示
        const invalid = Array.from(this.template.querySelectorAll('[data-side]')).filter((input) => {
            // コピー元には変更項目だけを送る。既存の未変更値で更新全体を止めない。
            const blank = missing.has(input.dataset.side + '.' + input.dataset.name);
            // コピー元の未編集項目か判定
            if (!blank && input.dataset.side === 'source' && !Object.hasOwn(this.sourceDraft, input.dataset.name))
                // 未変更のコピー元の値は検証対象から除外
                return false;
            // 通常入力とリッチテキストの検証を区別
            if (input.dataset.rich === undefined) {
                // 入力部品が提供する検証結果を取得
                const valid = input.checkValidity?.() ?? input.validity?.valid ?? input.reportValidity?.();
                // 未入力または形式不正を検出
                return blank || valid !== true;
            }
            // リッチテキストは標準の制約検証 API を持たない。画像だけの入力も有効。
            const html = input.value || '';
            // リッチテキストの必須条件と文字数上限を検証
            input.valid = !blank && (!Number(input.dataset.limit) || html.length <= Number(input.dataset.limit));
            // リッチテキストの入力不備を判定
            return !input.valid;
        });
        // 基本コンポーネントが返した個別の理由を表示
        invalid.forEach((input) => input.reportValidity?.());
        // 入力エラーを上部の通知にまとめる
        if (invalid.length) {
            // コピー元・新規のどちらにある項目かを示す
            const reasons = invalid.map((input) => {
                // コピー元と新規を区別して項目名を表示
                const label = (input.dataset.side === 'source' ? 'コピー元' : '新規') + 'の「' + input.label + '」';
                // 必須値の不足と形式の不正を区別
                return missing.has(input.dataset.side + '.' + input.dataset.name)
                    ? label + ' は必須です。入力してください。'
                    : label + ' の入力内容を確認してください。';
            });
            // 入力不備とコピー元との重複を一緒に表示
            this.showError([...reasons, ...this.matchingFieldReasons].join('\n'), true);
            // サーバーへの作成要求を保留
            return;
        }
        // 無効な選択が残る間は確認を保留
        if (this.reportInvalidChoices())
            // 無効な選択値の修正を待つ
            return;
        // 前回失敗の表示を解除
        this.errorMessage = undefined;
        // 表示中のフォームから確認内容を確定
        this.confirmationSections = buildConfirmationSections(this.fields, this.sourceDraft, this.targetDraft, {
            deactivateSource: this.deactivateSource,
            copyPermissionSets: this.copyPermissionSets,
            copyPermissionSetGroups: this.copyPermissionSetGroups,
            sendResetEmail: this.sendResetEmail
        });
        // 確認画面の操作要素の描画を待つ
        await Promise.resolve();
        // 確定操作の誤入力を防ぐためキャンセルに初期フォーカスを設定
        this.refs?.cancel?.focus();
    }

    /**
     * 保存確認を閉じる
     */
    closeConfirmation() {
        // 確認画面を閉じて入力を再開
        this.confirmationSections = undefined;
    }

    /**
     * ページ先頭への移動
     */
    async returnToPageTop() {
        // 編集に戻る際は確認内容を破棄
        this.closeConfirmation();
        // モーダルが閉じ、背景の inert が解除されてから見出しに戻す。
        await Promise.resolve();
        // ページ見出しへフォーカスを戻す
        this.refs?.pageTitle?.focus({ preventScroll: true });
        // Lightning ページ内で実際にスクロールしているコンテナを先頭へ戻す。
        scrollToScreenStart(this.refs?.background);
    }

    /**
     * 確認画面のキーボード操作
     */
    handleConfirmationKey(event) {
        // 取消キーで確認画面を閉じる
        if (event.key === 'Escape') {
            // 確認を取り消すキーの既定動作を抑止
            event.preventDefault();
            // 閉じた後に入力画面の先頭を表示
            this.returnToPageTop();
        } else if (event.key === 'Tab') {
            // 確認画面の先頭と末尾の操作を取得
            const { cancel, confirm } = this.refs;
            // タブ移動が確認画面の外に出るか判定
            if ((event.shiftKey && event.target === cancel) || (!event.shiftKey && event.target === confirm)) {
                // 確認画面の外へフォーカスが移るのを防止
                event.preventDefault();
                // 移動方向に合わせて確認画面内でフォーカスを循環
                (event.shiftKey ? confirm : cancel).focus();
            }
        }
    }

    /**
     * 確認後の保存実行
     */
    async handleConfirmedSave() {
        // キャンセル後と二重送信は保存しない
        if (!this.confirmationSections || this.saving || !this.panels)
            // 確認済みの入力内容だけを一度送信
            return;
        // 確定操作で確認画面を閉じ、検証結果または保存状態をフォームに表示
        this.returnToPageTop();
        // 重複確認から保存結果の反映までの失敗を処理
        try {
            // コピー元と重複する項目の理由を収集
            const matching = this.matchingFieldReasons;
            // 重複の解消が必要か判定
            if (matching.length) {
                // コピー元の値と重複した理由をまとめて表示
                this.showError(matching.join('\n'), true);
                // 重複したまま保存することを防止
                return;
            }
            // 保存要求の重複送信を防止
            this.saving = true;
            // コピー元の変更と割り当ては同じ保存要求で実行
            const id = await saveUser({
                request: {
                    sourceId: this.sourceId,
                    originalProfileId: this.originalProfileId,
                    originalRoleId: this.originalRoleId,
                    deactivateSource: this.deactivateSource,
                    copyPermissionSets: this.copyPermissionSets,
                    copyPermissionSetGroups: this.copyPermissionSetGroups,
                    sendResetEmail: this.sendResetEmail,
                    sourceValuesJson: JSON.stringify(this.deactivateSource ? this.sourceDraft : {}),
                    targetValuesJson: JSON.stringify(this.targetDraft)
                }
            });
            // 作成完了を表示し、同じ入力を再送できない状態に戻す
            if (!id) {
                // 再送前に作成済みかを確認するよう案内
                this.showError(UNKNOWN_SAVE_RESULT);
                // 作成結果が不明な場合は後続操作を中止
                return;
            }
            // 作成済みユーザーの詳細リンクを構成
            this.createdUrl = '/lightning/r/User/' + id + '/view';
            // 次回は元ユーザーの最新状態を取り直す
            this.sourceId = undefined;
            // 連動候補の取得対象を解除
            this.dependencyRecordTypeId = undefined;
            // 保存成功後はこのフォームに対する通知を終了
            this.errorMessage = undefined;
            // 情報読込中の表示を解除
            this.loading = false;
            // 入力済み項目を画面から除去
            this.panels = undefined;
            // 以前の項目配置を破棄
            this.fieldLines = undefined;
            // 個人情報を含む編集中の値を解放
            this.fields = [];
            // 完了通知の描画後にフォーカスを調整
            await Promise.resolve();
            // 作成結果を読み上げられる位置へ移動
            this.refs?.created?.focus({ preventScroll: true });
            // 編集済みの元側項目を消去
            this.sourceDraft = {};
            // 作成済みの入力を消去
            this.targetDraft = {};
        } catch (error) {
            // 権限不足では保存の再試行より先に利用権限を再確認
            if (this.handleAccessDenial(error))
                // 権限不足の案内を別の失敗表示で上書きしない
                return;
            // 入力とチェック状態を維持して再試行できるようにする
            const message = getApexMessage(error, UNKNOWN_SAVE_RESULT);
            // 保存中に候補も失効していれば、編集を閉じて両方のエラーを表示
            if (!this.dependencyRecordTypeId && this.fields.some((field) => field.controllerName)) {
                // コピー元と新規の入力欄を破棄
                this.panels = undefined;
                // 操作の失敗と候補取得の失敗を併記
                this.showError(message + ' ' + DEPENDENCY_ERROR);
            } else {
                // 利用者に公開できる失敗理由を表示
                this.showError(message);
            }
        } finally {
            // 再接続時も送信済みの要求が完了するまでロックを維持
            this.saving = false;
        }
    }
}