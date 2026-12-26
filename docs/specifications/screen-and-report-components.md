# 画面・帳票の構成一覧

機能名から個別仕様書を開くと、「対象メタデータ」で LWC、Apex、対応するテストを確認できる。

## 機能の入口

| 機能・仕様書                                                               | 入口                                                    | テスト・確認手順                                   |
| -------------------------------------------------------------------------- | ------------------------------------------------------- | -------------------------------------------------- |
| [取引先データ品質スキャン](lwc/account-data-quality-scan/index.md)         | `accountDataQualityScan`                                | [テスト](lwc/account-data-quality-scan/tests.md)   |
| [データボード](lwc/object-metrics-overview/index.md)                       | `objectMetricsOverview`                                 | [テスト](lwc/object-metrics-overview/tests.md)     |
| [汎用レコード検索](lwc/object-record-search/index.md)                      | `objectRecordSearch`                                    | [テスト](lwc/object-record-search/tests.md)        |
| [ケース取引先責任者プロフィール](lwc/case-contact-profile/index.md)        | `caseContactProfile`                                    | [テスト](lwc/case-contact-profile/tests.md)        |
| [最近の問い合わせ](lwc/case-related-case-list/index.md)                    | `caseRelatedCaseList`                                   | [テスト](lwc/case-related-case-list/tests.md)      |
| [ケースメールメッセージ一覧](lwc/case-email-message-list/index.md)         | `caseEmailMessageList`                                  | [テスト](lwc/case-email-message-list/tests.md)     |
| [取引先一括削除](lwc/account-delete/index.md)                              | `accountDelete`                                         | [テスト](lwc/account-delete/tests.md)              |
| [テストデータ一括削除](lwc/test-data-delete/index.md)                      | `testDataDelete`                                        | [テスト](lwc/test-data-delete/tests.md)            |
| [Sandboxマスキング](lwc/sandbox-masking/index.md)                          | `sandboxMasking`                                        | [テスト](lwc/sandbox-masking/tests.md)             |
| [取引先一括更新](lwc/account-mass-update/index.md)                         | `accountMassUpdate`                                     | [テスト](lwc/account-mass-update/tests.md)         |
| [組織エクスプローラー](lwc/org-explorer/index.md)                          | `orgExplorer`                                           | [テスト](lwc/org-explorer/tests.md)                |
| [オブジェクトエクスプローラー](lwc/object-explorer/index.md)               | `objectExplorer`                                        | [テスト](lwc/object-explorer/tests.md)             |
| [Apexバッチエクスプローラー](lwc/apex-batch-explorer/index.md)             | `apexBatchExplorer`                                     | [テスト](lwc/apex-batch-explorer/tests.md)         |
| [ログイン履歴エクスプローラー](lwc/login-history-explorer/index.md)        | `loginHistoryExplorer`                                  | [テスト](lwc/login-history-explorer/tests.md)      |
| [設定変更履歴エクスプローラー](lwc/setup-audit-trail-explorer/index.md)    | `setupAuditTrailExplorer`                               | [テスト](lwc/setup-audit-trail-explorer/tests.md)  |
| [OAuthトークン発行](lwc/oauth-token-issuance/index.md)                     | `oauthTokenIssuance`                                    | [テスト](lwc/oauth-token-issuance/tests.md)        |
| [取引先情報PDF](visualforce/account-pdf/index.md)                          | `Account.PdfExport` → `accountPdfExport` → `AccountPdf` | [テスト](visualforce/account-pdf/tests.md)         |
| [ユーザーロケール更新](lwc/user-locale-settings/index.md)                  | `userLocaleSettings`                                    | [テスト](lwc/user-locale-settings/tests.md)        |
| [ユーザー作成アシスタント](lwc/user-create-assistant/index.md)             | `userCreateAssistant`                                   | [テスト](lwc/user-create-assistant/tests.md)       |
| [外部クライアントアプリ認証管理](lwc/external-client-app-manager/index.md) | `externalClientAppManager`                              | [テスト](lwc/external-client-app-manager/tests.md) |

---

## 共通部品と共有範囲

複数の画面で使う部品と、同じ機能の中で共有する処理を利用元から確認できる。

| 部品                                                                                                                                                                                  | 利用元・範囲                                                                                                                                     | 共有する責務                                                                                                 |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------ |
| [lwcDiagnosticUtils](../../force-app/main/default/lwc/lwcDiagnosticUtils/lwcDiagnosticUtils.js)                                                                                       | 画面・帳票の各LWCと組織図Canvas                                                                                                                  | 例外の分類、処理場所とスタック位置の整形、直前の診断との重複判定。表示状態を保持せず、コンソールに出力しない |
| [salesforceApiUtils](../../force-app/main/default/lwc/salesforceApiUtils/salesforceApiUtils.js)                                                                                       | 各画面の Controller・Logic                                                                                                                       | API 応答や入力エラーを画面の通知用に整形                                                                     |
| `salesforceApiUtils.DatatablePreferences`                                                                                                                                             | apexBatchExplorer、loginHistoryExplorer、objectRecordSearch、setupAuditTrailExplorer                                                             | 標準データテーブルの列幅と折り返し設定を画面内に保持し、表の再表示時に復元                                   |
| [csvExportModal](../../force-app/main/default/lwc/csvExportModal/csvExportModal.js)・[csvExportModalLogic.js](../../force-app/main/default/lwc/csvExportModal/csvExportModalLogic.js) | loginHistoryExplorer、objectExplorer、setupAuditTrailExplorer                                                                                    | CSV 出力の確認・進捗・キャンセル・エラー表示                                                                 |
| [lookupObjectIcon](../../force-app/main/default/lwc/lookupObjectIcon/lookupObjectIcon.js)                                                                                             | externalClientAppManager、loginHistoryExplorer、objectExplorer、objectExplorerLookup、orgExplorerSearch、sandboxMasking、setupAuditTrailExplorer | 参照先のアイコンを表示。UI API で取得できない場合は SLDS アイコンを使用                                      |
| `ObjectMetricCatalog`                                                                                                                                                                 | データボード、汎用レコード検索                                                                                                                   | 表示キー・オブジェクト対応と問い合わせ対象の許可リスト                                                       |
| `OrgEnvironment`                                                                                                                                                                      | 取引先一括削除、テストデータ一括削除、未完了ToDo削除、Sandboxの定期ジョブ一括登録、Sandboxマスキング                                             | Scratch Org・Sandboxの共通判定                                                                               |
| `SalesforceApiClient`、`SalesforceApiProtocol`、`MetadataApiSoapCodec`                                                                                                                | 現行の利用機能はオブジェクトエクスプローラー                                                                                                     | Named Credential経由のHTTP通信と、SOAPの生成・応答検証                                                       |
| `TestDataDeleteService`                                                                                                                                                               | テストデータ一括削除の画面・バッチ                                                                                                               | 固定の削除順序と`OrgEnvironment`による環境判定                                                               |
| `OrgExplorerPageResponse`等の要求・応答型                                                                                                                                             | 組織エクスプローラーのロール階層・上司階層・候補・メンバー取得                                                                                   | 同じ要求・応答の契約を機能内で共有                                                                           |
| `objectRecordSearch`                                                                                                                                                                  | データボードに組み込む汎用レコード検索機能                                                                                                       | 検索・フォーム・削除の画面を再利用。専用Apexの所属は汎用レコード検索                                         |

| Apex本体                                                                                | 役割                                                 | 同名Test                                                                                        |
| --------------------------------------------------------------------------------------- | ---------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| [ObjectMetricCatalog](../../force-app/main/default/classes/ObjectMetricCatalog.cls)     | データボードで扱うオブジェクト定義一元管理           | [ObjectMetricCatalogTest](../../force-app/main/default/classes/ObjectMetricCatalogTest.cls)     |
| [OrgEnvironment](../../force-app/main/default/classes/OrgEnvironment.cls)               | 現在の Salesforce 組織の実行環境情報を提供           | [OrgEnvironmentTest](../../force-app/main/default/classes/OrgEnvironmentTest.cls)               |
| [SalesforceApiClient](../../force-app/main/default/classes/SalesforceApiClient.cls)     | 同一組織のSalesforce API共通通信と接続先確認         | [SalesforceApiClientTest](../../force-app/main/default/classes/SalesforceApiClientTest.cls)     |
| [SalesforceApiProtocol](../../force-app/main/default/classes/SalesforceApiProtocol.cls) | API要求・応答の検証と安全な固定診断                  | [SalesforceApiProtocolTest](../../force-app/main/default/classes/SalesforceApiProtocolTest.cls) |
| [MetadataApiSoapCodec](../../force-app/main/default/classes/MetadataApiSoapCodec.cls)   | Metadata SOAPのXML生成・応答形式・項目の完全名を検証 | [MetadataApiSoapCodecTest](../../force-app/main/default/classes/MetadataApiSoapCodecTest.cls)   |

### 共通処理のテスト

| テストコード                                                                                                           | 条件                                             | 期待結果                                                                                                           |
| ---------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------ |
| [lwcDiagnosticUtils.test.js](../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js) | 例外名と Salesforce の応答から診断情報を生成する | 例外を分類し、本文と URL を除いてスタック位置を最大 8 件に絞る。コンソールには出力せず、同じ診断の更新を省略する。 |
| [salesforceApiUtils.test.js](../../force-app/main/default/lwc/salesforceApiUtils/__tests__/salesforceApiUtils.test.js) | Apex と UI API のエラーをまとめて渡す            | 入力順にメッセージを返す。応答がない場合は、既存のメッセージと代替文言の優先順位を維持する。                       |

### テスト専用の共通クラス

| クラス                                                                      | 利用元・責務                                   | 同名Test                                                                            |
| --------------------------------------------------------------------------- | ---------------------------------------------- | ----------------------------------------------------------------------------------- |
| [TestDataFactory](../../force-app/main/default/classes/TestDataFactory.cls) | 外部から呼び出さず、本体と対応テストだけを保持 | [TestDataFactoryTest](../../force-app/main/default/classes/TestDataFactoryTest.cls) |

---

## 画面操作に関連する自動処理

| 操作                   | 関連する仕様                                                                 |
| ---------------------- | ---------------------------------------------------------------------------- |
| 取引先の保存           | [取引先トリガー](apex/triggers/account-trigger/index.md)（作成・名称変更時） |
| 取引先の一括削除       | [取引先一括削除バッチ](apex/batches/account-delete/index.md)                 |
| テストデータの一括削除 | [テストデータ一括削除バッチ](apex/batches/test-data-delete/index.md)         |
| Sandbox のマスキング   | [マスキングバッチ](apex/batches/sandbox-masking/index.md)                    |
