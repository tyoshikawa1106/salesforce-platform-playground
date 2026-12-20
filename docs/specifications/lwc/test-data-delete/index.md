# テストデータ一括削除画面

## 機能の用途

| 項目                         | 内容                                                                                        |
| ---------------------------- | ------------------------------------------------------------------------------------------- |
| 用途                         | Scratch Org・Sandboxでテストデータを再作成する前に、子から親の順に削除                      |
| **削除範囲**                 | **投入対象オブジェクトの全レコード**。seed の識別値・投入履歴で絞り込まず、手動作成分も削除 |
| 確認中に画面を離れた場合     | 確認は無効。画面を開き直して再確認                                                          |
| 受付要求の送信後に戻った場合 | 送信済みの要求の結果を待つ                                                                  |

### 権限・実行条件

| 項目         | 内容                                                                                                                                                                                                                                                                          |
| ------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 環境         | Scratch Org・Sandbox（`Organization.IsSandbox = true`）のみ許可する。                                                                                                                                                                                                         |
| 実効権限     | `UserPermissionAccess.PermissionsModifyAllData`が有効であること。プロファイル名や単独の権限セット割当から推測しない。                                                                                                                                                         |
| 権限セット   | `PermissionsQueryAllFiles`は実行条件に含めない。<br>ファイルの削除と残件数確認は実行ユーザーが照会できる範囲に限られ、照会できないファイルの削除完了は保証しない。                                                                                                            |
| オブジェクト | 存在する対象オブジェクトの参照・クエリ・削除権限が必要。                                                                                                                                                                                                                      |
| アプリ       | Salesforceアプリと`TestDataDelete`タブへのアクセスが必要。<br>`SalesforceApplication`でアプリを、`TestDataDeleteAccess`でタブを表示する。                                                                                                                                     |
| Apex         | LWCから呼ぶ[TestDataDeleteController](../../../../force-app/main/default/classes/TestDataDeleteController.cls)へのアクセスが必要。<br>`TestDataDeleteAccess`でControllerの実行権限を付与する。<br>`Modify All Data`は付与しないため、プロファイルなどで実効権限を別途満たす。 |
| 残件数       | 残件数が未確認、全件ゼロ、権限不足、処理中、受付不明の場合は開始できない。                                                                                                                                                                                                    |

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

| 種別       | 実装・設定                                                                                             | 役割                                                               |
| ---------- | ------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------ |
| LWC        | [testDataDelete](../../../../force-app/main/default/lwc/testDataDelete/testDataDelete.js)              | Lightning App Builder、ホームページ、Lightningタブへ配置する画面。 |
| JavaScript | [testDataDelete.js](../../../../force-app/main/default/lwc/testDataDelete/testDataDelete.js)           | 実行条件・残件数の取得、確認ダイアログ、削除受付を制御。           |
| JavaScript | [testDataDeleteLogic.js](../../../../force-app/main/default/lwc/testDataDelete/testDataDeleteLogic.js) | 対象行、状態、開始可否を生成。                                     |

### Apexコードと対応テスト

| Apex本体                                                                                                  | 役割                                                             | 対応するテストクラス                                                                                              |
| --------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| [TestDataDeleteBatch](../../../../force-app/main/default/classes/TestDataDeleteBatch.cls)                 | 対象オブジェクト全件を子から親へ直列削除                         | [TestDataDeleteBatchTest](../../../../force-app/main/default/classes/TestDataDeleteBatchTest.cls)                 |
| [TestDataDeleteBatchSelector](../../../../force-app/main/default/classes/TestDataDeleteBatchSelector.cls) | バッチの実効権限、削除対象、標準ジョブを取得                     | [TestDataDeleteBatchSelectorTest](../../../../force-app/main/default/classes/TestDataDeleteBatchSelectorTest.cls) |
| [TestDataDeleteBatchService](../../../../force-app/main/default/classes/TestDataDeleteBatchService.cls)   | オブジェクト単位の削除可否、結果集計、次の処理への継続条件を判定 | [TestDataDeleteBatchServiceTest](../../../../force-app/main/default/classes/TestDataDeleteBatchServiceTest.cls)   |
| [TestDataDeleteBatchWrapper](../../../../force-app/main/default/classes/TestDataDeleteBatchWrapper.cls)   | テストデータ削除の固定対象とバッチ間で受け渡す集計値             | [TestDataDeleteBatchWrapperTest](../../../../force-app/main/default/classes/TestDataDeleteBatchWrapperTest.cls)   |
| [TestDataDeleteController](../../../../force-app/main/default/classes/TestDataDeleteController.cls)       | テストデータ一括削除画面の参照と実行受付                         | [TestDataDeleteControllerTest](../../../../force-app/main/default/classes/TestDataDeleteControllerTest.cls)       |
| [TestDataDeleteSelector](../../../../force-app/main/default/classes/TestDataDeleteSelector.cls)           | 削除画面の実効権限、残件数、標準ジョブを検索                     | [TestDataDeleteSelectorTest](../../../../force-app/main/default/classes/TestDataDeleteSelectorTest.cls)           |
| [TestDataDeleteService](../../../../force-app/main/default/classes/TestDataDeleteService.cls)             | テストデータ削除の共通定義・実行条件と画面応答                   | [TestDataDeleteServiceTest](../../../../force-app/main/default/classes/TestDataDeleteServiceTest.cls)             |
| [TestDataDeleteWrapper](../../../../force-app/main/default/classes/TestDataDeleteWrapper.cls)             | 削除画面に返す実行条件、対象一覧、残件数、標準ジョブ             | [TestDataDeleteWrapperTest](../../../../force-app/main/default/classes/TestDataDeleteWrapperTest.cls)             |

テストデータの準備は、対応するテストクラスの内部で管理する。

### 設定・権限

| 種別       | 実装・設定                                             | 役割                                                                               |
| ---------- | ------------------------------------------------------ | ---------------------------------------------------------------------------------- |
| 設定       | `TestDataDelete`                                       | CustomTab、「Salesforce」CustomApplication: 画面を開くためのタブとナビゲーション。 |
| 権限セット | テストデータ一括削除アクセス（`TestDataDeleteAccess`） | PermissionSet: 削除タブの表示とControllerの実行権限。                              |

### 関連コンポーネント

| 構成要素                                                                              |
| ------------------------------------------------------------------------------------- |
| [テストデータ削除バッチ](../../apex/batches/test-data-delete/index.md)                |
| [テストデータ投入](../../scripts/test-data-import/index.md)                           |
| [削除手順](../../../deployment/test-data-delete.md)                                   |
| `TestDataDeleteService.getEnvironment`: `OrgEnvironment.isSandbox()` による共通判定。 |
| `UserPermissionAccess`: 現在ユーザーの合成済み実効権限。                              |
| `AsyncApexJob`: 削除処理の標準ジョブ。                                                |

---

## アクセスするデータ・項目

組織名、削除順序、オブジェクト名、残件数、実行中の有無、受付ジョブIDとその状態を表示。実際の更新対象はバッチ仕様を参照。投入履歴・独自の実行ログ用オブジェクトは作成しない。

### SOQLで参照するデータ

```sql
SELECT IsSandbox
FROM Organization
WITH SYSTEM_MODE
LIMIT 1
```

```sql
SELECT PermissionsModifyAllData
FROM UserPermissionAccess
WITH SYSTEM_MODE
LIMIT 1
```

```sql
SELECT Id, NumberOfErrors
FROM AsyncApexJob
WHERE Id = :jobId AND ApexClass.Name = 'TestDataDeleteBatch'
WITH SYSTEM_MODE
```

```sql
SELECT Id
FROM AsyncApexJob
WHERE ApexClass.Name = 'TestDataDeleteBatch' AND JobType = 'BatchApex' AND Id != :jobId AND Status IN ('Holding', 'Queued', 'Preparing', 'Processing')
WITH SYSTEM_MODE
LIMIT 1
```

```sql
SELECT Id
FROM AsyncApexJob
WHERE ApexClass.Name = 'TestDataDeleteBatch' AND JobType = 'BatchApex' AND Status IN ('Holding', 'Queued', 'Preparing', 'Processing')
WITH SYSTEM_MODE
LIMIT 1
```

```sql
SELECT Id, Status, JobItemsProcessed, TotalJobItems, NumberOfErrors
FROM AsyncApexJob
WHERE Id = :jobId AND CreatedById = :UserInfo.getUserId() AND ApexClass.Name = 'TestDataDeleteBatch' AND JobType = 'BatchApex'
WITH SYSTEM_MODE
```

### クエリの組み立て

取得項目や検索条件を指定する実装は、[TestDataDeleteBatchSelector.cls](../../../../force-app/main/default/classes/TestDataDeleteBatchSelector.cls)、[TestDataDeleteSelector.cls](../../../../force-app/main/default/classes/TestDataDeleteSelector.cls)で確認できる。

---

## 操作

画面の「全件削除」と確認ダイアログの承認で開始する。オブジェクト名や順序を利用者が変更する機能はない。受付時は確認文字列をApexへ渡すが、認可は別途サーバーで判定する。

---

## エラー判定

実行状況・残件数の確認開始時と削除の確認後に前回のエラーと診断を解除する。確認をキャンセルした場合は表示を維持する。

| 項目       | 内容                                                                                                                                                                                                                                       |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 例外の捕捉 | 操作・取得処理と子部品の例外は各LWCのControllerで捕捉し、共通処理で診断情報を生成してHTML内に処理場所・種類を表示。<br>既存の業務エラーと操作可否は維持する。<br>診断情報はエラー時だけ生成する。                                          |
| 問い合わせ | 問い合わせの失敗時は状態を未確認に戻し、開始を抑止する。<br>削除要求の応答が失われた場合は「受付不明」を維持し、自動再送しない。<br>Apexジョブで状況を確認してから画面を開き直す。                                                         |
| 受付ジョブ | 受付したジョブはIDで追跡し、最新ジョブへ置き換えない。受付ジョブは連続実行の最初の一件なので、その終了を全体完了と表示しない。                                                                                                             |
| 受付ジョブ | 受付ジョブ終了後に通常データが残る場合は「削除停止・残件数あり」と表示し、後続の停止理由は結果メールで確認し、想定外のエラーや中断は設定のApexジョブでも確認する。                                                                         |
| 対象一覧   | 対象一覧・依存順序と実行環境の判定は[TestDataDeleteService](../../../../force-app/main/default/classes/TestDataDeleteService.cls)で画面・バッチから共用する。<br>画面はバッチ用Service・状態Wrapperへ依存しない。                          |
| 対象一覧   | バッチも共通定義の参照に同じServiceを使用し、集計・継続判定はBatchServiceが担当する。<br>[TestDataDeleteBatchWrapper](../../../../force-app/main/default/classes/TestDataDeleteBatchWrapper.cls)はバッチ間の位置・集計状態だけを保持する。 |

---

## 処理詳細

| 手順 | 操作・確認内容                                                                                                                                                                               |
| ---- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1    | 組織と実効権限を確認し、固定の対象一覧を表示する。                                                                                                                                           |
| 2    | 有効な各オブジェクトの残件数を別々のApex要求で取得する。権限不足・取得失敗はゼロ件と扱わない。                                                                                               |
| 3    | 全件削除を確認後、Apexで権限と重複を再確認して最初のバッチを登録する。                                                                                                                       |
| 4    | 「実行状況・残件数を確認」で標準ジョブと件数を再取得する。件数照会中に削除処理が終了した場合は、終了後の残件数とジョブ状態を再取得して表示と再実行可否を決める。定期的な自動更新は行わない。 |

### 制約・注意事項

| 項目             | 内容                                                                                                                                                                                                                                                                                                                                                        |
| ---------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 残件数           | 各残件数はその行の照会時点の値で、全オブジェクトを同一トランザクションで集計したものではない。処理中のデータ投入・編集は停止する。                                                                                                                                                                                                                          |
| 表示範囲         | 画面は現在の残件数と標準ジョブ状態を示し、削除成功・失敗の累計は表示しない。<br>バッチ間で引き継いだ累計件数は結果メールで通知する。<br>独自の履歴レコードとして保存せず、画面再表示時に過去の累計を復元する機能は持たない。<br>通知する件数の範囲と送信条件は[バッチ仕様の結果メール](../../apex/batches/test-data-delete/index.md#結果メール)を参照する。 |
| 画面を閉じた場合 | 画面を閉じても受け付けたバッチは継続する。<br>匿名Apex用の起動スクリプトやSchedulerは提供しない。<br>Apexを実行・変更できる管理者からの呼び出しを技術的に封鎖する仕組みではない。                                                                                                                                                                           |
| バッチ           | `TestDataDelete` Lightningタブを「Salesforce」アプリのナビゲーション末尾に配置する。アクセスできる管理者が画面を開いて実行する。                                                                                                                                                                                                                            |

### 既知の差異・確認事項

差異なし。[Issue #782](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/782)、[PR #1298](https://github.com/tyoshikawa1106/salesforce-platform-playground/pull/1298) と照合し、削除範囲、実行権限、Scratch Org・Sandbox に限定する受付条件が一致した。

手動作成分も削除対象に含むため、実行前に対象組織の管理者に削除範囲と残すべきデータの有無を確認する。

### テストコード

[テストコードと確認内容](tests.md)
