import { clientErrorDetails } from './orgExplorerCanvasLogic';
import { LightningElement, api } from 'lwc';
import { BASE_SCALE, isCanvasModel, alignRoot, zoomAt, panTo, clamp, scrollViewport } from './orgExplorerCanvasLogic';

/**
 * 組織図キャンバス
 */
export default class OrgExplorerCanvas extends LightningElement {
    // 不正データや別の対象の古い図をテンプレートへ渡さない。
    _model = { rows: [], edges: [], width: 600, height: 420, countText: '表示ロール数：0' };
    // 親の描画中には診断を送らず、子の描画完了時に一度通知
    modelIssue = false;

    /**
     * 組織図の表示モデルの取得
     */
    @api
    get model() {
        // 現在の描画モデルを公開
        return this._model;
    }
    /**
     * 組織図の表示モデルの設定
     */
    set model(value) {
        // 必要な構造だけを判定し、値そのものは診断へ公開しない。
        this.modelIssue = !isCanvasModel(value);
        // 不正な応答は正常なゼロ件と扱わず、空の図と診断を表示
        this._model = this.modelIssue
            ? { rows: [], edges: [], width: 600, height: 420, countText: '描画できません' }
            : value;
    }
    // 閲覧位置はブラウザメモリ内だけに保持
    viewport = { x: 0, y: 0, scale: BASE_SCALE };
    // 起点が変わった場合だけ初期位置へ戻す。
    _rootKey = '';
    // ドラッグの一時情報を保持
    pointer = null;
    // 描画更新をフレーム単位にまとめる。
    frame = null;
    // 取消APIが使えない環境でも古いコールバックを無効化
    frameVersion = 0;

    /**
     * 組織図の表示位置と倍率
     */
    get planeStyle() {
        // 計算済み数値だけをスタイルへ使用
        return `width:${this.model.width}px;height:${this.model.height}px;transform:translate(${this.viewport.x}px,${this.viewport.y}px) scale(${this.viewport.scale});`;
    }

    /**
     * 拡大率の表示
     */
    get zoomLabel() {
        // UIには倍率を百分率で表示
        return `${Math.round((this.viewport.scale / BASE_SCALE) * 100)}%`;
    }

    /**
     * 描画後の位置調整
     */
    renderedCallback() {
        // 不正なモデルはTypeErrorになる前に具体的な固定理由で通知
        if (this.modelIssue) {
            // 新しいモデルの検証前にエラー状態を解除
            this.modelIssue = false;
            // 不正な描画データの内容を含めず異常を記録
            this.reportCanvasError(new TypeError(), 'renderedCallback', 'model-validation', 'ORG-JS-MODEL');
            // 不正なモデルの描画を中止
            return;
        }
        // 選択中の子ではなく、現在の最上位ノードを確認
        const root = this.model.rows.find((row) => row.kind === 'ROLE' && row.depth === 0) || this.model.rows[0];
        // 空状態で起点の記録も解除し、同じ条件の再取得に備える。
        if (!root)
            // 起点変更後に前の位置を復元しないよう識別子を解除
            this._rootKey = '';
        // 新しい起点だけを100%の上部中央へ配置する。
        if (root && this._rootKey !== root.key) {
            // スクロールや再描画で初期位置へ戻らないよう記録
            this._rootKey = root.key;
            // 全体表示は手動ボタンからだけ実行する。
            this.resetZoom();
        }
    }

    /**
     * 描画予約の解除
     */
    disconnectedCallback() {
        // 自分で予約したフレームだけを取り消す。
        this.cancelPendingFrame();
        // 再接続後に取り消し済みの予約を引き継がない。
        this.frame = null;
        // 切断中に終了したドラッグを再開しない。
        this.pointer = null;
    }

    /**
     * 拡大率の変更
     */
    @api
    adjustZoom(delta) {
        // 未描画のドラッグ位置を先に確定し、倍率変更の後から上書きしない。
        this.handlePointerUp();
        // 現在表示している領域の寸法を確認
        const bounds = this.getBounds();
        // 中央を基準として倍率を変更する。
        this.viewport = zoomAt(this.viewport, this.viewport.scale + delta * BASE_SCALE, {
            x: bounds.width / 2,
            y: bounds.height / 2
        });
    }

    /**
     * 表示領域に合わせた縮尺
     */
    @api
    fit() {
        // 保留中の移動を終了してから全体表示の位置を確定
        this.handlePointerUp();
        // 非表示の組織全体の寸法は計算しない。
        const bounds = this.getBounds();
        // 読めないほど小さな倍率にしない。
        const scale = clamp(
            Math.min(bounds.width / this.model.width, bounds.height / this.model.height),
            BASE_SCALE * 0.25,
            BASE_SCALE
        );
        // 現在の表示領域へ合わせる。
        this.viewport = { scale, x: (bounds.width - this.model.width * scale) / 2, y: 0 };
    }

    /**
     * 拡大率の初期化
     */
    @api
    resetZoom() {
        // ドラッグ予約を残さず等倍復帰の位置を優先する。
        this.handlePointerUp();
        // 上司階層では先頭の起点を使用
        const root = this.model.rows.find((row) => row.kind === 'ROLE' && row.depth === 0) || this.model.rows[0];
        // 空状態でも等倍へ戻し、不明な座標では移動しない。
        this.viewport = alignRoot(root, this.getBounds());
    }

    /**
     * ドラッグ開始
     */
    handlePointerDown(event) {
        // ドラッグ開始時にポインターを捕捉できない場合を処理
        try {
            // カード側で開始イベントを止めるため、DOMを探索せず背景操作だけを扱う。
            if (event.button !== 0 || event.isPrimary === false)
                // 主ポインター以外のドラッグ開始を無視
                return;
            // 背景上の文字選択を開始しない。
            event.preventDefault();
            // pointerが領域外へ出ても終了を検知する。
            try {
                // セキュリティ設定によって公開されない環境では領域内ドラッグを使用
                event.currentTarget.setPointerCapture?.(event.pointerId);
            } catch (error) {
                // 取得できない場合も領域外へ出た時点で終了する代替操作を継続する。
                if (
                    error?.name !== 'TypeError' &&
                    error?.name !== 'NotFoundError' &&
                    error?.name !== 'NotSupportedError'
                ) {
                    // 捕捉失敗を図の診断に記録
                    this.reportCanvasError(error, 'handlePointerDown', 'pointer-capture');
                }
            }
            // 開始座標と表示位置を保持
            this.pointer = { id: event.pointerId, x: event.clientX, y: event.clientY, viewport: this.viewport };
        } catch (error) {
            // 子の操作失敗を標準エラーページへ伝播させない。
            this.reportCanvasError(error, 'handlePointerDown', 'pointer-event');
        }
    }

    /**
     * ドラッグ中の表示位置更新
     */
    handlePointerMove(event) {
        // 移動イベント内の例外をドラッグ操作に限定
        try {
            // ドラッグ中のpointer以外を処理しない。
            if (!this.pointer || this.pointer.id !== event.pointerId)
                // ドラッグ中のポインターだけを追跡
                return;
            // 最後のpointer位置を保持
            const x = event.clientX - this.pointer.x + this.pointer.viewport.x;
            // 開始時点を基準に差分を計算
            const y = event.clientY - this.pointer.y + this.pointer.viewport.y;
            // 終了操作が次の描画より早い場合も最後の移動位置を失わない。
            const position = panTo(this.viewport, { x, y });
            // 終了時に同じ位置を同期反映できるよう保持
            this.pointer.position = position;
            // 未実行のフレームを最新位置へ置き換える。
            this.cancelPendingFrame();
            // 任意の描画APIを使えない環境では移動位置を同期反映
            if (typeof requestAnimationFrame !== 'function') {
                // 既存の倍率を維持して表示位置を更新
                this.viewport = { ...this.viewport, ...position };
                // 調整済みの位置に再移動しない
                return;
            }
            // 取消後のコールバックから新しい表示位置を上書きしない。
            const version = this.frameVersion;
            // 描画予約に失敗した場合の復旧を準備
            try {
                // 過剰な再描画を避ける。
                // eslint-disable-next-line @lwc/lwc/no-async-operation -- ドラッグ描画をフレーム単位にまとめ、次の移動・破棄時に解除する
                this.frame = requestAnimationFrame(() => {
                    // 取消処理後や切断後の更新を反映しない。
                    if (version !== this.frameVersion)
                        // 新しい描画予約の結果を優先
                        return;
                    // 非同期の描画失敗は親のerrorCallbackへ自動伝播しないため明示的に捕捉
                    try {
                        // 有限の表示位置へ反映
                        this.viewport = { ...this.viewport, ...position };
                    } catch (error) {
                        // 本文を含まない診断だけを作成
                        const details = {
                            ...clientErrorDetails(error, 'handlePointerMove', 'animation-frame'),
                            code: 'ORG-JS-UNEXPECTED'
                        };
                        // DOMツリーを越えて公開せず、直接の親画面へ失敗を通知
                        this.dispatchEvent(new CustomEvent('clienterror', { detail: details }));
                    } finally {
                        // 成功・失敗とも次の描画予約を可能にする
                        this.frame = null;
                    }
                });
            } catch (error) {
                // 呼出し自体が許可されない環境では予約を残さず同期反映
                this.frame = null;
                // 移動後の座標を表示範囲に反映
                this.viewport = { ...this.viewport, ...position };
                // APIの利用不可以外の失敗だけを処理位置とともに通知
                if (error?.name !== 'TypeError' && error?.name !== 'NotSupportedError') {
                    // 移動時の描画予約失敗を記録
                    this.reportCanvasError(error, 'handlePointerMove', 'animation-request');
                }
            }
        } catch (error) {
            // 子の操作失敗を標準エラーページへ伝播させない。
            this.reportCanvasError(error, 'handlePointerMove', 'pointer-event');
        }
    }

    /**
     * 描画予約の取り消し
     */
    cancelPendingFrame() {
        // APIの取消結果に依存せず、既存コールバックを無効化
        this.frameVersion += 1;
        // 切断や操作終了時に同じ予約を再び取り消さない。
        const frame = this.frame;
        // 描画予約を解除
        this.frame = null;
        // 取消機能がない場合も世代番号で古い描画を無効化済み。
        if (frame === null || typeof cancelAnimationFrame !== 'function')
            // 取り消し可能な描画予約だけを処理
            return;
        // 予約を取り消せない環境でも操作状態を復旧
        try {
            // 対応環境では不要なブラウザ処理も解除
            cancelAnimationFrame(frame);
        } catch (error) {
            // 非対応の取消機能を必須条件にしない。
            if (error?.name !== 'TypeError' && error?.name !== 'NotSupportedError') {
                // 描画中止時の障害を記録
                this.reportCanvasError(error, 'cancelPendingFrame', 'animation-cancel');
            }
        }
    }

    /**
     * 描画エラーの通知
     */
    reportCanvasError(error, operation, phase, code = 'ORG-JS-UNEXPECTED') {
        // 入力値や例外本文を含めず診断情報を生成
        const details = { ...clientErrorDetails(error, operation, phase), code };
        // 直接の親が既存の画面内エラー表示へ反映
        this.dispatchEvent(new CustomEvent('clienterror', { detail: details }));
    }

    /**
     * ドラッグ終了
     */
    handlePointerUp() {
        // 次の操作へドラッグの描画予約を持ち越さない。
        this.cancelPendingFrame();
        // キャンセル済みの予約を次のドラッグで再利用しない。
        this.frame = null;
        // フレーム待ちだった最後の移動も終了位置へ反映
        if (this.pointer?.position)
            // 最後に受け取った移動位置を表示領域に確定
            this.viewport = { ...this.viewport, ...this.pointer.position };
        // 次のカード操作にドラッグ状態を残さない。
        this.pointer = null;
    }

    /**
     * ポインター離脱時のドラッグ終了
     */
    handlePointerLeave(event) {
        // 捕捉の有無を照会できない環境では安全に移動を確定
        try {
            // 対応環境では画面外へ移動したpointerも引き続き追跡する。
            if (event.currentTarget.hasPointerCapture?.(event.pointerId))
                // 同じポインターを二重に捕捉しない
                return;
        } catch (error) {
            // 捕捉状態を確認できなくてもドラッグを残さない。
            if (error?.name !== 'TypeError')
                // 図の外へ移動した際の捕捉状態の異常を記録
                this.reportCanvasError(error, 'handlePointerLeave', 'pointer-capture');
        }
        // 領域外へ出た時点の最後の移動を確定
        this.handlePointerUp();
    }

    /**
     * 組織図内のスクロールと拡大・縮小
     */
    handleWheel(event) {
        // ホイール操作中の表示更新失敗を処理
        try {
            // 図の端でもホイール操作は枠内で完結させる。
            event.preventDefault();
            // 最後のドラッグ位置から移動やズームを開始する。
            if (this.pointer)
                // ホイール移動に切り替える前にドラッグを確定
                this.handlePointerUp();
            // 通常のホイールとタッチパッドでは表示位置だけを変える。
            if (!event.ctrlKey) {
                // リサイズ後も現在の枠に合わせて移動可能な距離を決める。
                const next = scrollViewport(this.viewport, this.model, this.getBounds(), event);
                // 端に到達しているときは同じ位置で再描画しない。
                if (next.x !== this.viewport.x || next.y !== this.viewport.y)
                    // 移動可能な範囲に収めた位置を画面に反映
                    this.viewport = next;
                // 新しい表示範囲の反映後に処理を終了
                return;
            }
            // 領域内のポインタ位置を使用
            const rect = event.currentTarget.getBoundingClientRect();
            // 同じ位置を中心に倍率を変更する。
            this.viewport = zoomAt(this.viewport, this.viewport.scale + (event.deltaY < 0 ? 0.1 : -0.1) * BASE_SCALE, {
                x: event.clientX - rect.left,
                y: event.clientY - rect.top
            });
        } catch (error) {
            // 子の操作失敗を標準エラーページへ伝播させない。
            this.reportCanvasError(error, 'handleWheel', 'pointer-event');
        }
    }

    /**
     * 描画領域の寸法
     */
    getBounds() {
        // 描画領域だけを参照
        const element = this.template.querySelector('.c-viewport');
        // 未描画のテストや初期状態にも有限の寸法を返す。
        return { width: element?.clientWidth || 600, height: element?.clientHeight || 480 };
    }
}
