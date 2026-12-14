// Sandbox・スクラッチ組織判定
Assert.isTrue([SELECT IsSandbox FROM Organization LIMIT 1].IsSandbox);

// 1回の処理件数を最大200件に設定する
Integer batchSize = 200;

// 未完了ToDo削除バッチを実行する
Database.executeBatch(new TaskCleanupBatch(), batchSize);
