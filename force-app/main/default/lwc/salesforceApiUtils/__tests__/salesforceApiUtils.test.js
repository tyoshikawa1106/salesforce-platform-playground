import {
    getApexMessage,
    getErrorMessages,
    errorNoticePreview,
    errorNoticeText,
    multipleErrorLines,
    reduceErrors,
    scrollToScreenStart
} from 'c/salesforceApiUtils';

describe('Salesforce API応答のメッセージ整形', () => {
    it('ApexとUI APIの異なる応答形式を入力順で表示する', () => {
        const errors = [
            { body: { message: 'Apexの公開案内' } },
            { body: [{ message: '項目の拒否' }, { message: 'レコードの拒否' }] }
        ];

        expect(getErrorMessages(errors, '代替案内')).toEqual(['Apexの公開案内', '項目の拒否', 'レコードの拒否']);
        expect(reduceErrors(errors, '代替案内')).toBe('Apexの公開案内\n項目の拒否\nレコードの拒否');
    });

    it('応答がない場合の既存メッセージと代替文言の優先順位を維持する', () => {
        expect(reduceErrors(new Error('通信失敗'), '代替案内')).toBe('代替案内');
        expect(reduceErrors({}, '代替案内')).toBe('代替案内');
        expect(reduceErrors({ body: { message: '' }, message: '外側の案内' }, '代替案内')).toBe('');
        expect(reduceErrors({ body: { message: 'APIの案内' }, message: '外側の案内' }, '代替案内')).toBe('APIの案内');
    });

    it('欠落した要素を追加の案内へ置換せず、空の結果を維持する', () => {
        expect(getErrorMessages(null, '代替案内')).toEqual([]);
        expect(reduceErrors(undefined, '代替案内')).toBe('');
        expect(reduceErrors([], '代替案内')).toBe('');
        expect(reduceErrors([null, { body: { message: '有効な案内' } }, undefined], '代替案内')).toBe('有効な案内');
    });

    it('未処理の例外詳細を隠し、処理済みの業務エラーは表示する', () => {
        expect(getApexMessage({ body: { message: '' } }, '取得失敗')).toBe('取得失敗');
        expect(reduceErrors({ body: { exceptionType: 'System.QueryException', message: 'query' } }, '取得失敗')).toBe(
            '取得失敗'
        );
        expect(reduceErrors({ body: { stackTrace: 'Apex', message: 'internal' } }, '取得失敗')).toBe('取得失敗');
        expect(
            reduceErrors(
                { body: { exceptionType: 'System.AuraHandledException', message: '対象月を確認してください。' } },
                '取得失敗'
            )
        ).toBe('対象月を確認してください。');
    });

    it('複数行は同じ理由をまとめ、単一行は通常の本文にする', () => {
        expect(multipleErrorLines('確認してください')).toBeUndefined();
        expect(multipleErrorLines('権限を確認\r\n権限を確認')).toEqual(['権限を確認']);
        expect(multipleErrorLines(' 入力を確認 \n\n権限を確認')).toEqual(['入力を確認', '権限を確認']);
    });

    it('重複を除いた6件以上の理由を5件と総件数にまとめる', () => {
        const reasons = ['理由1', '理由2', '理由3', '理由4', '理由5', '理由6'];
        const message = [...reasons, reasons[0]].join('\n');
        expect(errorNoticePreview(message)).toEqual({
            reasons: reasons.slice(0, 5),
            summary: '全6件のうち先頭5件を表示しています。'
        });
        expect(errorNoticePreview(reasons.slice(0, 5).join('\n')).summary).toBe('');
        expect(errorNoticeText(message).split('\n')).toEqual([
            '全6件のうち先頭5件を表示しています。',
            ...reasons.slice(0, 5)
        ]);
        expect(errorNoticePreview(message, Infinity)).toEqual({ reasons, summary: '' });
    });

    it('項目・レコード両方の修正理由を初出順で返す', () => {
        const error = {
            body: {
                message: '保存失敗',
                output: {
                    errors: [{ message: '条件を確認' }],
                    fieldErrors: {
                        Name: [
                            { fieldLabel: '名前', message: '必須です' },
                            { fieldLabel: '名前', message: '必須です' }
                        ]
                    }
                }
            }
        };
        expect(getErrorMessages(error, '再試行')).toEqual(['条件を確認', '名前：必須です']);
        expect(getApexMessage(new TypeError('internal'), '再試行')).toBe('再試行');
        expect(getApexMessage({ status: 503, body: { message: 'private' } }, '再試行')).toBe('再試行');
    });

    it('入力の応答情報を書き換えない', () => {
        const body = Object.freeze({ message: 'APIの案内' });
        const response = Object.freeze({ body });

        expect(reduceErrors(response, '代替案内')).toBe('APIの案内');
        expect(response.body).toBe(body);
    });
});

describe('保存時の先頭へのスクロール', () => {
    it.each([
        [false, 'smooth'],
        [true, 'instant']
    ])('動きを減らす設定 %s を尊重する', (matches, behavior) => {
        const original = window.matchMedia;
        const start = document.createElement('main');
        start.scrollIntoView = jest.fn();
        try {
            window.matchMedia = jest.fn().mockReturnValue({ matches });
            scrollToScreenStart(start);
            expect(window.matchMedia).toHaveBeenCalledWith('(prefers-reduced-motion: reduce)');
            expect(start.scrollIntoView).toHaveBeenCalledWith({ block: 'start', inline: 'nearest', behavior });
        } finally {
            if (original) window.matchMedia = original;
            else delete window.matchMedia;
        }
    });
});
