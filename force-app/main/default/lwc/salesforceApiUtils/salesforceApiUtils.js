/** 初期表示を折り返す長文セルの共通スタイル。 */
export const MULTILINE_CELL_STYLE =
    'max-block-size: 5lh; overflow-x: hidden; text-overflow: ellipsis; white-space: inherit; overflow-wrap: anywhere;';

/**
 * 画面入力エラー
 */
export class ScreenInputError extends Error {}

/** 標準表が検索やページ移動で再生成される際に、利用者が変更した列設定を復元する。 */
export const DatatablePreferences = (Base) =>
    class extends Base {
        // 画面インスタンス内だけで保持し、並び順が変わっても項目名で照合する。
        tablePreferences = new Map();

        /** タブや対象オブジェクトごとに列の指定を分離する。 */
        columnKey(field) {
            return `${this.tableScope ?? ''}:${field}`;
        }

        /** 標準の列メニューの操作結果を保存する。 */
        handleTableAction(event) {
            const { action, columnDefinition } = event.detail;
            if (!columnDefinition?.fieldName || !['wrapText', 'clipText'].includes(action?.name)) return;
            const key = this.columnKey(columnDefinition.fieldName);
            this.tablePreferences.set(key, { ...this.tablePreferences.get(key), wrapText: action.name === 'wrapText' });
        }

        /** 自動調整は保存せず、手動リサイズ後の表示幅だけ保持する。 */
        handleTableResize(event) {
            const { columnWidths, isUserTriggered } = event.detail;
            if (!isUserTriggered || !columnWidths?.length) return;
            const columns = this.columns;
            // 行番号や選択チェックボックスが幅配列の先頭に含まれる場合を考慮する。
            const offset = columnWidths.length - columns.length;
            if (offset < 0) return;
            columns.forEach(({ fieldName, fixedWidth }, index) => {
                const width = columnWidths[index + offset];
                if (!fieldName || fixedWidth || !(width > 0)) return;
                const key = this.columnKey(fieldName);
                this.tablePreferences.set(key, { ...this.tablePreferences.get(key), initialWidth: width });
            });
        }

        /** 取得データやCSVの列定義は変更しない。 */
        get displayColumns() {
            const columns = this.columns;
            if (!this.tablePreferences.size) return columns;
            return columns.map((column) => ({
                ...column,
                ...this.tablePreferences.get(this.columnKey(column.fieldName))
            }));
        }
    };

/**
 * 内部エラーの判定
 */
function isInternal(entry) {
    // 型が確定した DML エラーは本文だけを取り出す
    if (['System.DmlException', 'DmlException'].includes(entry?.exceptionType))
        // DMLの入力エラーを内部障害の扱いから除外
        return false;
    // 例外の内部情報を含む応答を識別
    return (
        entry?.stackTrace ||
        (entry?.exceptionType && !['AuraHandledException', 'System.AuraHandledException'].includes(entry.exceptionType))
    );
}

/** 編集セルや行の実測が必要な表で列操作を共有する。状態は各画面のリアクティブなフィールドに保持する。 */
export const TableColumnsMixin = (Base) =>
    class extends Base {
        /** 表単位で列幅と折り返しを解決する。 */
        tableView(definitions, prefix = '') {
            const wrappedFields = {};
            const columns = definitions.map(([label, initialWidth, field]) => {
                // 同じ項目を複数の表に表示する場合も設定を分離する。
                const id = prefix + label;
                const key = field && prefix + field;
                const width = this.columnWidths[id] ?? initialWidth;
                const wrapped = Boolean(key && this.wrappedColumns[key]);
                if (field) wrappedFields[field] = wrapped;
                return {
                    id,
                    label,
                    key,
                    menuLabel: label + 'の列メニュー',
                    clipped: !wrapped,
                    wrapped,
                    width,
                    min: 80,
                    max: 1600,
                    style: `width: ${width}px`,
                    resizeLabel: `${label}の列幅`
                };
            });
            // 操作対象以外の幅を維持するため、表にも合計幅を指定する。
            const width = columns.reduce((total, column) => total + column.width, 0);
            return { columns, wrapped: wrappedFields, style: `width: ${width}px` };
        }

        /** 選択した列だけ表示方法を切り替える。 */
        handleWrapSelect(event) {
            const key = event.currentTarget.dataset.key;
            this.wrappedColumns = { ...this.wrappedColumns, [key]: event.detail.value === 'wrap' };
        }

        /** 列幅ドラッグの開始 */
        handleColumnPointerDown(event) {
            // 主ボタンによる一つのドラッグだけを受け付ける。
            if (event.button !== 0 || this.columnDrag) return;
            // 境界のドラッグ中はテキストの選択を開始しない。
            event.preventDefault();
            // 開始時の列幅と表幅を、操作した列の境界に対応付ける。
            const handle = event.currentTarget;
            // 一覧の要素はコンポーネント自身のテンプレートから取得する。
            const table = handle.closest('table');
            // ドラッグ中は表示中の表と見出しだけを伸縮させる。
            this.columnDrag = {
                handle,
                header: handle.parentElement,
                table,
                pointerId: event.pointerId,
                startX: event.clientX,
                tableWidth: table.offsetWidth,
                width: Number(handle.getAttribute('aria-valuenow'))
            };
            // 境界線を越えた位置への移動も同じ列に反映する。
            window.addEventListener('pointermove', this.handleColumnPointerMove);
            // マウスを離した位置で幅を確定する。
            window.addEventListener('pointerup', this.handleColumnRelease);
            // タッチの中断やウィンドウの切り替えでは開始幅へ戻す。
            window.addEventListener('pointercancel', this.cancelColumnDrag);
            // 画面からフォーカスが外れたら幅変更を中止
            window.addEventListener('blur', this.cancelColumnDrag);
        }

        /** ドラッグ位置への列幅調整 */
        handleColumnPointerMove = (event) => {
            // 操作を開始したポインターからだけ移動量を取得する。
            const drag = this.columnDrag;
            // 並行する別のタッチでは表幅を変更しない。
            if (!drag || drag.pointerId !== event.pointerId) return;
            // 開始位置からの移動量を対応する列の許容幅に収める。
            const width = this.boundedColumnWidth(drag.handle, drag.width + event.clientX - drag.startX);
            // 表全体を対象列の増減と同じ幅だけ伸縮させる。
            drag.table.style.width = `${drag.tableWidth + width - drag.width}px`;
            // 全行を再描画せず、固定レイアウトの見出しだけに幅を反映する。
            drag.header.style.width = `${width}px`;
        };

        /** 列幅ドラッグの終了 */
        handleColumnRelease = (event) => {
            // ボタンを離した座標で、最後の移動通知より先の位置も反映する。
            const drag = this.columnDrag;
            // 開始したポインターの終了だけを受け付ける。
            if (!drag || drag.pointerId !== event.pointerId) return;
            // マウスを離した時の列幅を次の描画へ引き継ぐ。
            this.columnWidths = {
                ...this.columnWidths,
                [drag.handle.dataset.column]: this.boundedColumnWidth(
                    drag.handle,
                    drag.width + event.clientX - drag.startX
                )
            };
            // ポインター移動中の一時幅とイベント監視を解除する。
            this.cancelColumnDrag();
        };

        /** ドラッグ中の一時表示とイベント監視の解除 */
        cancelColumnDrag = (event) => {
            // 開始した操作に対応する一時表示だけを解除する。
            const drag = this.columnDrag;
            // ドラッグ前や別のタッチの中断では表示を変えない。
            if (!drag || (event?.type === 'pointercancel' && event.pointerId !== drag.pointerId)) return;
            // 一時幅を戻してから、確定済みの列幅をテンプレートで描画する。
            drag.header.style.width = `${drag.width}px`;
            // キャンセル前の表全体の幅を復元
            drag.table.style.width = `${drag.tableWidth}px`;
            // 離脱後に前の表へアクセスしないよう参照と監視を解放する。
            this.columnDrag = undefined;
            // 列幅変更後にポインター追跡を終了
            window.removeEventListener('pointermove', this.handleColumnPointerMove);
            // 確定後の二重処理を防ぐため解放監視を解除
            window.removeEventListener('pointerup', this.handleColumnRelease);
            // 終了したドラッグの中断監視を解除
            window.removeEventListener('pointercancel', this.cancelColumnDrag);
            // フォーカス喪失時の取り消しを解除
            window.removeEventListener('blur', this.cancelColumnDrag);
        };

        /** キーボードによる列幅調整 */
        handleColumnKeydown(event) {
            // 左右キー以外は通常のフォーカス移動に委ねる。
            if (!['ArrowLeft', 'ArrowRight'].includes(event.key)) return;
            // 左右キーが表全体をスクロールするのを防ぐ。
            event.preventDefault();
            // フォーカス中の境界が示すピクセル幅を取得する。
            const handle = event.currentTarget;
            // 一押しごとに左右へ16pxずつ動かす。
            const width = Number(handle.getAttribute('aria-valuenow')) + (event.key === 'ArrowLeft' ? -16 : 16);
            // 対象列の更新だけを次の描画に反映する。
            this.columnWidths = {
                ...this.columnWidths,
                [handle.dataset.column]: this.boundedColumnWidth(handle, width)
            };
        }

        /** 列幅の上下限の適用 */
        boundedColumnWidth(handle, width) {
            // 境界の読み上げ値と同じ範囲で整数ピクセルに丸める。
            return Math.max(
                Number(handle.getAttribute('aria-valuemin')),
                Math.min(Number(handle.getAttribute('aria-valuemax')), Math.round(width))
            );
        }
    };

/**
 * 利用者に表示するエラー文言
 */
function publicMessage(entry) {
    // 画面に公開するメッセージの候補を取得
    const text = entry?.message;
    // 内部情報や文字列以外の値を除外
    if (isInternal(entry) || typeof text !== 'string')
        // 内部情報と文字列以外を画面表示から除外
        return undefined;
    // 基盤が付加するシステムエラーの定型文は操作固有の案内に置き換える
    if (
        /^(?:Script-thrown exception|An internal server error has occurred|内部サーバーエラーが発生しました)/i.test(
            text
        )
    )
        // システムの定型文は呼び出し元の案内に置き換える
        return undefined;
    // 項目ラベルがあれば理由の先頭に付加
    return entry.fieldLabel && text ? entry.fieldLabel + '：' + text : text;
}

/**
 * 項目別エラーの取り出し
 */
function fieldErrors(fields) {
    // 項目別のエラーを一つの一覧に展開
    return Object.values(fields || {}).flat();
}

/**
 * 応答メッセージの抽出
 */
function responseMessages(body) {
    // 応答全体に内部情報がないか確認
    if (isInternal(body))
        // 内部例外の明細を利用者向けの一覧に含めない
        return [];
    // 応答形式ごとにエラーの明細を抽出
    const entries = Array.isArray(body)
        ? body
        : [
              body?.output?.errors,
              body?.pageErrors,
              fieldErrors(body?.output?.fieldErrors),
              fieldErrors(body?.fieldErrors)
          ].flat();
    // 画面に公開できる理由だけを抽出
    const details = entries.map(publicMessage).filter(Boolean);
    // 明細がなければ応答全体の案内を使用
    return details.length ? details : [publicMessage(body)].filter((message) => message !== undefined);
}

/**
 * 複数エラーの行分割
 */
export function multipleErrorLines(message) {
    // 文字列以外の改行分割を防止
    if (typeof message !== 'string')
        // 文字列でない場合は要約を省略
        return undefined;
    // 空行と前後の空白を除いて理由を分離
    const lines = message
        .split(/\r?\n/)
        .map((line) => line.trim())
        .filter(Boolean);
    // 複数行の場合だけ重複を除いた一覧に変換
    return lines.length > 1 ? [...new Set(lines)] : undefined;
}

/**
 * エラー通知の要約
 */
export function errorNoticePreview(message, limit = 5) {
    // 個別に表示できる理由を取得
    const reasons = multipleErrorLines(message);
    // 単一の案内は分割せず表示
    if (!reasons)
        // 表示する理由がない場合は案内の作成を省略
        return undefined;
    // 要約と表示対象の理由をまとめる
    return {
        reasons: reasons.slice(0, limit),
        summary:
            reasons.length > limit
                ? `全${reasons.length.toLocaleString('ja-JP')}件のうち先頭${limit}件を表示しています。`
                : ''
    };
}

/**
 * トースト用のエラー要約
 */
export function errorNoticeText(message) {
    // 表示件数を調整した案内を取得
    const preview = errorNoticePreview(message);
    // 要約と理由を改行で連結
    return preview ? [preview.summary, ...preview.reasons].filter(Boolean).join('\n') : message;
}

/**
 * エラーメッセージの抽出
 */
export function getErrorMessages(errors, fallbackMessage) {
    // 同じ案内の重複表示を防止
    const messages = new Set();
    // 単一応答と複数応答を同じ順序で処理
    for (const error of Array.isArray(errors) ? errors : [errors]) {
        // エラー情報のない要素を除外
        if (!error)
            // 欠落した応答を集計から除外
            continue;
        // 画面の入力エラーを通信失敗と区別
        if (error instanceof ScreenInputError) {
            // 画面側で検証したメッセージを重複なく採用
            messages.add(error.message);
            // 入力エラーを通信障害として再処理しない
            continue;
        }
        // ゲートウェイの障害時は操作側の回復手順を表示
        const offline = [0, 408, 502, 503, 504].includes(error.status);
        // オフライン時は応答本文の利用を回避
        const details = offline ? [] : responseMessages(error.body);
        // 公開できる明細がなければ代替文を使用
        for (const message of details.length ? details : [fallbackMessage]) {
            // 表示できる文字列だけを追加
            if (typeof message === 'string')
                // 同じ案内を繰り返さず表示順を維持
                messages.add(message);
        }
    }
    // 収集した理由を出現順に返却
    return [...messages];
}

/**
 * エラーメッセージの集約
 */
export function reduceErrors(errors, fallbackMessage) {
    // 複数の案内を改行で区切って表示
    return getErrorMessages(errors, fallbackMessage).join('\n');
}

/**
 * Apex応答からのエラーメッセージ取得
 */
export function getApexMessage(error, fallbackMessage) {
    // 取得できる案内がなければ既定文を使用
    return reduceErrors(error, fallbackMessage) || fallbackMessage;
}
/**
 * CSV 出力の中断制御
 */
export function createExportCancellation() {
    // 出力の開始時は取消前として初期化
    let cancelled = false;
    // 取消通知の重複登録を防止
    const listeners = new Set();
    // 出力処理に取消状態と通知先を公開
    return {
        signal: {
            /**
             * 処理が中断されたかを返す
             */
            get aborted() {
                // 出力の取消状態を通知
                return cancelled;
            },
            /**
             * 中断通知のリスナーを登録する
             */
            addEventListener(type, listener) {
                // 取消用の通知先を登録
                if (type === 'abort')
                    // 中断時に通知する処理を登録
                    listeners.add(listener);
            },
            /**
             * 中断通知のリスナーを解除する
             */
            removeEventListener(type, listener) {
                // 不要になった取消通知を解除
                if (type === 'abort')
                    // 終了した処理を中断通知から除外
                    listeners.delete(listener);
            }
        },
        /**
         * 処理を中断してリスナーに通知する
         */
        abort() {
            // 取消の二重通知を防止
            if (cancelled)
                // 中断済みの処理から後続操作に進まない
                return;
            // 後から登録された処理でも中断を認識可能にする
            cancelled = true;
            // 待機している処理へ中断を通知
            listeners.forEach((listener) => listener());
            // 通知後の参照を解除
            listeners.clear();
        }
    };
}

/**
 * 画面先頭へのスクロール
 */
export function scrollToScreenStart(start) {
    // スクロール先がない場合は移動を省略
    if (!start?.scrollIntoView)
        // スクロールできない環境では表示位置を維持
        return;
    // スクロール先には Lightning のページまたはモーダル本文の上余白も含める。
    start.style.scrollMarginBlockStart = 'var(--slds-g-spacing-4, 1rem)';
    // 利用者の視差効果の設定を確認
    const reducedMotion = window.matchMedia?.('(prefers-reduced-motion: reduce)')?.matches;
    // 動きを減らす設定に合わせて案内の先頭へ移動
    start.scrollIntoView({ block: 'start', inline: 'nearest', behavior: reducedMotion ? 'instant' : 'smooth' });
}
