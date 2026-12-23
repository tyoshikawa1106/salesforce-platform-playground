import { errorNoticePreview } from 'c/salesforceApiUtils';

// コピー元から新規側に固定で引き継ぐユーザー設定
const LOCKED = new Set(['ProfileId', 'UserRoleId', 'UserLicenseId']);
// 日本語表示ラベルを基準にし、同一ラベルの場合も順序を安定させる
const collator = new Intl.Collator('ja', { numeric: true });
// 数値型は文字列のまま小数部の余分なゼロを除き、Salesforce の有効桁を保持
const numericValue = new Intl.NumberFormat('en-US', { useGrouping: false, maximumFractionDigits: 20 });

/**
 * 一意項目のコピー元と新規側の値の照合
 */
function valuesMatch(field, raw, otherValue) {
    // 空欄と前後の空白を同じ基準で比較
    const left = String(otherValue ?? '').trim();
    // 比較する値の前後空白を除去
    const right = String(raw ?? '').trim();
    // 未入力の項目には重複の案内を出さない
    if (!left || !right)
        // 片方の値が欠けた場合は一致対象から除外
        return false;
    // 数値の等価性は表示上の桁数に依存しない
    if (field.type === 'number')
        // 数値の表記差をそろえて比較
        return numericValue.format(left) === numericValue.format(right);
    // テキストは項目定義の大文字・小文字の区別に従う
    return field.caseSensitive ? left === right : left.toLowerCase() === right.toLowerCase();
}

/**
 * 必須項目の空欄判定
 */
function isBlankValue(value, richText) {
    // タグと空白だけの編集内容は空欄、画像は入力済みとして扱う
    const text = String(value ?? '');
    // リッチテキスト固有の空欄判定を選択
    if (richText)
        // 画像と空白以外の本文の有無から空欄を判定
        return !/<img\b/i.test(text) && !text.replace(/<[^>]*>|&nbsp;/gi, '').trim();
    // 空白だけの文字列を未入力と判定
    return !text.trim();
}

/**
 * 保存エラー本文の改行表示
 */
function formatErrorText(message) {
    // 案内の改行タグを通常の改行に変換
    return message.replace(/<br\s*\/?>/gi, '\n');
}

/**
 * ユーザー作成エラー通知の組み立て
 */
export function buildErrorNotice(message) {
    // 表示するエラーの有無を確認
    if (!message)
        // メッセージがなければエラー欄を生成しない
        return undefined;
    // 理由の件数と表示対象を原文で決めてから、各理由内の改行タグを変換
    const preview = errorNoticePreview(message);
    // 要約を作成できない場合を区別
    if (!preview)
        // 表示用の改行を反映した案内を返す
        return { text: formatErrorText(message) };
    // 画面表示用に理由と案内を整理
    return {
        summary: preview.summary,
        reasons: preview.reasons.map((reason) => ({ key: reason, text: formatErrorText(reason) }))
    };
}

/**
 * 表示項目の抽出
 */
function getEntries(fields) {
    // サーバーが返した標準ユーザー画面の項目順を維持
    const standard = fields.filter((field) => !field.custom);
    // 組織固有のカスタム項目は表示ラベルの日本語順で配置
    const custom = fields
        .filter((field) => field.custom)
        .sort((a, b) => collator.compare(a.label, b.label) || a.apiName.localeCompare(b.apiName));
    // 見出しを含む共通の行順を作成
    const entries = [];
    // 各セクションに所属する項目を出力
    for (const [label, items] of [
        ['標準項目', standard],
        ['カスタム項目', custom]
    ]) {
        // 各列で同じ位置にセクション名を表示
        entries.push({ key: label, title: label, section: true });
        // 空のセクションは参照可能な項目がないことを示す
        if (!items.length)
            // 値がない位置でも確認欄の配置を保持
            entries.push({ key: label + '-empty', empty: true });
        // 標準画面内の小見出しを連続する項目間で共有
        let previousGroup;
        // 左右それぞれの入力形式は後で組み立てる
        for (const [index, field] of items.entries()) {
            // カスタム項目を表示単位で区切る
            if (field.custom && index > 0 && index % 4 === 0) {
                // 区切り行を対象項目ごとに識別
                entries.push({ key: 'divider-' + field.apiName, divider: true });
            }
            // 標準のグループが切り替わる位置に見出しを挿入
            if (!field.custom && field.groupLabel && field.groupLabel !== previousGroup) {
                // 同名グループが別の位置にあってもキーを一意に保つ
                entries.push({ key: 'group-' + field.apiName, title: field.groupLabel, group: true });
            }
            // 次の項目とのグループ境界を判断するために保持
            previousGroup = field.groupLabel;
            // 組織が返した型・表示名・アクセス権を保持
            entries.push({ key: field.apiName, field });
        }
    }
    // 両列が共有する配置を返す
    return entries;
}

/**
 * フォームのセル作成
 */
function makeCell(field, source, draft, deactivate, originalController, otherDraft) {
    // ライセンス、プロファイル、ロールは保存時もサーバーがコピー元から決定
    const fixed = LOCKED.has(field.apiName);
    // コピー元の有効状態は無効化オプションによってのみ変更
    const active = field.apiName === 'IsActive';
    // コピー元を無効にする予定か確認
    const pendingDeactivation = source && active && deactivate;
    // 元側は明示的に編集を許可した場合だけ入力部品へ切り替える
    const editable =
        !fixed && !active && (source ? deactivate && field.canUpdate : field.canCreate) && field.type !== 'readonly';
    // 未入力と利用者が明示的に空にした値を区別
    const raw = Object.hasOwn(draft, field.apiName) ? draft[field.apiName] : source ? field.value : null;
    // 相手側がコピー元の場合は未編集の元値を使用し、明示的な空欄は維持
    const otherValue = Object.hasOwn(otherDraft, field.apiName)
        ? otherDraft[field.apiName]
        : source
          ? null
          : field.value;
    // 元の設定に影響する操作を読み取り欄に反映
    const display = field.displayValue ?? field.value;
    // CallCenter は UI API 非対応のため、初回からレコード ID を入力する
    const type = field.type === 'reference' && field.apiName === 'CallCenterId' ? 'referenceId' : field.type;
    // チェックを外した状態も有効な入力値として扱う
    const required = editable && type !== 'checkbox' && field.required;
    // 標準選択リストの任意項目は明示的な解除も許容
    let choices = field.options || [];
    // 制御項目に依存する選択肢を判定
    if (field.controllerName) {
        // 許可される候補の対応表を取得
        const dependency = field.dependency;
        // 編集済みの制御値を元の値より優先
        let controller = Object.hasOwn(draft, field.controllerName)
            ? draft[field.controllerName]
            : source
              ? originalController
              : null;
        // 無効化予定の状態を制御値に反映
        if (source && deactivate && field.controllerName === 'IsActive')
            // 無効化するコピー元の連動候補を無効状態で評価
            controller = false;
        // 制御値に対応する候補の位置を取得
        const index = dependency?.controllerValues?.[String(controller)];
        // 制御元の値に対応する候補だけを提示
        choices = dependency?.values.filter((option) => option.validFor.includes(index)) || [];
    }
    // 多値項目の保存形式と画面上の配列を変換
    const value =
        type === 'multipicklist'
            ? String(raw ?? '')
                  .split(';')
                  .filter(Boolean)
            : raw == null
              ? null
              : String(raw);
    // 保存済みの候補外値を明示し、選び直すか解除できるようにする。
    const selected = type === 'multipicklist' ? value : [value];
    // 選択できなくなった値を抽出
    const unavailable =
        editable && (type === 'picklist' || type === 'multipicklist')
            ? selected.filter((item) => item && !choices.some((choice) => choice.value === item))
            : [];
    // 編集対象の無効な選択だけを検証
    const invalidChoice =
        unavailable.length > 0 &&
        (!source ||
            Object.hasOwn(draft, field.apiName) ||
            Object.hasOwn(draft, field.controllerName) ||
            (field.controllerName === 'IsActive' && deactivate));
    // 候補外の保存値を選び直せるよう区別して表示
    choices = choices.concat(unavailable.map((item) => ({ label: item + '（選択対象外）', value: item })));
    // 列の入力可否、型と表示値をまとめて返す
    return {
        key: field.apiName,
        name: field.apiName,
        label: field.label,
        value,
        required,
        missingRequired: required && isBlankValue(raw, field.richText),
        matchingUnique: editable && field.compareUnique && valuesMatch(field, raw, otherValue),
        display: (source || fixed) && display != null && display !== '' ? String(display) : '—',
        readOnly: !editable,
        readOnlyCheckbox: !editable && type === 'checkbox' && raw != null,
        checkbox: type === 'checkbox',
        pendingDeactivation,
        checked: !pendingDeactivation && String(raw) === 'true',
        richText: field.richText,
        invalidChoice,
        picklist: type === 'picklist',
        multi: type === 'multipicklist',
        textarea: type === 'textarea',
        reference: type === 'reference' && !field.referenceIdInput,
        referenceTo: field.referenceTo,
        idInput: type === 'referenceId' || (type === 'reference' && field.referenceIdInput),
        options: editable && type === 'picklist' && !required ? [{ label: '未選択', value: '' }, ...choices] : choices,
        inputType: type === 'datetime' ? 'datetime' : type,
        step: type === 'number' ? String(10 ** -(field.scale || 0)) : undefined,
        maxLength: field.maxLength > 0 ? field.maxLength : undefined
    };
}

/**
 * 作成先ユーザーの初期値
 */
export function initialTargetValues(fields) {
    // 空にできる項目は null を明示して、作成時の既定値による置き換えを防ぐ
    return Object.fromEntries(
        fields
            .filter(
                (field) =>
                    field.canCreate &&
                    field.type !== 'readonly' &&
                    !LOCKED.has(field.apiName) &&
                    (field.value != null || field.nillable)
            )
            .map((field) => [
                field.apiName,
                field.type === 'checkbox'
                    ? field.apiName === 'IsActive' || String(field.value) === 'true'
                    : (field.value ?? null)
            ])
    );
}

/**
 * 項目の行配置
 */
export function buildFieldLines(fields) {
    // 左右共通の行順を組み立てる
    const lines = [];
    // 項目名から元の値を参照できるように整理
    const originals = new Map(fields.map((field) => [field.apiName, field.value]));
    // 見出しと空の案内は単独で一行を使う
    for (const entry of getEntries(fields)) {
        // 直前の行に相方のない項目があれば隣に配置する
        if (entry.field?.controllerName)
            // 連動元の初期値を変更前の比較に使用
            entry.originalController = originals.get(entry.field.controllerName);
        // 直前の表示行の空き状況を取得
        const previous = lines[lines.length - 1];
        // 複数選択リストは候補と選択済みの二つの欄で一行を使う。
        const paired = Boolean(entry.field) && entry.field.type !== 'multipicklist';
        // 同じ行に並べられる項目か判定
        if (paired && previous?.paired && previous.entries.length === 1) {
            // 直前のグループへ関連項目を追加
            previous.entries.push(entry);
        } else {
            // 最初の項目のキーを行の識別にも使う
            lines.push({ key: entry.key, paired, entries: [entry] });
        }
    }
    // 各パネルで同じ組み合わせを利用する
    return lines;
}

/**
 * フォームパネルの作成
 */
export function buildPanel(lines, side, draft, deactivate = false, otherDraft = {}) {
    // コピー元を編集できる条件は無効化の選択に従う
    const source = side === 'source';
    // 項目の表示情報をまとめる
    return {
        matchHint: source ? '新規ユーザーと同じ値です' : 'コピー元と同じ値です',
        side,
        label: source ? 'コピー元ユーザー' : '新規ユーザー',
        panelClass: 'c-panel slds-no-space c-' + side + ' slds-box slds-theme_default',
        rows: lines.map((line) => ({
            key: line.key,
            className: line.paired ? 'c-field-pair' : undefined,
            cells: line.entries.map((entry) => {
                // 項目があるセルだけ表示用に変換して返す。
                return entry.field
                    ? makeCell(entry.field, source, draft, deactivate, entry.originalController, otherDraft)
                    : entry;
            })
        }))
    };
}

/**
 * 編集中の項目値
 */
export function getDraftValue(value) {
    // 多値選択は Salesforce の保存形式にそろえる
    return Array.isArray(value) ? value.join(';') : value === '' ? null : value;
}

/**
 * 確認画面のユーザー情報
 */
function confirmationUserRows(user, active) {
    // 日本語画面では姓・名の順に並べ、未入力の名前部分は省く。
    const name = [user.LastName, user.FirstName, user.MiddleName, user.Suffix].filter(Boolean).join(' ');
    // 確認対象を表示順に構成
    return [
        { label: '氏名', value: name || '—' },
        { label: 'メール', value: user.Email || '—' },
        { label: 'ユーザー名', value: user.Username || '—' },
        { label: '有効', checkbox: active != null, checked: active, value: '参照不可' }
    ];
}

/**
 * 確認画面のセクション構成
 */
export function buildConfirmationSections(fields, sourceDraft, target, options) {
    // 無効化するときは、保存が予定されているコピー元の変更も示す。
    const source = Object.fromEntries(fields.map((field) => [field.apiName, field.value]));
    // コピー元を無効化する選択を確認
    if (options.deactivateSource)
        // コピー元の入力変更を送信用データに反映
        Object.assign(source, sourceDraft);
    // コピー元の有効状態を比較用の文字列に変換
    const sourceActive = source.IsActive == null ? null : String(source.IsActive) === 'true';
    // 確認画面に表示する変更内容を返却
    return [
        {
            title: 'コピー元ユーザー',
            rows: confirmationUserRows(source, options.deactivateSource ? false : sourceActive),
            deactivating: options.deactivateSource
        },
        {
            title: '新規ユーザー',
            rows: [
                ...confirmationUserRows(target, true),
                { label: 'パスワードリセットメール', value: options.sendResetEmail ? '送信する' : '送信しない' }
            ]
        },
        {
            title: '権限の引き継ぎ',
            rows: [
                { label: '権限セット', value: options.copyPermissionSets ? '引き継ぐ' : '引き継がない' },
                { label: '権限セットグループ', value: options.copyPermissionSetGroups ? '引き継ぐ' : '引き継がない' }
            ]
        }
    ];
}