import { getApexMessage, errorNoticePreview, scrollToScreenStart } from 'c/salesforceApiUtils';
import { LightningElement } from 'lwc';
import getSettings from '@salesforce/apex/UserLocaleSettingsController.getSettings';
import saveSettings from '@salesforce/apex/UserLocaleSettingsController.saveSettings';
import { createOptions, selectDefaultLocale, getDisplayLabel, createSaveRequest } from './userLocaleSettingsLogic';

/**
 * 言語・地域設定
 */
export default class UserLocaleSettings extends LightningElement {
    /**
     * 設定エラーの要約
     */
    get errorMessagePreview() {
        // 利用者向けのエラーを通知欄に収まる長さで返す
        return errorNoticePreview(this.errorMessage);
    }

    // 保存済みの設定を保持
    settings = { language: '', locale: '', canEdit: false };
    // 表示順に整えた言語候補を保持
    languageOptions = [];
    // 表示順に整えた地域候補を保持
    localeOptions = [];
    // 編集中の言語を保存値と分離
    language = '';
    // 編集中の地域を保存値と分離
    locale = '';
    // 初期状態は参照表示
    isEditing = false;
    // 初回取得前の操作を禁止
    isLoading = true;
    // 保存中の再実行を防止
    isSaving = false;
    // 初期取得成功後だけ現在値を表示
    isLoaded = false;
    // 再試行可能な失敗を表示
    errorMessage = '';
    // 接続し直した後に古い応答を採用しない
    operationVersion = 0;
    // 再接続時の取得をサーバー側の保存完了まで待たせる
    pendingSave = null;

    /**
     * 言語・地域設定の初回取得
     */
    connectedCallback() {
        // 初期表示の取得を開始
        this.loadSettings();
    }

    /**
     * 画面離脱時の要求の無効化
     */
    disconnectedCallback() {
        // 進行中の画面処理を無効化
        this.operationVersion += 1;
    }

    /**
     * 設定取得の再試行
     */
    handleRetry() {
        // 処理中の重複取得を防止
        if (this.isBusy)
            // 先行する要求の完了まで操作を抑止
            return;
        // 取得に失敗した設定を再取得
        this.loadSettings();
    }

    /**
     * 言語・地域設定の取得
     */
    async loadSettings() {
        // 今回の接続で開始した処理を識別
        const version = ++this.operationVersion;
        // 取得中の状態へ遷移
        this.isLoading = true;
        // 再接続時の古い保存状態を解除
        this.isSaving = false;
        // 取得前の編集を終了
        this.isEditing = false;
        // 古い設定を現在値として表示しない
        this.isLoaded = false;
        // 前回の失敗案内を解除
        this.errorMessage = '';
        // 通信失敗後に再取得できるよう捕捉
        try {
            // 切断しても取り消せない保存の結果を待つ
            if (this.pendingSave) {
                // 保存の成否にかかわらず確定後の現在値を取得
                await this.pendingSave.catch(() => undefined);
                // 待機中に切断または再接続された取得は開始しない
                if (!this.isConnected || version !== this.operationVersion)
                    // 離脱前の設定を現在の画面へ反映しない
                    return;
            }
            // キャッシュを使わず最新の本人設定を取得
            const settings = await getSettings();
            // 古い接続の応答を破棄
            if (!this.isConnected || version !== this.operationVersion)
                // 離脱前の設定を現在の画面へ反映しない
                return;
            // サーバーで判定された取得失敗を表示
            if (settings.errorMessage) {
                // 再試行案内として保持
                this.errorMessage = settings.errorMessage;
                // 不完全なデータで表示しない
                return;
            }
            // 言語候補は日本語・英語を優先
            this.languageOptions = createOptions(settings.languages, true);
            // 地域候補の表示順を確定
            this.localeOptions = createOptions(settings.locales);
            // 保存済みの現在値を保持
            this.settings = settings;
            // 取得済みの参照表示へ遷移
            this.isLoaded = true;
        } catch (error) {
            // 現在の接続に対する失敗だけを表示
            if (this.isConnected && version === this.operationVersion) {
                // 内部例外を公開せず再試行を案内
                this.errorMessage = getApexMessage(error, '言語・地域を取得できませんでした。再読み込みしてください。');
            }
        } finally {
            // 古い応答で新しい取得中状態を解除しない
            if (this.isConnected && version === this.operationVersion) {
                // 操作を再開できる状態へ遷移
                this.isLoading = false;
            }
        }
    }

    /**
     * 設定の編集開始
     */
    handleEdit() {
        // 未取得や権限不足の編集を禁止
        if (this.editDisabled)
            // 変更可能な状態でのみ編集を開始
            return;
        // 現在の言語をそのまま引き継ぐ
        this.language = this.settings.language;
        // 言語変更前は現在の地域を維持
        this.locale = this.settings.locale;
        // 前回の失敗案内を解除
        this.errorMessage = '';
        // 編集表示へ遷移
        this.isEditing = true;
    }

    /**
     * 言語の選択
     */
    handleLanguageChange(event) {
        // 保存中や参照中は編集しない
        if (this.isBusy || !this.isEditing)
            // 保存中や参照中の言語変更を無視
            return;
        // 同じ言語の通知では手動選択した地域を維持
        if (this.language === event.detail.value)
            // 言語が変わらない場合は選択肢を維持
            return;
        // 新しい言語を編集値へ反映
        this.language = event.detail.value;
        // 有効な地域が決まる場合だけ自動設定
        this.locale = selectDefaultLocale(this.language, this.localeOptions);
        // 修正前のエラーを解除
        this.errorMessage = '';
    }

    /**
     * 地域の選択
     */
    handleLocaleChange(event) {
        // 保存中や参照中は編集しない
        if (this.isBusy || !this.isEditing)
            // 編集できない状態での地域の上書きを防止
            return;
        // 利用者が選んだ地域を保持
        this.locale = event.detail.value;
        // 修正前のエラーを解除
        this.errorMessage = '';
    }

    /**
     * 設定変更の取り消し
     */
    handleCancel() {
        // 保存中は結果が確定するまで待機
        if (this.isBusy)
            // 先行する要求の完了まで操作を抑止
            return;
        // 編集値を保存済みの言語へ戻す
        this.language = this.settings.language;
        // 編集値を保存済みの地域へ戻す
        this.locale = this.settings.locale;
        // 編集を終了
        this.isEditing = false;
        // 未保存のエラーを解除
        this.errorMessage = '';
    }

    /**
     * 言語・地域設定の保存
     */
    async handleSave() {
        // 二重保存と参照中の更新を防止
        if (this.isBusy || !this.isEditing)
            // 編集していない値の送信や二重保存を防止
            return;
        // 候補外の値をサーバーへ送信しない
        const request = createSaveRequest(this.language, this.locale, this.languageOptions, this.localeOptions);
        // 項目を修正できる形で入力エラーを表示
        scrollToScreenStart(this.template.querySelector('lightning-card'));
        // 保存要求の不備を設定画面に反映
        this.errorMessage = request.errorMessage;
        // 不正な入力は保存しない
        if (this.errorMessage)
            // エラーが解消するまで後続処理を保留
            return;
        // 保存開始時の接続を記録
        const version = this.operationVersion;
        // 保存完了まで入力を固定
        this.isSaving = true;
        // 失敗後も編集値を保持して再試行可能にする
        try {
            // ユーザーIDを受け付けない公開APIで本人を更新
            this.pendingSave = saveSettings(request.parameters);
            // 再接続後の取得と同じ保存要求の完了を待つ
            const result = await this.pendingSave;
            // 画面を離れた後に再読み込みしない
            if (!this.isConnected || version !== this.operationVersion)
                // 離脱前の設定を現在の画面へ反映しない
                return;
            // サーバー側の入力・権限エラーを表示
            if (result.errorMessage) {
                // 編集内容を保持したまま拒否理由を表示
                this.errorMessage = result.errorMessage;
                // 保存済みとして扱わない
                return;
            }
            // 保存成功後は新しい値を参照表示へ反映
            this.settings = { ...this.settings, language: result.language, locale: result.locale };
            // 再読み込みまでの再保存を防止
            this.isEditing = false;
            // 標準画面の表示言語・地域を更新
            window.location.reload();
        } catch (error) {
            // 現在の接続に対する失敗だけを表示
            if (this.isConnected && version === this.operationVersion) {
                // 再読み込み失敗と保存失敗を区別
                this.errorMessage = this.isEditing
                    ? getApexMessage(
                          error,
                          '保存結果を確認できませんでした。再読み込みして現在の言語・地域を確認してください。'
                      )
                    : '保存しました。画面を再読み込みしてください。';
            }
        } finally {
            // 切断済みでも完了した保存への参照を解放
            this.pendingSave = null;
            // 古い保存結果で新しい接続を変更しない
            if (this.isConnected && version === this.operationVersion) {
                // 再試行できる状態へ戻す
                this.isSaving = false;
            }
        }
    }

    /**
     * 設定の取得・保存状態
     */
    get isBusy() {
        // 取得と保存のいずれかを待機
        return this.isLoading || this.isSaving;
    }

    /**
     * 編集ボタンの無効判定
     */
    get editDisabled() {
        // 通信中・未取得・権限不足の編集を禁止
        return this.isBusy || !this.isLoaded || !this.settings.canEdit;
    }

    /**
     * 言語の表示名
     */
    get languageLabel() {
        // 取得済みの対応表から保存値の表示名を直接参照
        return getDisplayLabel(this.settings.language, this.settings.languages);
    }

    /**
     * 地域の表示名
     */
    get localeLabel() {
        // 取得済みの対応表から保存値の表示名を直接参照
        return getDisplayLabel(this.settings.locale, this.settings.locales);
    }

    /**
     * 再試行ボタンの表示条件
     */
    get showRetry() {
        // 初期取得中に不要な再試行を出さない
        return !this.isLoaded && !this.isLoading;
    }

    /**
     * 読み取り専用の案内表示
     */
    get showReadOnlyMessage() {
        // 権限を確認した結果だけを表示
        return this.isLoaded && !this.settings.canEdit;
    }
}
