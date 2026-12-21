import { getApexMessage, reduceErrors, errorNoticePreview } from 'c/salesforceApiUtils';
import { api } from 'lwc';
import LightningModal from 'lightning/modal';
import { confirmationText } from './csvExportModalLogic';

/**
 * CSV の出力確認
 */
export default class CsvExportModal extends LightningModal {
    /**
     * 出力エラーの要約
     */
    get errorPreview() {
        // 出力対象に合わせたエラーの要約を表示
        return errorNoticePreview(this.error, this.exportSubject ? undefined : Infinity);
    }

    // 項目CSVではオブジェクト名、種類と対象件数を受け取る。
    @api exportSubject;
    // 確認対象の月と期間を呼び出し時点に固定
    @api month;
    // 月別、全期間、検索結果のいずれかを受け取る。
    @api period;
    // 適用済みの検索条件を件数と一緒に確認できるようにする。
    @api filters;
    // 呼び出し元の離脱を、モーダルの切断より先にも検知する。
    @api ownerSignal;
    // 一覧と同じ基準時刻、照合方法で件数を確定
    @api prepareSelection;
    // 確認後にだけ呼び出し元のページ取得処理を開始
    @api buildFile;
    // 確認済みの検索条件と件数を再試行でも維持
    selection;
    // 多重出力を防ぎ、取得中だけ進捗を表示
    exporting = false;
    // 取得が完了したページの行数を表示
    rows = 0;
    // 取得失敗を確認画面内に表示
    error;
    // 閉じるアニメーションの間に到着した応答も破棄
    closing = false;

    // 呼び出し元の離脱による出力確認の終了
    handleCancel = () => {
        // 既に閉じ始めたモーダルへ終了理由を再度渡さない。
        if (this.closing)
            // 終了処理の重複を防止
            return;
        // 次ページの取得と遅れて届く進捗を直ちに無効にする。
        this.closing = true;
        // Escや標準の閉じるボタンと同様に、保存せず終了
        this.close();
    };

    // 切断後の応答を表示や保存に使用しない。
    componentConnected = false;
    // 閉じたモーダルや呼び出し元が中断した要求を無効化
    isCurrent = () => this.componentConnected && !this.closing && !this.ownerSignal.aborted;

    /**
     * 出力確認の初期化
     */
    async connectedCallback() {
        // 画面が有効な間だけ進捗を反映
        this.componentConnected = true;
        // モーダルの準備中に呼び出し元が離脱した場合も閉じる。
        if (this.ownerSignal.aborted) {
            // 古い画面から新しい処理を開始しない。
            this.handleCancel();
            // 離脱済みの画面には取消通知を登録しない
            return;
        }
        // 所有画面の離脱時に標準モーダルを閉じる。
        this.ownerSignal.addEventListener('abort', this.handleCancel);
        // 月別・全期間では事前の件数照会を必要としない。
        if (this.period !== 'results')
            // 検索結果以外の期間設定を維持
            return;
        // 検索条件と件数が確定するまで出力ボタンを無効にする。
        try {
            // 出力時にも同じ一致IDを使用
            const selection = await this.prepareSelection(this.isCurrent);
            // 閉じた確認画面に件数を反映しない。
            if (this.isCurrent())
                // 件数確認済みの出力範囲を保持
                this.selection = selection;
        } catch (error) {
            // 件数取得を再開できるように閉じて開き直す手順を表示
            if (this.isCurrent())
                // 件数取得の失敗時にダイアログの開き直しを案内
                this.error = getApexMessage(
                    error,
                    '検索結果の件数を取得できませんでした。閉じてもう一度お試しください。'
                );
        }
    }

    /**
     * 画面離脱時の出力中断
     */
    disconnectedCallback() {
        // 離脱後の進捗反映を停止
        this.componentConnected = false;
        // 既に閉じたモーダルを呼び出し元が保持し続けないようにする。
        this.ownerSignal.removeEventListener('abort', this.handleCancel);
    }

    /**
     * 出力範囲
     */
    get range() {
        // 進捗中もどの範囲を出力しているか表示
        return this.exportSubject || (this.period === 'all' ? '取得可能な全期間' : this.month);
    }

    /**
     * 出力内容の確認文
     */
    get confirmation() {
        // 件数の未確定とゼロ件を区別
        return this.exportSubject && this.period !== 'results'
            ? this.exportSubject + 'をCSV出力しますか？'
            : confirmationText(this.period, this.range, this.selection?.count);
    }

    /**
     * 出力ボタンの無効判定
     */
    get confirmDisabled() {
        // 閉じ始めたモーダルからの再操作も防ぐ。
        return this.closing || this.exporting || (this.period === 'results' && !this.selection?.count);
    }

    /**
     * CSV の出力
     */
    async handleExport() {
        // 二重クリックや画面離脱後の開始を防ぐ。
        if (this.confirmDisabled || !this.isCurrent())
            // 有効なダイアログでの確定操作だけを受け付ける
            return;
        // 再試行時は前回の進捗とエラーを取り下げる。
        this.rows = 0;
        // 読み込み中は前回のエラーを表示しない。
        this.error = undefined;
        // 出力だけを無効化し、キャンセルは常に使える状態にする。
        this.exporting = true;
        // ページ取得中も同じ確認画面で進捗とエラーを扱う。
        try {
            // 終了したページだけを進捗に加える。
            await this.buildFile(this.selection, this.isCurrent, (rows) => {
                // 中断済みの画面に進捗を反映しない。
                if (this.isCurrent())
                    // 完了したページまでの出力件数を進捗欄に反映
                    this.rows = rows;
            });
            // Esc・キャンセル・離脱が先なら保存を通知しない。
            if (this.isCurrent()) {
                // 完了通知とキャンセルの競合を防ぐ。
                this.closing = true;
                // 出力完了で閉じた場合だけ呼び出し元でファイルを保存
                this.close(true);
            }
        } catch (error) {
            // 現在の出力だけに失敗理由を表示
            if (this.isCurrent()) {
                // 同じ条件で再試行できるよう操作を戻す。
                this.exporting = false;
                // Apexからのエラーと件数照合の失敗を確認画面に表示
                this.error = reduceErrors(error, 'CSVを出力できませんでした。');
            }
        }
    }
}
