# テストデータ一括削除画面のテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

組織、権限、確認操作を検証し、全対象の残件数を確認できるまで完了と判定しない。

---

## テストコード一覧

| テストコード                                                                                                                 | 確認内容                                                                               |
| ---------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js) | [共通処理](../../screen-and-report-components.md#共通処理のテスト)の診断情報と重複判定 |
| [testDataDelete/localError.test.js](../../../../force-app/main/default/lwc/testDataDelete/__tests__/localError.test.js)      | 処理位置と例外の分類                                                                   |
| [testDataDelete.test.js](../../../../force-app/main/default/lwc/testDataDelete/__tests__/testDataDelete.test.js)             | 削除終了後の残件数に基づく再実行判定                                                   |
| [testDataDeleteLogic.test.js](../../../../force-app/main/default/lwc/testDataDelete/__tests__/testDataDeleteLogic.test.js)   | 残件数の未取得と 0 件の区別                                                            |
| [TestDataDeleteControllerTest.cls](../../../../force-app/main/default/classes/TestDataDeleteControllerTest.cls)              | 確認後の環境判定、重複起動の防止、削除状況の取得                                       |
| [TestDataDeleteServiceTest.cls](../../../../force-app/main/default/classes/TestDataDeleteServiceTest.cls)                    | 固定計画外の指定、未確認の要求、重複起動の拒否                                         |
| [TestDataDeleteSelectorTest.cls](../../../../force-app/main/default/classes/TestDataDeleteSelectorTest.cls)                  | ジョブ ID 未指定時の照会抑止と対象別の残件数                                           |
| [TestDataDeleteBatchTest.cls](../../../../force-app/main/default/classes/TestDataDeleteBatchTest.cls)                        | 後続ジョブの登録条件と最終段階の通知回数                                               |
| [TestDataDeleteBatchSelectorTest.cls](../../../../force-app/main/default/classes/TestDataDeleteBatchSelectorTest.cls)        | 削除段階別の検索条件と対象がない場合の空カーソル                                       |
| [TestDataDeleteBatchServiceTest.cls](../../../../force-app/main/default/classes/TestDataDeleteBatchServiceTest.cls)          | 段階間の件数の引き継ぎと完了・途中停止の通知                                           |
| [TestDataDeleteBatchWrapperTest.cls](../../../../force-app/main/default/classes/TestDataDeleteBatchWrapperTest.cls)          | 子から親への削除順序、除外対象、コピーした集計状態の独立性                             |
| [TestDataDeleteWrapperTest.cls](../../../../force-app/main/default/classes/TestDataDeleteWrapperTest.cls)                    | 未受付時の画面応答                                                                     |

---

## 主なテストケース

| 確認項目 | 条件                                                     | 期待結果                                           |
| -------- | -------------------------------------------------------- | -------------------------------------------------- |
| 受付拒否 | 対象外の組織、実効権限不足、または未確認の状態で要求する | ジョブを登録しない。                               |
| 重複起動 | 正常に受け付けた後に再度要求する                         | 最初のジョブだけが実行対象になる。                 |
| 計画作成 | 全ファイルの照会権限がない                               | 権限に応じて削除計画を作成する。                   |
| 進捗取得 | ジョブ ID を省略する                                     | ジョブを照会しない。指定時は他のジョブと区別する。 |
| 残件数   | 削除済みのレコードがある                                 | 削除済みを除外し、未確認と 0 件を区別する。        |
| 画面操作 | 確認を取り消す、または残件数の照会中に削除が終了する     | 意図しない再実行を防ぐ。                           |

受付応答が失われた場合は、再照会の成功時と失敗時のどちらも画面を開き直す案内が残り、再実行できないことを確認する。

権限エラー、通信失敗、受付結果が不明な場合の全体表示とアクセシビリティも確認する。
