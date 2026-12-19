# Apexバッチエクスプローラーのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

タブごとの検索結果を表示し、画面で省略する予約情報も CSV に残す。

---

## テストコード一覧

| テストコード                                                                                                                        | 確認内容                                                                                                                                                                                 |
| ----------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [ApexBatchExplorerControllerTest](../../../../force-app/main/default/classes/ApexBatchExplorerControllerTest.cls)                   | Cron式・予約タイムゾーン列の位置と見出し、4タブの公開入口と対象外タブの拒否                                                                                                              |
| [ApexBatchExplorerSelectorTest](../../../../force-app/main/default/classes/ApexBatchExplorerSelectorTest.cls)                       | 未指定IDの照会抑止とクラス定義のページ境界                                                                                                                                               |
| [ApexBatchExplorerServiceTest](../../../../force-app/main/default/classes/ApexBatchExplorerServiceTest.cls)                         | 履歴の対象が BatchApex のみであること、クラス一覧の項目、予約の起動先が不明な場合、履歴の複合境界                                                                                        |
| [ApexBatchExplorerWrapperTest](../../../../force-app/main/default/classes/ApexBatchExplorerWrapperTest.cls)                         | 空ページの初期値                                                                                                                                                                         |
| [apexBatchExplorer.test.js](../../../../force-app/main/default/lwc/apexBatchExplorer/__tests__/apexBatchExplorer.test.js)           | タブ切替中の応答順逆転、再試行、全件表示・タブ内でのCSV保存、アクセシビリティ                                                                                                            |
| [apexBatchExplorerLogic.test.js](../../../../force-app/main/default/lwc/apexBatchExplorer/__tests__/apexBatchExplorerLogic.test.js) | Cron式の原文と単発予約の空欄、現地時刻が同じ予約のCSVでの区別、実行タイミングの表記、複雑なCRON式の維持、CSVの引用符・改行、空白に続く半角・全角の数式開始文字の保護、数値型の負数の維持 |

---

## 主なテストケース

組織上では、初期表示・更新・タブ切り替え時に「検索」の仮表示がないこと、ジョブ予定の一覧に予約タイムゾーンと種別がなくCSVには両列が残ることを確認する。登録名・CSVのタイムゾーン・次回実行予定を設定画面と突き合わせる。すべてのタブで表示件数とダウンロードしたCSVの明細数を照合する。
