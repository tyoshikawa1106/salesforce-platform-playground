import { getApexMessage } from 'c/salesforceApiUtils';
/**
 * アプリの選択候補
 */
export function applicationOptions(applications = [], activeIndex = -1) {
    // 選択値にはIDを使い、表示に必要な公開属性だけを渡す
    return applications.map((app, index) => ({
        label: app.label,
        name: app.name,
        value: app.id,
        domId: `app-option-${app.id}`,
        selected: index === activeIndex,
        className: `slds-media slds-listbox__option slds-listbox__option_entity slds-listbox__option_has-meta${index === activeIndex ? ' slds-has-focus' : ''}`
    }));
}

/**
 * 操作失敗時のメッセージ
 */
export function errorMessage(error) {
    // JavaScript例外や生の通信本文は公開しない
    return getApexMessage(error, '処理結果を確認できません。再実行せず、現在の状態を確認してください。');
}

/**
 * OAuthログイン情報の表示行
 */
export function stageRows(stages) {
    // 応答欠落を空一覧とみなして更新ボタンを有効にしない
    if (!Array.isArray(stages)) {
        // 呼出元が公開用案内へ変換し、未取得状態を維持
        throw new Error('ステージ一覧の応答が不正です。');
    }
    // 認証情報が混入しても画面の状態へ保持しない
    return stages.map(({ id, state, expirationDate }) => ({
        id,
        state,
        expirationDate,
        canDelete: ['active', 'rotated', 'expired'].includes(state?.toLowerCase()),
        stateLabel: { active: '未適用', rotated: '適用済み', expired: '期限切れ' }[state?.toLowerCase()] || '不明'
    }));
}

/**
 * ステージ操作の確認内容
 */
export function stageOperation(action, application, stage, confirmationId) {
    // 公開された参照・更新操作だけをサーバーへ送る
    if (!['stages', 'generate', 'apply', 'deleteStage'].includes(action))
        // 対応する操作だけを要求に変換
        throw new Error('操作が不正です。');
    // 適用と削除では同じ確認済みの行をサーバーへ照合させる
    const input = {
        action,
        appId: application.id,
        confirmation: application.name,
        confirmationId,
        ...(stage ? { stageId: stage.id, stageState: stage.state } : {})
    };
    // 削除確認はOAuthログイン情報の状態に合わせて対象と確認事項を示す
    if (action === 'deleteStage') {
        // 未適用と期限切れを旧コンシューマ鍵と秘密の切り替え確認と混同しない
        const credentialLabel =
            {
                active: '未適用のコンシューマ鍵と秘密',
                rotated: '旧コンシューマ鍵と秘密',
                expired: '期限切れのコンシューマ鍵と秘密'
            }[stage.state?.toLowerCase()] || 'コンシューマ鍵と秘密';
        // 旧コンシューマ鍵と秘密を削除する前だけ連携先の切り替え確認を促す
        const notice =
            stage.state?.toLowerCase() === 'rotated'
                ? '連携先が新しい鍵と秘密に切り替わっていることを確認してください。'
                : '削除した鍵と秘密は利用できなくなります。';
        // API名とステージIDの列挙を避け、削除対象を簡潔に伝える
        return {
            input,
            message: `「${application.label}」の${credentialLabel}を削除します。${notice}削除してよろしいですか？`
        };
    }
    // 参照・生成・適用では表示しない確認文を組み立てない
    return { input };
}

/**
 * アプリケーション ID の正規化
 */
export function normalizedApplicationId(value) {
    // 入力前後の空白だけを除く
    const id = (value || '').trim();
    // 外部クライアントアプリの正式な長さと文字だけを受け付ける
    if (!/^0xI[a-zA-Z0-9]{12}([a-zA-Z0-9]{3})?$/.test(id))
        // 形式が正しくないアプリIDを照合から除外
        return '';
    // 15桁部分の大文字位置からSalesforceのチェックサムを計算
    const suffix = [0, 5, 10]
        .map((offset) => {
            // 各5文字の大文字位置をビットへ変換
            const bits = [...id.slice(offset, offset + 5)].reduce(
                (mask, char, index) => mask + (/[A-Z]/.test(char) ? 1 << index : 0),
                0
            );
            // Salesforce IDの符号表で一文字へ変換
            return 'ABCDEFGHIJKLMNOPQRSTUVWXYZ012345'[bits];
        })
        .join('');
    // 18桁の場合は入力チェックサムも照合
    return id.length === 18 && id.slice(15) !== suffix ? '' : id.slice(0, 15) + suffix;
}

/**
 * 自動更新対象のステージ照合
 */
export function automationStage(stages, stageId, expectedState) {
    // 今回のIDと期待する状態に一致する行だけを候補にする
    const matches = stages.filter(
        (row) => row.id && (!stageId || row.id === stageId) && row.state?.toLowerCase() === expectedState
    );
    // 旧コンシューマ鍵と秘密の共存を許容し、対象の欠落と重複は拒否
    if (matches.length !== 1) {
        // 公開案内は呼出元で工程名と合わせる
        throw new Error('自動更新の対象を確認できません。');
    }
    // 検証済みの同一ステージだけを返す
    return matches[0];
}

/**
 * ステージ操作を開始できない理由
 */
export function stageBlockingMessage(stages) {
    // 未知の状態を削除可能な以前のOAuthログイン情報とみなさない
    if (stages.some((row) => !['active', 'rotated', 'expired'].includes(row.state?.toLowerCase()))) {
        // 状態を確認できない場合の確認先を提示
        return '状態を確認できないOAuthログイン情報があります。処理を停止しました。Salesforceの標準設定画面で状態を確認してください。';
    }
    // 適用済みのOAuthログイン情報を削除する前に連携先の切り替えを確認
    if (stages.some((row) => row.state?.toLowerCase() === 'rotated')) {
        // 切り替え前の鍵を残している場合の対処を提示
        return '旧コンシューマ鍵と秘密が残っています。連携先の切り替えを確認し、一覧から手動で削除してから適用してください。';
    }
    // 期限切れは連携先の切り替え確認と区別
    if (stages.some((row) => row.state?.toLowerCase() === 'expired')) {
        // 期限切れのOAuthログイン情報を削除する手順を提示
        return '期限切れのOAuthログイン情報が残っています。一覧から削除してから適用してください。';
    }
    // 空一覧と未適用だけの場合は確認モーダルへ進める
    return '';
}
