# 取引先データ品質スキャン

## 機能の用途

| 項目     | 内容                                                                                      |
| -------- | ----------------------------------------------------------------------------------------- |
| 対象     | 利用者が参照できる取引先。データは更新しない                                              |
| 検査項目 | 電話番号、業種、請求先住所、Web サイト、取引先番号の未入力件数                            |
| 実行     | Salesforce アプリのホームから開始。`Database.Cursor` と連鎖する Queueable Apex で分割検査 |
| 結果     | 手動更新で進捗と最終結果を確認                                                            |

### 権限・実行条件

`AccountDataQualityScanAccess` Permission Setが必要です。

| 項目       | 内容                                                                               |
| ---------- | ---------------------------------------------------------------------------------- |
| Account    | Accountの参照権限と検査対象項目のFLS                                               |
| Contact    | Contactの参照権限（個人取引先が有効な組織でAccount参照権限の依存条件を満たすため） |
| 権限セット | `DataQualityScan__c`の作成、参照、更新権限と対象項目のFLS                          |
| Apex       | 対象Apexクラスの実行権限                                                           |

| 必要な権限・前提条件                                                                                                                     |
| ---------------------------------------------------------------------------------------------------------------------------------------- |
| AccountのCursorは`AccessLevel.USER_MODE`で作成し、スキャン管理レコードは`as user`で保存します。<br>共有、CRUD、FLSを超えて処理しません。 |
| `DataQualityScan__c`の内部共有モデルは`ReadWrite`、外部共有モデルは`Private`です。検索とトピックは無効です。                             |

---

## 対象メタデータ

| 担当・参照先                                                                                          | 役割                                                                                                                                                                                           |
| ----------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [lwcLoggerUtils](../../../../force-app/main/default/lwc/lwcLoggerUtils/lwcLoggerUtils.js)             | 診断情報を整形し、重複した状態更新を抑止                                                                                                                                                       |
| 各画面                                                                                                | 例外の種類を判定し、案内・復旧操作・表示状態を管理。診断情報と API 応答本文はコンソールに出力しない                                                                                            |
| 検証                                                                                                  | [対応テスト](../../../../force-app/main/default/lwc/lwcLoggerUtils/__tests__/lwcLoggerUtils.test.js)で安全化と記録条件、画面側のテストで接続を確認                                             |
| [salesforceApiUtils](../../../../force-app/main/default/lwc/salesforceApiUtils/salesforceApiUtils.js) | API 応答を表示用に整形。[共通テスト](../../../../force-app/main/default/lwc/salesforceApiUtils/__tests__/salesforceApiUtils.test.js)で Apex・UI API 形式、複数メッセージの順序、代替文言を確認 |
| エラー時                                                                                              | 画面状態と復旧操作は各画面で管理                                                                                                                                                               |
| [画面・帳票の構成一覧](../../screen-and-report-components.md)                                         | Apex・テストクラス・補助 LWC・共通部品の対応                                                                                                                                                   |

### 画面・JavaScript

| 種別       | 実装・設定                                                                                                                     | 役割                                           |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------- |
| LWC        | [accountDataQualityScan](../../../../force-app/main/default/lwc/accountDataQualityScan/accountDataQualityScan.js)              | 品質スキャンの開始・状態・集計結果を表示       |
| JavaScript | [accountDataQualityScan.js](../../../../force-app/main/default/lwc/accountDataQualityScan/accountDataQualityScan.js)           | 初期取得・スキャン受付・状態更新を制御         |
| JavaScript | [accountDataQualityScanLogic.js](../../../../force-app/main/default/lwc/accountDataQualityScan/accountDataQualityScanLogic.js) | スキャン状態・進捗・操作可否の表示モデルを生成 |

### Apexコードと対応テスト

| Apex本体                                                                                                            | 役割                                                     | 対応するテストクラス                                                                                                        |
| ------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| [AccountDataQualityScanController](../../../../force-app/main/default/classes/AccountDataQualityScanController.cls) | 取引先データ品質スキャンLWCのApexクラスの実行            | [AccountDataQualityScanControllerTest](../../../../force-app/main/default/classes/AccountDataQualityScanControllerTest.cls) |
| [AccountDataQualityScanQueueable](../../../../force-app/main/default/classes/AccountDataQualityScanQueueable.cls)   | Cursorを分割取得して取引先データ品質を集計する非同期処理 | [AccountDataQualityScanQueueableTest](../../../../force-app/main/default/classes/AccountDataQualityScanQueueableTest.cls)   |
| [AccountDataQualityScanSelector](../../../../force-app/main/default/classes/AccountDataQualityScanSelector.cls)     | 取引先Cursorとスキャン管理レコードのデータアクセス       | [AccountDataQualityScanSelectorTest](../../../../force-app/main/default/classes/AccountDataQualityScanSelectorTest.cls)     |
| [AccountDataQualityScanService](../../../../force-app/main/default/classes/AccountDataQualityScanService.cls)       | 取引先データ品質の判定とスキャン状態遷移                 | [AccountDataQualityScanServiceTest](../../../../force-app/main/default/classes/AccountDataQualityScanServiceTest.cls)       |
| [AccountDataQualityScanWrapper](../../../../force-app/main/default/classes/AccountDataQualityScanWrapper.cls)       | 取引先データ品質スキャンの画面表示値                     | [AccountDataQualityScanWrapperTest](../../../../force-app/main/default/classes/AccountDataQualityScanWrapperTest.cls)       |

テストデータの準備は、対応する対応するテストクラスの内部で管理します。

### 設定・権限

| 種別                   | 実装・設定                                                         | 役割                                                                                                                                                                      |
| ---------------------- | ------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| FlexiPage              | `HomeFlexiPage`                                                    | ホームのメイン領域でデータボードの直下に同じ幅で配置                                                                                                                      |
| CustomObject・関連設定 | `DataQualityScan__c`                                               | スキャン状態、進捗、集計結果、最終エラーを保持                                                                                                                            |
| CustomField            | `DataQualityScan__c.Active_Key__c`                                 | Accountスキャンの同時実行を防ぐ一意キー                                                                                                                                   |
| CustomField            | `DataQualityScan__c.Status__c`                                     | `Pending`、`Running`、`Completed`、`Failed`を保持                                                                                                                         |
| CustomField            | `DataQualityScan__c.Target_Object__c`                              | MVPでは`Account`を保持                                                                                                                                                    |
| CustomField            | `DataQualityScan__c.Total_Count__c`                                | スキャン管理項目                                                                                                                                                          |
| CustomField            | `DataQualityScan__c.Processed_Count__c`                            | スキャン管理項目                                                                                                                                                          |
| CustomField            | `DataQualityScan__c.Missing_Phone_Count__c`                        | スキャン管理項目                                                                                                                                                          |
| CustomField            | `DataQualityScan__c.Missing_Industry_Count__c`                     | スキャン管理項目                                                                                                                                                          |
| CustomField            | `DataQualityScan__c.Missing_Address_Count__c`                      | スキャン管理項目                                                                                                                                                          |
| CustomField            | `DataQualityScan__c.Missing_Website_Count__c`                      | スキャン管理項目                                                                                                                                                          |
| CustomField            | `DataQualityScan__c.Missing_Account_Number_Count__c`               | スキャン管理項目                                                                                                                                                          |
| CustomField            | `DataQualityScan__c.Started_At__c`                                 | スキャン管理項目                                                                                                                                                          |
| CustomField            | `DataQualityScan__c.Completed_At__c`                               | スキャン管理項目                                                                                                                                                          |
| CustomField            | `DataQualityScan__c.Error_Message__c`                              | スキャン管理項目                                                                                                                                                          |
| CustomField            | `DataQualityScan__c.Requested_By__c`                               | スキャン管理項目                                                                                                                                                          |
| Layout                 | `DataQualityScan__c-データ品質スキャンレイアウト`                  | Name、Owner、監査項目を表示する標準レイアウト                                                                                                                             |
| 設定                   | `DataQualityScan__c-en_US`                                         | 英語ロケールでオブジェクト名を表示する翻訳                                                                                                                                |
| CustomObject・関連設定 | `DataQualityScan__c`                                               | Sharing Rules: 共有ルールなし                                                                                                                                             |
| CustomObject・関連設定 | `DataQualityScan__c`                                               | Topics for Objects: トピック無効                                                                                                                                          |
| 権限セット             | 取引先データ品質スキャンアクセス（`AccountDataQualityScanAccess`） | PermissionSet（表示ラベル: 「取引先データ品質スキャンアクセス」）: Account・Contact参照、スキャン対象項目の参照、スキャン管理データの読み書き、関連Apexクラスへのアクセス |

### 構成上の補足

| 項目       | 内容                                                                                                                     |
| ---------- | ------------------------------------------------------------------------------------------------------------------------ |
| 受付       | 受付レコードの一意制約などで保存が拒否された場合は、Salesforce が返した各 DML メッセージの原文とステータスコードを表示。 |
| Controller | Controllerは開始時に状態レコードをUSER_MODEで作成し、Queueableは受付後の状態をUSER_MODEで更新します。                    |
| 開始失敗   | 開始処理が例外で終了した場合、作成したレコードもロールバックされます。                                                   |
| Service    | Serviceは保存対象の生成と判定・集計に限定し、区間集計と失敗判定では元のレコードを変更せず新しい状態を返します。          |
| 呼び出し元 | Controllerは画面から呼び出すApexメソッドから検証し、テストのためのService・Selectorの差し替え用フィールドは持ちません。  |

### 関連コンポーネント

| 構成要素                                  |
| ----------------------------------------- |
| Salesforce標準のAccount                   |
| Salesforce標準のQueueable ApexとFinalizer |

---

## アクセスするデータ・項目

対象レコードの取得には次のSOQLを使用。

```sql
SELECT Id, Phone, Industry, BillingStreet, BillingCity, BillingState,
       BillingPostalCode, BillingCountry, Website, AccountNumber
FROM Account ORDER BY Id
```

LWCは次を表示。

| 対象データと操作範囲             |
| -------------------------------- |
| ステータス                       |
| 対象総件数、処理済み件数、進捗率 |
| 検査項目ごとの不足件数           |
| 開始日時、終了日時               |
| 失敗時の利用者向けエラー         |

| 対象データと操作範囲                                                                                                                                                       |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ステータスまたはエラー文言が未設定の場合は空文字列、件数または進捗率が未設定の場合は `0` としてLWCへ返します。<br>開始日時と終了日時は未到達の状態で `null` を許容します。 |
| 更新するのは`DataQualityScan__c`だけです。Accountレコードは更新しません。                                                                                                  |

### SOQLで参照するデータ

```sql
SELECT Id, Status__c
FROM DataQualityScan__c
WHERE Active_Key__c = :AccountDataQualityScanService.ACCOUNT_ACTIVE_KEY
WITH USER_MODE
LIMIT 1
```

```sql
SELECT Id, Status__c, Total_Count__c, Processed_Count__c, Missing_Phone_Count__c, Missing_Industry_Count__c, Missing_Address_Count__c, Missing_Website_Count__c, Missing_Account_Number_Count__c, Started_At__c, Completed_At__c, Error_Message__c
FROM DataQualityScan__c
WITH USER_MODE
ORDER BY CreatedDate DESC
LIMIT 1
```

```sql
SELECT Id, Status__c, Active_Key__c, Total_Count__c, Processed_Count__c, Missing_Phone_Count__c, Missing_Industry_Count__c, Missing_Address_Count__c, Missing_Website_Count__c, Missing_Account_Number_Count__c, Started_At__c, Completed_At__c, Error_Message__c
FROM DataQualityScan__c
WHERE Id = :scanId
WITH USER_MODE
LIMIT 1
```

### クエリの組み立て

取得項目や検索条件を指定する実装は、[AccountDataQualityScanSelector.cls](../../../../force-app/main/default/classes/AccountDataQualityScanSelector.cls)で確認できます。

---

## 操作

| 操作と結果                                                                                                                   |
| ---------------------------------------------------------------------------------------------------------------------------- |
| 利用者が「スキャンを開始」を押したことを開始入力とします。対象条件、検査項目、分割件数は利用者入力で変更できません。         |
| 対象は、開始利用者が`USER_MODE`で参照できるすべてのAccountです。Person Accountが有効な組織ではPerson Accountも除外しません。 |

---

## エラー判定

| 項目             | 内容                                                                                                                                                                                                                                                                                           |
| ---------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 例外の捕捉       | 操作・取得処理と子部品の例外は各LWCのControllerで捕捉し、同じバンドルのLogicで診断情報を生成してHTML内に処理場所・種類を表示。<br>既存の業務エラーと操作可否は維持します。<br>診断ログはエラー時だけ生成します。                                                                               |
| 結果取得と開始時 | 結果取得と開始の入口でAccountと`DataQualityScan__c`の参照権限を確認。<br>いずれかが不足する場合は、`accessErrorMessage`に権限確認の案内を返し、スキャン検索、管理レコード作成、Queueable登録を行いません。                                                                                     |
| 結果取得と開始時 | 通常応答の同項目は空文字列で、参照可能な履歴がない場合の応答は従来どおり`null`です。                                                                                                                                                                                                           |
| 画面の動作       | LWCはこの専用項目で権限不足を判別し、保持していた結果を消してエラーだけを表示し、開始操作を無効にします。<br>履歴なしや0件として表示しません。<br>状態更新は可能とし、権限回復後の正常応答で通常表示と操作へ戻ります。<br>参照可能な利用者には、実行者で絞り込まず共有範囲内の最新結果を表示。 |
| 開始処理         | LWCは開始成功時の応答を保持してから最新状態を再取得します。<br>その再取得が失敗しても開始失敗と通知せず、確認済みの実行状態を保持して重複開始を抑止し、状態更新から再試行できます。                                                                                                            |
| 受付レコード     | 受付レコードの作成でエラーがあった場合は、Salesforce が返した各エラーの本文を表示。実行中スキャンがある場合は、新しい開始を拒否して完了後の再実行を案内します。                                                                                                                                |
| 受付レコード     | Queueableが未処理例外で終了した場合はFinalizerが`Failed`、終了日時、最終エラー（DML 失敗は Salesforce の本文、その他の内部障害はスキャン失敗の案内）を保存し、同時実行防止キーを解放します。                                                                                                   |
| 管理画面         | LWCと管理レコードにはSOQL、スタックトレース、内部ID、個人情報を含む例外詳細を表示しません。                                                                                                                                                                                                    |

### 管理者による実行中キーの復旧

| 項目      | 内容                                                                                                                                                                                                                                  |
| --------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 受付時    | 受付時に設定する一意キー `Active_Key__c = 'Account'` は、正常完了時またはFinalizerによる失敗状態の保存時に解除されます。                                                                                                              |
| 実行中    | 初回または後続のQueueableが実行開始前に中止されると、そのジョブではFinalizerが登録されません。                                                                                                                                        |
| Finalizer | Finalizer自体が失敗した場合も、キーが残って次回の開始を妨げることがあります。                                                                                                                                                         |
| 解除条件  | **停止を確認できない場合は更新しません。<br>** 経過時間、進捗の停滞、単一ジョブの終了、ジョブ履歴が見つからないことだけでは、停止したと判断できません。<br>復旧のためにジョブを中止したり、管理レコードを削除したりしないでください。 |

#### 1. 管理レコードとジョブを照合する

対象組織で全利用者のスキャンとApexジョブを参照できる管理者が、次のSOQLで確認します。確認中は新規スキャンの開始を控えるよう利用者に案内します。

```sql
SELECT Id, Target_Object__c, Status__c, Active_Key__c, Requested_By__c,
       Started_At__c, LastModifiedDate, Processed_Count__c, Total_Count__c
FROM DataQualityScan__c
WHERE Active_Key__c = 'Account'
```

| 項目       | 内容                                                                                                                            |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------- |
| 対象あり   | 対象が1件で、対象オブジェクトが `Account`、状態が `Pending` または `Running` の場合に限り、レコードIDと更新前の各値を控えます。 |
| 対象なし   | 該当なしの場合は解除不要です。                                                                                                  |
| 状態の矛盾 | 状態に矛盾がある場合は更新せず調査します。                                                                                      |

```sql
SELECT Id, ParentJobId, CreatedById, CreatedDate, Status, CompletedDate, NumberOfErrors
FROM AsyncApexJob
WHERE ApexClass.Name = 'AccountDataQualityScanQueueable'
AND JobType = 'Queueable'
ORDER BY CreatedDate DESC
```

| 項目         | 内容                                                                                                                                    |
| ------------ | --------------------------------------------------------------------------------------------------------------------------------------- |
| 管理レコード | 管理レコードにジョブIDは保存されません。                                                                                                |
| 要求者       | 要求者とジョブ作成者、開始日時と各ジョブの作成・終了日時、進捗と最終更新日時を照合し、［設定］の［Apex ジョブ］や障害記録も確認します。 |
| 親ジョブ     | 親ジョブが完了しても後続ジョブが登録されるため、同じクラスの全利用者のジョブを確認。                                                    |

| 項目       | 内容                                                                                                                                                                         |
| ---------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 実行中     | 待機中・実行中など、`Completed`、`Failed`、`Aborted` 以外のジョブが1件でもあれば操作を中止します。全件を確認できない場合も同様です。                                         |
| 連鎖の中止 | 対象の連鎖が中止された記録、または失敗後のFinalizerの異常終了記録を確認。<br>対象との対応が曖昧な場合やFinalizerがまだ更新する可能性がある場合は、解除せず調査を継続します。 |

#### 2. 停止を確認した1件だけを更新する

| 確認項目                                                                                       |
| ---------------------------------------------------------------------------------------------- |
| 更新直前に両方の照会を再実行します。                                                           |
| 対象ID、キー、状態、最終更新日時、処理件数が変わった場合や新たなジョブがある場合は中止します。 |
| 管理者が組織で許可されたレコード編集手段で対象IDを指定し、次の4項目を一度に保存します。        |
| キーだけの解除や一括更新は行いません。                                                         |

| 項目               | 設定値                                                                           |
| ------------------ | -------------------------------------------------------------------------------- |
| `Status__c`        | `Failed`                                                                         |
| `Completed_At__c`  | 復旧操作時の現在日時                                                             |
| `Error_Message__c` | 確認した復旧理由（例「ジョブの中止を確認し、管理者が失敗状態に更新しました。」） |
| `Active_Key__c`    | 値を消去して空にする（文字列の `null` は入力しない）                             |

要求者、開始日時、集計済み件数は維持します。エラー欄には個人情報や内部の例外詳細を記載しません。保存に失敗した場合は再実行せず、権限や入力エラーを確認。

#### 3. 復旧を確認する

| 確認項目                                                                                                            |
| ------------------------------------------------------------------------------------------------------------------- |
| 控えたIDで元のレコードを開き、4項目の保存と集計値の維持を確認。                                                     |
| 最初の照会でキーが残っていないことを確認し、画面の状態を更新。                                                      |
| 新しい実行が既にあればそのキーには触れません。                                                                      |
| 再実行が必要な場合は画面から1回だけ開始し、新しいレコードで最初から処理が進み、完了時にキーが解除されることを確認。 |

---

## 処理詳細

| 手順 | 操作・確認内容                                                                                                                                                                                                                                                                                                         |
| ---- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1    | Accountと`DataQualityScan__c`の参照権限を確認し、`Pending`または`Running`のAccountスキャンがないことを確認。                                                                                                                                                                                                           |
| 2    | 利用者が参照できるAccountの`Database.Cursor`を作成し、対象総件数を`DataQualityScan__c`へ保存します。                                                                                                                                                                                                                   |
| 3    | Cursor残件数を分割件数で割って切り上げた必要段数（対象なしでも初回ジョブは必要）を `AsyncOptions.MaximumQueueableStackDepth` に設定し、初回の [AccountDataQualityScanQueueable](../../../../force-app/main/default/classes/AccountDataQualityScanQueueable.cls) を登録します。<br>後続ジョブはこの上限を引き継ぎます。 |
| 4    | QueueableごとにCursorから分割件数を上限に取得し、項目不足を集計します。                                                                                                                                                                                                                                                |
| 5    | 処理済み位置と累積件数を保存し、残りがあればCursorと次位置を次のQueueableへ引き継ぎます。                                                                                                                                                                                                                              |
| 6    | 全取得位置を処理したら`Completed`へ変更し、終了日時を保存。                                                                                                                                                                                                                                                            |
| 7    | LWCは自動ポーリングせず、「スキャン状態を更新」の操作で最新状態を再取得します。                                                                                                                                                                                                                                        |

### 品質判定

| 集計項目   | 不足条件                                                                                            |
| ---------- | --------------------------------------------------------------------------------------------------- |
| 電話番号   | `Account.Phone`が空                                                                                 |
| 業種       | `Account.Industry`が空                                                                              |
| 請求先住所 | `BillingStreet`、`BillingCity`、`BillingState`、`BillingPostalCode`、`BillingCountry`のいずれかが空 |
| Webサイト  | `Account.Website`が空                                                                               |
| 取引先番号 | `Account.AccountNumber`が空                                                                         |

### 状態遷移と重複防止

```text
Pending -> Running -> Completed
                  \-> Failed
```

| 項目   | 内容                                                                                    |
| ------ | --------------------------------------------------------------------------------------- |
| 開始時 | `Pending`または`Running`の間は`Active_Key__c`へ`Account`を設定。                        |
| 一意性 | この項目の一意制約により、画面のボタン制御とは別に同時開始を拒否します。                |
| 完了時 | `Completed`または`Failed`へ移るとキーを空にし、新しいスキャンを開始できるようにします。 |

### 制約・注意事項

| 制約・注意点                                                                                  |
| --------------------------------------------------------------------------------------------- |
| 1 Queueableの取得件数は500件固定です。                                                        |
| 自動ポーリングとPlatform Event通知は行いません。                                              |
| 途中位置からの再開は行わず、失敗後は新しいスキャンとして最初から実行します。                  |
| 過去のスキャン管理レコードを自動削除しません。                                                |
| 複数オブジェクト、CSV出力、自動修正、任意項目設定には対応しません。                           |
| Cursorはガバナ制限を回避する機能ではなく、各`fetch()`と取得行はSOQL関連の制限へ加算されます。 |

### 既知の差異・確認事項

| 項目       | 内容                                                                                                                                                                                            |
| ---------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 確認状況   | 状態: 未確認（承認済み要求または外部契約との比較元を特定していません）                                                                                                                          |
| 組織       | 組織上の確認では、分割境界をまたぐ完了、複数段のQueueable連鎖、端数区間の集計を検証します。実行結果は対象変更のPRとログへ記録します。                                                           |
| ブラウザー | LWCのChrome上での動作と、Permission Setを割り当てた利用者権限での操作は、対象組織で別途確認が必要です。                                                                                         |
| 実データ   | 実データによるQueueable連鎖と、実障害時のFinalizerによる失敗記録は、組織上で別途確認が必要です。<br>Finalizerの失敗記録テストはコンテキストmockを使用し、実際の非同期障害の再現とは区別します。 |

### テストコード

[テストコードと確認内容](tests.md)
