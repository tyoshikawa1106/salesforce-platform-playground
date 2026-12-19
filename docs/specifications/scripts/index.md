# Scripts 機能仕様

## Node.js

| 機能                           | 実行入口                                                                                                    | 仕様書                                                               |
| ------------------------------ | ----------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| 文書検査スクリプト             | `npm run docs:check`                                                                                        | [文書検査スクリプト](documentation-check/index.md)                   |
| 定期品質チェック結果報告       | GitHub Actionsの定期品質チェック結果報告job                                                                 | [定期品質チェック結果報告スクリプト](ci-quality-reporting/index.md)  |
| テストデータ投入スクリプト     | `npm run setup:data:dry-run`、`npm run setup:data`                                                          | [テストデータ投入スクリプト](test-data-import/index.md)              |
| Scratch Org 管理スクリプト     | `node scripts/scratch-org/setup.js [--alias <alias>]`、`node scripts/scratch-org/delete.js --alias <alias>` | [Scratch Org管理スクリプト](scratch-org-management/index.md)         |
| メタデータ削除スクリプト       | `npm run sf:destructive`                                                                                    | [メタデータ削除スクリプト](metadata-deletion/index.md)               |
| Profile権限セット変換          | `npm run sf:convert:profile`、`npm run sf:verify:permissionsets`                                            | [Profile権限セット変換スクリプト](permissionset-conversion/index.md) |
| メタデータ取得スクリプト       | `npm run sf:retrieve`                                                                                       | [メタデータ取得スクリプト](metadata-retrieve/index.md)               |
| 組織テスト実行スクリプト       | `npm run sf:test:apex`、`npm run sf:test:flow`                                                              | [組織テスト実行スクリプト](org-tests/index.md)                       |
| 最新レコードエクスポート       | `npm run sf:export:record-fields-preview` / `npm run sf:export:records`                                     | [最新レコードエクスポートスクリプト](record-export/index.md)         |
| 組織エクスプローラーデモデータ | `npm run setup:org-explorer`                                                                                | [デモデータ作成スクリプト](org-explorer-demo/index.md)               |

---

## 匿名 Apex

Sandbox・Scratch Org の開発者コンソールで、必要なファイルの内容だけを匿名実行する。

| 用途                     | 実行ファイル                                                                         | 仕様                                                           |
| ------------------------ | ------------------------------------------------------------------------------------ | -------------------------------------------------------------- |
| 未完了 ToDo の削除を開始 | [batch-execute.apex](../../../scripts/apex/batch/batch-execute.apex)                 | [削除対象と実行条件](../apex/batches/task-cleanup/index.md)    |
| 毎日 3 時の削除を予約    | [batch-scheduler-setup.apex](../../../scripts/apex/batch/batch-scheduler-setup.apex) | [予約条件と重複確認](../apex/schedulers/task-cleanup/index.md) |
