# 未完了ToDo削除の定期実行

## 機能の用途

[保管期限を過ぎた未完了ToDoの削除](../../batches/task-cleanup/index.md)を1日1回起動します。

## 対象メタデータ

| Apex本体                                                                                                 | 対応テスト                                                                                                       |
| -------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| [TaskCleanupBatchScheduler](../../../../../force-app/main/default/classes/TaskCleanupBatchScheduler.cls) | [TaskCleanupBatchSchedulerTest](../../../../../force-app/main/default/classes/TaskCleanupBatchSchedulerTest.cls) |

## アクセスするデータ・項目

スケジューラーはバッチを1件登録します。ToDoの照会と削除はバッチが担当します。

## 起動条件・入力

スケジュールを管理するユーザーが、設定の「Apexクラス」から `TaskCleanupBatchScheduler` を指定し、毎日1回の周期と開始時刻を登録します。時刻は登録ユーザーのタイムゾーンに従います。たとえば毎日午前3時にする場合は、スケジュール式 `0 0 3 * * ?` を使えます。

## エラー判定

バッチ登録時の例外はスケジュール実行の失敗として扱います。登録後の進捗と処理エラーは、設定の「Apexジョブ」で `TaskCleanupBatch` を確認します。

## 処理詳細

スケジュールの発火時に `Database.executeBatch` で削除バッチを起動します。1回の処理単位は最大200件です。

[テストコードと確認内容](tests.md)
