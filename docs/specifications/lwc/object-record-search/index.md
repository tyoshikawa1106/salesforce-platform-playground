# 汎用レコード検索

## 機能の用途

| 項目 | 内容                                                                     |
| ---- | ------------------------------------------------------------------------ |
| 対象 | データボードの件数カードで選択した標準オブジェクト                       |
| 一覧 | レコードの検索、並べ替え、ページ移動                                     |
| 操作 | 権限と対応状況に応じて、同じ画面で作成・編集・削除・ファイルアップロード |

### 権限・実行条件

| 項目         | 内容                                                                                                                                                                                                                                                                                            |
| ------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 親画面       | 親の `objectMetricsOverview` から有効な `metricKey` が渡されることを前提とする。                                                                                                                                                                                                                |
| 権限セット   | `ObjectRecordSearchAccess` Permission Setで、LWCから直接呼び出す[ObjectRecordSearchController](../../../../force-app/main/default/classes/ObjectRecordSearchController.cls)のApexクラス実行権限を付与する。<br>Controllerから呼び出す内部クラスへ個別のApexクラス実行権限を付与する必要はない。 |
| 対象         | 対象オブジェクトが参照可能かつクエリ可能で、`Name` 相当項目を参照できる必要がある。                                                                                                                                                                                                             |
| ユーザー一覧 | データボードの件数と同様に有効ユーザー（`IsActive = true`）だけを検索する。                                                                                                                                                                                                                     |
| 一覧と削除   | 一覧取得と削除は `with sharing`、`AccessLevel.USER_MODE` で利用者の権限を適用。                                                                                                                                                                                                                 |
| 検索語       | 検索語は任意フィルターとして扱い、空の場合も許可済みオブジェクトと項目、決定的なソート、[検索・ページング仕様](#検索ソートページング)の取得上限で初期一覧を取得。                                                                                                                               |
| ボタン       | 作成、編集、削除ボタンは Describe 結果と UI 対応状況に応じて無効化する。                                                                                                                                                                                                                        |
| 表示項目     | 表示項目は項目レベル参照権限で絞り込む。                                                                                                                                                                                                                                                        |

### レコード操作の利用条件

| 項目     | 内容                                                                                                                                                                                                              |
| -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 実行可否 | 作成、更新、削除の可否はオブジェクトの Describe 結果を使用。                                                                                                                                                      |
| フォーム | フォームに表示できる項目は UI API、ページレイアウト、項目レベル権限に依存する。                                                                                                                                   |
| 削除     | 削除対象の取得と削除DMLは利用者の共有設定と権限を適用。                                                                                                                                                           |
| 操作制限 | 操作中、必要な権限がない操作、対応外の操作はボタンを無効化する。                                                                                                                                                  |
| 保存中   | 保存中はモーダル本文の先頭へスクロールし、見出しと進捗通知を表示。<br>二重送信を防ぎ、［閉じる］、右上の×、Escapeでフォームを閉じられる。<br>結果が返る前に閉じた場合は、一覧の［再読み込み］で結果を確認できる。 |

### 検索・ソート・ページングの利用条件

| 項目     | 内容                                                                             |
| -------- | -------------------------------------------------------------------------------- |
| 参照権限 | 対象オブジェクトが参照可能かつクエリ可能で、Name相当項目を参照できる必要がある。 |
| 表示項目 | 表示項目は項目レベル参照権限で絞り込む。                                         |
| 共有     | `with sharing` と `AccessLevel.USER_MODE` を適用。                               |

---

## 対象メタデータ

| 担当・参照先                                                                                          | 役割                                                                                                                                                                                           |
| ----------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [lwcDiagnosticUtils](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/lwcDiagnosticUtils.js) | 例外の種類を判定し、処理場所とスタック位置を整形。直前と同じ診断なら画面の更新を省略                                                                                                           |
| 各画面                                                                                                | 処理場所を指定し、画面固有の案内・復旧操作・表示状態を管理。診断情報と API 応答本文はコンソールに出力しない                                                                                    |
| 検証                                                                                                  | [対応テスト](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)で例外の分類、スタックの整形、更新条件を確認。画面側のテストで表示を確認           |
| [salesforceApiUtils](../../../../force-app/main/default/lwc/salesforceApiUtils/salesforceApiUtils.js) | API 応答を表示用に整形。[共通テスト](../../../../force-app/main/default/lwc/salesforceApiUtils/__tests__/salesforceApiUtils.test.js)で Apex・UI API 形式、複数メッセージの順序、代替文言を確認 |
| エラー時                                                                                              | 権限不足の判定、画面状態と復旧操作は各画面で管理                                                                                                                                               |
| [画面・帳票の構成一覧](../../screen-and-report-components.md)                                         | Apex・テストクラス・補助 LWC・共通部品の対応                                                                                                                                                   |

### 画面・JavaScript

| 種別       | 実装・設定                                                                                                                   | 役割                                                                               |
| ---------- | ---------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------- |
| LWC        | [objectRecordSearch](../../../../force-app/main/default/lwc/objectRecordSearch/objectRecordSearch.js)                        | 検索条件、一覧、ページング、作成、編集、削除 UI                                    |
| LWC        | [objectRecordFormModal](../../../../force-app/main/default/lwc/objectRecordFormModal/objectRecordFormModal.js)               | 標準モーダル内のレコード保存・アップロード                                         |
| JavaScript | [objectRecordFormModalLogic.js](../../../../force-app/main/default/lwc/objectRecordFormModal/objectRecordFormModalLogic.js)  | 保存・アップロード結果とエラー表示値の生成                                         |
| JavaScript | [objectRecordSearch.js](../../../../force-app/main/default/lwc/objectRecordSearch/objectRecordSearch.js)                     | 画面操作と Apex、UI API 呼び出しの統括                                             |
| JavaScript | [objectRecordSearchLogic.js](../../../../force-app/main/default/lwc/objectRecordSearch/objectRecordSearchLogic.js)           | 画面単位の検索、一覧、フォーム状態生成                                             |
| JavaScript | [objectRecordSearchDisplay.js](../../../../force-app/main/default/lwc/objectRecordSearch/objectRecordSearchDisplay.js)       | 一覧列と表示行の組み立て                                                           |
| JavaScript | [objectRecordSearchForm.js](../../../../force-app/main/default/lwc/objectRecordSearch/objectRecordSearchForm.js)             | レコードフォームとレイアウトの組み立て                                             |
| JavaScript | [objectRecordSearchFormPolicy.js](../../../../force-app/main/default/lwc/objectRecordSearch/objectRecordSearchFormPolicy.js) | オブジェクト別のフォーム対応方針                                                   |
| JavaScript | [objectRecordSearchState.js](../../../../force-app/main/default/lwc/objectRecordSearch/objectRecordSearchState.js)           | 検索、ソート、ページング状態の管理。前後のページへの移動時は画面から直接呼び出す。 |

### Apexコードと対応テスト

| Apex本体                                                                                                            | 役割                                                                              | 対応するテストクラス                                                                                                        |
| ------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| [ObjectRecordSearchConfigWrapper](../../../../force-app/main/default/classes/ObjectRecordSearchConfigWrapper.cls)   | 汎用レコード検索画面の設定を LWC に返す Wrapper                                   | [ObjectRecordSearchConfigWrapperTest](../../../../force-app/main/default/classes/ObjectRecordSearchConfigWrapperTest.cls)   |
| [ObjectRecordSearchContext](../../../../force-app/main/default/classes/ObjectRecordSearchContext.cls)               | 汎用レコード検索の Apex 内部処理で共有する状態                                    | [ObjectRecordSearchContextTest](../../../../force-app/main/default/classes/ObjectRecordSearchContextTest.cls)               |
| [ObjectRecordSearchController](../../../../force-app/main/default/classes/ObjectRecordSearchController.cls)         | データボードから遷移する汎用レコード検索画面の Apex 入口                          | [ObjectRecordSearchControllerTest](../../../../force-app/main/default/classes/ObjectRecordSearchControllerTest.cls)         |
| [ObjectRecordSearchDeleteWrapper](../../../../force-app/main/default/classes/ObjectRecordSearchDeleteWrapper.cls)   | 汎用レコード検索画面に返す削除結果 Wrapper                                        | [ObjectRecordSearchDeleteWrapperTest](../../../../force-app/main/default/classes/ObjectRecordSearchDeleteWrapperTest.cls)   |
| [ObjectRecordSearchFieldCatalog](../../../../force-app/main/default/classes/ObjectRecordSearchFieldCatalog.cls)     | 汎用レコード検索の一覧に追加表示する固定項目管理                                  | [ObjectRecordSearchFieldCatalogTest](../../../../force-app/main/default/classes/ObjectRecordSearchFieldCatalogTest.cls)     |
| [ObjectRecordSearchFieldWrapper](../../../../force-app/main/default/classes/ObjectRecordSearchFieldWrapper.cls)     | 汎用レコード検索画面の一覧に表示する固定項目の Wrapper                            | [ObjectRecordSearchFieldWrapperTest](../../../../force-app/main/default/classes/ObjectRecordSearchFieldWrapperTest.cls)     |
| [ObjectRecordSearchQueryPlan](../../../../force-app/main/default/classes/ObjectRecordSearchQueryPlan.cls)           | 問い合わせ条件の保持と検証。対象オブジェクトを `ObjectMetricCatalog` と照合する。 | [ObjectRecordSearchQueryPlanTest](../../../../force-app/main/default/classes/ObjectRecordSearchQueryPlanTest.cls)           |
| [ObjectRecordSearchRequestWrapper](../../../../force-app/main/default/classes/ObjectRecordSearchRequestWrapper.cls) | 汎用レコード検索画面から Apex に渡す検索リクエスト Wrapper                        | [ObjectRecordSearchRequestWrapperTest](../../../../force-app/main/default/classes/ObjectRecordSearchRequestWrapperTest.cls) |
| [ObjectRecordSearchResultWrapper](../../../../force-app/main/default/classes/ObjectRecordSearchResultWrapper.cls)   | 汎用レコード検索画面に返す検索結果 Wrapper                                        | [ObjectRecordSearchResultWrapperTest](../../../../force-app/main/default/classes/ObjectRecordSearchResultWrapperTest.cls)   |
| [ObjectRecordSearchRowWrapper](../../../../force-app/main/default/classes/ObjectRecordSearchRowWrapper.cls)         | 汎用レコード検索画面の一覧行 Wrapper                                              | [ObjectRecordSearchRowWrapperTest](../../../../force-app/main/default/classes/ObjectRecordSearchRowWrapperTest.cls)         |
| [ObjectRecordSearchSelector](../../../../force-app/main/default/classes/ObjectRecordSearchSelector.cls)             | 汎用レコード検索画面で使う Salesforce レコード問い合わせ                          | [ObjectRecordSearchSelectorTest](../../../../force-app/main/default/classes/ObjectRecordSearchSelectorTest.cls)             |
| [ObjectRecordSearchService](../../../../force-app/main/default/classes/ObjectRecordSearchService.cls)               | 汎用レコード検索画面の判定と Wrapper 組み立て提供                                 | [ObjectRecordSearchServiceTest](../../../../force-app/main/default/classes/ObjectRecordSearchServiceTest.cls)               |
| [ObjectRecordSearchSortSupport](../../../../force-app/main/default/classes/ObjectRecordSearchSortSupport.cls)       | 汎用レコード検索で許可されたソート項目と並び順の決定                              | [ObjectRecordSearchSortSupportTest](../../../../force-app/main/default/classes/ObjectRecordSearchSortSupportTest.cls)       |
| [ObjectMetricCatalog](../../../../force-app/main/default/classes/ObjectMetricCatalog.cls)                           | データボードで扱うオブジェクト定義一元管理                                        | [ObjectMetricCatalogTest](../../../../force-app/main/default/classes/ObjectMetricCatalogTest.cls)                           |

テストデータの準備は、対応するテストクラスの内部で管理する。

### 設定・権限

| 種別       | 実装・設定                                                     | 役割                                                                                                                            |
| ---------- | -------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| 権限セット | オブジェクトレコード検索アクセス（`ObjectRecordSearchAccess`） | [ObjectRecordSearchController](../../../../force-app/main/default/classes/ObjectRecordSearchController.cls)のApexクラス実行権限 |

### 関連コンポーネント

| 構成要素                                                                |
| ----------------------------------------------------------------------- |
| [データボード](../object-metrics-overview/index.md)                     |
| [検索・ソート・ページング](#検索ソートページング)                       |
| [レコード操作](#レコード操作)                                           |
| Lightning UI Object Info API、Layout API、Record Edit Form、File Upload |

---

## アクセスするデータ・項目

削除対象を照合するクエリの形式。対象オブジェクトは固定のカタログから決定する。検索一覧は参照可能な表示項目とソート条件を使って別途取得する。

```sql
SELECT Id
FROM {対象オブジェクト}
WHERE Id IN :recordIds
LIMIT :recordLimit
```

| 対象データと操作範囲                                                                                                                   |
| -------------------------------------------------------------------------------------------------------------------------------------- |
| 対象オブジェクトの `Name` 相当項目と、参照可能な追加表示項目の一覧                                                                     |
| 検索、ソート、前後ページ移動の結果                                                                                                     |
| UI API によるレコード作成、更新                                                                                                        |
| `ContentDocument` 向けのファイルアップロード                                                                                           |
| 選択レコードの削除結果。成功件数と行単位エラーを表示。削除開始から結果通知と一覧再取得が終わるまでデータボードへ戻る操作を無効にする。 |

### クエリの組み立て

取得項目や検索条件を指定する実装は、[ObjectRecordSearchSelector.cls](../../../../force-app/main/default/classes/ObjectRecordSearchSelector.cls)で確認できる。

### レコード操作の対象データ

| 項目       | 内容                                                                     |
| ---------- | ------------------------------------------------------------------------ |
| 作成・編集 | UI API による対象オブジェクトのレコード作成、更新                        |
| ファイル   | ContentDocument向けのファイルアップロード                                |
| 削除       | 選択レコードの削除結果と、成功件数、失敗行のエラー                       |
| 再取得     | 操作成功後に再読み込みした一覧と、親のデータボードへ通知する変更イベント |

### 検索・ソート・ページングの対象データ

| 項目       | 内容                                       |
| ---------- | ------------------------------------------ |
| 検索条件   | 検索画面設定とページ単位の表示行           |
| ページ情報 | ページサイズ、現在ページ番号、次ページ有無 |
| カーソル   | 標準カーソルと `nextIndex`                 |
| 表示上限   | 表示上限到達を示す `isResultLimitReached`  |

| 項目   | 内容                                                            |
| ------ | --------------------------------------------------------------- |
| 真偽値 | Boolean、数値、日付、日時、nullは元の型を保持する。             |
| 日時   | 日時はUTCのISO 8601文字列で返し、画面では年月日と時・分を表示。 |
| 日付   | Date専用項目は日付だけを表示。                                  |
| 名前   | Name相当項目がnullの場合のId代替ラベルは表示専用。              |
| 一覧   | 一覧取得ではレコードを作成・更新・削除しない。                  |

---

## 操作

レコード検索は標準の `lightning-datatable` を使用する。説明（`Description`）とメール本文（`TextBody`）は初期表示で折り返す。`wrap-text-max-lines="5"` を指定し、上限を超えた部分は省略する。列メニューから1行の切り詰め表示に切り替えられる。Dev組織の標準テーブルでは5行指定でもメール本文が3行で省略されることを確認している。

データボードから対象を選び、一覧で検索・並べ替え・レコード操作を行う。

| 操作と結果                                                                                                                                |
| ----------------------------------------------------------------------------------------------------------------------------------------- |
| `metricKey`: [ObjectMetricCatalog](../../../../force-app/main/default/classes/ObjectMetricCatalog.cls) に定義されたデータボードカードキー |
| 検索語: 対象オブジェクトの `Name` 相当項目に対する部分一致条件                                                                            |
| ソート項目と昇順、降順                                                                                                                    |
| ページ番号、標準PaginationCursorと取得位置                                                                                                |
| 削除対象として選択したレコード ID                                                                                                         |
| 作成、編集フォームへの入力、またはファイルアップロード                                                                                    |

### レコード操作の操作

| 項目         | 内容                                     |
| ------------ | ---------------------------------------- |
| フォーム     | 作成または編集フォームへ入力された項目値 |
| 編集         | 編集対象のレコード ID                    |
| 削除         | 削除対象として選択されたレコード ID      |
| アップロード | アップロード対象のファイル               |

### 検索・ソート・ページングの操作

| 項目               | 内容                                             |
| ------------------ | ------------------------------------------------ |
| `metricKey`        | `ObjectMetricCatalog` に定義されたカードキー     |
| `searchTerm`       | `Name` 相当項目へ適用する検索語                  |
| `sortBy`           | 一覧で選択されたソート項目                       |
| `sortDirection`    | `asc` または `desc`                              |
| `paginationCursor` | 初回はnull、継続取得では前回返された標準カーソル |
| `startIndex`       | 標準APIが返した取得位置。初回は0                 |
| `pageNumber`       | 画面に表示するページ番号                         |

---

## エラー判定

削除要求の応答を確認できない場合は成否を断定せず、行の選択を解除して一覧の再読み込みを案内する。明示的な拒否では理由を表示する。

オブジェクト定義、作成レイアウト、編集レイアウトの取得はそれぞれ独立して復旧を判定する。正常なデータが再配信された処理の診断だけを解除する。

検索・ページ移動・並び替え・手動再読み込み・削除・フォーム起動時に前回の通知と診断を解除する。失敗後は同じ条件でも再取得する。削除後の自動再取得では今回の削除結果を残す。フォームの再送信時には保存エラーと診断を解除する。

| 判定と動作                                                                                                                                                       |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2ページ目以降が空になった場合は、そのページに表示できるレコードがないことを案内し、前のページへ戻れる。                                                          |
| フォームの起動前には接続・切断コールバックで保持した状態を確認。`isConnected`プロパティの公開状態へ依存せず、画面離脱後は待機中のモーダルを開かない。            |
| 各 LWC の Controller が操作・取得・子部品の例外を捕捉。<br>エラー時だけ共通処理で診断情報を生成し、HTML に処理場所と種類を表示。<br>業務エラーと操作可否は維持。 |

| 判定と動作                                                                                                                                                                                           |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 想定内の状態を例外型で識別せず、下位層の判定結果と Controller の固定メッセージを境界にする。<br>空の独自例外では公開可能なメッセージを保証できないため、`ObjectRecordSearchException` は使用しない。 |
| 未定義のカードキー、利用できないオブジェクト、参照不可の `Name` 相当項目、不正なページ取得位置は、Service が判定結果と原因コードで Controller へ返す。                                               |
| Controller は原因コードを利用者が次の操作を選べるメッセージへ対応付け、LWC の境界で `AuraHandledException` として返す。                                                                              |
| 内部の検索状態や検索条件が成立しない場合は処理を継続せず、Controller が内部エラーの詳細を公開しない一般化メッセージへ変換する。                                                                      |
| 予期しない検索、設定、削除エラーは操作別の一般化メッセージに変換する。                                                                                                                               |
| 削除は部分成功を許容し、失敗した行ごとに Salesforce の DML メッセージを返す。                                                                                                                        |
| UI API の作成、編集エラーとファイルアップロードエラーはトーストまたはフォームメッセージで表示する。                                                                                                  |

### レコード操作のエラー

| 項目           | 内容                                                                                                                                                                                                                                                                                                   |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 操作完了       | 保存、アップロード、削除の処理結果と、その後の一覧再取得の成否は分けて扱う。再取得が失敗しても成功済みの操作を失敗と通知しない。                                                                                                                                                                       |
| 親画面への通知 | 削除要求の送信後に画面を離れた場合は、完了まで二重送信を防止する。以前の結果通知は表示せず、要求完了と再接続の両方が揃った時点で一覧と親の件数を一度同期する。<br>親への `recordschanged` 通知は一覧再取得より先に送る。再取得失敗時は古い一覧と選択状態を破棄し、一覧取得エラーから手動再試行できる。 |
| 再取得中       | 一覧再取得中は検索、ページ移動、保存、削除の操作を抑止する。                                                                                                                                                                                                                                           |

| 項目         | 内容                                                                                                                                                                     |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 作成・編集   | 作成、編集エラーは標準フォームメッセージとモーダル内のアラートで表示し、その場で再入力できる。                                                                           |
| 起動失敗     | モーダル自体の起動失敗はトーストで表示し、再度開く操作を許可する。                                                                                                       |
| 部分成功     | 削除は部分成功を許容し、DML で失敗した行には Salesforce の原文とステータスコードを返す。<br>DML に到達しなかった要求 ID には権限または関連データの確認を促す案内を返す。 |
| 削除時の例外 | 予期しない削除エラーは操作全体の一般化メッセージへ変換する。                                                                                                             |

### 検索・ソート・ページングのエラー

| 判定と動作                                                                                                                                                                                                            |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 未定義のカードキー、利用不能なオブジェクト・項目は利用者向けエラーにする。                                                                                                                                            |
| 負の取得位置と、カーソルなしで先頭以外を要求した場合は拒否する。                                                                                                                                                      |
| カーソル失効などの取得失敗では古い一覧を消し、再読み込みで先頭から取得できる。<br>再検索・再読み込みが成功すると一覧取得の診断を解除し、0件なら該当なしの案内を表示する。自動取得の成功時は別の処理の診断を保持する。 |
| 検索条件変更後の先頭ページ取得が失敗した場合も、その条件のwire応答を再読み込みに使用する。再取得が失敗した場合は操作待ちを解除し、再読み込みや検索をやり直せる。                                                      |
| 予期しない例外は一般化した検索エラーとして表示する。                                                                                                                                                                  |

---

## 処理詳細

| 手順 | 操作・確認内容                                                                                                                          |
| ---- | --------------------------------------------------------------------------------------------------------------------------------------- |
| 1    | `metricKey` から対象オブジェクトを解決し、オブジェクトと `Name` 相当項目の参照、検索、作成、更新、削除可否を Describe で取得する。      |
| 2    | オブジェクト別の固定表示項目から、利用者が参照できる項目だけを一覧列にする。                                                            |
| 3    | 検索、ソート、ページ移動を処理する。詳細は [検索・ソート・ページング](#検索ソートページング) を参照。                                   |
| 4    | 権限とオブジェクト別の対応状況に応じて、作成、編集、削除、ファイルアップロードを処理する。詳細は [レコード操作](#レコード操作) を参照。 |
| 5    | レコード変更後は親のデータボードへ `recordschanged` イベントを通知し、一覧を再読み込みする。                                            |

### レコード操作

`objectRecordSearch` におけるレコードの作成、編集、削除、ファイルアップロードの詳細仕様。

### 作成・編集

| 項目       | 内容                                                                                                           |
| ---------- | -------------------------------------------------------------------------------------------------------------- |
| 画面遷移   | 画面を離れた後に返ったフォームの保存結果やエラーは、再接続先の一覧・通知・新しく開いたフォームに反映しない。   |
| 作成・編集 | 作成・編集とファイルアップロードは、`LightningModal` を継承した `objectRecordFormModal` で開く。               |
| 初期表示   | 初期フォーカス、Tab・Shift+Tabの移動範囲、Escapeによる終了、閉じた後のフォーカス復帰は標準モーダルに委譲する。 |
| キャンセル | キャンセル時は一覧を再取得しない。                                                                             |

| 手順           | 操作・確認内容                                                                                                                                                                                                                            |
| -------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1              | UI Object Info APIからオブジェクト情報とデフォルトレコードタイプを取得。                                                                                                                                                                  |
| 2.1 作成時     | 作成用は利用者のデフォルトレコードタイプ、編集用は一覧取得時に権限を確認した対象レコードのレコードタイプから、Layout APIでFullレイアウトを取得。                                                                                          |
| 2.2 編集時     | 既存行のレコードタイプが未指定の場合はMasterを明示し、利用者のデフォルトタイプへ置き換えない。                                                                                                                                            |
| 2.3 編集対象   | 編集対象のオブジェクト・レコードタイプと取得済みの編集レイアウトが一致することを確認し、一致する応答が確定してからモーダルを開く。                                                                                                        |
| 2.4 閉じた直後 | 編集を閉じた直後の別レコードの編集でも、前のレイアウトを流用しない。                                                                                                                                                                      |
| 2.5 対象なし   | 編集対象がない間はデフォルトタイプの編集レイアウトを先行取得する。                                                                                                                                                                        |
| 2.6 応答       | 応答と読込状態を分け、各モードの項目権限から新規作成と編集の可否を独立して判定する。                                                                                                                                                      |
| 3              | 作成時は作成可能、編集時は更新可能な標準項目だけを表示する。レイアウトに利用可能な項目がある場合、個別定義のある対象では同じ項目権限で不足項目を補い、既存項目の必須条件を維持したまま定義の必須条件も適用する。                          |
| 4              | レイアウト取得に失敗した場合、Account、Contact、Lead、Opportunityは定義済み項目のうち操作に必要な項目権限を確認できたものだけを表示する。<br>それ以外のフォーム対応オブジェクトは、利用可能であれば `Name` 相当項目へフォールバックする。 |
| 5              | 保存成功後に選択状態を解除して親コンポーネントへ変更を通知し、一覧を再読み込みする。                                                                                                                                                      |

### ファイルアップロード

`ContentDocument` ではレコードフォームを使用せず、標準ファイルアップロードを表示。アップロード完了後に一覧と親の件数を更新。

### 削除

| 手順 | 操作・確認内容                                                                                                                                                                                                                                           |
| ---- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1    | 選択されたレコード ID を、カードキーに対応するオブジェクトから `USER_MODE` で再取得する。                                                                                                                                                                |
| 2    | `Database.delete` を `allOrNone=false`、`AccessLevel.USER_MODE` で実行する。                                                                                                                                                                             |
| 3    | 成功件数と各失敗行の修正案内を返す。<br>複数の削除理由は一覧の再取得後も画面上で読み返せる。<br>重複、対象外、取得不能により削除DMLへ到達しなかったIDも失敗として扱う。<br>Apex呼び出しが完了した場合は、部分成功や0件成功を含めて一覧と親の件数を更新。 |

### 実装上の責務

| 項目                       | 内容                                                                                 |
| -------------------------- | ------------------------------------------------------------------------------------ |
| 削除                       | `ObjectRecordSearchController` が DML を実行。Service が対象可否を判定し、結果を集計 |
| 編集                       | モーダルには項目構成と同じレコードタイプを渡す                                       |
| レイアウト取得中の画面遷移 | 応答後もモーダルを開かない                                                           |

### 検索・ソート・ページング

`objectRecordSearch` の一覧を、Apex標準の `Database.PaginationCursor` でページ取得する。

### 関連情報

[Apex Developer Guide: Pagination Cursors](https://resources.docs.salesforce.com/latest/latest/en-us/sfdc/pdf/salesforce_apex_developer_guide.pdf)

| 手順 | 操作・確認内容                                                                                                                                                           |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1    | カードキーから許可済みオブジェクトを解決し、Describeで参照権限と項目を確認。                                                                                             |
| 2    | 検索語の前後空白を除去し、検索可能なName相当項目に部分一致条件を設定。検索語はbind値で渡す。                                                                             |
| 3    | Controllerが `ObjectRecordSearchSortSupport` を直接呼び出し、ソート項目をName相当項目または参照可能でソート可能な追加項目に限定する。                                    |
| 4    | 初回は `Database.getPaginationCursorWithBinds` を `AccessLevel.USER_MODE` で呼び出す。<br>並び順は `ORDER BY <指定項目> ASC/DESC NULLS LAST, Id ASC`で、取得上限を設定。 |
| 5    | 継続取得では標準カーソルの `fetchPage(startIndex, fetchSize)` を使い、ページサイズを上限に取得する。<br>独自のソート値比較WHERE条件やOFFSETは使用しない。                |
| 6    | `CursorFetchResult.getNextIndex()` を次の取得位置に使用する。カーソル件数と取得位置から次ページ有無を判定する。                                                          |

| 項目                       | 内容                                                          |
| -------------------------- | ------------------------------------------------------------- |
| 検索・ソート条件の変更     | カーソルとページ履歴を初期化                                  |
| 再読み込み・保存後・削除後 | 先頭ページの wire を `refreshApex` で更新し、結果集合を再作成 |
| 応答待ち                   | 追加の検索とページ操作を抑止                                  |
| 同一条件での再操作         | 新しい応答待ちを開始しない                                    |

### レコード操作の制約・注意事項

| 制約・注意点                                                                                                                               |
| ------------------------------------------------------------------------------------------------------------------------------------------ |
| `EmailMessage` は汎用作成、編集フォームの対象外。                                                                                          |
| `ContentDocument` は標準ファイルアップロードだけを提供する。`record-id` は指定しないため、特定レコードへの関連付けは行わない。             |
| フォールバックの複数項目定義はAccount、Contact、Lead、Opportunityだけ。その他のフォーム対応オブジェクトは `Name` 相当項目だけを使用。      |
| 作成・編集フォームはレイアウトの標準項目と個別の補完項目を対象とし、カスタム項目は表示しない。                                             |
| オブジェクトが作成可能または更新可能でも、利用可能なフォーム項目がない場合は操作できない。代替項目の表示案内も実際に表示できる場合に限る。 |

### 権限とデータ更新

| 項目         | 内容                                                                                                            |
| ------------ | --------------------------------------------------------------------------------------------------------------- |
| 作成と編集   | 作成と編集はLightning UI API、削除はApexの `AccessLevel.USER_MODE` を使用するため、操作ごとに適用経路が異なる。 |
| 削除         | 削除は `allOrNone=false` の部分成功を許容し、Apex呼び出し完了後に削除結果を表示して一覧と親の件数を更新。       |
| アップロード | ファイルアップロードは標準 `lightning-file-upload` の実行権限とSalesforce標準動作に依存する。                   |

### 検索・ソート・ページングの制約・注意事項

| 制約・注意点                                                                                                                      |
| --------------------------------------------------------------------------------------------------------------------------------- |
| 1ページは50件固定。検索対象はName相当項目のみ。                                                                                   |
| 標準PaginationCursorの上限に合わせて最大100,000件を取得。上限到達時には検索条件を絞る案内を表示。全件を表示できたとは断定しない。 |
| ページ番号は表示用であり、取得位置の計算には使わない。                                                                            |
| 標準カーソルの有効期間とAPI制限に従う。データ変更後は再読み込みが必要。                                                           |
| ソート不可項目を直接Apexへ指定した場合は、Name相当項目へフォールバックする。                                                      |

### レコード操作の既知の差異・確認事項

| 項目     | 内容                                                                                                                               |
| -------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| 状態     | 差異なし                                                                                                                           |
| 現行実装 | 現行実装はレコード操作関連Apexクラスと `objectRecordSearch` のフォーム・削除処理、代表テストから確認している。                     |
| 比較対象 | [Issue #105](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/105) に記載された新規作成、編集、一括選択削除 |

### 検索・ソート・ページングの既知の差異・確認事項

差異なし。[Issue #182](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/182)、[Issue #192](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/192)、[PR #759](https://github.com/tyoshikawa1106/salesforce-platform-playground/pull/759) と照合し、50 件単位のページ取得、サーバー側のソート、標準カーソルによるページ移動が一致した。

ページ取得は標準PaginationCursorへ統一している。独自の境界値比較による取得制御はない。

取得上限を超える結果と標準カーソルの有効期間はSalesforceの制約に従う。無制限の全件取得は保証しない。

### 制約・注意事項

| 制約・注意点                                                                                                                        |
| ----------------------------------------------------------------------------------------------------------------------------------- |
| 検索対象は [ObjectMetricCatalog](../../../../force-app/main/default/classes/ObjectMetricCatalog.cls) に定義されたオブジェクトだけ。 |
| 検索とページングの制約は [検索・ソート・ページング](#検索ソートページング) に記載する。                                             |
| 作成、編集、削除、ファイルアップロードの制約は [レコード操作](#レコード操作) に記載する。                                           |

### 既知の差異・確認事項

| 項目     | 内容                                                                                                                                                                                                                                                                                |
| -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 状態     | 差異なし                                                                                                                                                                                                                                                                            |
| 現行実装 | 現行実装は `objectRecordSearch`、関連Apexクラス、Apex テスト、Jestテストから確認している。                                                                                                                                                                                          |
| 比較対象 | [Issue #105](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/105)、[Issue #1307](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/1307) に記載されたデータボードからの検索、標準テーブルの列メニュー、説明とメール本文の初期折り返し |

### テストコード

[テストコードと確認内容](tests.md)
