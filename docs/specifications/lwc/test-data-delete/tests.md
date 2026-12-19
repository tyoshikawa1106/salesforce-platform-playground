# テストデータ一括削除画面のテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

組織、権限、確認操作を検証し、全対象の残件数を確認できるまで完了と判定しない。

---

## テストコード一覧

| テストコード                                                                                                                 | 確認内容                                                                                                                                                   |
| ---------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js) | 例外名と Salesforce 応答から種類を判定し、本文や URL を除外してスタック位置を最大8件に絞る。同じ診断の更新を省略し、コンソールに出力しないことを確認する。 |
| [localError.test.js](../../../../force-app/main/default/lwc/testDataDelete/__tests__/localError.test.js)                     | 画面固有の処理位置と例外の分類を維持する。                                                                                                                 |
| [testDataDelete.test.js](../../../../force-app/main/default/lwc/testDataDelete/__tests__/testDataDelete.test.js)             | 再接続前の確認が成立しても送信せず、新しい確認のロックを維持する。送信後の再接続では受付結果を待ち、削除を二重に開始しない。                               |
| [testDataDeleteLogic.test.js](../../../../force-app/main/default/lwc/testDataDelete/__tests__/testDataDeleteLogic.test.js)   | 未取得をゼロ件と扱わない。全対象を確認してから実行を許可する。                                                                                             |
| [TestDataDeleteControllerTest.cls](../../../../force-app/main/default/classes/TestDataDeleteControllerTest.cls)              | 公開メソッドの入力と応答                                                                                                                                   |
| [TestDataDeleteServiceTest.cls](../../../../force-app/main/default/classes/TestDataDeleteServiceTest.cls)                    | 業務処理の判定と実行結果                                                                                                                                   |
| [TestDataDeleteSelectorTest.cls](../../../../force-app/main/default/classes/TestDataDeleteSelectorTest.cls)                  | 対象レコードの取得条件                                                                                                                                     |

---

## 主なテストケース

| 項目                                                                                                        | 内容                                                                                                                 |
| ----------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| [TestDataDeleteControllerTest](../../../../force-app/main/default/classes/TestDataDeleteControllerTest.cls) | 組織区分による受付と拒否時のジョブ未登録、実効権限による拒否、確認なしの拒否、正規受付、重複起動、指定ジョブの取得。 |
| [TestDataDeleteServiceTest](../../../../force-app/main/default/classes/TestDataDeleteServiceTest.cls)       | 対象外照会、全ファイル照会権限なしでの計画生成、実行環境。                                                           |
| [TestDataDeleteSelectorTest](../../../../force-app/main/default/classes/TestDataDeleteSelectorTest.cls)     | 削除済みを除く件数、未指定IDの検索抑止。                                                                             |
| `testDataDelete.test.js`                                                                                    | 確認キャンセル、残件数照会中の削除終了と再実行の抑止、二重起動、権限・通信失敗、受付不明、アクセシビリティ。         |
| `testDataDeleteLogic.test.js`                                                                               | 未確認とゼロ件の区別、別ジョブとの混同防止、全体状態。                                                               |
