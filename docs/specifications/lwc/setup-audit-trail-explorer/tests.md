# 設定変更履歴エクスプローラーのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

対象月と利用者を区別し、グラフの選択結果を履歴の検索条件に反映する。

---

## テストコード一覧

| テストコード                                                                                                                                          | 確認内容                                                                                                                  |
| ----------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| [setupAuditTrailExplorer.test.js](../../../../force-app/main/default/lwc/setupAuditTrailExplorer/__tests__/setupAuditTrailExplorer.test.js)           | 権限を確認できるまで履歴・分析・CSVの操作と取得を開始しない。権限照会の通信失敗と再接続前の古い許可応答で機能を開かない。 |
| [setupAuditTrailExplorerLogic.test.js](../../../../force-app/main/default/lwc/setupAuditTrailExplorer/__tests__/setupAuditTrailExplorerLogic.test.js) | 対象月を保持し、利用者のタイムゾーンで出力日時を付ける。escapes metadata labels that contain CSV separators。             |
| [SetupAuditTrailExplorerControllerTest.cls](../../../../force-app/main/default/classes/SetupAuditTrailExplorerControllerTest.cls)                     | 公開メソッドの入力と応答                                                                                                  |
| [SetupAuditTrailExplorerSelectorTest.cls](../../../../force-app/main/default/classes/SetupAuditTrailExplorerSelectorTest.cls)                         | 対象レコードの取得条件                                                                                                    |
| [SetupAuditTrailExplorerServiceTest.cls](../../../../force-app/main/default/classes/SetupAuditTrailExplorerServiceTest.cls)                           | 業務処理の判定と実行結果                                                                                                  |
| [setupAuditTrailChart.test.js](../../../../force-app/main/default/lwc/setupAuditTrailChart/__tests__/setupAuditTrailChart.test.js)                    | 同名ユーザーの識別、曜日表示、棒の選択                                                                                    |

---

## 主なテストケース

| 検証内容                                                                                                                                            |
| --------------------------------------------------------------------------------------------------------------------------------------------------- |
| `setupAuditTrailChart.test.js` は同名ユーザーの識別、曜日表示と棒の選択を検証する。CSVでは数式開始文字の保護と負の数値の維持を確認する。            |
| `setupAuditTrailExplorer.test.js` は各ダウンロード操作、ページ境界、ファイル名と CSV の内容を確認する。                                             |
| `setupAuditTrailExplorerLogic.test.js` は日付をまたぐ時刻、セル内改行、Unicode 文字を確認する。                                                     |
| `SetupAuditTrailExplorerSelectorTest` と `SetupAuditTrailExplorerServiceTest` は検索期間の境界、一覧とCSVの取得条件、文字数と件数の上限を検証する。 |
| `SetupAuditTrailExplorerControllerTest` は全期間CSVの1ページにつき、権限確認と明細取得が各1回で、後続ページも基準時刻を引き継ぐことを確認する。     |
