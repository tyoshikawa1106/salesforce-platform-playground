import { classifyInput, normalizeClassify, createOwnerOptions } from '../objectExplorerClassifyLogic';
import { fieldTypeGroup, structureFieldView } from '../objectExplorerFieldLogic';
import { csvParts, csvFileName, readClassifyCsv, applyClassifyCsv } from '../objectExplorerCsv';
import {
    applyClassifyBatch,
    buildRelationBoard,
    clientErrorDetails,
    classifyBatches,
    classifyChanges,
    classifyFieldView,
    classifySummary,
    createClassifyEdits,
    fieldListView,
    objectOptionScrollTop,
    objectOptionWindow,
    visibleRelations
} from '../objectExplorerLogic';

it('構造と分類のCSV名に利用者のタイムゾーンで出力日時を付ける', () => {
    const at = new Date('2026-11-24T15:00:00.123Z');
    expect(csvFileName('Account', true, at, 'Asia/Tokyo')).toBe('Account-fields_20261125000000123.csv');
    expect(csvFileName('Account', false, at, 'Asia/Tokyo')).toBe('Account-classify_20261125000000123.csv');
});

/**
 * 分類テスト用の CSV を組み立てる
 */
function classifyCsv(objectName, fields, classification, edits, objectLabel) {
    return [
        ...csvParts({
            fields: fieldListView(fields, '', '', undefined, classification).rows,
            classification,
            edits,
            objectName,
            objectLabel
        })
    ]
        .map((part) => part.text)
        .join('');
}
/**
 * 構造テスト用の CSV を組み立てる
 */
function structureCsv(fields, locale, timeZone, classification) {
    return [
        ...csvParts({ fields: fieldListView(fields, '', '').rows, reference: true, locale, timeZone, classification })
    ]
        .map((part) => part.text)
        .join('');
}

it.each([true, false])('出力対象が0件なら見出しだけのCSVを生成する（構造=%s）', (reference) => {
    const parts = [...csvParts({ fields: [], reference })];
    expect(parts).toHaveLength(1);
    expect(parts[0].count).toBe(0);
    expect(parts[0].text.startsWith('\uFEFF"')).toBe(true);
    expect(parts[0].text).not.toContain('\r\n');
});

const fields = [
    { apiName: 'Phone', label: '電話', type: 'PHONE', typeLabel: '電話', custom: false },
    { apiName: 'Name', label: '名前', type: 'STRING', typeLabel: 'テキスト(255)', custom: false }
];
const options = {
    ComplianceGroup: [{ label: '個人情報', value: 'PII' }],
    SecurityClassification: [],
    BusinessStatus: [{ label: '使用中', value: 'Active' }]
};
const classifyData = {
    Name: {
        editable: true,
        complianceGroup: '',
        securityClassification: '',
        businessStatus: '',
        ownerId: '',
        ownerLabel: '未設定'
    }
};
/**
 * 変更済みの編集内容を生成する
 */
const changedEdits = () => {
    const edits = createClassifyEdits(classifyData);
    edits.Name.draft.businessStatus = 'Active';
    return edits;
};

describe('オブジェクトエクスプローラーの表示・分類契約', () => {
    it('項目の絞り込みと再利用で入力を変更しない', () => {
        const view = fieldListView(fields, ' name ', '', undefined);
        expect(view.rows.map((field) => field.apiName)).toEqual(['Name']);
        expect(fieldListView(fields, ' name ', '', view)).toBe(view);
        expect(fields.map((field) => field.apiName)).toEqual(['Phone', 'Name']);
    });
    it('通常と多態の参照元だけを切り替え、参照先は維持する', () => {
        /**
         * 関連項目のテストデータを生成する
         */
        const relation = (direction, polymorphic) => ({
            key: direction,
            direction,
            apiName: 'Contact',
            label: '連絡先',
            links: [{ field: 'AccountId', label: '取引先', polymorphic }]
        });
        const data = { apiName: 'Account', label: '取引先', relations: [relation('IN', true), relation('OUT', true)] };
        const standard = visibleRelations(data);
        expect(standard.map((row) => row.direction)).toEqual(['OUT']);
        expect(visibleRelations(data, 'polymorphic')).toHaveLength(2);
        expect(buildRelationBoard(data, standard, 'root').outgoing).toHaveLength(1);
    });
    it('候補の末尾でも全件をDOM用モデルへ展開しない', () => {
        const all = Array.from({ length: 2000 }, (_, index) => ({ value: `Object${index}`, label: `対象${index}` }));
        const view = objectOptionWindow(all, 1999, 2000 * 42, 42);
        expect(view.items).toHaveLength(40);
        expect(view.topStyle).toBe('height:82320px');
        expect(view.bottomStyle).toBe('height:0px');
        expect(view.items.at(-1)).toMatchObject({ position: 2000, total: 2000, selected: true });
    });
    it('実測した行高で末尾と先頭へのキー移動を計算する', () => {
        expect(objectOptionScrollTop(6, 0, 210, 42)).toBe(84);
        expect(objectOptionScrollTop(0, 84, 210, 42)).toBe(0);
        expect(objectOptionScrollTop(4, 0, 210, 42)).toBe(0);
        expect(objectOptionScrollTop(6, 0, 210, 41.996)).toBeCloseTo(83.972);
    });
    it('分類変更と不正入力を独立して集計する', () => {
        const edits = changedEdits();
        edits.Name.inputErrors = { owner: '候補を選択' };
        expect(classifySummary(edits)).toEqual({ changeCount: 1, inputErrorCount: 1, saveErrors: [] });
        expect(classifyInput('businessStatus', 'Unknown', options, edits.Name.original).valid).toBe(false);
        expect(classifyInput('businessStatus', '', options, edits.Name.original)).toEqual({ valid: true, value: '' });
        expect(classifyChanges(edits)[0]).toMatchObject({
            apiName: 'Name',
            draft: { businessStatus: 'Active', ownerId: '' }
        });
    });
    it('変更のない分類行はキャッシュを再利用する', () => {
        const context = { fields, classifyData, edits: createClassifyEdits(classifyData), options, canEdit: true };
        const before = classifyFieldView(context);
        const after = classifyFieldView(context, before);
        expect(after.rows[0]).toBe(before.rows[0]);
        expect(after.rows[1]).toBe(before.rows[1]);
    });
    it('参照専用でも保存済み分類を表示し、編集状態を混在させない', () => {
        const data = {
            Name: {
                editable: true,
                complianceGroup: 'PII',
                securityClassification: 'Restricted',
                businessStatus: 'Active',
                ownerId: '005000000000001AAA',
                ownerLabel: '分類所有者'
            }
        };
        const choices = { ...options, SecurityClassification: [{ label: '制限', value: 'Restricted' }] };
        const edits = createClassifyEdits(data);
        edits.Name.draft.businessStatus = '';
        const view = classifyFieldView({
            fields: [fields[1]],
            classifyData: data,
            edits,
            options: choices,
            canEdit: false
        });
        expect(view.rows[0]).toMatchObject({
            editing: false,
            complianceLabel: '個人情報',
            securityLabel: '制限',
            businessLabel: '使用中',
            ownerLabel: '分類所有者',
            changed: false
        });
        expect(view.rows[0].reason).toBe('');
        const empty = classifyFieldView({ fields: [fields[1]], classifyData, edits: {}, options, canEdit: false });
        expect(empty.rows[0]).toMatchObject({
            complianceLabel: '',
            securityLabel: '',
            businessLabel: '',
            ownerLabel: ''
        });
    });
    it('保存後の分類表示を選択リスト順に揃え、比較値と廃止済み値を保持する', () => {
        const data = { Name: { ...classifyData.Name, complianceGroup: 'HIPAA;Legacy;PII' } };
        const choices = {
            ...options,
            ComplianceGroup: [
                { value: 'PII', label: '個人情報' },
                { value: 'HIPAA', label: '医療情報' }
            ]
        };
        const edits = createClassifyEdits(data);
        edits.Name.draft.businessStatus = 'Active';
        const saved = applyClassifyBatch(classifyChanges(edits), edits, data, [
            {
                apiName: 'Name',
                success: true,
                latest: { complianceGroup: 'HIPAA;Legacy;PII', businessStatus: 'Active' },
                owner: { value: '', label: '未設定' }
            }
        ]);
        const context = {
            fields: [fields[1]],
            classifyData: saved.classifyData,
            edits: saved.edits,
            options: choices,
            canEdit: true
        };
        const view = classifyFieldView(context);
        expect(view.rows[0].complianceLabel).toBe('個人情報,医療情報,Legacy');
        expect(saved.edits.Name.original.complianceGroup).toBe('HIPAA;Legacy;PII');
        expect(classifySummary(saved.edits).changeCount).toBe(0);
        const reordered = { ...choices, ComplianceGroup: [...choices.ComplianceGroup].reverse() };
        expect(classifyFieldView({ ...context, options: reordered }, view).rows[0].complianceLabel).toBe(
            '医療情報,個人情報,Legacy'
        );
    });
    it('保存結果をAPI名で照合し、失敗行の入力を保持する', () => {
        const edits = changedEdits();
        const changes = classifyChanges(edits);
        const failed = applyClassifyBatch(changes, edits, classifyData, [
            { apiName: 'Name', success: false, message: '競合' }
        ]);
        expect(failed.edits.Name.draft.businessStatus).toBe('Active');
        expect(failed.failureCount).toBe(1);
        const saved = applyClassifyBatch(changes, edits, classifyData, [
            {
                apiName: 'Name',
                success: true,
                latest: { businessStatus: 'Active' },
                owner: { value: '', label: '未設定' }
            }
        ]);
        expect(saved.successCount).toBe(1);
        expect(classifySummary(saved.edits).changeCount).toBe(0);
        expect(edits.Name.original.businessStatus).toBe('');
        expect(() => applyClassifyBatch(changes, edits, classifyData, [{ apiName: 'Other', success: true }])).toThrow(
            '一致'
        );
    });
    it('保存要求を上限で分割して入力順を維持する', () => {
        const changes = Array.from({ length: 21 }, (_, index) => ({ apiName: String(index) }));
        const batches = classifyBatches(changes);
        expect(batches.map((batch) => batch.length)).toEqual([10, 10, 1]);
        expect(batches.flat()).toEqual(changes);
    });
});

describe('分類CSVの読取と反映', () => {
    it('分類非対応の標準5項目を編集・CSVから除外し、CSVで指定されても取り込まない', () => {
        const excluded = ['Id', 'IsDeleted', 'SystemModstamp', 'CreatedById', 'LastModifiedById'];
        const all = [...fields, ...excluded.map((apiName) => ({ apiName, label: apiName, custom: false }))];
        const data = {
            ...classifyData,
            ...Object.fromEntries(excluded.map((name) => [name, { ...classifyData.Name, editable: false }]))
        };
        const edits = createClassifyEdits(data);
        expect(Object.keys(edits)).toEqual(['Name']);
        const csv = classifyCsv('Account', all, data, edits);
        expect(csv.split('\r\n')).toHaveLength(2);
        for (const name of excluded) {
            expect(csv).not.toContain(`"${name}"`);
            const input = `ObjectApiName,FieldApiName,ComplianceGroup,SecurityClassification,BusinessStatus,BusinessOwnerId\nAccount,${name},,,Active,`;
            expect(readClassifyCsv(input, 'Account', edits, options, data, all).errors[0].message).toContain(
                '編集対象外'
            );
        }
        expect(fieldListView(all, '', '', undefined, data).rows.map((field) => field.apiName)).toEqual(['Name']);
        expect(fieldListView(all, '', '').rows).toHaveLength(all.length);
    });

    it('オブジェクトと項目のラベルを出力し、照合ではラベルに依存しない', () => {
        const edits = changedEdits();
        const csv = classifyCsv('Account', fields, classifyData, edits, '取引先');
        expect(csv.split('\r\n')[0]).toContain('"オブジェクトラベル","オブジェクトAPI名","項目ラベル","項目API名"');
        expect(csv).toContain('"取引先","Account","名前","Name"');
        const changedLabels = csv.replaceAll('取引先', '別の表示名').replace('"名前"', '"変更ラベル"');
        expect(readClassifyCsv(changedLabels, 'Account', edits, options, classifyData, fields).errors).toEqual([]);
        const legacy = csv
            .split('\r\n')
            .map((line) =>
                line
                    .split(',')
                    .filter((_, i) => i !== 0 && i !== 2)
                    .join(',')
            )
            .join('\r\n');
        expect(readClassifyCsv(legacy, 'Account', edits, options, classifyData, fields).errors).toEqual([]);
    });

    it('分類の画面とCSVは編集可能な項目だけを含め、構造側は全項目を維持する', () => {
        const data = { ...classifyData, Phone: { editable: false } };
        const all = [...fields, { apiName: 'UnknownType__c', label: '未取得' }];
        const edits = createClassifyEdits(data);
        const csv = classifyCsv('Account', all, data, edits);
        expect(csv.split('\r\n')).toHaveLength(2);
        expect(csv).not.toContain('Phone');
        expect(csv).not.toContain('UnknownType__c');
        expect(readClassifyCsv(csv, 'Account', edits, options, data, all).errors).toEqual([]);
        const initial = fieldListView(all, '', '', undefined, {});
        expect(initial.rows).toEqual([]);
        const view = fieldListView(all, '', '', initial, data);
        expect(view.rows.map((field) => field.apiName)).toEqual(['Name']);
        expect(fieldListView(all, '', '', view, data)).toBe(view);
        expect(fieldListView(all, '', '', view).rows).toHaveLength(3);
    });

    it('日本語ヘッダーと引用符を往復し、未保存の変更だけを反映する', () => {
        const edits = changedEdits();
        const csv = classifyCsv('Account', fields, classifyData, edits);
        const baseline = createClassifyEdits(classifyData);
        const parsed = readClassifyCsv(csv, 'Account', baseline, options, classifyData, fields);
        expect(parsed.errors).toEqual([]);
        const applied = applyClassifyCsv(parsed.rows, {}, baseline, 1);
        expect(applied.errors).toEqual([]);
        expect(applied.edits.Name.draft.businessStatus).toBe('Active');
        expect(baseline.Name.draft.businessStatus).toBe('');
        expect(applied.edits.Name.original).toEqual(baseline.Name.original);
    });
    it('別オブジェクト・重複行・不正所有者を保存入力へ混入させない', () => {
        const edits = createClassifyEdits(classifyData);
        const csv = classifyCsv('Account', fields, classifyData, changedEdits());
        expect(readClassifyCsv(csv, 'Contact', edits, options).errors[0].message).toContain('一致');
        const lines = csv.split('\r\n');
        expect(
            readClassifyCsv([...lines, lines[1]].join('\r\n'), 'Account', edits, options, classifyData, fields)
                .errors[0].message
        ).toContain('重複');
        const ownerCsv = csv.replace(/,""$/u, ',"任意の名前"');
        expect(readClassifyCsv(ownerCsv, 'Account', edits, options, classifyData, fields).errors[0].message).toContain(
            '18桁'
        );
    });
    it('閉じていない引用符と未知の分類値を拒否する', () => {
        expect(() => readClassifyCsv('"未閉鎖', 'Account', {}, options)).toThrow('引用符');
        const csv = classifyCsv('Account', fields, classifyData, changedEdits()).replace('Active', 'Unknown');
        expect(
            readClassifyCsv(csv, 'Account', createClassifyEdits(classifyData), options, classifyData, fields).errors[0]
                .message
        ).toContain('有効な候補');
    });
    it('所有者の照合失敗では他の行も反映せず元の入力を返す', () => {
        const edits = createClassifyEdits(classifyData);
        const applied = applyClassifyCsv(
            [{ apiName: 'Name', line: 2, draft: { businessStatus: 'Active' }, ownerId: '005000000000001AAA' }],
            {},
            edits,
            1
        );
        expect(applied.edits).toBe(edits);
        expect(applied.errors).toHaveLength(1);
    });
    it('履歴の対象だけに絞り込み、CSVは対象と対象外を区別する', () => {
        const source = fields.map((field, i) => ({ ...field, historyTracked: i === 0 }));
        const view = fieldListView(source, '', '');
        const tracked = fieldListView(source, '', '', view, undefined, true);
        expect(tracked.rows.map((row) => row.apiName)).toEqual([source[0].apiName]);
        const csv = structureCsv(source, 'ja-JP', 'Asia/Tokyo');
        expect(csv).toContain('"true"');
        expect(csv).toContain('"false","false"');
    });
    it('構造CSVは分類4列を追加し、編集不可・未取得の項目も保持する', () => {
        const all = [...fields, { apiName: 'Missing__c', label: '未取得', type: 'STRING' }];
        const data = {
            Name: {
                editable: false,
                complianceGroup: 'PII;HIPAA',
                securityClassification: 'Restricted',
                businessStatus: 'Active',
                ownerId: '005000000000001AAA'
            }
        };
        const lines = structureCsv(all, 'ja-JP', 'Asia/Tokyo', data).split('\r\n');
        expect(lines).toHaveLength(4);
        expect(lines[0]).toContain('"カスタム","項目変更履歴","説明","ヘルプテキスト","コンプライアンス分類"');
        expect(lines.find((line) => line.includes('"Missing__c"'))).toContain(
            '"false","","","","","","","","—","—","—","—"'
        );
        expect(lines[0]).toContain(
            '"コンプライアンス分類","データ機密度","項目の利用状況","データ所有者ID","作成日","作成者","最終更新日","最終更新者"'
        );
        expect(lines.find((line) => line.includes('"Name"'))).toContain(
            '"PII;HIPAA","Restricted","Active","005000000000001AAA"'
        );
        expect(lines.find((line) => line.includes('"Missing__c"'))).toMatch(/,"","","","","—","—","—","—"$/u);
    });
    it('作成者と最終更新者を各日時の直後の独立したセルに出力する', () => {
        const field = {
            ...fields[1],
            createdDate: '2025-01-01T00:00:00Z',
            createdByName: '作成担当',
            lastModifiedDate: '2025-02-01T00:00:00Z',
            lastModifiedByName: '更新担当'
        };
        const csv = structureCsv([field], 'ja-JP', 'Asia/Tokyo');
        expect(csv).toMatch(/,"2025[^"]+","作成担当","2025[^"]+","更新担当"$/u);
    });
    it('構造CSVは表示順と同じ項目整形を使用する', () => {
        const csv = structureCsv(
            [{ ...fields[1], label: '名前,"確認"', description: '行1\n行2\n行3\n行4', help: 'ヘルプ, "入力例"' }],
            'ja-JP',
            'Asia/Tokyo'
        );
        expect(csv).toContain('"名前,""確認"""');
        expect(csv).toContain('"API名"');
        expect(csv).toContain('"false","","行1\n行2\n行3\n行4","ヘルプ, ""入力例"""');
    });
});

it('エラー位置から組織URL・端末パス・入力値・応答本文を除外する', () => {
    const error = {
        name: 'TypeError',
        message: 'sensitive value',
        body: { accessToken: 'secret-token' },
        stack: 'TypeError: sensitive value\n    at save (https://private.example/modules/c/objectExplorer.js:123:7)\n    at caller (/Users/private/project/helper.js:45:9)'
    };
    const details = clientErrorDetails(error, 'handleSaveClassifyData', 'confirmation');
    expect(details.location).toBe('objectExplorer.js / handleSaveClassifyData / confirmation');
    expect(details.errorType).toBe('TypeError');
    expect(details.frames).toEqual(['objectExplorer.js:123:7', 'helper.js:45:9']);
    const log = JSON.stringify(details);
    for (const privateValue of ['private.example', '/Users/', 'sensitive value', 'secret-token']) {
        expect(log).not.toContain(privateValue);
    }
});
it('スタックのないAPIエラーでも処理名と種別を表示する', () => {
    expect(clientErrorDetails({ body: { message: 'server value' } }, 'readObjectInfo', 'field-audit')).toEqual({
        location: 'objectExplorer.js / readObjectInfo / field-audit',
        errorType: 'SalesforceError',
        frames: []
    });
});

it('保存失敗一覧は編集入力を変更せずAPI名と表示ラベルを対応付ける', () => {
    const edits = Object.freeze({
        Name: Object.freeze({ error: 'HTTP 403' }),
        Other__c: Object.freeze({ error: '競合' }),
        Success__c: Object.freeze({ error: '' })
    });
    expect(classifySummary(edits, [{ apiName: 'Name', label: '名前' }]).saveErrors).toEqual([
        { apiName: 'Name', label: '名前', message: 'HTTP 403' },
        { apiName: 'Other__c', label: 'Other__c', message: '競合' }
    ]);
    expect(classifySummary({}).saveErrors).toEqual([]);
});

it('公開API診断は固定書式の許可されたコードだけを抽出する', () => {
    const { apiDiagnosticCode } = require('../objectExplorerLogic');
    expect(apiDiagnosticCode('API接続：[OE-AUTH-401] APIが認証を拒否しました。')).toBe('OE-AUTH-401');
    expect(apiDiagnosticCode('[OE-API-HTTP-403] 拒否')).toBe('OE-API-HTTP-403');
    expect(apiDiagnosticCode('[OE-ORG-MISMATCH] 不一致')).toBe('OE-ORG-MISMATCH');
    for (const value of [null, { code: 'PRIVATE' }, '[OE-API-HTTP-999]', '[PRIVATE_TOKEN]'])
        expect(apiDiagnosticCode(value)).toBe('');
});

it('CSVと保存失敗が同時に残っても明細は合わせて5件までにする', () => {
    const { classificationErrorGroups } = require('../objectExplorerLogic');
    const csv = [{ line: 2, message: '列数を確認' }];
    const failed = Array.from({ length: 6 }, (_, i) => ({ apiName: `F${i}`, label: `項目${i}`, message: '保存失敗' }));
    const [csvGroup, saveGroup] = classificationErrorGroups(csv, failed);
    expect(csvGroup.summary).toBe('全7件のうち先頭5件を表示しています。');
    expect(csvGroup.rows).toHaveLength(1);
    expect(saveGroup.rows.map((row) => row.key)).toEqual(['F0', 'F1', 'F2', 'F3']);
    expect(classificationErrorGroups([], failed)[0].rows).toHaveLength(5);
});

it.each(['=1', '  +2', '-2', '@a,"b"\nc', '＝1', '＋2', '－2', '＠a,"b"\nc', '　＝1', '\ttext', '\rtext', '\ntext'])(
    'CSVの数式開始文字を保護して元の文字列を保持する %j',
    (value) => {
        const data = { Name: { ...classifyData.Name, businessStatus: value, securityClassification: "'=literal" } };
        const edits = createClassifyEdits(data);
        const csv = classifyCsv('Account', fields, data, edits);
        expect(csv).toContain('"\'' + value.replace(/"/g, '""') + '"');
        expect(csv).toContain("''=literal");
        const parsed = readClassifyCsv(csv, 'Account', edits, options, data, fields);
        expect(parsed.errors).toEqual([]);
        expect(parsed.rows[0].draft).toMatchObject({ businessStatus: value, securityClassification: "'=literal" });
        expect(structureCsv([{ ...fields[1], description: value }], 'ja', 'Asia/Tokyo', data)).toContain(
            '"\'' + value.replace(/"/g, '""') + '"'
        );
    }
);

it('分類CSVで保護文字だけを長さから除外し、空白で上限を超える入力を拒否する', () => {
    const edits = createClassifyEdits(classifyData);
    const read = (label) =>
        readClassifyCsv(
            classifyCsv('Account', fields, classifyData, edits, label),
            'Account',
            edits,
            options,
            classifyData,
            fields
        );
    expect(read('=' + 'a'.repeat(4095)).errors).toEqual([]);
    expect(read('=' + 'a'.repeat(4096)).errors[0].message).toContain('長すぎ');
    expect(read(' '.repeat(4097)).errors[0].message).toContain('長すぎ');
});

it('分類の重複と順序だけの差を吸収し、未設定の単一選択は空文字にする', () => {
    expect(normalizeClassify({ complianceGroup: 'B;A;B;' })).toEqual({
        complianceGroup: 'A;B',
        securityClassification: '',
        businessStatus: ''
    });
});

it('候補にない現在の所有者だけを追加し元の一覧は維持する', () => {
    const owner = { value: '005', label: '担当者' };
    const ownerOptions = [{ value: '00G', label: '担当グループ' }];
    const combined = createOwnerOptions(ownerOptions, owner);
    expect(combined).toEqual([...ownerOptions, owner]);
    expect(createOwnerOptions(combined, owner)).toEqual(combined);
    expect(createOwnerOptions(ownerOptions, { value: '' })).toEqual(ownerOptions);
    expect(ownerOptions).toHaveLength(1);
});

it('データ型の絞り込みでは参照先と数値の桁数を除外する', () => {
    expect(fieldTypeGroup({ type: 'REFERENCE', typeLabel: '参照関係（取引先）' })).toBe('参照関係');
    expect(fieldTypeGroup({ type: 'DOUBLE', typeLabel: '数値(18, 2)' })).toBe('数値');
    expect(fieldTypeGroup({ type: 'ID' })).toBe('ID');
});

it('項目構造の行は元データ・言語・タイムゾーンが一致する場合だけ再利用する', () => {
    const structureFields = [{ type: 'ID', historyTracked: false }];
    const view = structureFieldView(structureFields, 'ja', 'Asia/Tokyo');
    expect(view.rows[0]).toMatchObject({ typeLabel: 'ID', historyUntracked: true, descriptionDisplay: '—' });
    expect(structureFieldView(structureFields, 'ja', 'Asia/Tokyo', view)).toBe(view);
    expect(structureFieldView([...structureFields], 'ja', 'Asia/Tokyo', view)).not.toBe(view);
    expect(structureFieldView(structureFields, 'en', 'Asia/Tokyo', view)).not.toBe(view);
    expect(structureFieldView(structureFields, 'ja', 'UTC', view)).not.toBe(view);
});
