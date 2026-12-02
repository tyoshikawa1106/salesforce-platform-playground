# 未完了ToDo削除の定期実行テスト

[機能仕様に戻る](index.md)

[TaskCleanupBatchSchedulerTest](../../../../../force-app/main/default/classes/TaskCleanupBatchSchedulerTest.cls)では、テスト内で日次のスケジュールを登録します。テスト終了時にスケジューラーを発火させ、対象クラスのバッチジョブが1件登録されたことを確認します。
