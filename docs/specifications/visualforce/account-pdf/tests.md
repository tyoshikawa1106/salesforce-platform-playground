# 取引先情報PDFのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

有効な取引先の情報を PDF に表示し、識別子が不正な場合は安全なエラーを返す。

---

## テストコード一覧

| テストコード                                                                                                                     | 確認内容                                                                               |
| -------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| [accountPdfExport.test.js](../../../../force-app/main/default/lwc/accountPdfExport/__tests__/accountPdfExport.test.js)           | 帳票の別タブ表示と ID 未指定時の通知                                                   |
| [accountPdfExportLogic.test.js](../../../../force-app/main/default/lwc/accountPdfExport/__tests__/accountPdfExportLogic.test.js) | 取引先 ID の形式と桁数                                                                 |
| [accountPdfExport/localError.test.js](../../../../force-app/main/default/lwc/accountPdfExport/__tests__/localError.test.js)      | 処理位置と例外の分類                                                                   |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)     | [共通処理](../../screen-and-report-components.md#共通処理のテスト)の診断情報と重複判定 |
| [AccountPdfControllerTest.cls](../../../../force-app/main/default/classes/AccountPdfControllerTest.cls)                          | URL の取引先情報の変換と ID 未指定時の表示                                             |
| [AccountPdfServiceTest.cls](../../../../force-app/main/default/classes/AccountPdfServiceTest.cls)                                | 取引先 ID の検証と空欄の代替表示                                                       |
| [AccountPdfSelectorTest.cls](../../../../force-app/main/default/classes/AccountPdfSelectorTest.cls)                              | 利用者権限での帳票項目の取得と該当なしの判定                                           |
| [AccountPdfViewModelTest.cls](../../../../force-app/main/default/classes/AccountPdfViewModelTest.cls)                            | 帳票の全項目に共通する空値表示                                                         |

---

## 主なテストケース

| 確認項目 | 条件                                                                           | 期待結果                                                                         |
| -------- | ------------------------------------------------------------------------------ | -------------------------------------------------------------------------------- |
| 出力     | 有効な取引先 ID を指定する                                                     | 利用者の権限で出力項目を取得し、PDF を表示する。                                 |
| 入力検証 | ID が未指定、不正、別のオブジェクトの ID、または存在しないレコードの ID である | 取引先情報を出力せず、安全なエラーを表示する。                                   |
| 整形     | 空項目、日本語、住所や説明の改行、HTML に見える文字列を含める                  | 空項目は代替表示にし、改行を保ち、文字列を HTML として解釈しない。               |
| 起動     | 15 桁または 18 桁の取引先 ID で連続して操作する                                | ID を検証し、エンコードした Visualforce URL を新しいタブで開く。二重起動を防ぐ。 |
| 失敗     | ID が無効、または URL 生成や `window.open` で例外が発生する                    | 起動を中止し、エラーをトーストで通知する。                                       |

`window.open` の戻り値は判定しない。ポップアップ制限などで例外が発生せずにタブが開かない場合、トーストは表示されない。

手動確認では、Lightning から PDF を開き、表示・ダウンロード・印刷を確認する。日本語、空項目、長い URL、複数行、空行、改ページの表示と、権限不足時の動作も確認する。
