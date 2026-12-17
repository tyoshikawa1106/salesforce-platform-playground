# Sandboxの定期ジョブ一括登録テスト

[機能仕様に戻る](index.md)

## Sandbox コピー完了時の呼び出し

[PrepareMySandboxTest](../../../../../force-app/main/default/classes/PrepareMySandboxTest.cls) は、`Test.testSandboxPostCopyScript` で自動プロセスユーザーとして入口を呼び出す。

Sandbox で有効な対象ジョブがない場合だけ登録件数が 1 件増え、それ以外では元の件数が維持されることを確認。

---

## 登録条件と重複防止

[SandboxApexSchedulerTest](../../../../../force-app/main/default/classes/SandboxApexSchedulerTest.cls) は、次の条件で日次ジョブの登録結果を確認。

| テストメソッド            | 条件と確認内容                                                                                                                                                                                   |
| ------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `testScheduleForSandbox1` | Sandbox として同名で 2 回登録してもジョブは 1 件で、登録ユーザーのタイムゾーンで毎日午前 3 時に実行する設定になる。発火時の実組織が Sandbox なら `TaskCleanupBatch` は 1 件、それ以外では 0 件。 |
| `testScheduleForSandbox2` | 末尾に ` JST` が付く既存ジョブを用意すると、新規登録せず元のジョブ ID を維持する。                                                                                                               |
| `testScheduleAll`         | Sandbox 区分が無効なら登録しない。公開入口では実行組織の区分と既存ジョブの有無に応じた登録件数になる。                                                                                           |
