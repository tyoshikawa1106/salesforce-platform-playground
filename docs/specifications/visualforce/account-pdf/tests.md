# 取引先情報PDFのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

有効な取引先の情報を PDF に表示し、識別子が不正な場合は安全なエラーを返す。

---

## テストコード一覧

| テストコード                                                                                                                     | 確認内容                                                                                                                                                   |
| -------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [accountPdfExport.test.js](../../../../force-app/main/default/lwc/accountPdfExport/__tests__/accountPdfExport.test.js)           | Visualforce の URL を生成して新しいタブで開く。レコード ID がない場合はエラーをトーストで表示する。                                                        |
| [accountPdfExportLogic.test.js](../../../../force-app/main/default/lwc/accountPdfExport/__tests__/accountPdfExportLogic.test.js) | accepts 15 and 18 character Account IDs。rejects missing malformed and non-Account IDs。                                                                   |
| [localError.test.js](../../../../force-app/main/default/lwc/accountPdfExport/__tests__/localError.test.js)                       | 画面固有の処理位置と例外の分類を維持する。                                                                                                                 |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)     | 例外名と Salesforce 応答から種類を判定し、本文や URL を除外してスタック位置を最大8件に絞る。同じ診断の更新を省略し、コンソールに出力しないことを確認する。 |
| [AccountPdfControllerTest.cls](../../../../force-app/main/default/classes/AccountPdfControllerTest.cls)                          | 公開メソッドの入力と応答                                                                                                                                   |
| [AccountPdfServiceTest.cls](../../../../force-app/main/default/classes/AccountPdfServiceTest.cls)                                | 業務処理の判定と実行結果                                                                                                                                   |
| [AccountPdfSelectorTest.cls](../../../../force-app/main/default/classes/AccountPdfSelectorTest.cls)                              | 対象レコードの取得条件                                                                                                                                     |
| [AccountPdfViewModelTest.cls](../../../../force-app/main/default/classes/AccountPdfViewModelTest.cls)                            | 帳票に表示する値の組み立て                                                                                                                                 |

---

## 主なテストケース

| 項目                                                                                                | 内容                                                                                                          |
| --------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| [AccountPdfControllerTest](../../../../force-app/main/default/classes/AccountPdfControllerTest.cls) | 正常な取引先、parameter未指定、不正ID、別SObject ID、不存在レコード、安全なエラー                             |
| [AccountPdfServiceTest](../../../../force-app/main/default/classes/AccountPdfServiceTest.cls)       | ID検証、空項目、住所改行、日本語、HTMLに見える文字列、説明の複数行                                            |
| [AccountPdfSelectorTest](../../../../force-app/main/default/classes/AccountPdfSelectorTest.cls)     | 利用者権限による出力項目取得、null、不存在レコード                                                            |
| [AccountPdfViewModelTest](../../../../force-app/main/default/classes/AccountPdfViewModelTest.cls)   | 空項目の代替表示                                                                                              |
| `accountPdfExport.test.js`                                                                          | URL生成、新しいタブ、IDエラー、二重実行防止、起動失敗Toast                                                    |
| `accountPdfExportLogic.test.js`                                                                     | 15桁・18桁の取引先ID判定とVisualforce URL encoding                                                            |
| 接続org                                                                                             | Lightningからの起動、日本語、空項目、長いURL、複数行と空行、改ページ、権限不足、PDFの表示・ダウンロード・印刷 |
