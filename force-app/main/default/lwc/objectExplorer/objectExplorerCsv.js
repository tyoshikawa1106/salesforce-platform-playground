import { classifyInput, normalizeClassify, createOwnerOptions } from './objectExplorerClassifyLogic';
import { formatStructureRows } from './objectExplorerFieldLogic';

/** CSVの入力不備。ファイル全体に関わる場合はレコード番号を付けない。 */
export class CsvInputError extends Error {
    constructor(message, line) {
        super(message);
        this.line = line;
    }
}

// 出力と読取で同じ列名・順序を使用し、表示ラベルで項目を推測しない
const CLASSIFY_CSV_COLUMNS = [
    'ObjectLabel',
    'ObjectApiName',
    'FieldLabel',
    'FieldApiName',
    'ComplianceGroup',
    'SecurityClassification',
    'BusinessStatus',
    'BusinessOwnerId'
];
// 出力用の日本語列と内部のAPI列を同じ位置で対応付ける
const CLASSIFY_CSV_LABELS = [
    'オブジェクトラベル',
    'オブジェクトAPI名',
    '項目ラベル',
    '項目API名',
    'コンプライアンス分類',
    'データ機密度',
    '項目の利用状況',
    'データ所有者ID'
];
// ブラウザの入力検証とDOMのエラー表示を一定の規模へ制限
export const CLASSIFY_CSV_LIMITS = Object.freeze({ rows: 10000, bytes: 5 * 1024 * 1024, owners: 500 });

// 空白に続く演算子や先頭の制御文字も数式として保護
const CSV_FORMULA = /^(?:[\t\r\n]|\s*[=+@＝＋－＠-])/u;

// 構造一覧の列と保存済み分類の列順を固定
const STRUCTURE_CSV_LABELS = [
    '項目ラベル',
    'API名',
    'データ型',
    'カスタム',
    '項目変更履歴',
    '説明',
    'ヘルプテキスト',
    'コンプライアンス分類',
    'データ機密度',
    '項目の利用状況',
    'データ所有者ID',
    '作成日',
    '作成者',
    '最終更新日',
    '最終更新者'
];

/**
 * 項目構造の CSV 列
 */
function structureCells(fields, locale, timeZone, classifyData) {
    // 項目定義を同じ表示モデルへ変換
    return formatStructureRows(fields, locale, timeZone).map((field) => {
        // 編集可否では除外せず、取得できた保存済みの分類を同じ項目へ対応付ける
        const info = classifyData[field.apiName] || {};
        // 分類未取得の項目も行を保持し、分類欄は空欄で出力
        const history = field.historyTracked == null ? '' : String(field.historyTracked);
        // 項目定義をCSVの列順に変換
        return [
            field.label,
            field.apiName,
            field.typeLabel,
            field.custom ? 'True' : 'false',
            history,
            field.description,
            field.help,
            info.complianceGroup,
            info.securityClassification,
            info.businessStatus,
            info.ownerId,
            field.createdAudit.dateText,
            field.createdAudit.userName,
            field.modifiedAudit.dateText,
            field.modifiedAudit.userName
        ];
    });
}

/**
 * CSV ファイル名
 */
export function csvFileName(objectName, isReference, date, timeZone) {
    // 言語による区切りや午前午後表記をファイル名へ持ち込まない
    const parts = new Intl.DateTimeFormat('en-US', {
        timeZone,
        numberingSystem: 'latn',
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
        second: '2-digit',
        hourCycle: 'h23'
    }).formatToParts(date);
    // 数字の構成要素だけを固定の年月日時分秒へ対応付け
    const values = Object.fromEntries(parts.map((part) => [part.type, part.value]));
    // 利用者の現地日時をミリ秒まで連続した数字で表す。
    return `${objectName}-${isReference ? 'fields' : 'classify'}_${values.year}${values.month}${values.day}${values.hour}${values.minute}${values.second}${String(date.getMilliseconds()).padStart(3, '0')}.csv`;
}

/**
 * CSV のエンコード
 */
function encodeCsv(rows, classification = false) {
    // すべての列で改行と区切り文字を保持
    return rows
        .map((row) =>
            row
                .map((cell) => {
                    // 分類CSVでは元からある先頭の引用符も区別して往復させる
                    const protect =
                        typeof cell === 'string' &&
                        (CSV_FORMULA.test(cell) || (classification && cell.startsWith("'")));
                    // 数値には文字列用の保護を付けない
                    const safe = protect ? "'" + cell : String(cell ?? '');
                    // 引用符を二重にして一つのセルとして出力
                    return '"' + safe.replace(/"/g, '""') + '"';
                })
                .join(',')
        )
        .join('\r\n');
}

/**
 * 分類設定の CSV 列
 */
function classifyCells(objectName, fields, classifyData, edits, objectLabel) {
    // 選択済みの項目から分類CSVの各セルを取り出す
    return fields.map((field) => {
        // 同じAPI名の取得済み分類を出力の基準にする
        const info = classifyData[field.apiName];
        // 編集中の行は入力値、それ以外は取得値を使用
        const values = edits[field.apiName]?.draft || info;
        // 所有者の表示名ではなく同じ行のIDを出力
        const ownerId = edits[field.apiName]?.owner.value ?? info.ownerId ?? '';
        // 項目一覧にある全対象をAPI名のまま保持
        return [
            objectLabel,
            objectName,
            field.label || field.apiName,
            field.apiName,
            values.complianceGroup,
            values.securityClassification,
            values.businessStatus,
            ownerId
        ];
    });
}

/**
 * CSV の分割生成
 */
export function* csvParts({
    fields,
    reference,
    locale,
    timeZone,
    classification = {},
    edits,
    objectName,
    objectLabel = objectName
}) {
    // 空の対象でも既存と同じ見出しを持つCSVにする。
    yield { text: '\uFEFF' + encodeCsv([reference ? STRUCTURE_CSV_LABELS : CLASSIFY_CSV_LABELS]), count: 0 };
    // 分割の間に呼び出し側で進捗表示とキャンセルを処理
    const size = 25;
    // 並べ替え済みの項目を重複なく処理
    for (let index = 0; index < fields.length; index += size) {
        // 最終グループの実件数もそのまま使用
        const group = fields.slice(index, index + size);
        // 各モードの列定義と同じ規則でセルを整形する。
        const rows = reference
            ? structureCells(group, locale, timeZone, classification)
            : classifyCells(objectName, group, classification, edits, objectLabel);
        // 見出しと各グループの境界だけに改行を付ける。
        yield { text: '\r\n' + encodeCsv(rows, !reference), count: index + rows.length };
    }
}

/**
 * 読み取り専用行の変更有無
 */
function unchangedReadOnlyCsv(values, info) {
    // 空欄と複数分類の並び順を通常の編集と同じ基準で比較
    const original = normalizeClassify(info);
    // CSVのAPI値を取得済み値へ正規化して照合
    const current = normalizeClassify({
        complianceGroup: values.ComplianceGroup,
        securityClassification: values.SecurityClassification,
        businessStatus: values.BusinessStatus
    });
    // 表示名による所有者の同一視を行わない
    return (
        ['complianceGroup', 'securityClassification', 'businessStatus'].every(
            (key) => original[key] === current[key]
        ) && values.BusinessOwnerId === (info.ownerId || '')
    );
}

/**
 * 分類 CSV の解析
 */
function parseClassifyCsv(text) {
    // 文字コード判定用BOMだけを先頭から除外
    const source = text.replace(/^\uFEFF/u, '');
    // セル内と引用符を閉じた後を区別
    let state = 'plain';
    // 未確定の一セルだけを保持
    let cell = '';
    // 一行の列数は見出しと同じ境界で確認
    let cells = [];
    // 空行も行番号を維持して扱う
    const rows = [];
    // 空行を除外しても検証結果のレコード番号を維持
    let line = 1;
    // 最後のセルも同じ区切り処理へ渡す
    for (let index = 0; index <= source.length; index += 1) {
        // ファイル終端を一つの改行と同じ境界へ揃える
        const char = index === source.length ? '\n' : source[index];
        // 引用中の区切り文字と改行はセル内に保持
        if (state === 'quoted') {
            // 引用符が閉じないCSVを黙って採用しない
            if (index === source.length) {
                // 未完の引用セルを通知
                throw new CsvInputError('閉じていない引用符があります。', line);
            }
            // 連続した引用符だけをセル内の引用符へ戻す
            if (char === '"' && source[index + 1] === '"') {
                // 連続する引用符を一文字の値として復元
                cell += '"';
                // エスケープに使った二文字目の引用符を読み飛ばす
                index += 1;
            }
            // 引用を閉じた後は区切りだけを受け付ける
            else if (char === '"') {
                // 閉じ引用符の後は区切りか改行だけを受け付ける
                state = 'closed';
            }
            // 引用中の改行も列の一部として保持
            else {
                // 引用内の区切り文字や改行を値に保持
                cell += char;
            }
            // 引用中の内容を行区切りとして再処理しない
            continue;
        }
        // 引用符はセルの先頭だけで開始
        if (char === '"') {
            // セルの途中や閉じた引用符の直後に別の引用を開始しない
            if (state === 'closed' || cell !== '') {
                // セル途中の不正な引用符を通知
                throw new CsvInputError('引用符の位置が不正です。', line);
            }
            // 次の区切りを文字列として扱う
            state = 'quoted';
            // 開始引用符を値へ含めない
            continue;
        }
        // 区切り以外の内容だけをセルへ追加
        if (![',', '\r', '\n'].includes(char)) {
            // 閉じた引用符の後へ文字を連結しない
            if (state === 'closed') {
                // 閉じ引用符の後の不正な文字を通知
                throw new CsvInputError('引用符の後に区切り以外の文字があります。', line);
            }
            // 空白の扱いは列の意味を検証する段階で決める
            cell += char;
            // セルの途中で行を確定しない
            continue;
        }
        // 行内と行末で同じセル確定を使用
        cells.push(cell);
        // 次のセルは未引用の空値から開始
        cell = '';
        // 引用を閉じた状態を次のセルへ持ち越さない
        state = 'plain';
        // カンマは行を確定しない
        if (char === ',') {
            // 列区切りの後は同じ行の次のセルへ進む
            continue;
        }
        // CRLFを二つの行として扱わない
        if (char === '\r' && source[index + 1] === '\n') {
            // 改行コードの後半が空行になるのを防止
            index += 1;
        }
        // 空行の配列を保持せず、見出しと内容のある行だけを格納
        if (!rows.length || cells.some((value) => value.trim())) {
            // 元の行番号を残して検証用の行を確定
            rows.push({ cells, line });
        }
        // 見出しを除いたデータ行の上限を途中で確認
        if (rows.length > CLASSIFY_CSV_LIMITS.rows + 1) {
            // 取り込める行数の超過を通知
            throw new CsvInputError(`CSVは${CLASSIFY_CSV_LIMITS.rows}行以内にしてください。`, line);
        }
        // 空行を含む元のCSVレコード番号を次の行へ引き継ぐ
        line += 1;
        // 次の行の列を独立して保持
        cells = [];
    }
    // 空行は内容を持つレコードと区別したまま返却
    return rows;
}

/**
 * 分類 CSV の読み込み
 */
export function readClassifyCsv(text, objectName, edits, options, classifyData = {}, fields = []) {
    // ファイル形式の不正は行データへ補完しない
    const parsed = parseClassifyCsv(text);
    // 日本語ヘッダーと既存のAPIヘッダーを固定対応で正規化
    const headings = parsed.shift()?.cells || [];
    // API名の旧形式には出力時の保護文字がない
    const exported = headings.some((value) => value.trim() === CLASSIFY_CSV_LABELS[1]);
    // 入力列順に内部名を割り当てる
    const header = headings.map((value) => {
        // 任意の表示名から列を推測しない
        const name = value.trim();
        // 正式な日本語列だけを内部のAPI列へ変換
        const index = CLASSIFY_CSV_LABELS.indexOf(name);
        // 重複は正規化後に検出し、後勝ちで対応付けない
        return index < 0 ? name : CLASSIFY_CSV_COLUMNS[index];
    });
    // 表示用ラベル列は省略可能とし、既存の6列CSVも受け付ける
    const required = CLASSIFY_CSV_COLUMNS.filter((name) => !['ObjectLabel', 'FieldLabel'].includes(name));
    // 未知の列・重複列・更新に必要な列の不足を拒否
    if (
        new Set(header).size !== header.length ||
        header.some((name) => !CLASSIFY_CSV_COLUMNS.includes(name)) ||
        required.some((name) => !header.includes(name))
    ) {
        // 必要な列名と順序を案内
        throw new CsvInputError(`CSVの列は ${CLASSIFY_CSV_LABELS.join(', ')} にしてください。`, 1);
    }
    // 同じ項目の二重指定を後勝ちで処理しない
    const seen = new Set();
    // 所有者解決を行う前に全行の形式を検証
    const rows = [];
    // 行番号と理由を同じ単位へ保持
    const errors = [];
    // IDの参照だけをまとめてサーバーへ送信
    const ownerIds = new Set();
    // ファイル全体を保存前の入力モデルへ変換
    parsed.forEach(({ cells, line }) => {
        // 列ずれしたレコードを別の項目へ対応付けない
        if (cells.length !== header.length) {
            // 列のずれを検出した行を利用者へ通知
            errors.push({ line, message: '列数が見出しと一致しません。' });
            // 列数の異なる行を除外
            return;
        }
        // 出力時の保護文字と元の先頭文字を区別する
        const protectedCells = cells.map(
            (cell) => exported && cell.startsWith("'") && (cell.startsWith("''") || CSV_FORMULA.test(cell.slice(1)))
        );
        // 誤った列に巨大な本文を入れたCSVを入力やエラー表示へ展開しない
        if (cells.some((value, index) => value.length > (protectedCells[index] ? 4097 : 4096))) {
            // 長さ制限を超えた行を修正対象に追加
            errors.push({ line, message: 'セルの値が長すぎます。分類用のCSV列を確認してください。' });
            // 長さの上限を超えた行を除外
            return;
        }
        // 長さを検証した後、保護された元の空白や改行は維持する
        const values = Object.fromEntries(
            header.map((name, position) => {
                // 列を並べ替えた場合も見出しと同じ位置から読み取る
                const cell = cells[position];
                // 出力時に付加した一文字だけを復元し、通常の値は従来どおり前後空白を除く
                return [name, protectedCells[position] ? cell.slice(1) : cell.trim()];
            })
        );
        // ラベルや大文字小文字の推測で項目を補完しない
        const apiName = values.FieldApiName;
        // 読取専用・不可視・存在しない項目は更新対象にしない
        const edit = Object.hasOwn(edits, apiName) ? edits[apiName] : undefined;
        // 同じAPI名の別オブジェクトへ反映しない
        if (values.ObjectApiName !== objectName) {
            // 選択中の対象と異なるオブジェクトの更新を拒否
            errors.push({ line, message: '選択中のオブジェクトとObjectApiNameが一致しません。' });
            // 別オブジェクトの項目を除外
            return;
        }
        // 更新可能な同じ項目を一件だけ受け付ける
        if (seen.has(apiName)) {
            // 同一項目への複数の変更を行番号付きで通知
            errors.push({ line, message: `${apiName}：重複した項目です。` });
            // 同じ項目への二重反映を防止
            return;
        }
        // 二重指定は内容の一致にかかわらず拒否
        seen.add(apiName);
        // 取得済みの読取専用行は、値の変更がない場合だけ読み飛ばす
        if (!edit) {
            // 未取得の行へ空の分類を補完しない
            const info = Object.hasOwn(classifyData, apiName) ? classifyData[apiName] : undefined;
            // 既知の設定不可項目だけ表示用の値を読み飛ばす
            const known = Boolean(info) || fields.some((field) => field.apiName === apiName);
            // 変更できない項目の分類欄がすべて空か確認
            if (known && !info?.editable && CLASSIFY_CSV_COLUMNS.slice(4).every((key) => values[key] === '設定不可')) {
                // 空欄の参照専用行は変更対象外
                return;
            }
            // 旧形式の取得値を含むCSVとの互換性を維持
            if (info && !info.editable && unchangedReadOnlyCsv(values, info)) {
                // 元のままの参照専用行を除外
                return;
            }
            // 読取専用行の変更や未取得の行はファイル全体のエラー
            errors.push({ line, message: `${apiName}：編集対象外の項目です。読取専用行は変更しないでください。` });
            // 別の入力へ変更を対応付けない
            return;
        }
        // 分類値は既存の入力・候補検証を共用
        const inputs = {
            complianceGroup: values.ComplianceGroup ? values.ComplianceGroup.split(';') : [],
            securityClassification: values.SecurityClassification,
            businessStatus: values.BusinessStatus
        };
        // 編集値だけを新しい行へ組み立てる
        const draft = {};
        // 選択肢にない値を空値へ変換しない
        for (const [key, value] of Object.entries(inputs)) {
            // 現在値の維持も通常の入力と同じ条件で許可
            const result = classifyInput(key, value, options, edit.original);
            // エラー行は保存対象へ反映しない
            if (!result.valid) {
                // 分類値の検証結果に対象項目と行番号を付加
                errors.push({ line, message: `${apiName}：${result.message}` });
                // 検証に失敗した分類値の反映を防止
                return;
            }
            // 有効なAPI値だけを保持
            draft[key] = result.value;
        }
        // 表示名・15桁ID・別種別のIDを所有者として受け付けない
        const ownerId = values.BusinessOwnerId;
        // 空値は明示解除として受け付ける
        if (ownerId && !/^(005|00G)[a-zA-Z0-9]{15}$/u.test(ownerId)) {
            // 所有者の種別と桁数の条件を違反行に表示
            errors.push({
                line,
                message: `${apiName}：所有者はユーザーまたは公開グループの18桁IDを指定してください。`
            });
            // 不正な所有者IDの照会を防止
            return;
        }
        // すべての入力を確認できた同じ項目だけを追加
        rows.push({ line, apiName, draft, ownerId });
        // 既に同じIDを保持する所有者以外だけを問い合わせ
        if (ownerId && edit.owner.value !== ownerId && edit.originalOwner.value !== ownerId) {
            // 所有者の一括確認用に重複のないIDを収集
            ownerIds.add(ownerId);
        }
    });
    // 空のCSVを成功した取り込みとして扱わない
    if (!rows.length && !errors.length) {
        // 見出しだけの場合は明細入力を案内
        errors.push({ line: 2, message: '更新対象の行がありません。' });
    }
    // エラーがあれば候補解決も入力反映も行わない
    return { rows, errors, ownerIds: [...ownerIds] };
}

/**
 * CSV の分類値の反映
 */
export function applyClassifyCsv(rows, owners, edits, ownerRequest) {
    // 途中でエラーが発生しても元の入力を変更しない
    const next = { ...edits };
    // 所有者の不足を黙って未設定へ変換しない
    const errors = [];
    // 現在の選択位置ではなくCSVの項目API名で反映
    for (const row of rows) {
        // 同じ行の最新の編集状態だけを使用
        const state = edits[row.apiName];
        // 現在の所有者と同じIDなら同じ候補を維持
        const current = [state.owner, state.originalOwner].find((owner) => owner.value === row.ownerId);
        // APIで取得した実レコードとの対応だけを採用
        const owner = row.ownerId ? current || owners[row.ownerId] : { value: '', label: '' };
        // ID・表示名・有効状態が未確認ならその行を拒否
        if (
            !owner ||
            owner.value !== row.ownerId ||
            (row.ownerId &&
                (typeof owner.label !== 'string' || !owner.label || (!current && typeof owner.active !== 'boolean'))) ||
            (owner.active === false && state.originalOwner.value !== row.ownerId)
        ) {
            // 指定できない所有者を項目別の失敗一覧に追加
            errors.push({
                line: row.line,
                message: `${row.apiName}：所有者を確認できないか、新しく指定できない所有者です。`
            });
            // 照合できなかった所有者の行は反映対象から除外
            continue;
        }
        // CSV対象外の行と入力基準は維持し、同じ行だけを新しい状態へ更新
        next[row.apiName] = {
            ...state,
            draft: row.draft,
            owner,
            ownerSearch: '',
            ownerOptions: createOwnerOptions([], owner),
            ownerOpen: false,
            complianceOpen: false,
            ownerActive: -1,
            ownerRequest,
            inputErrors: {},
            error: ''
        };
    }
    // 全件の照合が完了するまで一件も入力へ反映しない
    return { edits: errors.length ? edits : next, errors };
}

/**
 * 所有者照合の分割
 */
export function classifyOwnerBatches(ids) {
    // 保存用の10項目分割とは別の読取単位を使用
    const size = CLASSIFY_CSV_LIMITS.owners;
    // 入力配列を変更せず順序を維持して分割
    return Array.from({ length: Math.ceil(ids.length / size) }, (_, index) =>
        ids.slice(index * size, (index + 1) * size)
    );
}

/**
 * 所有者の照合結果の統合
 */
export function mergeClassifyOwners(ids, response, previous) {
    // 不正なJSON形式を空の所有者集合として採用しない
    if (!response || typeof response !== 'object' || Array.isArray(response)) {
        // 所有者の応答形式が不正な場合は取込を中止
        throw new CsvInputError('所有者の確認結果の形式が不正です。');
    }
    // 応答順による別IDへの対応付けを拒否
    const requested = new Set(ids);
    // 同じバッチのID・表示名・有効状態をすべて照合
    for (const [id, owner] of Object.entries(response)) {
        // 余分なIDや未確認の有効状態を採用しない
        if (
            !requested.has(id) ||
            owner?.value !== id ||
            typeof owner.label !== 'string' ||
            !owner.label ||
            typeof owner.active !== 'boolean'
        ) {
            // 照会対象外の所有者の混入を防止
            throw new CsvInputError('所有者の確認結果が要求したIDと一致しません。');
        }
    }
    // 全バッチが成功するまで元の編集状態へ反映しない
    return { ...previous, ...response };
}
