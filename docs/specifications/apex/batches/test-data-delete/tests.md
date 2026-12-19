# テストデータ削除バッチのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

対象がない段階ではレコードを取得せず、削除の進行状況と結果を集計する。

---

## テストコード一覧

| テストコード                                                                                                             | 確認内容                                                   |
| ------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------- |
| [TestDataDeleteBatchSelectorTest.cls](../../../../../force-app/main/default/classes/TestDataDeleteBatchSelectorTest.cls) | 削除段階別の検索条件と対象がない場合の空カーソル           |
| [TestDataDeleteBatchServiceTest.cls](../../../../../force-app/main/default/classes/TestDataDeleteBatchServiceTest.cls)   | 段階間の件数の引き継ぎと完了・途中停止の通知               |
| [TestDataDeleteBatchTest.cls](../../../../../force-app/main/default/classes/TestDataDeleteBatchTest.cls)                 | 後続ジョブの登録条件と最終段階の通知回数                   |
| [TestDataDeleteBatchWrapperTest.cls](../../../../../force-app/main/default/classes/TestDataDeleteBatchWrapperTest.cls)   | 子から親への削除順序、除外対象、コピーした集計状態の独立性 |
| [TestDataDeleteServiceTest.cls](../../../../../force-app/main/default/classes/TestDataDeleteServiceTest.cls)             | 固定計画外の指定、未確認の要求、重複起動の拒否             |

---

## 主なテストケース

| 確認項目 | 条件                                       | 期待結果                                                      |
| -------- | ------------------------------------------ | ------------------------------------------------------------- |
| 削除順序 | 削除計画を作成する                         | 明細を親より先に削除し、Account を最後に処理する。            |
| 除外対象 | 計画の対象一覧を取得する                   | User、PermissionSet、Pricebook2 を含まない。                  |
| 集計状態 | コピー先のエラーコードと対象一覧を空にする | コピー元にはエラーコードが 1 件残り、対象一覧も空にならない。 |

任意オブジェクトが存在しないステージでは、取引先が登録済みでもSelectorから空のQueryLocatorが返ることを確認する。

| 項目                              | 内容                                                                                                                                                                                 |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `TestDataDeleteBatchTest`         | 単一スコープの一括削除、分割境界をまたぐ直接呼び出しによる集計維持、次バッチの登録、子の残存による停止、不正計画の拒否。型が混在する場合に全件を保持し、正しい対象だけなら削除する。 |
| `TestDataDeleteBatchServiceTest`  | 本番・権限拒否、部分失敗、未処理例外、残存、新しい対象への状態遷移。                                                                                                                 |
| `TestDataDeleteBatchSelectorTest` | 全対象のクエリ、ごみ箱除外、標準価格とカスタム価格の段階別の照合。                                                                                                                   |
| `TestDataDeleteBatchWrapperTest`  | 依存順序と対象外オブジェクトの保護。                                                                                                                                                 |
