# 取引先データ品質スキャンのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

開始要求のタイムアウト後は、再取得失敗時も開始を抑止し、再取得成功後に開始可否が更新されることを確認する。

進捗が一致した場合だけ次の処理へ進み、古い実行状態で処理を再開しない。

---

## テストコード一覧

| テストコード                                                                                                                                       | 確認内容                                                                               |
| -------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| [accountDataQualityScan.test.js](../../../../force-app/main/default/lwc/accountDataQualityScan/__tests__/accountDataQualityScan.test.js)           | 履歴の有無、開始操作、進捗の再取得                                                     |
| [accountDataQualityScanLogic.test.js](../../../../force-app/main/default/lwc/accountDataQualityScan/__tests__/accountDataQualityScanLogic.test.js) | 履歴に応じた表示モデルと操作可否                                                       |
| [accountDataQualityScan/localError.test.js](../../../../force-app/main/default/lwc/accountDataQualityScan/__tests__/localError.test.js)            | 処理位置と例外の分類                                                                   |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)                       | [共通処理](../../screen-and-report-components.md#共通処理のテスト)の診断情報と重複判定 |
| [salesforceApiUtils.test.js](../../../../force-app/main/default/lwc/salesforceApiUtils/__tests__/salesforceApiUtils.test.js)                       | [共通処理](../../screen-and-report-components.md#共通処理のテスト)のエラー表示順       |
| [AccountDataQualityScanServiceTest.cls](../../../../force-app/main/default/classes/AccountDataQualityScanServiceTest.cls)                          | 不足件数の累積、状態遷移、保存失敗の原因の保持                                         |
| [AccountDataQualityScanSelectorTest.cls](../../../../force-app/main/default/classes/AccountDataQualityScanSelectorTest.cls)                        | カーソルによる分割取得と管理レコードの読み書き                                         |
| [AccountDataQualityScanQueueableTest.cls](../../../../force-app/main/default/classes/AccountDataQualityScanQueueableTest.cls)                      | 空の対象、端数区間、後続ジョブと失敗記録                                               |
| [AccountDataQualityScanControllerTest.cls](../../../../force-app/main/default/classes/AccountDataQualityScanControllerTest.cls)                    | 履歴の初期表示、スキャン開始、重複起動の拒否                                           |
| [AccountDataQualityScanWrapperTest.cls](../../../../force-app/main/default/classes/AccountDataQualityScanWrapperTest.cls)                          | 集計値の初期化と項目の参照可否に応じた拒否理由の表示                                   |

---

## 主なテストケース

最小アクセスのテストユーザーで、権限判定後に管理レコードの照会が拒否される状況を再現する。取得と開始で内部情報を含まないエラーを返し、開始時に管理レコードの登録やジョブの追加を行わないことを確認する。実行途中の権限変更と復旧は管理者向けの手順で別途確認する。

- 初回取得または手動更新の失敗後に履歴なしの正常応答を受け取り、診断が消えて開始できることを確認する。
- 履歴がない場合に最初のスキャン開始を案内する。
- 処理中スキャンの進捗と不足件数を表示する。
- 履歴がない場合は表示モデルを作成しない。
- 完了スキャンを再実行可能な表示モデルへ変換する。

| 確認項目 | 条件                                                                       | 期待結果                                                                                                    |
| -------- | -------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| 進捗     | 分割処理の途中で実行中キーが欠落する、総件数が変わる、または処理位置が戻る | 不整合を拒否し、一致した場合だけ次の区間へ進む。                                                            |
| 取得     | 利用者権限でカーソルを分割取得する                                         | 管理レコードの読み書きで一意制約を守り、重複開始や禁止された状態遷移を拒否する。                            |
| 集計     | 対象がない場合、単一区間、端数を含む複数区間を処理する                     | 必要なジョブだけを連鎖させ、不足条件別の件数を累積して完了する。                                            |
| 障害     | 入力不足やジョブ例外が発生する                                             | 不完全な入力を拒否する。ジョブの失敗時は Finalizer が失敗を記録し、処理名、行別の理由、元の原因を保持する。 |
| 応答     | 集計値や保存エラーを画面用に変換する                                       | 集計値を正規化し、保存拒否理由の重複を除いて項目ラベルや DML 例外を表示する。                               |
| 画面     | 初期表示後に開始または手動更新する                                         | 直近の結果、状態ラベル、操作可否を更新する。キーボードでも操作できる。                                      |
| 開始     | 参照可能でも作成・編集権限の判定が不可になる                               | 権限エラーを返し、照会・保存・非同期登録を行わない。                                                        |
| 権限     | 参照を拒否された後に権限が回復する                                         | 拒否中は結果を隠し、取得・保存・非同期登録を行わない。回復後は再び操作できる。                              |

組織上ではCursorのQueueable間シリアライズ、Permission Setを割り当てた利用者権限、Queueable連鎖、Finalizerによる失敗記録を確認する。
