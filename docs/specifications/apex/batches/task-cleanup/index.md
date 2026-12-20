# 保管期限を過ぎた未完了ToDoの削除

## 機能の用途

作成日がバッチ開始日の3暦年前の同日以前である未完了のToDoを通常削除する。削除したToDoはごみ箱に移動する。

---

## 対象メタデータ

| Apex本体                                                                                               | 役割                                                           | 対応テスト                                                                                                     |
| ------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| [TaskCleanupBatch](../../../../../force-app/main/default/classes/TaskCleanupBatch.cls)                 | 開始時に対象最終日を固定し、処理単位ごとに対象を再確認して削除 | [TaskCleanupBatchTest](../../../../../force-app/main/default/classes/TaskCleanupBatchTest.cls)                 |
| [TaskCleanupBatchService](../../../../../force-app/main/default/classes/TaskCleanupBatchService.cls)   | 対象最終日の翌日0時の算出                                      | [TaskCleanupBatchServiceTest](../../../../../force-app/main/default/classes/TaskCleanupBatchServiceTest.cls)   |
| [TaskCleanupBatchSelector](../../../../../force-app/main/default/classes/TaskCleanupBatchSelector.cls) | 開始時の候補検索と削除直前の照会・ロック                       | [TaskCleanupBatchSelectorTest](../../../../../force-app/main/default/classes/TaskCleanupBatchSelectorTest.cls) |

---

## アクセスするデータ・項目

対象は標準の `Task`。期限は実行ユーザーのタイムゾーンでの作成日（`CreatedDate`）、完了状態は組織の状況値に対応した `IsClosed` で判定する。開始時に次のクエリで候補を取得。

```sql
SELECT
     Id
FROM
    Task
WHERE
    CreatedDate <: cutoffExclusive
AND
    IsClosed = false
AND
    IsRecurrence = false
WITH USER_MODE
```

繰り返しToDoのシリーズ親を削除すると、完了済みの回も連動削除されるため、親を保護する。個々の回は各レコードの作成日と完了状態で判定する。[Salesforce の Task オブジェクト仕様](https://developer.salesforce.com/docs/platform/object-reference/references/standard-objects/object-task.html)

---

## 起動条件・入力

### 権限・実行条件

| 起動方法       | 条件・動作                                                                                                     |
| -------------- | -------------------------------------------------------------------------------------------------------------- |
| 定期実行       | [未完了ToDo削除の定期実行](../../schedulers/task-cleanup/index.md)から毎日起動                                 |
| 手動実行       | 開発者コンソールで [batch-execute.apex](../../../../../scripts/apex/batch/batch-execute.apex) の内容を匿名実行 |
| 手動実行の制限 | `Organization.IsSandbox` が false なら登録前に停止。Sandbox・Scratch Org でのみ実行                            |
| 実行結果       | `Database.executeBatch` で最大 200 件ずつ処理。**対象の ToDo を実際に削除する**。進捗は［Apex ジョブ］で確認   |

### 削除対象

| 入力条件                                                                                                                   |
| -------------------------------------------------------------------------------------------------------------------------- |
| 開始日の3暦年前の同日を終日含めるため、実行ユーザーのタイムゾーンでその翌日の0時を求め、これより前に作成されたToDoが対象。 |
| 例えば12月3日の午前3時に開始した場合も、3年前の12月3日深夜に作成されたToDoまで含める。                                     |
| 実行者の共有範囲と項目参照権限で抽出し、削除にも実行者の権限を適用。                                                       |

---

## エラー判定

権限不足、ロック取得失敗、削除エラーなどは標準のApexジョブに記録される。削除に失敗した処理単位は全件ロールバックされる。次の日次実行で、その時点でも条件を満たすレコードを再び抽出する。

---

## 処理詳細

| 手順 | 操作・確認内容                                                                                                                     |
| ---- | ---------------------------------------------------------------------------------------------------------------------------------- |
| 1    | バッチ開始時に対象最終日の翌日0時を一度だけ確定し、候補のIDを抽出する。                                                            |
| 2    | 処理単位ごとに、同じ検索条件に `Id IN :scope` と `FOR UPDATE` を加えて再照会する。開始後に完了したToDoはこの段階で対象から外れる。 |
| 3    | ロックした対象をユーザーモードで通常削除する。対象が0件の場合はデータを変更せず終了する。                                          |

[テストコードと確認内容](tests.md)

### 制約・注意事項

- バッチを直接起動した場合も、Sandbox区分が真でなければ候補取得前に拒否する。各処理単位でも組織区分を再確認し、対象外なら削除しない。

### 既知の差異・確認事項

差異なし。[Issue #1114](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/1114)、[Issue #1127](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/1127)、[Issue #1133](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/1133)、[PR #1298](https://github.com/tyoshikawa1106/salesforce-platform-playground/pull/1298) と照合し、3 暦年前の同日を含む抽出、完了状態の再確認、ユーザーモードでの通常削除を確認した。

| 実装と影響                                                                        | 運用時の確認事項           |
| --------------------------------------------------------------------------------- | -------------------------- |
| 作成日から 3 暦年を基準に未完了 ToDo を通常削除。繰り返しのシリーズ親は削除対象外 | 導入先の保管期限と削除対象 |
