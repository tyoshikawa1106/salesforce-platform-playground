# 保管期限を過ぎた未完了ToDoの削除

## 機能の用途

毎日、作成日がバッチ開始日の3暦年前の同日以前である未完了のToDoを通常削除します。削除したToDoはごみ箱に移動します。

## 対象メタデータ

| Apex本体                                                                                               | 役割                                                           | 対応テスト                                                                                                     |
| ------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| [TaskCleanupBatch](../../../../../force-app/main/default/classes/TaskCleanupBatch.cls)                 | 開始時に対象最終日を固定し、処理単位ごとに対象を再確認して削除 | [TaskCleanupBatchTest](../../../../../force-app/main/default/classes/TaskCleanupBatchTest.cls)                 |
| [TaskCleanupBatchService](../../../../../force-app/main/default/classes/TaskCleanupBatchService.cls)   | 対象最終日の翌日0時の算出                                      | [TaskCleanupBatchServiceTest](../../../../../force-app/main/default/classes/TaskCleanupBatchServiceTest.cls)   |
| [TaskCleanupBatchSelector](../../../../../force-app/main/default/classes/TaskCleanupBatchSelector.cls) | 開始時の候補検索と削除直前の照会・ロック                       | [TaskCleanupBatchSelectorTest](../../../../../force-app/main/default/classes/TaskCleanupBatchSelectorTest.cls) |

## アクセスするデータ・項目

対象は標準の `Task` です。期限は実行ユーザーのタイムゾーンでの作成日（`CreatedDate`）、完了状態は組織の状況値に対応した `IsClosed` で判定します。開始時に次のクエリで候補を取得します。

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

繰り返しToDoのシリーズ親を削除すると、完了済みの回も連動削除されるため、親を保護します。個々の回は各レコードの作成日と完了状態で判定します。[Salesforce の Task オブジェクト仕様](https://developer.salesforce.com/docs/platform/object-reference/references/standard-objects/object-task.html)

## 起動条件・入力

[未完了ToDo削除の定期実行](../../schedulers/task-cleanup/index.md)から起動します。開始日の3暦年前の同日を終日含めるため、実行ユーザーのタイムゾーンでその翌日の0時を求め、これより前に作成されたToDoを対象とします。例えば12月3日の午前3時に開始した場合も、3年前の12月3日深夜に作成されたToDoまで含めます。実行者の共有範囲と項目参照権限で抽出し、削除にも実行者の権限を適用します。

## エラー判定

権限不足、ロック取得失敗、削除エラーなどは標準のApexジョブに記録されます。削除に失敗した処理単位は全件ロールバックされます。次の日次実行で、その時点でも条件を満たすレコードを再び抽出します。

## 処理詳細

1. バッチ開始時に対象最終日の翌日0時を一度だけ確定し、候補のIDを抽出します。
2. 処理単位ごとに、同じ検索条件に `Id IN :scope` と `FOR UPDATE` を加えて再照会します。開始後に完了したToDoはこの段階で対象から外れます。
3. ロックした対象をユーザーモードで通常削除します。対象が0件の場合はデータを変更せず終了します。

[テストコードと確認内容](tests.md)
