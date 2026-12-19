# テストデータ削除バッチのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

対象がない段階ではレコードを取得せず、削除の進行状況と結果を集計する。

---

## テストコード一覧

| テストコード                                                                                                             | 確認内容                 |
| ------------------------------------------------------------------------------------------------------------------------ | ------------------------ |
| [TestDataDeleteBatchSelectorTest.cls](../../../../../force-app/main/default/classes/TestDataDeleteBatchSelectorTest.cls) | 対象レコードの取得条件   |
| [TestDataDeleteBatchServiceTest.cls](../../../../../force-app/main/default/classes/TestDataDeleteBatchServiceTest.cls)   | 業務処理の判定と実行結果 |
| [TestDataDeleteBatchTest.cls](../../../../../force-app/main/default/classes/TestDataDeleteBatchTest.cls)                 | バッチの起動と処理結果   |
| [TestDataDeleteBatchWrapperTest.cls](../../../../../force-app/main/default/classes/TestDataDeleteBatchWrapperTest.cls)   | 応答データの初期値と変換 |
| [TestDataDeleteServiceTest.cls](../../../../../force-app/main/default/classes/TestDataDeleteServiceTest.cls)             | 業務処理の判定と実行結果 |

---

## 主なテストケース

任意オブジェクトが存在しないステージでは、取引先が登録済みでもSelectorから空のQueryLocatorが返ることを確認する。

| 項目                              | 内容                                                                                                                                                                                 |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `TestDataDeleteBatchTest`         | 単一スコープの一括削除、分割境界をまたぐ直接呼び出しによる集計維持、次バッチの登録、子の残存による停止、不正計画の拒否。型が混在する場合に全件を保持し、正しい対象だけなら削除する。 |
| `TestDataDeleteBatchServiceTest`  | 本番・権限拒否、部分失敗、未処理例外、残存、新しい対象への状態遷移。                                                                                                                 |
| `TestDataDeleteBatchSelectorTest` | 全対象のクエリ、ごみ箱除外、標準価格とカスタム価格の段階別の照合。                                                                                                                   |
| `TestDataDeleteBatchWrapperTest`  | 依存順序と対象外オブジェクトの保護。                                                                                                                                                 |
