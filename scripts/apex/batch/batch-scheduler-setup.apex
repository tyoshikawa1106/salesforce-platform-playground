// Sandbox・スクラッチ組織判定
Assert.isTrue([SELECT IsSandbox FROM Organization LIMIT 1].IsSandbox);

// 未完了ToDo削除バッチを登録ユーザーの現地時刻で毎日午前3時に実行するよう予約する
System.schedule('TaskCleanupBatch - Daily 03', '0 0 3 * * ?', new TaskCleanupBatchScheduler());
