# LWC 機能仕様

Lightning Web Componentsで実装した機能の仕様書一覧です。Apex本体・同名Test・共通部品の対応は[画面・帳票の構成一覧](../screen-and-report-components.md)を参照。

| 機能                           | 主なメタデータ             | 仕様書                                                                 |
| ------------------------------ | -------------------------- | ---------------------------------------------------------------------- |
| 取引先データ品質スキャン       | `accountDataQualityScan`   | [取引先データ品質スキャン](account-data-quality-scan/index.md)         |
| データボード                   | `objectMetricsOverview`    | [データボード](object-metrics-overview/index.md)                       |
| ユーザーロケール更新           | `userLocaleSettings`       | [ユーザーロケール更新](user-locale-settings/index.md)                  |
| ユーザー作成アシスタント       | `userCreateAssistant`      | [ユーザー作成アシスタント](user-create-assistant/index.md)             |
| 汎用レコード検索               | `objectRecordSearch`       | [汎用レコード検索](object-record-search/index.md)                      |
| ケース取引先責任者プロフィール | `caseContactProfile`       | [ケース取引先責任者プロフィール](case-contact-profile/index.md)        |
| 最近の問い合わせ               | `caseRelatedCaseList`      | [最近の問い合わせ](case-related-case-list/index.md)                    |
| ケースメールメッセージ一覧     | `caseEmailMessageList`     | [ケースメールメッセージ一覧](case-email-message-list/index.md)         |
| 取引先一括削除                 | `accountDelete`            | [取引先一括削除](account-delete/index.md)                              |
| テストデータ一括削除           | `testDataDelete`           | [テストデータ一括削除](test-data-delete/index.md)                      |
| Sandboxマスキング              | `sandboxMasking`           | [Sandboxマスキング](sandbox-masking/index.md)                          |
| 取引先一括更新                 | `accountMassUpdate`        | [取引先一括更新](account-mass-update/index.md)                         |
| 組織エクスプローラー           | `orgExplorer`              | [組織エクスプローラー](org-explorer/index.md)                          |
| オブジェクトエクスプローラー   | `objectExplorer`           | [オブジェクトエクスプローラー](object-explorer/index.md)               |
| 設定変更履歴エクスプローラー   | `setupAuditTrailExplorer`  | [設定変更履歴エクスプローラー](setup-audit-trail-explorer/index.md)    |
| Apexバッチエクスプローラー     | `apexBatchExplorer`        | [Apexバッチエクスプローラー](apex-batch-explorer/index.md)             |
| ログイン履歴エクスプローラー   | `loginHistoryExplorer`     | [ログイン履歴エクスプローラー](login-history-explorer/index.md)        |
| 外部クライアントアプリ認証管理 | `externalClientAppManager` | [外部クライアントアプリ認証管理](external-client-app-manager/index.md) |
| OAuthトークン発行              | `oauthTokenIssuance`       | [OAuthトークン発行](oauth-token-issuance/index.md)                     |

## 通知と画面操作

| 項目                   | 内容                                                                                                                                                                                                                                                                                                                 |
| ---------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 通知件数               | 設定変更履歴エクスプローラーを除き、複数の修正理由を一覧にする通知は、重複を除いた先頭5件まで表示します。<br>6件以上の場合は同じ通知に総件数を表示。<br>取引先一括更新の行別エラーは各行単位でこの上限を適用。                                                                                                       |
| エラー表示             | 画面・モーダル・検索候補に表示するエラーは、SLDS標準のScoped Notification（`slds-scoped-notification` と `slds-theme_error`）と `role="alert"` を使用。                                                                                                                                                              |
| エラー表示             | 診断情報を閉じるボタンは設けません。<br>例外の処理、診断情報、フォーカス、回復操作は各LWCで管理します。<br>複数の公開可能な理由は初出順に箇条書きで表示し、同じ案内は一度だけ表示します。                                                                                                                            |
| エラー表示             | 画面全体のエラー・操作結果は、その画面・カード・モーダルのヘッダー直下、入力や一覧の前に表示します。<br>通知には上下それぞれ SLDS の medium（1rem）のマージンを設けます。                                                                                                                                            |
| エラー表示             | タブ固有の処理結果は選択中のタブに合わせて表示し、検索候補の取得エラーは候補欄で案内します。通信障害や未処理例外には、操作結果の確認方法や再取得の手順を表示。                                                                                                                                                       |
| エラー表示             | 項目・行のエラーは該当箇所のヘルプテキスト、標準トーストと標準入力コンポーネントの検証メッセージはSalesforceの標準表示を使用。                                                                                                                                                                                       |
| スピナー               | ヘッダー右側の操作ボタンの左に1つだけ表示（`small`・`brand`）。操作ボタンとの間に0.75remの余白を確保し、ボタンがない場合は右端に表示。<br>背景は透過、枠線とスクロール追従はなし。<br>同時に実行中の処理がすべて終わるまで表示し、モーダルは独立して管理。                                                           |
| 結果と進捗             | 受付結果・案内・処理中の通知は共通表示部品 [statusNotice](../../../force-app/main/default/lwc/statusNotice/statusNotice.js) で表示します。<br>受付成功と一般の案内には SLDS の Scoped Notification を使います。<br>進捗件数は本文に表示し、通知内にスピナーは追加しません。<br>読み上げには `role="status"` を使用。 |
| 処理状態のバッジ       | 取引先データ品質スキャン、取引先一括削除、テストデータ一括削除では、最後に取得した処理状態を SLDS バッジで表示します。                                                                                                                                                                                               |
| スクロール             | 画面上部に結果が出る保存・実行操作では、確認がある場合は確定後に、操作したページ・カード・モーダルの先頭へスクロールします。動きを減らす設定では即座に移動します。                                                                                                                                                   |
| 取込・認証解除         | オブジェクトエクスプローラーの分類CSV取込と認証解除、外部クライアントアプリ認証管理の解除・資格情報更新の事前確認エラー、OAuthトークン発行の操作エラーでも、案内を表示する画面の先頭へ戻します。<br>モーダル内で入力を続ける間は、エラーをその入力欄またはモーダル本文に表示します。                                 |
| 外部クライアントアプリ | 外部クライアントアプリ認証管理の認証確認・処理中表示と、外部クライアント・設定変更履歴・ログイン履歴の候補検索では、ヘッダー右側のスピナーを使用。                                                                                                                                                                   |
| 一覧の罫線             | 縦線は列見出しのみ。本文は横線で区切ります。Lightning データテーブルは標準の列区切りを使用。固定見出しはスクロール中も本文より前面に表示。                                                                                                                                                                           |
| 一覧の余白・文字       | HTMLテーブルのセル余白は SLDS の cell-buffer、本文の文字サイズは HTMLテーブルとデータテーブルの両方で text-body_small を使用。                                                                                                                                                                                       |
