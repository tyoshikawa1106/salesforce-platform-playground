# 未完了ToDo削除の定期実行

## 機能の用途

[保管期限を過ぎた未完了ToDoの削除](../../batches/task-cleanup/index.md)を1日1回起動する。

---

## 対象メタデータ

| Apex本体                                                                                                 | 対応テスト                                                                                                       |
| -------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| [TaskCleanupBatchScheduler](../../../../../force-app/main/default/classes/TaskCleanupBatchScheduler.cls) | [TaskCleanupBatchSchedulerTest](../../../../../force-app/main/default/classes/TaskCleanupBatchSchedulerTest.cls) |

---

## アクセスするデータ・項目

スケジューラーはバッチを1件登録する。ToDoの照会と削除はバッチが担当する。

---

## 起動条件・入力

| 入力条件                                                                                                                                                                |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 対象外の組織に既存の予約が残っていても、スケジューラーは削除バッチを起動しない。                                                                                        |
| Sandbox作成・更新時に `PrepareMySandbox` を指定した場合は、[Sandbox定期ジョブの一括登録](../sandbox-registration/index.md)が `TaskCleanupBatch - Daily 03` を登録する。 |
| 自動登録の午前3時は登録ユーザーのタイムゾーンに従う。                                                                                                                   |

### 権限・実行条件

| 項目     | 内容                                                                                                                                                   |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 事前確認 | [登録の確認](#登録の確認)で両方のジョブ名を照合。登録済みの場合は追加しない                                                                            |
| 手動予約 | 開発者コンソールで [batch-scheduler-setup.apex](../../../../../scripts/apex/batch/batch-scheduler-setup.apex) の内容を匿名実行                         |
| 対象     | Sandbox・Scratch Org。`Organization.IsSandbox` が false の場合は登録前に停止。既存の予約から発火した場合も起動時に判定し、対象外ならバッチを登録しない |
| ジョブ   | `TaskCleanupBatch - Daily 03`。登録ユーザーのタイムゾーンで毎日 3 時（`0 0 3 * * ?`）                                                                  |
| 削除権限 | バッチ実行者の共有範囲・権限で ToDo を照会・削除                                                                                                       |

### Salesforce CLIでの登録

| 項目     | 内容                                                                                        |
| -------- | ------------------------------------------------------------------------------------------- |
| 登録前   | Scratch Org・Sandboxで手動登録するときは、先に下記の「登録の確認」を実行。                  |
| 登録済み | どちらかの名前のジョブがあれば登録済み。                                                    |
| 未登録   | 両方とも0件の場合に、次の匿名Apexを手元のファイル `schedule-task-cleanup.apex` に保存する。 |

```apex
Assert.isTrue([SELECT IsSandbox FROM Organization LIMIT 1].IsSandbox);
System.assertEquals('Asia/Tokyo', UserInfo.getTimeZone().getID());
String jobName = 'TaskCleanupBatch - Daily 03 JST';
String scheduleId = System.schedule(
    jobName,
    '0 0 3 * * ?',
    new TaskCleanupBatchScheduler()
);
System.assertNotEquals(null, scheduleId);
```

スケジュール式 `0 0 3 * * ?` は登録ユーザーのタイムゾーンで毎日午前3時を表す。次のコマンドを実行すると、匿名 Apex は `Organization.IsSandbox` が true で、登録ユーザーのタイムゾーンが `Asia/Tokyo` の場合にジョブを登録する。

登録・確認コマンドの実行前に `<org-name>` を認証済みの対象組織の別名に置き換える。

```sh
sf apex run --target-org "<org-name>" --file schedule-task-cleanup.apex
```

設定画面から登録する場合は、対象が Sandbox・Scratch Org であることと登録ユーザーのタイムゾーンを確認し、「Apex クラス」で同じクラス・周期・開始時刻を指定する。

### 登録の確認

```sh
sf data query --target-org "<org-name>" --query "
SELECT
     CronJobDetail.Name
    ,CronExpression
    ,TimeZoneSidKey
    ,State
    ,NextFireTime
    ,TimesTriggered
FROM
    CronTrigger
WHERE
    CronJobDetail.Name IN ('TaskCleanupBatch - Daily 03', 'TaskCleanupBatch - Daily 03 JST')
AND
    CronJobDetail.JobType = '7'
AND
    State NOT IN ('DELETED', 'COMPLETE')"
```

| 確認項目                                                                                              |
| ----------------------------------------------------------------------------------------------------- |
| 確認対象がSandboxの場合は、`--target-org` にそのSandboxの別名を指定。                                 |
| 待機中の日次ジョブが1件で、`State` が `WAITING`、`CronExpression` が `0 0 3 * * ?` であることを確認。 |
| `TimesTriggered` は発火回数で、初回の発火前は `0`。                                                   |
| 日本時間で運用する場合は `TimeZoneSidKey` が `Asia/Tokyo` であることも確認する。                      |
| `NextFireTime` がUTC表示なら、前日の18:00が日本時間の翌日03:00に当たる。                              |

---

## エラー判定

バッチ登録時の例外はスケジュール実行の失敗として扱う。登録後の進捗と処理エラーは、設定の「Apexジョブ」で `TaskCleanupBatch` を確認。

---

## 処理詳細

スケジュールの発火時に `Database.executeBatch` で削除バッチを起動する。

[テストコードと確認内容](tests.md)

### 制約・注意事項

削除バッチは 1 回の処理単位につき最大 200 件を処理する。スケジュールの発火だけでは削除の完了を判断できない。[エラー判定](#エラー判定)に従ってバッチの結果を確認する。

### 既知の差異・確認事項

差異なし。[Issue #1114](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/1114)、[Issue #1119](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/1119)、[PR #1298](https://github.com/tyoshikawa1106/salesforce-platform-playground/pull/1298) と照合し、Sandbox・Scratch Org での日次起動と対象外組織での起動抑止を確認した。

| 実装と影響                                                                                | 運用時の確認事項                     |
| ----------------------------------------------------------------------------------------- | ------------------------------------ |
| 日次予約の 3 時は登録ユーザーの現地時刻。登録ユーザーによって日本時間での実行時刻が変わる | 運用上の実行時刻と予約のタイムゾーン |
