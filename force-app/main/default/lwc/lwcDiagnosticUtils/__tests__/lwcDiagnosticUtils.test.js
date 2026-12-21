import { createDiagnosticDetails, shouldUpdateDiagnostic } from 'c/lwcDiagnosticUtils';

describe('LWC診断情報の整形と状態更新判定', () => {
    let output;

    beforeEach(() => {
        output = jest.spyOn(console, 'error').mockImplementation(() => {});
    });

    afterEach(() => {
        output.mockRestore();
    });

    it('本文・接続先・端末パスを除き、フレームの重複と件数を制限する', () => {
        const stack =
            'TypeError: PRIVATE_VALUE\n' +
            Array.from(
                { length: 12 },
                (_, index) => `at https://private.example/path/file${index}.js:${index + 1}:2`
            ).join('\n');
        const result = createDiagnosticDetails('sample.js', { name: 'TypeError', stack }, 'load', 'render');

        expect(result.location).toBe('sample.js / load / render');
        expect(result.errorType).toBe('TypeError');
        expect(result.frames).toHaveLength(8);
        expect(result.frames[0]).toBe('file0.js:1:2');
        expect(JSON.stringify(result)).not.toMatch(/PRIVATE_VALUE|https:|private.example/);
        expect(output).not.toHaveBeenCalled();
    });

    it('スタックが欠落しても呼び出し元の種類と固定位置を維持する', () => {
        const result = createDiagnosticDetails('sample.js', { body: {}, stack: null }, 'load', 'api');

        expect(result).toEqual({ location: 'sample.js / load / api', errorType: 'SalesforceError', frames: [] });
    });

    it.each([
        [new TypeError(), 'TypeError'],
        [{ name: 'RangeError', body: {} }, 'RangeError'],
        [{ name: 'PRIVATE_VALUE', body: { message: 'PRIVATE_MESSAGE' } }, 'SalesforceError'],
        [{ name: 'PRIVATE_VALUE' }, 'Error'],
        [null, 'Error']
    ])('例外名とSalesforce応答から表示用の種別を判定する: %p', (error, expected) => {
        const details = createDiagnosticDetails('sample.js', error, 'load', 'render');

        expect(details.errorType).toBe(expected);
        expect(JSON.stringify(details)).not.toContain('PRIVATE');
        expect(output).not.toHaveBeenCalled();
    });

    it('同じフレームを最初の出現順で一度だけ記録する', () => {
        const result = createDiagnosticDetails(
            'sample.js',
            { stack: 'Error\n at first.js:1:2\n at first.js:1:2\n at next.mjs:3:4' },
            'load',
            'render'
        );

        expect(result.frames).toEqual(['first.js:1:2', 'next.mjs:3:4']);
    });

    it('新規の診断状態を許可し、コンソールへ出力しない', () => {
        const details = Object.freeze({
            location: 'sample.js / load / api',
            errorType: 'SalesforceError',
            frames: Object.freeze([]),
            code: 'PUBLIC-CODE',
            message: 'PRIVATE_MESSAGE',
            body: 'PRIVATE_RESPONSE'
        });

        expect(shouldUpdateDiagnostic(undefined, details)).toBe(true);
        expect(output).not.toHaveBeenCalled();
    });

    it('同じ診断なら更新を省略し、画面が持つ状態も書き換えない', () => {
        const previous = Object.freeze({
            location: 'sample.js / load / render',
            errorType: 'Error',
            frames: Object.freeze(['first.js:1:2'])
        });

        expect(shouldUpdateDiagnostic(previous, { ...previous, frames: ['first.js:1:2'] })).toBe(false);
        expect(output).not.toHaveBeenCalled();
        expect(previous.frames).toEqual(['first.js:1:2']);
    });

    it.each([
        { code: 'PUBLIC-CODE' },
        { message: '別の公開案内' },
        { frames: ['next.js:3:4'] },
        { location: 'sample.js / save / api' },
        { errorType: 'TypeError' }
    ])('種類・処理位置・コード・公開案内が変わった診断を省略しない: %p', (change) => {
        const previous = { location: 'sample.js / load / api', errorType: 'Error', frames: [] };

        expect(shouldUpdateDiagnostic(previous, { ...previous, ...change })).toBe(true);
        expect(output).not.toHaveBeenCalled();
    });
});
