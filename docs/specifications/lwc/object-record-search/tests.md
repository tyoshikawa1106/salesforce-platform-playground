# 汎用レコード検索のテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

検索条件に対応する一覧を表示し、再検索や削除の後に古い応答を反映しない。

---

## テストコード一覧

| テストコード                                                                                                                                    | 確認内容                                           |
| ----------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------- |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)                    | 共通：本文・URL の除外と同じ診断の再表示防止       |
| [objectRecordFormModal/localError.test.js](../../../../force-app/main/default/lwc/objectRecordFormModal/__tests__/localError.test.js)           | 処理位置と例外の分類                               |
| [objectRecordFormModal.test.js](../../../../force-app/main/default/lwc/objectRecordFormModal/__tests__/objectRecordFormModal.test.js)           | 閉じる操作に失敗した場合の画面内通知               |
| [objectRecordFormModalLogic.test.js](../../../../force-app/main/default/lwc/objectRecordFormModal/__tests__/objectRecordFormModalLogic.test.js) | 保存エラーの詳細と代替表示の優先順位               |
| [localBusinessError.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/localBusinessError.test.js)                    | エラー通知の改行と代替文言                         |
| [objectRecordSearch/localError.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/localError.test.js)                 | 処理位置と例外の分類                               |
| [objectRecordSearch.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearch.test.js)                    | 検索結果のリンクと選択行の削除                     |
| [objectRecordSearchDisplay.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchDisplay.test.js)      | 説明・メール本文の折り返し                         |
| [objectRecordSearchForm.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchForm.test.js)            | オブジェクトとモードに応じたレイアウト選択         |
| [objectRecordSearchFormFlow.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchFormFlow.test.js)    | 接続状態に応じた作成画面の起動                     |
| [objectRecordSearchLogic.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchLogic.test.js)          | 画面の条件から検索要求への変換                     |
| [objectRecordSearchPaging.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchPaging.test.js)        | 検索失敗後の再試行条件                             |
| [objectRecordSearchState.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchState.test.js)          | ページと並び順の初期化・更新                       |
| [salesforceApiUtils.test.js](../../../../force-app/main/default/lwc/salesforceApiUtils/__tests__/salesforceApiUtils.test.js)                    | 共通：Apex と UI API のエラー表示順                |
| [ObjectRecordSearchFieldCatalogTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchFieldCatalogTest.cls)                     | ソート可否、固定列、参照できない項目の除外         |
| [ObjectRecordSearchControllerTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchControllerTest.cls)                         | 検索設定の取得、未対応キーの拒否、名称検索         |
| [ObjectRecordSearchSelectorTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchSelectorTest.cls)                             | 名称条件のバインドとカーソルによる一覧取得         |
| [ObjectRecordSearchServiceTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchServiceTest.cls)                               | 検索結果の組み立て、並び順、ページ位置の検証       |
| [ObjectRecordSearchQueryPlanTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchQueryPlanTest.cls)                           | 検索条件、識別子、取得件数の検証                   |
| [ObjectRecordSearchSortSupportTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchSortSupportTest.cls)                       | ソート対象外の項目と未設定の並び順                 |
| [ObjectRecordSearchConfigWrapperTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchConfigWrapperTest.cls)                   | 検索設定の集計定義と操作可否                       |
| [ObjectRecordSearchContextTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchContextTest.cls)                               | 検索設定の保持と照会項目の選定                     |
| [ObjectRecordSearchDeleteWrapperTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchDeleteWrapperTest.cls)                   | 削除件数とエラーの保持・初期化                     |
| [ObjectRecordSearchFieldWrapperTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchFieldWrapperTest.cls)                     | 表示項目とソート可否の初期値                       |
| [ObjectRecordSearchRequestWrapperTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchRequestWrapperTest.cls)                 | 検索要求で省略された項目の既定値                   |
| [ObjectRecordSearchResultWrapperTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchResultWrapperTest.cls)                   | 検索結果と継続状態の初期化・保持                   |
| [ObjectRecordSearchRowWrapperTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchRowWrapperTest.cls)                         | 表示項目の有無に応じた行の初期化                   |
| [ObjectMetricCatalogTest.cls](../../../../force-app/main/default/classes/ObjectMetricCatalogTest.cls)                                           | 共通：表示キーと定義の対応、定義順と返却値の独立性 |

---

## 主なテストケース

- 例外名と Salesforce 応答から種類を判定し、本文や URL を除外してスタック位置を最大8件に絞る。
- 同じ診断の更新を省略し、コンソールに出力しないことを確認する。
- 閉じる処理の失敗をモーダル内に表示する。
- 検証処理で例外になった場合はフォームの標準送信を止める。
- 日時列に時分を表示し、日付列には時刻を加えない。
- ソート可否が明示された列だけソート操作を表示する。
- オブジェクトごとにフォームの機能を返し、対象とモードに合う UI API のレイアウトを選ぶ。
- isConnectedが公開されない環境でも接続中は作成モーダルを開く。
- 作成可能項目がなくても更新可能なレコードを編集できる。
- 画面状態からApex検索要求を生成する。
- Apex検索成功応答を一覧とページング状態へ変換する。
- ApexとUI APIの異なる応答形式を入力順で表示する。
- 応答がない場合の既存メッセージと代替文言の優先順位を維持する。

同じ条件での再試行と別条件での再検索の両方で、応答を待つ間に前回のエラーと診断が消え、該当なしと表示されないことを確認する。

説明とメール本文は標準のテキスト列で初期表示を折り返すことを確認する。標準テーブルへの5行指定をテストし、実機では実際に表示される行数と切り詰め・折り返しの切り替えを確認する。

削除の完了と再接続の順序を変え、成功・部分成功・全件失敗・通信失敗の各結果が古い通知を残さず、親の件数と一覧を一度だけ同期することを確認する。

| 検証内容                                                                                                                                     |
| -------------------------------------------------------------------------------------------------------------------------------------------- |
| `ObjectRecordSearchControllerTest`では内部検索フローへ取得件数2件を渡し、取引先3件でページ継続・カーソルのJSON往復・先頭への復帰を確認する。 |
| 画面から呼び出すApexメソッドは50件を固定し、内部問い合わせは1〜50件のみ許可する。                                                            |
| 実行者は標準システム管理者とし、プロファイル名に依存する権限拒否のテストは行わない。                                                         |

[ObjectRecordSearchFieldCatalogTest](../../../../force-app/main/default/classes/ObjectRecordSearchFieldCatalogTest.cls)で、固定表示列の順序、表示型、ソート可否、未定義オブジェクトの扱いを確認すること

| 検証内容                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [ObjectRecordSearchControllerTest](../../../../force-app/main/default/classes/ObjectRecordSearchControllerTest.cls)、[ObjectRecordSearchSelectorTest](../../../../force-app/main/default/classes/ObjectRecordSearchSelectorTest.cls)、[ObjectRecordSearchServiceTest](../../../../force-app/main/default/classes/ObjectRecordSearchServiceTest.cls) で、設定取得、検索語の正規化、任意フィルターなしの初期一覧、ページング、削除、不正入力を確認すること                            |
| [ObjectRecordSearchSelectorTest](../../../../force-app/main/default/classes/ObjectRecordSearchSelectorTest.cls)、[ObjectRecordSearchQueryPlanTest](../../../../force-app/main/default/classes/ObjectRecordSearchQueryPlanTest.cls)、[ObjectRecordSearchSortSupportTest](../../../../force-app/main/default/classes/ObjectRecordSearchSortSupportTest.cls) で、動的 SOQL と bind、許可済み検索条件、取得件数の許容範囲、昇順・降順ソート、カーソル、不正ページ取得位置を確認すること |
| `objectRecordSearch.test.js`、`objectRecordSearchPaging.test.js`、`objectRecordSearchFormFlow.test.js` で、削除中の復帰抑止と通知後の復帰、一覧表示、検索、ページ移動、レコード操作、権限メッセージ、エラー、検索失敗後の0件案内、再読み込み成功時の診断解除と他処理の診断保持、親イベント通知を確認すること                                                                                                                                                                        |
| 対応する各オブジェクトで `Name` 相当項目と追加表示項目が正しく表示されることを確認する。                                                                                                                                                                                                                                                                                                                                                                                            |
| 権限の異なるユーザーでボタン状態、表示列、検索、各 DML を確認する。                                                                                                                                                                                                                                                                                                                                                                                                                 |

### レコード操作

| 操作と結果                                                                                                                                                                                            |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `ObjectRecordSearchControllerTest`、`ObjectRecordSearchSelectorTest`、`ObjectRecordSearchServiceTest` で、削除要求、USER_MODE削除、成功件数、空入力、不正IDを確認すること                             |
| `objectRecordSearch.test.js`、`objectRecordSearchFormFlow.test.js`、`objectRecordSearchForm.test.js` で、権限制御、フォーム構築、保存、ファイルアップロード、部分失敗、親イベント通知を確認すること   |
| 作成、更新、削除権限に応じて各操作が有効または無効になること                                                                                                                                          |
| 作成可能な項目がなくても、編集レイアウトに更新可能な項目があれば編集できること                                                                                                                        |
| 作成用と編集用の応答順に依存せず、取得済みモードの操作を許可し、項目がないモードだけを無効化すること                                                                                                  |
| 作成と編集で適切なレイアウトおよび必須項目を表示すること                                                                                                                                              |
| 利用者のデフォルトがカスタムレコードタイプでも、Masterの既存行はMasterのレイアウトと必須条件で編集し、編集を閉じた後の新規作成はデフォルトタイプを使うこと                                            |
| Masterの編集を閉じて既定タイプの行を続けて編集した場合、応答の速さによらず既定タイプの項目と必須条件を使うこと                                                                                        |
| レイアウト取得失敗時に定義済み項目へフォールバックすること                                                                                                                                            |
| 作成、編集、アップロード成功後に一覧と親の件数を更新すること                                                                                                                                          |
| モーダルの入力・保存・キャンセルと親への結果返却をJestで確認すること。<br>標準モーダルのフォーカス制御はJest mockでは再現せず、組織上で新規・編集・アップロードそれぞれのキーボード操作を確認すること |
| 複数レコード削除で成功件数と部分失敗を正しく表示し、0件成功の場合は成功トーストを表示しないこと                                                                                                       |
| 削除不可、ID未選択、不正IDの操作を安全に処理すること                                                                                                                                                  |

### 検索・ソート・ページング

| 項目       | 内容                                                                                                                                                                |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Apex       | `ObjectRecordSearchControllerTest` で設定順と字句順が異なる商談フェーズ、Booleanの両値、同値のページ境界、nullを含む一覧を検証する。                                |
| 全ページ   | 全ページを連結したIDと順序を同じORDER BYの結果と比較する。標準カーソルのJSON往復と先頭ページへの復帰も確認する。                                                    |
| Controller | Controller、Service、Selector、QueryPlan、SortSupportの関連テストで検索語、権限、ソート指定、不正な取得位置、空結果、無効ユーザーが一覧に含まれないことを確認する。 |
| LWC        | LWCテストでサーバーへのソート指定、前後ページ、検索条件変更、再読み込み、日時表示、操作待機と失敗後の復帰を確認する。                                               |
