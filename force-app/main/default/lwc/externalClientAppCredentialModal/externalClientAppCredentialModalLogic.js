/**
 * アプリケーション ID の照合
 */
export function matchesApplicationId(value, expectedId) {
    // 前後の空白を除いて確認する
    const entered = (value || '').trim();
    // 照合先には正規化済みの 18 桁のアプリ ID を使用
    if (!/^0xI[a-zA-Z0-9]{15}$/.test(expectedId || ''))
        // 確認条件を満たさない入力を拒否
        return false;
    // 入力が 15 桁なら先頭 15 桁、18 桁ならチェックサムを含む全桁を照合
    return entered === expectedId || entered === expectedId.slice(0, 15);
}
