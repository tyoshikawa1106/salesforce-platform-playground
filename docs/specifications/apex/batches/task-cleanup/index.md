# 保管期限を過ぎた未完了ToDoの削除

## 機能の用途

毎日、作成から3年経過した未完了のToDoを通常削除します。削除したToDoはごみ箱に移動します。

## 対象メタデータ

| Apex本体                                                                                               | 役割                                                                   | 対応テスト                                                                                                     |
| ------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| [TaskCleanupBatch](../../../../../force-app/main/default/classes/TaskCleanupBatch.cls)                 | 実行環境・権限から削除範囲を決定し、処理単位ごとに候補を再確認して削除 | [TaskCleanupBatchTest](../../../../../force-app/main/default/classes/TaskCleanupBatchTest.cls)                 |
| [TaskCleanupBatchService](../../../../../force-app/main/default/classes/TaskCleanupBatchService.cls)   | 基準日時の算出                                                         | [TaskCleanupBatchServiceTest](../../../../../force-app/main/default/classes/TaskCleanupBatchServiceTest.cls)   |
| [TaskCleanupBatchSelector](../../../../../force-app/main/default/classes/TaskCleanupBatchSelector.cls) | 実効権限の取得、ユーザーモードでの候補検索と削除直前の照会・ロック     | [TaskCleanupBatchSelectorTest](../../../../../force-app/main/default/classes/TaskCleanupBatchSelectorTest.cls) |

## アクセスするデータ・項目

対象は標準の `Task` です。期限は作成日時（`CreatedDate`）、完了状態は組織の状況値に対応した `IsClosed` で判定します。開始時の候補抽出には次の条件を使います。ユーザー権限で検索する場合のクエリを示します。

```sql
SELECT
     Id
FROM
    Task
WHERE
    CreatedDate <=: cutoff
AND
    IsClosed = false
AND
    IsRecurrence = false
WITH USER_MODE
```

繰り返しToDoのシリーズ親を削除すると、完了済みの回も連動削除されるため、親を保護します。個々の回は各レコードの作成日時と完了状態で判定します。[Salesforce の Task オブジェクト仕様](https://developer.salesforce.com/docs/platform/object-reference/references/standard-objects/object-task.html)

## 起動条件・入力

[未完了ToDo削除の定期実行](../../schedulers/task-cleanup/index.md)から起動します。開始日時の3暦年前の同時刻を基準とし、ちょうどその時刻に作成されたToDoも含めます。候補抽出時と削除直前に組織区分と実行者を確認します。

| 組織と実行者                                                                                    | 検索・削除範囲                                                         |
| ----------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| Sandbox区分の組織で、自動プロセスユーザーまたは「すべてのデータの編集」の実効権限を持つユーザー | 所有者・共有設定を問わず、条件に合うToDoを組織全体から検索し、通常削除 |
| その他の組織または実行者                                                                        | 実行者の共有範囲・権限で検索し、ユーザーモードで通常削除               |

Sandbox区分にはScratch Orgも含まれます。自動プロセスユーザーはユーザー種別で識別し、手動実行者の権限は `UserPermissionAccess.PermissionsModifyAllData` で確認します。組織全体の検索と削除はバッチ内の非公開クラスに限定し、`without sharing`、`WITH SYSTEM_MODE`、`delete as system` を適用します。

## エラー判定

権限不足、ロック取得失敗、削除エラーなどは標準のApexジョブに記録されます。削除に失敗した処理単位は全件ロールバックされます。次の日次実行で、その時点でも条件を満たすレコードを再び抽出します。

## 処理詳細

1. バッチ開始時に基準日時を一度だけ確定し、候補のIDを抽出します。
2. 処理単位ごとに、同じ検索条件に `Id IN :scope` と `FOR UPDATE` を加えて再照会します。開始後に完了したToDoはこの段階で対象から外れます。
3. ロックした対象を、実行環境と権限に応じたモードで通常削除します。対象が0件の場合はデータを変更せず終了します。

[テストコードと確認内容](tests.md)
