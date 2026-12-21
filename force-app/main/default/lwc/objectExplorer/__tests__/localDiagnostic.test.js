import { clientErrorDetails, safeClientDiagnostic } from '../objectExplorerLogic';
it.each([
    'PRIVATE',
    'toString',
    '__proto__',
    null,
    {
        /**
         * 文字列変換時の動作を再現する
         */
        toString() {
            throw new Error('must not coerce');
        }
    }
])('未知コードを固定理由に置き換える: %p', (code) => {
    expect(safeClientDiagnostic(code).code).toBe('OE-JS-UNEXPECTED');
});

it('画面固有の処理位置と共通の例外分類を確認する', () => {
    expect(clientErrorDetails(new TypeError(), 'load', 'render')).toMatchObject({
        location: 'objectExplorer.js / load / render',
        errorType: 'TypeError'
    });
    expect(clientErrorDetails({ body: {} }, 'load', 'api').errorType).toBe('SalesforceError');
});
