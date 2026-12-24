# 取引先一括削除画面

## 機能の用途

| 項目                         | 内容                                                                     |
| ---------------------------- | ------------------------------------------------------------------------ |
| 対象                         | Scratch Org・Sandboxで実行ユーザーが参照できる法人・個人取引先           |
| 開始                         | 画面の説明を読み、実行ボタンから確認モーダルを開いて一括削除バッチを開始 |
| 確認中に画面を離れた場合     | 確認は無効。画面を開き直して再確認                                       |
| 受付要求の送信後に戻った場合 | 送信済みの要求の結果を待つ                                               |

### 権限・実行条件

`AccountDeleteAccess`権限セットは、機能の実行に必要なAccountの参照・編集・削除権限を付与する。「すべてのデータの編集」は別途必要。画面表示では一度確認した実効権限でジョブの取得可否を判断。受付時はロック取得の前後、バッチでは開始時と各処理単位の削除直前に実効権限を確認。

---

## 対象メタデータ

| 補助 LWC                                                                                              | 役割                                     |
| ----------------------------------------------------------------------------------------------------- | ---------------------------------------- |
| [salesforceApiUtils](../../../../force-app/main/default/lwc/salesforceApiUtils/salesforceApiUtils.js) | API 応答や入力エラーを画面の通知用に整形 |

| 担当・参照先                                                                                          | 役割                                                                                                                                                                                 |
| ----------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| [lwcDiagnosticUtils](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/lwcDiagnosticUtils.js) | 例外の種類を判定し、処理場所とスタック位置を整形。直前と同じ診断なら画面の更新を省略                                                                                                 |
| 各画面                                                                                                | 処理場所を指定し、画面固有の案内・復旧操作・表示状態を管理。診断情報と API 応答本文はコンソールに出力しない                                                                          |
| 検証                                                                                                  | [対応テスト](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)で例外の分類、スタックの整形、更新条件を確認。画面側のテストで表示を確認 |
| [画面・帳票の構成一覧](../../screen-and-report-components.md)                                         | Apex・テストクラス・補助 LWC・共通部品の対応                                                                                                                                         |

### 画面・JavaScript

| 種別       | 実装・設定                                                                                                               | 役割                                       |
| ---------- | ------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------ |
| LWC        | [accountDelete](../../../../force-app/main/default/lwc/accountDelete/accountDelete.js)                                   | 一括削除の確認と実行状況を表示             |
| JavaScript | [accountDelete.js](../../../../force-app/main/default/lwc/accountDelete/accountDelete.js)                                | 初期取得、確認モーダル、Apex受付、状態更新 |
| JavaScript | [accountDeleteLogic.js](../../../../force-app/main/default/lwc/accountDelete/accountDeleteLogic.js)                      | 実行可否、標準ジョブ状態の表示モデル       |
| LWC        | [accountDeleteConfirm](../../../../force-app/main/default/lwc/accountDeleteConfirm/accountDeleteConfirm.js)              | 削除確認のモーダルを表示                   |
| JavaScript | [accountDeleteConfirm.js](../../../../force-app/main/default/lwc/accountDeleteConfirm/accountDeleteConfirm.js)           | キャンセル／実行結果を返す内部表示部品     |
| JavaScript | [accountDeleteConfirmLogic.js](../../../../force-app/main/default/lwc/accountDeleteConfirm/accountDeleteConfirmLogic.js) | 確認モーダルの診断に使うファイル名を指定   |

### Apexコードと対応テスト

| Apex本体                                                                                                | 役割                                                       | 対応するテストクラス                                                                                            |
| ------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| [AccountDeleteBatch](../../../../force-app/main/default/classes/AccountDeleteBatch.cls)                 | 参照可能な取引先を分割削除し、確定件数をfinishまで保持する | [AccountDeleteBatchTest](../../../../force-app/main/default/classes/AccountDeleteBatchTest.cls)                 |
| [AccountDeleteBatchSelector](../../../../force-app/main/default/classes/AccountDeleteBatchSelector.cls) | 取引先削除の対象と標準バッチジョブを検索                   | [AccountDeleteBatchSelectorTest](../../../../force-app/main/default/classes/AccountDeleteBatchSelectorTest.cls) |
| [AccountDeleteBatchService](../../../../force-app/main/default/classes/AccountDeleteBatchService.cls)   | 取引先削除の実行条件判定、件数集計、実行者への通知を行う   | [AccountDeleteBatchServiceTest](../../../../force-app/main/default/classes/AccountDeleteBatchServiceTest.cls)   |
| [AccountDeleteBatchWrapper](../../../../force-app/main/default/classes/AccountDeleteBatchWrapper.cls)   | バッチが引き継ぐ取引先削除の集計結果                       | [AccountDeleteBatchWrapperTest](../../../../force-app/main/default/classes/AccountDeleteBatchWrapperTest.cls)   |
| [AccountDeleteController](../../../../force-app/main/default/classes/AccountDeleteController.cls)       | 取引先一括削除画面の入口                                   | [AccountDeleteControllerTest](../../../../force-app/main/default/classes/AccountDeleteControllerTest.cls)       |
| [AccountDeleteSelector](../../../../force-app/main/default/classes/AccountDeleteSelector.cls)           | 画面に表示する実行者自身の標準ジョブを検索                 | [AccountDeleteSelectorTest](../../../../force-app/main/default/classes/AccountDeleteSelectorTest.cls)           |
| [AccountDeleteService](../../../../force-app/main/default/classes/AccountDeleteService.cls)             | 画面の実行可否判定と受付応答を生成                         | [AccountDeleteServiceTest](../../../../force-app/main/default/classes/AccountDeleteServiceTest.cls)             |
| [AccountDeleteWrapper](../../../../force-app/main/default/classes/AccountDeleteWrapper.cls)             | 画面に返す受付結果と標準ジョブの状態                       | [AccountDeleteWrapperTest](../../../../force-app/main/default/classes/AccountDeleteWrapperTest.cls)             |
| [OrgEnvironment](../../../../force-app/main/default/classes/OrgEnvironment.cls)                         | 現在の Salesforce 組織の実行環境情報を提供                 | [OrgEnvironmentTest](../../../../force-app/main/default/classes/OrgEnvironmentTest.cls)                         |

テストデータの準備は、対応するテストクラスの内部で管理する。

### 設定・権限

| 種別       | 実装・設定                                      | 役割                                                                                                                                   |
| ---------- | ----------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| 設定       | `AccountDelete`                                 | 取引先一括削除の専用タブ。`Salesforce`アプリのナビゲーションで末尾の「テストデータ一括削除」の直前に配置                               |
| 権限セット | 取引先一括削除アクセス（`AccountDeleteAccess`） | PermissionSet（表示ラベル: 「取引先一括削除アクセス」）: 専用タブ、関連Apexクラスへのアクセス。Accountの参照・編集・削除権限を付与する |

### 構成上の補足

バッチ側の処理と設定は[バッチ仕様](../../apex/batches/account-delete/index.md)を参照

| 項目         | 内容                                                                                        |
| ------------ | ------------------------------------------------------------------------------------------- |
| Controller   | Controllerが`Database.executeBatch(new AccountDeleteBatch(), 2000)`で直接バッチを登録する。 |
| Service      | 画面用Service・Selectorはバッチ用クラスを呼ばない。                                         |
| 表示とジョブ | 画面表示とジョブ検索は画面側のクラスだけで完結する。                                        |

### 関連コンポーネント

| 構成要素                                                           |
| ------------------------------------------------------------------ |
| [取引先一括削除バッチ](../../apex/batches/account-delete/index.md) |
| 標準`lightning/modal`: フォーカス管理と閉じる操作                  |

---

## アクセスするデータ・項目

| 対象データと操作範囲                                                                                                             |
| -------------------------------------------------------------------------------------------------------------------------------- |
| 削除バッチは取引先のIDを取得。画面は `AsyncApexJob` を参照してバッチの受付と実行状況を表示。                                     |
| 画面には標準ジョブの状態とIDを表示。削除の成功・失敗件数は結果メールで確認する。ジョブの完了だけでは全件の削除成功を意味しない。 |

### 実行状況の表示

| 項目     | 内容                                                                                                                                                                                   |
| -------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 受付直後 | 受付直後は「待機中」、サーバーのジョブ状態がProcessingの場合は「進行中」、Completedの場合は「完了」と表示する。<br>今回受け付けたジョブと異なる過去の完了状態は表示しない。            |
| 手動更新 | 「実行状況を確認」ボタンで最新の処理状態を取得。<br>状態は自動更新されず、その旨を画面に表示する。<br>取得に失敗した場合は、受付済みジョブIDを保持し、状態は「状態未確認」と表示する。 |
| 初期表示 | 画面を開いた時点ですでに終了しているジョブは、ジョブIDと処理状態を表示しない。                                                                                                         |
| 画面操作 | 画面上で受け付けたジョブ、または実行中に確認したジョブは、その画面を開いている間は終了状態まで表示する。                                                                               |
| 再表示   | 画面を開き直すと、過去の終了結果は表示対象から外れる。                                                                                                                                 |

### SOQLで参照するデータ

受付権限の確認後、`AccountDeleteSelector` は `with sharing` で取引先を ID の昇順に 1 件選び、同じ行を `FOR UPDATE` でロックする。IDは画面へ返さず、削除対象の取得と削除には実行ユーザーの権限を適用。

```sql
SELECT Id FROM Account WITH SYSTEM_MODE ORDER BY Id LIMIT 1
```

```sql
SELECT Id FROM Account WHERE Id IN :candidates WITH SYSTEM_MODE FOR UPDATE
```

実行状況は `AccessLevel.SYSTEM_MODE` で照会し、`requestedBy` にログインユーザーのIDを指定して本人のジョブだけに限定する。初回は次の条件で最新の1件を取得する。受付済みのジョブIDがある場合は `AND Id = :jobId` を加え、そのジョブだけを追跡する。

```sql
SELECT Id, Status
FROM AsyncApexJob
WHERE CreatedById = :requestedBy AND ApexClass.Name = 'AccountDeleteBatch' AND JobType = 'BatchApex'
ORDER BY CreatedDate DESC, Id DESC
LIMIT 1
```

重複受付の確認では、実行者を限定せずに処理中のジョブがあるかを調べる。他の実行者のジョブ情報は画面に返さない。

```sql
SELECT Id
FROM AsyncApexJob
WHERE ApexClass.Name = 'AccountDeleteBatch' AND JobType = 'BatchApex' AND Status IN ('Holding', 'Queued', 'Preparing', 'Processing')
WITH SYSTEM_MODE
LIMIT 1
```

### クエリの組み立て

取得項目や検索条件を指定する実装は、[AccountDeleteBatchSelector.cls](../../../../force-app/main/default/classes/AccountDeleteBatchSelector.cls)、[AccountDeleteSelector.cls](../../../../force-app/main/default/classes/AccountDeleteSelector.cls)で確認できる。

---

## 操作

初期表示で実行状態を取得。「実行」で確認モーダルを開き、モーダルの「実行」で開始する。「キャンセル」や閉じる操作では起動しない。「状態を更新」で最新の権限とジョブを取得。

---

## エラー判定

実行状況の確認開始時と削除の確認後に前回のエラーと診断を解除する。確認をキャンセルした場合は表示を維持する。

| 判定と動作                                                                                                                                                       |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 各 LWC の Controller が操作・取得・子部品の例外を捕捉。<br>エラー時だけ共通処理で診断情報を生成し、HTML に処理場所と種類を表示。<br>業務エラーと操作可否は維持。 |
| 状態更新で自身の標準ジョブの完了・失敗・中断を確認。                                                                                                             |
| 通信・モーダルの失敗では内部の例外を公開せず、固定メッセージを表示。                                                                                             |
| 送信直前に前回のジョブIDを解除する。                                                                                                                             |
| 受付応答が不明な場合は開始ボタンを無効にし、状態更新で自身の実行中ジョブが見つかれば追跡する。                                                                   |
| 終了履歴だけでは再実行を許可せず、設定のApexジョブを確認してから画面を開き直すよう案内する。                                                                     |
| 受付後の取得失敗でも確認済みジョブIDを保持する。                                                                                                                 |
| 別ジョブの古い完了応答では再実行を許可しない。                                                                                                                   |

---

## 処理詳細

| 手順 | 操作・確認内容                                                                                                                                                                                                       |
| ---- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1    | 初回表示では環境・権限の拒否理由と自身の直近実行を取得。<br>ジョブIDを保持した後の状態確認では、そのIDを検索条件に指定する。<br>実行者・バッチクラス・ジョブ種別も限定し、該当しない場合は最新ジョブへ切り替えない。 |
| 2    | 参照できる全取引先が対象であること、個人取引先を削除すると対応する取引先責任者も削除されることを案内する。                                                                                                           |
| 3    | 確認中・通信中の二重操作を防止し、確認結果がtrueのときだけApexへ要求する。                                                                                                                                           |
| 4    | サーバーは組織共通の取引先1件をロックしてから重複を確認。取引先がない場合はジョブの重複確認だけを行う。選択した行のロックに失敗した場合は登録しない。                                                                |
| 5    | サーバーが返したジョブIDと受付メッセージを表示。受付成功を削除完了とは扱わない。                                                                                                                                     |
| 6    | 同じジョブの終端状態（`Completed`、`Failed`、`Aborted`）を再取得するまで再実行を禁止する。                                                                                                                           |

### 制約・注意事項

専用の「取引先一括削除」タブから開ける。App Builderのアプリケーションページとホームページへも配置できる。特定のFlexiPageは変更しない。自動ポーリングは行わない。開始後に画面を閉じてもバッチは継続する。

### 既知の差異・確認事項

差異なし。[Issue #772](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/772)、[PR #1212](https://github.com/tyoshikawa1106/salesforce-platform-playground/pull/1212)、[PR #1298](https://github.com/tyoshikawa1106/salesforce-platform-playground/pull/1298) と照合し、確認モーダルからの受付と重複確認、Scratch Org・Sandbox に限定する実行条件が一致した。

専用タブを入口として提供する。Chromeでの実削除操作と実メール配信は組織への反映後に確認する。

### テストコード

[テストコードと確認内容](tests.md)
