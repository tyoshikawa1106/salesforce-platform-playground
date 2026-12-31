# 汎用レコード検索のテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

削除要求がタイムアウトした場合の通知と選択解除、明示的な拒否時のエラー表示を確認する。

検索条件に対応する一覧を表示し、再検索や削除の後に古い応答を反映しない。

---

## テストコード一覧

| テストコード                                                                                                                                    | 確認内容                                                                               |
| ----------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| [lwcDiagnosticUtils.test.js](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)                    | [共通処理](../../screen-and-report-components.md#共通処理のテスト)の診断情報と重複判定 |
| [objectRecordFormModal/localError.test.js](../../../../force-app/main/default/lwc/objectRecordFormModal/__tests__/localError.test.js)           | 処理位置と例外の分類                                                                   |
| [objectRecordFormModal.test.js](../../../../force-app/main/default/lwc/objectRecordFormModal/__tests__/objectRecordFormModal.test.js)           | 閉じる操作に失敗した場合の画面内通知                                                   |
| [objectRecordFormModalLogic.test.js](../../../../force-app/main/default/lwc/objectRecordFormModal/__tests__/objectRecordFormModalLogic.test.js) | 保存エラーの詳細と代替表示の優先順位                                                   |
| [localBusinessError.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/localBusinessError.test.js)                    | エラー通知の改行と代替文言                                                             |
| [objectRecordSearch/localError.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/localError.test.js)                 | 処理位置と例外の分類                                                                   |
| [objectRecordSearch.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearch.test.js)                    | 検索結果のリンクと選択行の削除                                                         |
| [objectRecordSearchDisplay.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchDisplay.test.js)      | 説明・メール本文の折り返し                                                             |
| [objectRecordSearchForm.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchForm.test.js)            | オブジェクトとモードに応じたレイアウト選択                                             |
| [objectRecordSearchFormFlow.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchFormFlow.test.js)    | 接続状態に応じた作成画面の起動                                                         |
| [objectRecordSearchLogic.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchLogic.test.js)          | 画面の条件から検索要求への変換                                                         |
| [objectRecordSearchPaging.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchPaging.test.js)        | 検索失敗後の再試行条件                                                                 |
| [objectRecordSearchState.test.js](../../../../force-app/main/default/lwc/objectRecordSearch/__tests__/objectRecordSearchState.test.js)          | ページと並び順の初期化・更新                                                           |
| [salesforceApiUtils.test.js](../../../../force-app/main/default/lwc/salesforceApiUtils/__tests__/salesforceApiUtils.test.js)                    | [共通処理](../../screen-and-report-components.md#共通処理のテスト)のエラー表示順       |
| [ObjectRecordSearchFieldCatalogTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchFieldCatalogTest.cls)                     | ソート可否、固定列、参照できない項目の除外                                             |
| [ObjectRecordSearchControllerTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchControllerTest.cls)                         | 検索設定の取得、未対応キーの拒否、名称検索                                             |
| [ObjectRecordSearchSelectorTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchSelectorTest.cls)                             | 名称条件のバインドとカーソルによる一覧取得                                             |
| [ObjectRecordSearchServiceTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchServiceTest.cls)                               | 検索結果の組み立て、並び順、ページ位置の検証                                           |
| [ObjectRecordSearchQueryPlanTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchQueryPlanTest.cls)                           | 検索条件、識別子、取得件数の検証                                                       |
| [ObjectRecordSearchSortSupportTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchSortSupportTest.cls)                       | ソート不可項目を既定列に戻す際の方向維持と未指定時の昇順                               |
| [ObjectRecordSearchConfigWrapperTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchConfigWrapperTest.cls)                   | 検索設定の集計定義と操作可否                                                           |
| [ObjectRecordSearchContextTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchContextTest.cls)                               | 検索設定の保持と照会項目の選定                                                         |
| [ObjectRecordSearchDeleteWrapperTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchDeleteWrapperTest.cls)                   | 削除件数とエラーの保持・初期化                                                         |
| [ObjectRecordSearchFieldWrapperTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchFieldWrapperTest.cls)                     | 表示項目とソート可否の初期値                                                           |
| [ObjectRecordSearchRequestWrapperTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchRequestWrapperTest.cls)                 | 検索要求で省略された項目の既定値                                                       |
| [ObjectRecordSearchResultWrapperTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchResultWrapperTest.cls)                   | 検索結果と継続状態の初期化・保持                                                       |
| [ObjectRecordSearchRowWrapperTest.cls](../../../../force-app/main/default/classes/ObjectRecordSearchRowWrapperTest.cls)                         | 表示項目の有無に応じた行の初期化                                                       |
| [ObjectMetricCatalogTest.cls](../../../../force-app/main/default/classes/ObjectMetricCatalogTest.cls)                                           | 共通：表示キーと定義の対応、定義順と返却値の独立性                                     |

---

## 主なテストケース

- オブジェクト定義の再配信と作成・編集レイアウトの復旧を確認し、別モードの成功では診断を残す。
- 閉じる処理の失敗をモーダル内に表示する。
- 検証処理で例外になった場合はフォームの標準送信を止める。
- 日時列に時分を表示し、日付列には時刻を加えない。
- ソート可否が明示された列だけソート操作を表示する。
- オブジェクトごとにフォームの機能を返し、対象とモードに合う UI API のレイアウトを選ぶ。
- isConnectedが公開されない環境でも接続中は作成モーダルを開く。
- 作成可能項目がなくても更新可能なレコードを編集できる。
- 画面状態からApex検索要求を生成する。
- Apex検索成功応答を一覧とページング状態へ変換する。

同じ条件での再試行と別条件での再検索の両方で、応答を待つ間に前回のエラーと診断が消え、該当なしと表示されないことを確認する。

説明とメール本文は標準のテキスト列で初期表示を折り返すことを確認する。標準テーブルへの5行指定をテストし、実機では実際に表示される行数と切り詰め・折り返しの切り替えを確認する。

削除の完了と再接続の順序を変え、成功・部分成功・全件失敗・通信失敗の各結果が古い通知を残さず、親の件数と一覧を一度だけ同期することを確認する。

| 検証内容                                                                                                  |
| --------------------------------------------------------------------------------------------------------- |
| 取得件数を小さく設定し、上限を 1 件超える取引先でページ継続・カーソルのJSON往復・先頭への復帰を確認する。 |
| 画面から呼び出すApexメソッドは50件を固定し、内部問い合わせは1〜50件のみ許可する。                         |
| 実行者は標準システム管理者とし、プロファイル名に依存する権限拒否のテストは行わない。                      |

表示列の定義を取得し、固定表示列の順序、表示型、ソート可否、未定義オブジェクトの扱いを確認する。

| 検証内容                                                                                                                                                                                        |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 検索語の %、_、バックスラッシュを文字として扱い、2ページ目まで該当する名称だけを取得する。                                                                                                      |
| 検索から削除までの操作で、設定取得、検索語の正規化、任意フィルターなしの初期一覧、ページング、削除、不正入力を確認する。                                                                        |
| 検索条件を変えて、動的 SOQL と bind、許可済み検索条件、取得件数の許容範囲、昇順・降順ソート、カーソル、不正ページ取得位置を確認する。                                                           |
| 削除中の復帰抑止と通知後の復帰、一覧表示、検索、ページ移動、レコード操作、権限メッセージ、エラー、検索失敗後の0件案内、再読み込み成功時の診断解除と他処理の診断保持、親イベント通知を確認する。 |
| 対応する各オブジェクトで `Name` 相当項目と追加表示項目が正しく表示されることを確認する。                                                                                                        |
| 権限の異なるユーザーでボタン状態、表示列、検索、各 DML を確認する。                                                                                                                             |

### レコード操作

- 取引先の「新規」で利用可能な法人・個人のレコードタイプを選択し、各フォームのレコードタイプと入力項目を照合する。Masterと利用不可の候補は表示せず、候補が1件なら選択を省略する。
- 選択を取り消した場合、個人のフォームを閉じた場合、選択したレイアウトを取得できなかった場合に、再度「新規」から既定のタイプで開始できることを確認する。

- 個人取引先の編集では氏名を一組だけ表示し、敬称と名が空でも姓を保存できることを確認する。保存後は再検索し、変更した姓を照合する。
- 連動する取引先責任者だけでは削除を有効にせず、通常の取引先責任者との混在時には通常の行だけを選択・削除対象とする。Apexでも直接指定された連動レコードのIDを除外する。

| 操作と結果                                                                                                                                                                                         |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 削除要求、USER_MODE削除、成功件数、空入力、不正IDを確認する。                                                                                                                                      |
| 権限制御、フォーム構築、保存、ファイルアップロード、部分失敗、親イベント通知を確認する。                                                                                                           |
| 作成、更新、削除権限に応じて各操作が有効または無効になること                                                                                                                                       |
| 作成可能な項目がなくても、編集レイアウトに更新可能な項目があれば編集できること                                                                                                                     |
| 作成用と編集用の応答順に依存せず、取得済みモードの操作を許可し、項目がないモードだけを無効化すること。編集先のレコードタイプにカスタム項目しかない場合は警告を表示し、新規作成は引き続き可能なこと |
| 作成と編集で適切なレイアウトおよび必須項目を表示し、個別定義の不足項目を重複なく補うこと                                                                                                           |
| 利用者のデフォルトがカスタムレコードタイプでも、Masterの既存行はMasterのレイアウトと必須条件で編集し、編集を閉じた後の新規作成はデフォルトタイプを使うこと                                         |
| Masterの編集を閉じて既定タイプの行を続けて編集した場合、応答の速さによらず既定タイプの項目と必須条件を使うこと                                                                                     |
| レイアウト取得失敗時も定義済み項目の作成・更新権限を区別し、更新専用の項目しかなければ編集だけを許可し、新規作成の代替表示を案内しないこと                                                         |
| 作成、編集、アップロード成功後に一覧と親の件数を更新すること                                                                                                                                       |
| モーダルの入力・保存・キャンセルと親への結果返却を Jest で確認する。<br>標準モーダルのフォーカス制御はJest mockでは再現せず、組織上で新規・編集・アップロードそれぞれのキーボード操作を確認する。  |
| 複数レコード削除で成功件数と部分失敗を正しく表示し、0件成功の場合は成功トーストを表示しないこと                                                                                                    |
| 削除不可、ID未選択、不正IDの操作を安全に処理できることを確認する。                                                                                                                                 |

### 検索・ソート・ページング

| 項目       | 内容                                                                                                                                                                |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Apex       | 設定順と字句順が異なる商談フェーズ、Booleanの両値、同値のページ境界、nullを含む一覧を検証する。                                                                     |
| 全ページ   | 全ページを連結したIDと順序を同じORDER BYの結果と比較する。標準カーソルのJSON往復と先頭ページへの復帰も確認する。                                                    |
| Controller | Controller、Service、Selector、QueryPlan、SortSupportの関連テストで検索語、権限、ソート指定、不正な取得位置、空結果、無効ユーザーが一覧に含まれないことを確認する。 |
| LWC        | LWCテストでサーバーへのソート指定、前後ページ、検索条件変更、再読み込み、日時表示、操作待機と失敗後の復帰を確認する。                                               |
