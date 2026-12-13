# Sandboxの定期ジョブ一括登録

## 機能の用途

Sandbox作成・更新後の初期化処理で、未完了ToDo削除の日次ジョブを登録します。

## 対象メタデータ

| Apex本体                                                                                       | 対応テスト                                                                                             |
| ---------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| [PrepareMySandbox](../../../../../force-app/main/default/classes/PrepareMySandbox.cls)         | [PrepareMySandboxTest](../../../../../force-app/main/default/classes/PrepareMySandboxTest.cls)         |
| [SandboxApexScheduler](../../../../../force-app/main/default/classes/SandboxApexScheduler.cls) | [SandboxApexSchedulerTest](../../../../../force-app/main/default/classes/SandboxApexSchedulerTest.cls) |

登録先は[未完了ToDo削除の定期実行](../task-cleanup/index.md)です。自動プロセスユーザーが実行する場合も、[削除バッチ](../../batches/task-cleanup/index.md)は実行者の共有範囲と権限でToDoを照会・削除します。

## アクセスするデータ・項目

[OrgEnvironment](../../../../../force-app/main/default/classes/OrgEnvironment.cls) で組織のSandbox区分を取得します。重複確認には `CronTrigger.State`、`CronJobDetail.JobType`、`CronJobDetail.Name` を使います。

## 起動条件・入力

Sandboxの作成・更新時に、実行するApexクラスとして `PrepareMySandbox` を指定します。コピーが完了すると、Salesforceの自動プロセスユーザーが `runApexClass` を実行し、次のメソッドを呼び出します。

```apex
SandboxApexScheduler.scheduleAll();
```

## エラー判定

スケジュールの照会・登録が失敗した場合は、例外が呼び出し元に伝わります。設定の「スケジュール済みジョブ」で登録結果を確認できます。

## 処理詳細

Sandbox区分が有効な組織で、`TaskCleanupBatchScheduler` をジョブ名 `TaskCleanupBatch - Daily 03`、周期 `0 0 3 * * ?` で登録します。実行予定は**登録ユーザーのタイムゾーンで毎日午前3時**です。

同じ名前、または手動登録名 `TaskCleanupBatch - Daily 03 JST` のスケジュール済みApexが存在すると、そのジョブと実行時刻を維持します。完了済み・削除済みジョブは再登録できます。別名で手動登録したジョブはこの重複確認の対象外です。

[テストコードと確認内容](tests.md)
