# 保管期限を過ぎた未完了ToDoの削除テスト

[機能仕様に戻る](index.md)

| テストクラス                                                                                                   | 確認する振る舞い                                                                                                                                                       |
| -------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [TaskCleanupBatchTest](../../../../../force-app/main/default/classes/TaskCleanupBatchTest.cls)                 | 非同期バッチで古い未完了ToDoだけがごみ箱に移ること、候補取得後に完了したToDoが残ること、繰り返しシリーズの古い未完了の回だけがごみ箱に移り、親と完了済みの回が残ること |
| [TaskCleanupBatchSelectorTest](../../../../../force-app/main/default/classes/TaskCleanupBatchSelectorTest.cls) | 境界の1秒前・ちょうど・1秒後、完了済み、別の処理単位、空の候補、繰り返しシリーズ親の扱い                                                                               |
| [TaskCleanupBatchServiceTest](../../../../../force-app/main/default/classes/TaskCleanupBatchServiceTest.cls)   | うるう日をまたいでも、基準が3暦年前の同時刻になること                                                                                                                  |
