# Apex バッチ エクスプローラーのテスト

[機能仕様](index.md)

| 対象                            | 確認内容                                                                      |
| ------------------------------- | ----------------------------------------------------------------------------- |
| ApexBatchExplorerControllerTest | 4タブの公開入口と対象外タブの拒否                                             |
| ApexBatchExplorerSelectorTest   | 未指定IDの照会抑止とクラス定義のページ境界                                    |
| ApexBatchExplorerServiceTest    | 履歴の対象4種別、クラス一覧の項目、予約の起動先が不明な場合、履歴の複合境界   |
| ApexBatchExplorerWrapperTest    | 空ページの初期値                                                              |
| apexBatchExplorer.test.js       | タブ切替中の応答順逆転、再試行、全件表示・タブ内でのCSV保存、アクセシビリティ |
| apexBatchExplorerLogic.test.js  | 実行タイミングの表記、複雑なCRON式の維持、CSVの引用符・改行・式の保護         |

組織上では、予約の登録名・タイムゾーン・次回実行予定を設定画面と突き合わせる。すべてのタブで表示件数とダウンロードしたCSVの明細数を照合する。
