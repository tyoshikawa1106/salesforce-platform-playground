import { createLogDetails } from 'c/lwcLoggerUtils';
// 狭いサイドバーで一覧が長くなりすぎないよう表示数を制限
const DISPLAY_LIMIT = 20;
// 参照できない表示値を空欄にせず代替表示
const UNAVAILABLE_VALUE = '-';
// 件名が空のケースを識別できるよう代替表示
const MISSING_SUBJECT = '（件名なし）';

/**
 * ケースのレイアウト項目
 */
export function getCaseLayoutFields(layout) {
    // API名から表示情報を引ける空の索引を用意
    const fields = {};
    // レイアウト未取得時はセクションを走査しない
    for (const section of layout?.sections ?? []) {
        // 各セクションの配置順で行を参照
        for (const row of section.layoutRows) {
            // 行の各配置枠から表示項目を選択
            for (const item of row.layoutItems) {
                // 単一項目の判定に使う先頭要素を取得
                const [component] = item.layoutComponents;
                // 複合要素やラベルのない配置を除外
                if (item.layoutComponents.length === 1 && component.componentType === 'Field' && item.label) {
                    // レイアウト固有のラベルを項目API名に対応付け
                    fields[component.apiName] = { label: item.label };
                }
            }
        }
    }
    // 一覧の列見出しに利用できる項目を返却
    return fields;
}

/**
 * ケース作成日時
 */
const getCreatedDate = (record) => record?.fields?.CreatedDate?.value || '';

/**
 * 作成日時の降順比較
 */
const compareCreatedDateDescending = (left, right) =>
    getCreatedDate(right).localeCompare(getCreatedDate(left));

/**
 * 表示対象ケースの抽出
 */
export function selectRelatedCaseRecords(records = [], currentRecord) {
    // 関連リスト側の表示中Caseを除き、別Caseを作成日時の降順に並べる
    const otherRecords = records
        .filter((record) => record.id !== currentRecord?.id)
        .sort(compareCreatedDateDescending);

    // 表示中Caseを必ず含めるため、別Caseに割り当てる最大件数を調整
    const otherRecordLimit = currentRecord
        ? DISPLAY_LIMIT - 1
        : DISPLAY_LIMIT;

    // 表示中Caseを含む最大20件を作成日時の降順で返却
    return [
        ...otherRecords.slice(0, otherRecordLimit),
        ...(currentRecord ? [currentRecord] : [])
    ].sort(compareCreatedDateDescending);
}

/**
 * ケースカードの作成
 */
export function createCaseCard({
    id,
    caseNumber,
    subject,
    status,
    caseType,
    createdDate,
    closedDate,
    accountName,
    contactName,
    isCurrentCase = false,
    url,
    accountUrl,
    contactUrl
}) {
    // 表示、リンク、代替値を含むカード状態を返却
    return {
        // 繰り返し描画のキーにCase IDを使用
        id,
        // ケース番号をカードのリンクラベルとして表示
        caseNumber: caseNumber || UNAVAILABLE_VALUE,
        // 件名未入力時もカードの内容を識別可能にする
        subject: subject || MISSING_SUBJECT,
        // 状況を表示し、参照できない場合は代替値を使用
        status: status || UNAVAILABLE_VALUE,
        // 種別を表示し、参照できない場合は代替値を使用
        caseType: caseType || UNAVAILABLE_VALUE,
        // 作成日時を日付表示コンポーネントへ渡す
        createdDate,
        // クローズ日時がある場合だけ日付表示コンポーネントを描画
        hasClosedDate: Boolean(closedDate),
        // クローズ日時を日付表示コンポーネントへ渡す
        closedDate,
        // クローズ日時がない場合の代替表示
        closedDateText: UNAVAILABLE_VALUE,
        // 取引先名を表示し、参照できない場合は代替値を使用
        accountName: accountName || UNAVAILABLE_VALUE,
        // 取引先名とURLがある場合だけアンカーを描画
        hasAccountUrl: Boolean(accountName && accountUrl),
        // 取引先レコードURLを保持
        accountUrl,
        // 取引先責任者名を表示し、参照できない場合は代替値を使用
        contactName: contactName || UNAVAILABLE_VALUE,
        // 取引先責任者名とURLがある場合だけアンカーを描画
        hasContactUrl: Boolean(contactName && contactUrl),
        // 取引先責任者レコードURLを保持
        contactUrl,
        // 現在表示中のCaseへ識別バッジを描画する状態
        isCurrentCase,
        // URLがある場合だけテンプレートでアンカーを描画
        hasUrl: Boolean(url),
        // URL生成に失敗した場合はリンクなしとして保持
        url
    };
}
/**
 * 画面エラーの診断情報
 */
export function clientErrorDetails(error, operation, phase) {
    // 例外名がなければ Salesforce の応答形式から種類を判定
    const errorType = typeof error?.name === 'string' && /^(?:Error|[A-Za-z]+Error)$/.test(error.name)
        ? error.name : (error?.body ? 'SalesforceError' : 'Error');
    // 処理名・発生箇所・エラー種別から診断情報を作成
    return createLogDetails({ source: 'caseRelatedCaseList.js', operation, phase, errorType, stack: error?.stack });
}