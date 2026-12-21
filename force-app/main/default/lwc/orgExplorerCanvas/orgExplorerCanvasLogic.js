import { createDiagnosticDetails } from 'c/lwcDiagnosticUtils';
// カード配置の座標に対する標準表示サイズを定義
export const BASE_SCALE = 0.85;

/**
 * 倍率の上下限
 */
export function clamp(value, minimum, maximum) {
    // 有限値だけを許可
    return Math.min(maximum, Math.max(minimum, Number.isFinite(value) ? value : 0));
}

/**
 * ドラッグ後の表示位置
 */
export function panTo(viewport, point) {
    // ドラッグとズームで同じ有限値の確認を使用
    return {
        x: Number.isFinite(point.x) ? point.x : viewport.x,
        y: Number.isFinite(point.y) ? point.y : viewport.y
    };
}

/**
 * 軸方向に枠からはみ出した分だけスクロールする
 */
function scrollAxis(offset, delta, size, visibleSize) {
    // 奥へ進むときは、図の末端が枠内に収まる位置で止める。
    if (delta > 0)
        // 図の末端が見える位置で前方への移動を止める
        return offset - Math.min(delta, Math.max(0, offset + size - visibleSize));
    // 手前へ戻るときは、図の先頭が見えた位置で止める。
    return offset + Math.min(-delta, Math.max(0, -offset));
}

/**
 * ホイールの入力単位と現在の倍率から表示位置を決める
 */
export function scrollViewport(viewport, model, bounds, { deltaMode, deltaX, deltaY, shiftKey }) {
    // Shift付きの縦ホイールを横移動に使い、端末が横入力へ変換済みならその値を使う。
    const horizontal = shiftKey && !deltaX ? deltaY : deltaX;
    // Shiftを押している間は縦位置を保つ。
    const vertical = shiftKey ? 0 : deltaY;
    // 行単位の入力は1行16px、ページ単位の入力は軸ごとの表示枠1つ分に換算する。
    const unit = deltaMode === 1 ? 16 : 1;
    // 図の寸法にはレイアウトで確保した末端の余白を含む。
    return {
        x: scrollAxis(
            viewport.x,
            horizontal * (deltaMode === 2 ? bounds.width : unit),
            model.width * viewport.scale,
            bounds.width
        ),
        y: scrollAxis(
            viewport.y,
            vertical * (deltaMode === 2 ? bounds.height : unit),
            model.height * viewport.scale,
            bounds.height
        ),
        scale: viewport.scale
    };
}

/**
 * 指定位置を中心とする拡大・縮小
 */
export function zoomAt(viewport, scale, point) {
    // 固定された倍率範囲に収める。
    const nextScale = clamp(scale, BASE_SCALE * 0.25, BASE_SCALE * 2);
    // 拡大前のワールド座標を計算
    const worldX = (point.x - viewport.x) / viewport.scale;
    // 同じ基準で縦位置を計算
    const worldY = (point.y - viewport.y) / viewport.scale;
    // ポインタ位置から同じワールド位置が動かない平行移動量を返す。
    return {
        scale: nextScale,
        ...panTo(viewport, { x: point.x - worldX * nextScale, y: point.y - worldY * nextScale })
    };
}

/**
 * 起点カードの位置合わせ
 */
export function alignRoot(node, bounds) {
    // 描画に使用した数値と同じ位置・幅から中央を求める。
    const layout = node?.layout;
    // 未描画や不正な座標では等倍の原点へ戻す。
    if (!layout || ![layout.x, layout.y, layout.width].every(Number.isFinite) || layout.width <= 0)
        // 位置と倍率を初回の表示条件に戻す
        return { x: 0, y: 0, scale: BASE_SCALE };
    // カードの半幅を考慮し、上端には余白を確保
    return {
        scale: BASE_SCALE,
        x: bounds.width / 2 - (layout.x + layout.width / 2) * BASE_SCALE,
        y: 24 - layout.y * BASE_SCALE
    };
}

/**
 * 組織図モデルの形式判定
 */
export function isCanvasModel(model) {
    // 内容や個人情報は診断へ含めない
    const frames = model?.frames;
    // 指定された枠の一覧と各座標を検証
    if (
        frames !== undefined &&
        !(
            Array.isArray(frames) &&
            frames.every(
                (frame) =>
                    frame &&
                    typeof frame.key === 'string' &&
                    [frame.x, frame.y, frame.width, frame.height].every(Number.isFinite) &&
                    frame.width > 0 &&
                    frame.height > 0
            )
        )
    )
        // 座標や寸法が不正な枠を描画対象から除外
        return false;
    // 描画に必要な行と接続情報の形式を確認
    return Boolean(
        model &&
        Array.isArray(model.rows) &&
        Array.isArray(model.edges) &&
        Number.isFinite(model.width) &&
        model.width > 0 &&
        Number.isFinite(model.height) &&
        model.height > 0 &&
        model.rows.every(
            (row) => row && typeof row === 'object' && typeof row.key === 'string' && row.key.length > 0
        ) &&
        model.edges.every((edge) => edge && typeof edge.key === 'string' && typeof edge.d === 'string')
    );
}

/**
 * 画面のファイル名を固定した診断情報の生成
 */
export const clientErrorDetails = createDiagnosticDetails.bind(null, 'orgExplorerCanvas.js');
