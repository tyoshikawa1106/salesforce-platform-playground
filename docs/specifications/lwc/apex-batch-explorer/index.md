# Apexバッチエクスプローラー

## 機能の用途

Salesforceアプリの「Apexバッチエクスプローラー」で、予約、クラス定義、実行履歴を参照し、監査資料をCSVで出力する。

### 権限・実行条件

| 制約・注意点                                                                           |
| -------------------------------------------------------------------------------------- |
| `ApexBatchExplorerAccess` はタブと Apex コントローラーへのアクセスを付与する。         |
| SalesforceApplication権限セットにタブとコントローラーへのアクセスを追加する。          |
| 利用者には別途、設定・定義を参照する権限が必要。                                       |
| 取得するデータは標準オブジェクトの可視範囲に従う。                                     |
| 管理パッケージ等の可視性や履歴保持期間により一覧に現れない場合がある。                 |
| データは照会時点で取得可能なものに限り、過去の構成や履歴をこの画面に蓄積しない。       |
| 取得基準日時は照会開始時刻であり、複数ページの取得中にジョブの状態が変わる場合がある。 |

---

## 対象メタデータ

| 対象資材                                                                                                                                                                                                                                                                                   |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| カスタムタブ `ApexBatchExplorer` が `apexBatchExplorer` を開く。                                                                                                                                                                                                                           |
| 画面操作とページ取得は [apexBatchExplorer.js](../../../../force-app/main/default/lwc/apexBatchExplorer/apexBatchExplorer.js)、日時、表示列、CRONの表記、CSVは [apexBatchExplorerLogic.js](../../../../force-app/main/default/lwc/apexBatchExplorer/apexBatchExplorerLogic.js) が担当する。 |
| [salesforceApiUtils](../../../../force-app/main/default/lwc/salesforceApiUtils/salesforceApiUtils.js) の `DatatablePreferences` で、利用者が変更した列幅と折り返し設定をタブごとに保持し、表の再表示時に復元する。                                                                         |

| 本体                                                                                                      | 責務                                       | 対応するテスト                  |
| --------------------------------------------------------------------------------------------------------- | ------------------------------------------ | ------------------------------- |
| [ApexBatchExplorerController](../../../../force-app/main/default/classes/ApexBatchExplorerController.cls) | 公開入口、権限確認、照会の順序             | ApexBatchExplorerControllerTest |
| [ApexBatchExplorerSelector](../../../../force-app/main/default/classes/ApexBatchExplorerSelector.cls)     | 利用者権限でのSOQL                         | ApexBatchExplorerSelectorTest   |
| [ApexBatchExplorerService](../../../../force-app/main/default/classes/ApexBatchExplorerService.cls)       | 検索条件、予約の紐づけ、集計結果の組み立て | ApexBatchExplorerServiceTest    |
| [ApexBatchExplorerWrapper](../../../../force-app/main/default/classes/ApexBatchExplorerWrapper.cls)       | 基準時刻、表示行、次ページの境界           | ApexBatchExplorerWrapperTest    |

---

## アクセスするデータ・項目

すべて利用者権限で参照する。動的SOQLは `AccessLevel.USER_MODE` で実行する。レコードの登録・更新・削除は行わない。

### 各ページの権限確認

```sql
SELECT PermissionsViewSetup FROM UserPermissionAccess WITH USER_MODE LIMIT 1
```

### ジョブ予定とスケジューラクラス

取得開始時刻（`cutoff`）までの予約を取得し、予約IDからクラスを照合する。

```sql
SELECT Id, CreatedDate, CronExpression, TimeZoneSidKey, NextFireTime, PreviousFireTime, StartTime, EndTime, State,
    OwnerId, CronJobDetail.Name, CronJobDetail.JobType
FROM CronTrigger
WHERE CronJobDetail.JobType IN ('7','9') AND State NOT IN ('COMPLETE','DELETED') AND CreatedDate <= :cutoff
WITH USER_MODE ORDER BY CronJobDetail.Name, Id
```

```sql
SELECT CronTriggerId triggerKey, ApexClassId classKey, ApexClass.Name classLabel, ApexClass.NamespacePrefix namespacePrefix
FROM AsyncApexJob
WHERE JobType = 'ScheduledApex' AND CronTriggerId IN :triggerIds AND ApexClassId != null
WITH USER_MODE GROUP BY CronTriggerId, ApexClassId, ApexClass.Name, ApexClass.NamespacePrefix
```

ジョブ予定では所有者名も取得する。

```sql
SELECT Id, Name FROM User WHERE Id IN :ownerIds WITH USER_MODE
```

### バッチクラスとスケジューラクラス

| 項目               | 内容                                                                                                                                    |
| ------------------ | --------------------------------------------------------------------------------------------------------------------------------------- |
| バッチクラス       | バッチクラスは `interfaceName` に `Batchable`、`namespacePrefix` に `Database` を指定する。                                             |
| スケジューラクラス | スケジューラクラスはそれぞれ `Schedulable`、`System` を指定し、末尾の `ApexClass.LengthWithoutComments` を `ApexClassId` に置き換える。 |
| 先頭ページ         | 先頭ページでは `DurableId > :boundary` の条件を省く。                                                                                   |

```sql
SELECT DurableId, ClassName, ClassNamespacePrefix, ApexClass.ApiVersion,
       ApexClass.CreatedDate, ApexClass.LastModifiedDate, ApexClass.CreatedBy.Name,
       ApexClass.LastModifiedBy.Name, ApexClass.LengthWithoutComments
FROM ApexTypeImplementor
WHERE InterfaceName = :interfaceName AND InterfaceNamespacePrefix = :namespacePrefix
  AND InterfaceApexClassId = null AND IsConcrete = true AND DurableId > :boundary
ORDER BY DurableId LIMIT :size
```

バッチクラスでは取得したクラス名から追加の実装インターフェースを調べる。

```sql
SELECT ClassNamespacePrefix, ClassName, InterfaceName FROM ApexTypeImplementor
WHERE InterfaceName IN ('AllowsCallouts','Stateful') AND InterfaceNamespacePrefix = 'Database'
    AND InterfaceApexClassId = null AND IsConcrete = true AND ClassName IN :classNames
WITH USER_MODE
```

### ジョブ履歴

`types` は画面・CSV ともに `BatchApex` のみ。

先頭ページでは前ページの最終行の作成日時（`before`）とID（`lastId`）による絞り込みを省く。

```sql
SELECT Id, ApexClass.Name, ApexClass.NamespacePrefix, CreatedBy.Name, CreatedDate,
       CompletedDate, JobType, Status, ExtendedStatus, JobItemsProcessed, TotalJobItems, NumberOfErrors
FROM AsyncApexJob
WHERE JobType IN :types AND CreatedDate <= :cutoff
  AND (CreatedDate < :before OR (CreatedDate = :before AND Id < :lastId))
ORDER BY CreatedDate DESC, Id DESC LIMIT :size
```

---

## 操作

初期表示は「ジョブ予定」。確認したいタブを選択する。

| タブ               | 対象と読み方                                                                                                                                                                                      |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ジョブ予定         | 種別7・9の予約を登録名で表示し、完了・削除を除く。停止・エラーも状態を区別して掲載する。予約のタイムゾーンで実行タイミングと次回予定を読む。                                                      |
| ジョブ履歴         | バッチ本体の実行履歴のみを表示し、CSV も同じ条件で出力する。                                                                                                                                      |
| スケジューラクラス | 標準のSystem.Schedulableを実装する具象クラス。APIバージョン、紐づけ済み予約数、登録名と予約IDを表示し、末尾に作成日・作成者・最終更新日・最終更新者を表示する。                                   |
| バッチクラス       | 標準のDatabase.Batchableを実装する具象クラス。クラス名、名前空間、APIバージョン、外部コールアウト許可、状態保持、コード文字数（コメント除く）、作成日、作成者、最終更新日、最終更新者を表示する。 |

検索欄のラベルとプレースホルダーには各タブの検索対象列の見出しを使う。英字の大小を区別せず、前後の空白を除いて検索する。「完全一致」は初期状態でオン。オフにすると部分一致で検索する。ジョブ予定は紐づいたスケジューラクラス名、他のタブはクラス名が対象。ジョブ予定は照合済みの予約を画面で検索する。残りの3タブでは入力が300ミリ秒止まるとApexで検索し、ジョブ履歴は名前空間を含む表示名を照合する。条件変更時は先頭に戻る。更新時は条件を維持し、タブ切替時に入力を消して完全一致に戻す。

一覧の左下には件数と取得基準日時を「・」で区切って表示する。全タブで「1 ～ 250 件 / 全 320 件」のように表示範囲と検索該当総数を示す。0件の場合は「0件」を表示する。右側の［前へ］［次へ］で移動し、移動先がないボタンは無効にする。

検索欄は対象列の見出しを取得してから表示し、取得中に仮の「検索」ラベルは表示しない。各タブの一覧は初期表示時にテーブルの幅を各列に均等に配分する。一覧は列見出しだけを縦線で区切り、縦スクロール中も列見出しを固定する。ヘッダー右側の［更新］アイコンを押すと、選択中のタブを維持して最新の一覧を取得する。

### CSV出力

| 項目       | 内容                                                                                                                                                    |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 出力範囲   | 画面は全タブ250件単位。複数ページの履歴・クラスはCSV出力時に同じ条件と基準日時で先頭から再取得し、取得件数が一致しない場合は保存しない。                |
| タブ       | タブ内の「CSV出力」から、検索結果の全件（未入力時は取得した全件）をExcel用のUTF-8 BOM・CRLF付きCSVとして保存する。                                      |
| CSV        | ジョブ履歴のCSVは先頭にApexジョブID、3列目にジョブ種別を出力し、全11列とする。ジョブ予定のCSVは予約タイムゾーンと種別も元の順序で出力する。             |
| ファイル名 | ファイル名はタブ名と取得基準日を組み合わせる。                                                                                                          |
| Excel      | Excelなどの表計算ソフトは、`=`、`+`、`-`、`@` および全角の `＝`、`＋`、`－`、`＠` で始まる文字列を数式として解釈することがある（CSVインジェクション）。 |
| セルの扱い | これらの記号で始まる文字列（先頭に空白がある場合を含む）と、タブ・改行で始まる文字列には、先頭にシングルクォートを付ける。                              |
| 数値       | 数値には付けない。                                                                                                                                      |
| 確認時     | 確認時はCSVのインポートで対象列を文字列として読み込む。                                                                                                 |

---

## エラー判定

| 項目       | 内容                                                                                                                                                                           |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 参照権限   | 設定・定義の参照権限がない場合は一覧の照会を止め、必要な権限を通知する。権限の付与後に再試行する。                                                                             |
| 不正なタブ | タブの指定が不正な場合、基準日時が未来の場合、ページ境界の解析や照会に失敗した場合は、参照権限の確認と再試行を促す。                                                           |
| 通信失敗   | 通信に失敗した場合や同じページ境界が続いた場合も取得を止める。<br>途中までの行は表示せず、Salesforceのデータも変更しない。<br>取得中、エラー時、0件の場合はCSVを出力できない。 |

取得に失敗した場合はエラー通知の「再試行」から同じ条件で取得できる。

---

## 処理詳細

### 一覧の取得

| 項目       | 内容                                                                                                                                                                                        |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 再取得     | `refresh` は一覧を空にし、選択タブ、ページ境界、基準日時を `ApexBatchExplorerController.loadPage` に渡す。                                                                                  |
| 権限と検索 | 権限と検索条件を確認し、ジョブ履歴は `getJobs`、それ以外は `loadInventory` で取得する。                                                                                                     |
| ジョブ予定 | ジョブ予定は一括で取得する。                                                                                                                                                                |
| クラス定義 | クラス定義とジョブ履歴は最大251件（`size`）を照会し、250件を超えた場合は次ページの境界を返す。                                                                                              |
| 初期表示   | ジョブ予定は取得後に画面で分割する。残りの3タブでは複数ページの場合のみ初回に同じ検索条件で総件数を照会する。画面は初回の基準日時と各ページの境界を保持し、ページ移動時に表示分を取得する。 |
| 取得中     | 取得中も一覧と同じ高さ（画面高の55%、最小18.75rem）を確保し、ヘッダー右側に青いスピナーを表示。<br>取得中のタブ切り替えでは古い応答を破棄する。                                             |

### クラスと予約の照合

| 項目     | 内容                                                                                                                                                                                                                       |
| -------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| クラス   | クラスは `ApexTypeImplementor` の標準インターフェースの名前空間と実装情報で判定する。<br>実績がなくても表示し、複数の役割を持つクラスはそれぞれのタブに掲載する。<br>ジョブ履歴は投入日時とIDの降順で取得する。            |
| 外部参照 | バッチの外部コールアウト許可と状態保持は、`ApexTypeImplementor` の `Database.AllowsCallouts` と `Database.Stateful` を名前空間とクラス名で照合する。                                                                       |
| 外部参照 | 文字数は `ApexClass` の定義情報を使う。内部クラスの文字数は外側のクラス定義の値となる。                                                                                                                                    |
| 予約     | 予約は `CronTrigger` と `CronJobDetail`、クラス紐づけは `AsyncApexJob` の `ScheduledApex` 行の `CronTriggerId` を使う。                                                                                                    |
| 予約     | スケジューラクラスの「紐づけ済み予約数」は、照合できた予約IDとクラスIDの組を重複なく数えた値で、予約明細と同じデータを使う。<br>一時停止中の予約も含む。<br>クラスとの紐づけが確認できない予約も「ジョブ予定」に表示する。 |
| 予約     | 日本語化できる日次・平日・週次・月次の式は実行タイミング欄に表示し、その他の式は原文で表示する。                                                                                                                           |

### 表示範囲

| 項目         | 内容                                                                                                                                                                                                          |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ジョブ予定   | ジョブ予定は予約名、状況、実行タイミング、Cron式、次の実行時刻、スケジューラクラス、前の実行時刻、開始・終了時刻、所有者の氏名、作成日を表示する。                                                            |
| 所有者       | 所有者はCronTrigger.OwnerIdからUser.Nameを一括照会する。                                                                                                                                                      |
| 表示とCSV    | 画面とCSVの「Cron式」列には CronTrigger.CronExpression の原文を表示し、式がない場合は空欄にする。                                                                                                             |
| ジョブ履歴   | ジョブ履歴はApexジョブIDとジョブ種別を一覧から除き、9列を表示する。一覧とCSVは状況の直後に状況の詳細（`AsyncApexJob.ExtendedStatus`）を表示し、値がない場合は空欄とする。末尾は失敗・作成日・氏名の順とする。 |
| バッチクラス | バッチクラスは10列、スケジューラクラスは9列を表示する。                                                                                                                                                       |
| 予約         | 予約スケジュールの日時は予約タイムゾーン、作成日・最終更新日は利用者のタイムゾーンで表示する。                                                                                                                |
| データなし   | データがない値は空欄にする。                                                                                                                                                                                  |

### 作成日と最終更新日

| 項目         | 内容                                                                                     |
| ------------ | ---------------------------------------------------------------------------------------- |
| タブ別の項目 | 各タブの列順とラベルはApexが先頭ページで返す。                                           |
| 標準項目     | 標準項目には実行ユーザーの言語での項目定義のラベル、計算列には日本語の固定見出しを使う。 |
| 表示とCSV    | 画面とCSVはこの定義を共有し、IDを表す項目ラベル末尾の「ID」を省く。                      |
| 照合不可     | 照合できない値は空欄とする。                                                             |
| クラス       | クラスの作成者・最終更新者は参照先の名前を表示する。                                     |
| 作成日       | 作成日と最終更新日は利用者のタイムゾーンで整形する。                                     |
| 最終更新     | 最終更新日は項目が存在するクラス一覧に表示する。                                         |

### 既知の差異・確認事項

差異なし。[Issue #1131](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/1131)、[Issue #1295](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/1295) と照合し、予約・履歴・クラス定義の照会と、ジョブ履歴の ID・種別を画面から除いて CSV に残す仕様が一致した。

長期間の実績が必要なときは、対象期間の履歴が組織に残っているか確認する。クラス定義だけで業務上の運用有無を確定しない。大量データでの応答時間とブラウザーのメモリー使用量は対象組織で確認する。

### テスト・確認観点

[テストと操作確認](tests.md)
