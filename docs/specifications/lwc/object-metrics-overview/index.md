# データボード

## 機能の用途

| 項目 | 内容                                                                       |
| ---- | -------------------------------------------------------------------------- |
| 表示 | Lightning ホームのカードに、主要オブジェクトの参照可能なレコード件数を表示 |
| 移動 | カードを選ぶと汎用レコード検索で対象の一覧を表示                           |

### 権限・実行条件

| 項目         | 内容                                                                                                                                                                                                                                                                                                     |
| ------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 権限セット   | `ObjectMetricsOverviewAccess` Permission Setで、LWCから直接呼び出す[ObjectMetricsOverviewController](../../../../force-app/main/default/classes/ObjectMetricsOverviewController.cls)のApexクラス実行権限を付与する。<br>Controllerから呼び出す内部クラスへ個別のApexクラス実行権限を付与する必要はない。 |
| オブジェクト | 対象オブジェクトの参照権限が必要。参照できないオブジェクトは件数を取得不能として扱う。                                                                                                                                                                                                                   |
| 共有と権限   | `with sharing` と `WITH USER_MODE` により、利用者の共有設定と参照権限を適用。                                                                                                                                                                                                                            |
| 画面         | LWCは `lightning__HomePage` に公開されている。                                                                                                                                                                                                                                                           |

---

## 対象メタデータ

| 担当・参照先                                                                                          | 役割                                                                                                                                                                                           |
| ----------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [lwcDiagnosticUtils](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/lwcDiagnosticUtils.js) | 例外の種類を判定し、処理場所とスタック位置を整形。直前と同じ診断なら画面の更新を省略                                                                                                           |
| 各画面                                                                                                | 処理場所を指定し、画面固有の案内・復旧操作・表示状態を管理。診断情報と API 応答本文はコンソールに出力しない                                                                                    |
| 検証                                                                                                  | [対応テスト](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)で例外の分類、スタックの整形、更新条件を確認。画面側のテストで表示を確認           |
| [salesforceApiUtils](../../../../force-app/main/default/lwc/salesforceApiUtils/salesforceApiUtils.js) | API 応答を表示用に整形。[共通テスト](../../../../force-app/main/default/lwc/salesforceApiUtils/__tests__/salesforceApiUtils.test.js)で Apex・UI API 形式、複数メッセージの順序、代替文言を確認 |
| エラー時                                                                                              | 画面状態と復旧操作は各画面で管理                                                                                                                                                               |
| [画面・帳票の構成一覧](../../screen-and-report-components.md)                                         | Apex・テストクラス・補助 LWC・共通部品の対応                                                                                                                                                   |

### 画面・JavaScript

| 種別       | 実装・設定                                                                                                                  | 役割                                               |
| ---------- | --------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------- |
| LWC        | [objectMetricsOverview](../../../../force-app/main/default/lwc/objectMetricsOverview/objectMetricsOverview.js)              | 件数カードの表示、再読み込み、検索画面への切り替え |
| LWC        | [objectRecordSearch](../../../../force-app/main/default/lwc/objectRecordSearch/objectRecordSearch.js)                       | 選択したカードのレコード一覧表示                   |
| JavaScript | [objectMetricsOverview.js](../../../../force-app/main/default/lwc/objectMetricsOverview/objectMetricsOverview.js)           | 件数取得と画面状態の制御                           |
| JavaScript | [objectMetricsOverviewLogic.js](../../../../force-app/main/default/lwc/objectMetricsOverview/objectMetricsOverviewLogic.js) | 件数応答とカード表示モデルの生成                   |

### Apexコードと対応テスト

| Apex本体                                                                                                                  | 役割                                                               | 対応するテストクラス                                                                                                              |
| ------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------- |
| [ObjectMetricsOverviewController](../../../../force-app/main/default/classes/ObjectMetricsOverviewController.cls)         | データボード LWC に表示するレコード件数サマリ提供                  | [ObjectMetricsOverviewControllerTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewControllerTest.cls)         |
| [ObjectMetricsOverviewItemWrapper](../../../../force-app/main/default/classes/ObjectMetricsOverviewItemWrapper.cls)       | 1 つのオブジェクト件数カードを LWC に返す Wrapper                  | [ObjectMetricsOverviewItemWrapperTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewItemWrapperTest.cls)       |
| [ObjectMetricsOverviewQueryRunner](../../../../force-app/main/default/classes/ObjectMetricsOverviewQueryRunner.cls)       | 固定カタログに含まれる異なる SObject の件数問い合わせを調整        | [ObjectMetricsOverviewQueryRunnerTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewQueryRunnerTest.cls)       |
| [ObjectMetricsOverviewSelector](../../../../force-app/main/default/classes/ObjectMetricsOverviewSelector.cls)             | オブジェクト件数一覧で使う件数 SOQL の実行                         | [ObjectMetricsOverviewSelectorTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewSelectorTest.cls)             |
| [ObjectMetricsOverviewService](../../../../force-app/main/default/classes/ObjectMetricsOverviewService.cls)               | データボードで表示するオブジェクト件数の検証、集計、サマリ組み立て | [ObjectMetricsOverviewServiceTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewServiceTest.cls)               |
| [ObjectMetricsOverviewSummaryWrapper](../../../../force-app/main/default/classes/ObjectMetricsOverviewSummaryWrapper.cls) | オブジェクト件数結果を LWC に返す Wrapper                          | [ObjectMetricsOverviewSummaryWrapperTest](../../../../force-app/main/default/classes/ObjectMetricsOverviewSummaryWrapperTest.cls) |
| [ObjectMetricCatalog](../../../../force-app/main/default/classes/ObjectMetricCatalog.cls)                                 | データボードで扱うオブジェクト定義一元管理                         | [ObjectMetricCatalogTest](../../../../force-app/main/default/classes/ObjectMetricCatalogTest.cls)                                 |

テストデータの準備は、対応するテストクラスの内部で管理する。

### 設定・権限

| 種別       | 実装・設定                                                        | 役割                                                                                                                                  |
| ---------- | ----------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| 権限セット | オブジェクト件数サマリーアクセス（`ObjectMetricsOverviewAccess`） | [ObjectMetricsOverviewController](../../../../force-app/main/default/classes/ObjectMetricsOverviewController.cls)のApexクラス実行権限 |

### 関連コンポーネント

| 構成要素                                             |
| ---------------------------------------------------- |
| [汎用レコード検索](../object-record-search/index.md) |
| Lightningホームページ                                |

---

## アクセスするデータ・項目

ユーザーの件数カードで使用するクエリ。他のカードはカタログの対象オブジェクトに切り替え、ユーザーの有効条件を外す。

```sql
SELECT COUNT()
FROM User
WHERE IsActive = TRUE
WITH USER_MODE
LIMIT 50000
```

| 対象データと操作範囲                                                                                                                                                                            |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 対象オブジェクトごとの件数カード                                                                                                                                                                |
| 初回表示から全カードの名前とアイコンをカタログ順に表示する。<br>件数取得中はヘッダー右側にスピナーを1つ表示し、初回応答後にカードを選択できる。<br>再読み込み中もカードの並びと高さを維持する。 |
| 50,000件以上の場合は `50,000+` と表示する。                                                                                                                                                     |
| カード選択時は、カードキーを `objectRecordSearch` へ渡す。                                                                                                                                      |
| この機能自体はレコードを更新しない。                                                                                                                                                            |

### クエリの組み立て

取得項目や検索条件を指定する実装は、[ObjectMetricsOverviewSelector.cls](../../../../force-app/main/default/classes/ObjectMetricsOverviewSelector.cls)、[ObjectMetricsOverviewService.cls](../../../../force-app/main/default/classes/ObjectMetricsOverviewService.cls)で確認できる。

---

## 操作

| 操作と結果                                              |
| ------------------------------------------------------- |
| 利用者によるホームページの表示                          |
| 再読み込み操作                                          |
| 件数カードの選択                                        |
| `objectRecordSearch` から通知されるレコード変更イベント |

カードの対象と表示順は [ObjectMetricCatalog](../../../../force-app/main/default/classes/ObjectMetricCatalog.cls) を正とする。

---

## エラー判定

件数が正常に再配信された場合、カードを更新して初回取得と再読み込みのどちらで発生した件数取得の診断も解除する。他の処理の診断は維持する。

再読み込みを開始した時点で前回の件数取得エラーと診断を解除する。

| 判定と動作                                                                                                                                                                   |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 各 LWC の Controller が操作・取得・子部品の例外を捕捉。<br>エラー時だけ共通処理で診断情報を生成し、HTML に処理場所と種類を表示。<br>業務エラーと操作可否は維持。             |
| 手動更新と子の `recordschanged` 通知は同じ再取得処理を使用。<br>再取得失敗はデータボードに表示し、子の保存・削除の成功とは区別する。<br>次の再取得成功時にエラーを解除する。 |

| 項目       | 内容                                                                                                                                                       |
| ---------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 個別の失敗 | 個別オブジェクトのCOUNTでQueryExceptionが発生した場合は、Coordinatorがそのカードだけを取得不能として処理を継続する。<br>Selectorは例外を捕捉・変換しない。 |
| 全体の失敗 | 件数取得全体で例外が発生した場合は、Apexが一般化したメッセージを返し、LWCがエラーアラートを表示。                                                          |
| 再読み込み | 再読み込みに失敗した場合も、画面上にエラーメッセージを表示。                                                                                               |

---

## 処理詳細

| 手順 | 操作・確認内容                                                                                                                                    |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1    | `getObjectMetrics` をWireで呼び出す。                                                                                                             |
| 2    | Serviceがカタログに定義された各オブジェクトの参照権限を確認し、件数取得計画を作成する。                                                           |
| 3    | 専用Coordinatorが現在トランザクションの残りSOQL数を確認し、`WITH USER_MODE` のCOUNTクエリを順次実行する。<br>ユーザーは有効ユーザーだけを数える。 |
| 4    | Serviceが未加工件数を表示上限付きの値へ集計し、カタログの定義順にラベル、アイコン、件数を返す。                                                   |
| 5    | LWCは件数カードを表示し、カード選択時に同じ画面内で `objectRecordSearch` へ切り替える。                                                           |
| 6    | 検索画面から戻る、またはレコード変更通知を受けると、ダッシュボード表示または件数を更新。                                                          |

### 制約・注意事項

| 制約・注意点                                                                                                                                                                         |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 対象オブジェクトと表示順は [ObjectMetricCatalog](../../../../force-app/main/default/classes/ObjectMetricCatalog.cls) の固定定義。                                                    |
| 件数取得計画は最大50件。固定カタログの対象数または現在トランザクションの残りSOQL数が上限を満たさない場合は、個別取得を始める前に全体をエラーとして返す。                             |
| 件数は表示上限で打ち切るため、上限以上の正確な総数は表示しない。                                                                                                                     |
| 取得に成功した0件は「0」、参照不可・機能なし・個別の取得失敗は「-」と表示する。<br>取得不可時は件数欄とそのタイトルに説明文を表示しない。<br>取得状態は件数と別の`available`で返す。 |
| 対象オブジェクト数に応じてCOUNTクエリを個別に実行する。                                                                                                                              |

### 大量データと性能

| 項目     | 内容                                                                                                      |
| -------- | --------------------------------------------------------------------------------------------------------- |
| 件数照会 | 各COUNTクエリは表示上限で打ち切り、上限到達時は `capped=true` としてLWCへ返す。                           |
| カタログ | カタログ内のオブジェクトごとにCOUNTクエリを実行するため、対象追加時はSOQL数と画面応答時間への影響を確認。 |
| 取得時   | 件数取得は同期Apexで実行し、再読み込みと子コンポーネントのレコード変更通知でも再実行される。              |

### 既知の差異・確認事項

| 項目     | 内容                                                                                                                                                                                                                                                                         |
| -------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 状態     | 差異なし                                                                                                                                                                                                                                                                     |
| 現行実装 | 現行実装は `objectMetricsOverview`、関連Apexクラス、Apex テスト、Jestテストから確認している。                                                                                                                                                                                |
| 比較対象 | [Issue #89](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/89)、[Issue #93](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/93) に記載されたホームの集計対象、利用者の参照権限に応じた件数取得、上限到達時の `50,000+` 表示 |

権限セットには、件数サマリーの入口と、配下のレコード検索で使う[ObjectRecordSearchController](../../../../force-app/main/default/classes/ObjectRecordSearchController.cls)へのアクセスを含める。オブジェクト・項目の参照や更新権限は付与しない。

### テストコード

[テストコードと確認内容](tests.md)
