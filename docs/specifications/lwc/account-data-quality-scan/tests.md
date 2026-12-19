# 取引先データ品質スキャンのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

進捗が一致した場合だけ次の処理へ進み、古い実行状態で処理を再開しない。

---

## テストコード一覧

| テストコード                                                                                                                                       | 確認内容                                             |
| -------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------- |
| [accountDataQualityScan.test.js](../../../../force-app/main/default/lwc/accountDataQualityScan/__tests__/accountDataQualityScan.test.js)           | 履歴の有無、開始操作、進捗の再取得                   |
| [accountDataQualityScanLogic.test.js](../../../../force-app/main/default/lwc/accountDataQualityScan/__tests__/accountDataQualityScanLogic.test.js) | 履歴に応じた表示モデルと操作可否                     |
| [accountDataQualityScan/localError.test.js](../../../../force-app/main/default/lwc/accountDataQualityScan/__tests__/localError.test.js)            | 処理位置と例外の分類                                 |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)                       | 共通：本文・URL の除外と同じ診断の再表示防止         |
| [salesforceApiUtils.test.js](../../../../force-app/main/default/lwc/salesforceApiUtils/__tests__/salesforceApiUtils.test.js)                       | 共通：Apex と UI API のエラー表示順                  |
| [AccountDataQualityScanServiceTest.cls](../../../../force-app/main/default/classes/AccountDataQualityScanServiceTest.cls)                          | 不足件数の累積、状態遷移、保存失敗の原因の保持       |
| [AccountDataQualityScanSelectorTest.cls](../../../../force-app/main/default/classes/AccountDataQualityScanSelectorTest.cls)                        | カーソルによる分割取得と管理レコードの読み書き       |
| [AccountDataQualityScanQueueableTest.cls](../../../../force-app/main/default/classes/AccountDataQualityScanQueueableTest.cls)                      | 空の対象、端数区間、後続ジョブと失敗記録             |
| [AccountDataQualityScanControllerTest.cls](../../../../force-app/main/default/classes/AccountDataQualityScanControllerTest.cls)                    | 履歴の初期表示、スキャン開始、重複起動の拒否         |
| [AccountDataQualityScanWrapperTest.cls](../../../../force-app/main/default/classes/AccountDataQualityScanWrapperTest.cls)                          | 集計値の初期化と項目の参照可否に応じた拒否理由の表示 |

---

## 主なテストケース

- 履歴がない場合に最初のスキャン開始を案内する。
- 処理中スキャンの進捗と不足件数を表示する。
- 履歴がない場合は表示モデルを作成しない。
- 完了スキャンを再実行可能な表示モデルへ変換する。
- 例外名と Salesforce 応答から種類を判定し、本文や URL を除外してスタック位置を最大8件に絞る。
- 同じ診断の更新を省略し、コンソールに出力しないことを確認する。
- ApexとUI APIの異なる応答形式を入力順で表示する。
- 応答がない場合の既存メッセージと代替文言の優先順位を維持する。

進捗の照合では、501件のうち500件が処理済みの状態を用いる。実行中キーの欠落、総件数の変更、処理位置の巻き戻りを個別に拒否し、一致する場合だけ次の区間へ進む。

| 項目                                                                                                                        | 内容                                                                                                               |
| --------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| [AccountDataQualityScanServiceTest](../../../../force-app/main/default/classes/AccountDataQualityScanServiceTest.cls)       | 各不足条件、累積、完了、失敗、禁止状態遷移、ジョブ例外の処理名と行別理由、原因の保持                               |
| [AccountDataQualityScanSelectorTest](../../../../force-app/main/default/classes/AccountDataQualityScanSelectorTest.cls)     | USER_MODE Cursor、分割取得、管理レコードI/O、一意制約                                                              |
| [AccountDataQualityScanQueueableTest](../../../../force-app/main/default/classes/AccountDataQualityScanQueueableTest.cls)   | 0件、1区間完了、端数区間、複数段の連鎖、入力不足の拒否、Finalizerの失敗記録                                        |
| [AccountDataQualityScanControllerTest](../../../../force-app/main/default/classes/AccountDataQualityScanControllerTest.cls) | 初期表示、開始、分割境界をまたぐ完了、重複開始拒否、直近結果、参照拒否応答で取得・保存・非同期登録が行われないこと |
| [AccountDataQualityScanWrapperTest](../../../../force-app/main/default/classes/AccountDataQualityScanWrapperTest.cls)       | 集計値の変換、保存拒否理由の重複排除、項目ラベルとDML例外の表示                                                    |
| `accountDataQualityScan.test.js`                                                                                            | 画面状態、開始、手動更新、エラー、権限不足時の結果非表示・開始抑止・回復、アクセシビリティ                         |
| `accountDataQualityScanLogic.test.js`                                                                                       | 状態ラベル、操作可否、表示値の正規化                                                                               |

組織上ではCursorのQueueable間シリアライズ、Permission Setを割り当てた利用者権限、Queueable連鎖、Finalizerによる失敗記録を確認する。
