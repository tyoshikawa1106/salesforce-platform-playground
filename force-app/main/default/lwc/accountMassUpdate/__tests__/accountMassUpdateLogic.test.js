import { applyEdit, buildRows, buildSaveRequest, retainFailedChanges, validateSearch } from '../accountMassUpdateLogic';

const record = {
    Id: '001000000000001AAA',
    Name: 'テスト法人',
    OwnerId: '005000000000001AAA',
    Industry: 'Technology',
    Type: null,
    Rating: 'Hot',
    LastModifiedDate: '2026-09-24T00:00:00.000Z'
};

describe('取引先一括更新の画面ロジック', () => {
    it.each(['Industry', 'Type', 'Rating'])('%sの候補外の保存値に戻しても他の編集は保持する', (field) => {
        const original = { ...record, [field]: 'Legacy', RecordTypeId: 'custom' };
        const picklists = { custom: { [field]: { values: [{ label: '有効', value: 'Active' }] } } };
        const other = { [record.Id]: { OwnerId: '005000000000002AAA' } };
        for (const value of ['Active', '']) {
            const changes = applyEdit([original], other, record.Id, field, value);
            const [row] = buildRows([original], changes, {}, [field], picklists, false);
            const key = field.toLowerCase();
            expect(row[key + 'Value']).toBe(value);
            expect(row[key + 'Options'].map((option) => option.value)).toEqual(['', 'Active', 'Legacy']);

            const restored = applyEdit([original], changes, record.Id, field, 'Legacy');
            expect(restored).toEqual(other);
            expect(buildSaveRequest([original], restored).changes).toEqual([{ Id: record.Id, ...other[record.Id] }]);
        }
    });

    it.each([null, '012000000000000AAA'])('レコードタイプが%sの既存行にはMasterの候補を使う', (recordTypeId) => {
        const masterValues = [{ label: '低', value: 'Cold' }];
        const customValues = [{ label: '高', value: 'Hot' }];
        const records = [
            { ...record, RecordTypeId: recordTypeId, Rating: null },
            { ...record, Id: '001000000000002AAA', RecordTypeId: '012000000000001AAA', Rating: null }
        ];
        const rows = buildRows(
            records,
            {},
            {},
            ['Rating'],
            {
                '012000000000000AAA': { Rating: { values: masterValues } },
                '012000000000001AAA': { Rating: { values: customValues } }
            },
            false
        );
        expect(rows[0].ratingOptions).toEqual([{ label: '-- なし --', value: '' }, ...masterValues]);
        expect(rows[1].ratingOptions).toEqual([{ label: '-- なし --', value: '' }, ...customValues]);
        expect(rows.every((row) => !row.ratingDisabled)).toBe(true);
    });

    it('元の値へ戻すと変更行を解除し、クリア要求はnullで保持する', () => {
        const changed = applyEdit([record], {}, record.Id, 'Rating', 'Cold');
        expect(changed[record.Id]).toEqual({ Rating: 'Cold' });
        expect(applyEdit([record], changed, record.Id, 'Rating', 'Hot')).toEqual({});
        expect(applyEdit([record], {}, record.Id, 'Industry', '')[record.Id]).toEqual({ Industry: null });
        expect(applyEdit([record], {}, record.Id, 'Name', '変更禁止')).toEqual({});
    });
    it('変更項目と元の日時だけを送信する', () => {
        expect(buildSaveRequest([record], { [record.Id]: { Rating: 'Cold', Industry: null } })).toEqual({
            changes: [{ Id: record.Id, Industry: null, Rating: 'Cold' }],
            versions: { [record.Id]: record.LastModifiedDate }
        });
    });
    it('所有者クリアと201件以上を拒否する', () => {
        expect(() => buildSaveRequest([record], { [record.Id]: { OwnerId: null } })).toThrow('所有者');
        const changes = Object.fromEntries(Array.from({ length: 201 }, (_, i) => [String(i), { Rating: 'Cold' }]));
        expect(() => buildSaveRequest([], changes)).toThrow('200');
    });
    it('成功行だけを除き失敗行の値を保持する', () => {
        expect(retainFailedChanges({ a: { Rating: 'Hot' }, b: { Rating: null } }, ['a'])).toEqual({
            b: { Rating: null }
        });
    });
    it('終了日当日や片側だけの日付は許可し、逆転を拒否する', () => {
        expect(validateSearch({ startDate: '2026-09-24', endDate: '2026-09-24' })).toBe('');
        expect(validateSearch({ startDate: '2026-09-24' })).toBe('');
        expect(validateSearch({ startDate: '2026-09-25', endDate: '2026-09-24' })).toBe(
            '「作成日 FROM」には「作成日 TO」以前の日付を指定してください。'
        );
    });
    it('行の変更表示・エラー・権限とレコードタイプ別選択肢を合成する', () => {
        const rows = buildRows(
            [record],
            { [record.Id]: { Rating: 'Cold' } },
            { [record.Id]: '競合' },
            ['Rating'],
            { '012000000000000AAA': { Rating: { values: [{ label: '低', value: 'Cold' }] } } },
            false
        );
        expect(rows[0]).toMatchObject({
            rowClass: 'c-row-changed',
            status: '変更あり',
            error: '競合',
            ratingValue: 'Cold',
            ownerDisabled: true,
            ratingDisabled: false
        });
        expect(rows[0].ratingOptions).toContainEqual({ label: '低', value: 'Cold' });
        expect(buildRows([record], {}, {}, ['Rating'], {}, false)[0].ratingDisabled).toBe(true);
    });
});
