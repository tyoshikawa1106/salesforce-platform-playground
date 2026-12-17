# Admin Toolkit のデプロイ

## デプロイ前の準備

対象組織で外部認証 ID プロバイダー `SalesforceApi` と `ExternalClientAppManager` を事前に設定します。ZIP に含まれる外部ログイン情報が、それぞれ同名のプロバイダーを参照します。

デプロイ後、外部接続を利用する前に、各外部ログイン情報を同名の指定ログイン情報に関連付け、接続先と実行ユーザーの認証を設定します。外部認証 ID プロバイダーと指定ログイン情報は ZIP に含まれません。

## ZIP の展開

空の展開先を使用します。展開後は対象組織に応じて Sandbox または本番の手順に進みます。

```sh
unzip packages/admin-toolkit.zip -x 'README.md' -d packages/admin-toolkit
```

## Sandbox へのデプロイ

```sh
sf project deploy start --metadata-dir packages/admin-toolkit --target-org "<org-name>" --test-level NoTestRun --wait 60
```

## 本番へのデプロイ

### 1. 事前検証

```sh
sf project deploy validate --metadata-dir packages/admin-toolkit --target-org "<org-name>" --test-level RunLocalTests --wait 60
```

### 2. デプロイ実行

検証が `Succeeded` になったら、`VALIDATION_ID` を検証時の `Deploy ID` に置き換え、同じ本番組織で検証開始から 10 日以内に実行します。

```sh
sf project deploy quick --job-id VALIDATION_ID --target-org "<org-name>" --wait 60
```

## リリース対象資材一覧

`admin-toolkit.zip` の `package.xml`（API 68.0）に準拠。LWC はバンドル単位で集計。ApexClass は本体 61 件と同名テスト 61 件を含む。「—」は独立した表示名のない資材。

| 種別                     |    件数 |
| ------------------------ | ------: |
| CustomApplication        |       1 |
| CustomTab                |       9 |
| LightningComponentBundle |      23 |
| ApexClass                |     122 |
| ExternalCredential       |       2 |
| PermissionSet            |      10 |
| PermissionSetGroup       |       1 |
| **合計**                 | **168** |

### アプリケーション

| ラベル        | API名          | 種別              | 対象機能 | 備考                             |
| ------------- | -------------- | ----------------- | -------- | -------------------------------- |
| Admin Toolkit | `AdminToolkit` | CustomApplication | 共通     | 9機能をまとめた Lightning アプリ |

### カスタムタブ

| ラベル                         | API名                      | 種別      | 対象機能                       | 備考           |
| ------------------------------ | -------------------------- | --------- | ------------------------------ | -------------- |
| Apexバッチエクスプローラー     | `ApexBatchExplorer`        | CustomTab | Apexバッチエクスプローラー     | 画面を開くタブ |
| 外部クライアントアプリ認証管理 | `ExternalClientAppManager` | CustomTab | 外部クライアントアプリ認証管理 | 画面を開くタブ |
| ログイン履歴エクスプローラー   | `LoginHistoryExplorer`     | CustomTab | ログイン履歴エクスプローラー   | 画面を開くタブ |
| OAuthトークン発行              | `OAuthTokenIssuance`       | CustomTab | OAuthトークン発行              | 画面を開くタブ |
| オブジェクトエクスプローラー   | `ObjectExplorer`           | CustomTab | オブジェクトエクスプローラー   | 画面を開くタブ |
| 組織エクスプローラー           | `OrgExplorer`              | CustomTab | 組織エクスプローラー           | 画面を開くタブ |
| Sandboxマスキング              | `SandboxMasking`           | CustomTab | Sandboxマスキング              | 画面を開くタブ |
| 設定変更履歴エクスプローラー   | `SetupAuditTrailExplorer`  | CustomTab | 設定変更履歴エクスプローラー   | 画面を開くタブ |
| ユーザー作成アシスタント       | `UserCreateAssistant`      | CustomTab | ユーザー作成アシスタント       | 画面を開くタブ |

### Lightning Web コンポーネント

| ラベル                         | API名                              | 種別                     | 対象機能                       | 備考                     |
| ------------------------------ | ---------------------------------- | ------------------------ | ------------------------------ | ------------------------ |
| Apexバッチエクスプローラー     | `apexBatchExplorer`                | LightningComponentBundle | Apexバッチエクスプローラー     | タブの画面               |
| —                              | `externalClientAppCredentialModal` | LightningComponentBundle | 外部クライアントアプリ認証管理 | 資格情報の操作ダイアログ |
| 外部クライアントアプリ認証管理 | `externalClientAppManager`         | LightningComponentBundle | 外部クライアントアプリ認証管理 | タブの画面               |
| —                              | `loginHistoryChart`                | LightningComponentBundle | ログイン履歴エクスプローラー   | 集計グラフ               |
| ログイン履歴エクスプローラー   | `loginHistoryExplorer`             | LightningComponentBundle | ログイン履歴エクスプローラー   | タブの画面               |
| —                              | `lookupObjectIcon`                 | LightningComponentBundle | 共通                           | オブジェクトアイコン     |
| —                              | `lwcLoggerUtils`                   | LightningComponentBundle | 共通                           | ログ出力                 |
| OAuthトークン発行              | `oauthTokenIssuance`               | LightningComponentBundle | OAuthトークン発行              | タブの画面               |
| オブジェクトエクスプローラー   | `objectExplorer`                   | LightningComponentBundle | オブジェクトエクスプローラー   | タブの画面               |
| —                              | `objectExplorerLookup`             | LightningComponentBundle | オブジェクトエクスプローラー   | 検索候補の選択           |
| 組織エクスプローラー           | `orgExplorer`                      | LightningComponentBundle | 組織エクスプローラー           | タブの画面               |
| —                              | `orgExplorerCanvas`                | LightningComponentBundle | 組織エクスプローラー           | 組織図の描画             |
| —                              | `orgExplorerCard`                  | LightningComponentBundle | 組織エクスプローラー           | 組織図のカード           |
| —                              | `orgExplorerDatatable`             | LightningComponentBundle | 組織エクスプローラー           | 一覧テーブル             |
| —                              | `orgExplorerDetails`               | LightningComponentBundle | 組織エクスプローラー           | 詳細表示                 |
| —                              | `orgExplorerHierarchyModal`        | LightningComponentBundle | 組織エクスプローラー           | 階層表示ダイアログ       |
| —                              | `orgExplorerSearch`                | LightningComponentBundle | 組織エクスプローラー           | 検索操作                 |
| —                              | `salesforceApiUtils`               | LightningComponentBundle | 共通                           | Salesforce API の処理    |
| Sandboxマスキング              | `sandboxMasking`                   | LightningComponentBundle | Sandboxマスキング              | タブの画面               |
| —                              | `setupAuditTrailChart`             | LightningComponentBundle | 設定変更履歴エクスプローラー   | 集計グラフ               |
| 設定変更履歴エクスプローラー   | `setupAuditTrailExplorer`          | LightningComponentBundle | 設定変更履歴エクスプローラー   | タブの画面               |
| —                              | `csvExportModal`                   | LightningComponentBundle | 共通                           | CSV出力の確認・進捗      |
| ユーザー作成アシスタント       | `userCreateAssistant`              | LightningComponentBundle | ユーザー作成アシスタント       | タブの画面               |

### Apex クラス

| ラベル | API名                                     | 種別      | 対象機能                       | 備考                                           |
| ------ | ----------------------------------------- | --------- | ------------------------------ | ---------------------------------------------- |
| —      | `ApexBatchExplorerController`             | ApexClass | Apexバッチエクスプローラー     | 画面からの要求を受け付ける                     |
| —      | `ApexBatchExplorerControllerTest`         | ApexClass | Apexバッチエクスプローラー     | `ApexBatchExplorerController` のテスト         |
| —      | `ApexBatchExplorerSelector`               | ApexClass | Apexバッチエクスプローラー     | データを照会する                               |
| —      | `ApexBatchExplorerSelectorTest`           | ApexClass | Apexバッチエクスプローラー     | `ApexBatchExplorerSelector` のテスト           |
| —      | `ApexBatchExplorerService`                | ApexClass | Apexバッチエクスプローラー     | 機能の処理を実行する                           |
| —      | `ApexBatchExplorerServiceTest`            | ApexClass | Apexバッチエクスプローラー     | `ApexBatchExplorerService` のテスト            |
| —      | `ApexBatchExplorerWrapper`                | ApexClass | Apexバッチエクスプローラー     | 入出力データを保持する                         |
| —      | `ApexBatchExplorerWrapperTest`            | ApexClass | Apexバッチエクスプローラー     | `ApexBatchExplorerWrapper` のテスト            |
| —      | `ExternalClientAppManagerApiClient`       | ApexClass | 外部クライアントアプリ認証管理 | API を呼び出す                                 |
| —      | `ExternalClientAppManagerApiClientTest`   | ApexClass | 外部クライアントアプリ認証管理 | `ExternalClientAppManagerApiClient` のテスト   |
| —      | `ExternalClientAppManagerController`      | ApexClass | 外部クライアントアプリ認証管理 | 画面からの要求を受け付ける                     |
| —      | `ExternalClientAppManagerControllerTest`  | ApexClass | 外部クライアントアプリ認証管理 | `ExternalClientAppManagerController` のテスト  |
| —      | `ExternalClientAppManagerService`         | ApexClass | 外部クライアントアプリ認証管理 | 機能の処理を実行する                           |
| —      | `ExternalClientAppManagerServiceTest`     | ApexClass | 外部クライアントアプリ認証管理 | `ExternalClientAppManagerService` のテスト     |
| —      | `LoginHistoryExplorerController`          | ApexClass | ログイン履歴エクスプローラー   | 画面からの要求を受け付ける                     |
| —      | `LoginHistoryExplorerControllerTest`      | ApexClass | ログイン履歴エクスプローラー   | `LoginHistoryExplorerController` のテスト      |
| —      | `LoginHistoryExplorerSelector`            | ApexClass | ログイン履歴エクスプローラー   | データを照会する                               |
| —      | `LoginHistoryExplorerSelectorTest`        | ApexClass | ログイン履歴エクスプローラー   | `LoginHistoryExplorerSelector` のテスト        |
| —      | `LoginHistoryExplorerService`             | ApexClass | ログイン履歴エクスプローラー   | 機能の処理を実行する                           |
| —      | `LoginHistoryExplorerServiceTest`         | ApexClass | ログイン履歴エクスプローラー   | `LoginHistoryExplorerService` のテスト         |
| —      | `LoginHistoryExplorerWrapper`             | ApexClass | ログイン履歴エクスプローラー   | 入出力データを保持する                         |
| —      | `LoginHistoryExplorerWrapperTest`         | ApexClass | ログイン履歴エクスプローラー   | `LoginHistoryExplorerWrapper` のテスト         |
| —      | `MetadataApiSoapCodec`                    | ApexClass | 共通                           | Metadata API の SOAP メッセージ変換            |
| —      | `MetadataApiSoapCodecTest`                | ApexClass | 共通                           | `MetadataApiSoapCodec` のテスト                |
| —      | `OAuthTokenIssuanceController`            | ApexClass | OAuthトークン発行              | 画面からの要求を受け付ける                     |
| —      | `OAuthTokenIssuanceControllerTest`        | ApexClass | OAuthトークン発行              | `OAuthTokenIssuanceController` のテスト        |
| —      | `OAuthTokenIssuanceResult`                | ApexClass | OAuthトークン発行              | 発行結果を保持する                             |
| —      | `OAuthTokenIssuanceResultTest`            | ApexClass | OAuthトークン発行              | `OAuthTokenIssuanceResult` のテスト            |
| —      | `OAuthTokenIssuanceService`               | ApexClass | OAuthトークン発行              | 機能の処理を実行する                           |
| —      | `OAuthTokenIssuanceServiceTest`           | ApexClass | OAuthトークン発行              | `OAuthTokenIssuanceService` のテスト           |
| —      | `ObjectExplorerAccessPolicy`              | ApexClass | オブジェクトエクスプローラー   | アクセス権を判定する                           |
| —      | `ObjectExplorerAccessPolicyTest`          | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerAccessPolicy` のテスト          |
| —      | `ObjectExplorerApiClient`                 | ApexClass | オブジェクトエクスプローラー   | API を呼び出す                                 |
| —      | `ObjectExplorerApiClientTest`             | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerApiClient` のテスト             |
| —      | `ObjectExplorerApiProtocol`               | ApexClass | オブジェクトエクスプローラー   | API の応答を解析する                           |
| —      | `ObjectExplorerApiProtocolTest`           | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerApiProtocol` のテスト           |
| —      | `ObjectExplorerAuthenticationService`     | ApexClass | オブジェクトエクスプローラー   | API の認証処理                                 |
| —      | `ObjectExplorerAuthenticationServiceTest` | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerAuthenticationService` のテスト |
| —      | `ObjectExplorerClassifyService`           | ApexClass | オブジェクトエクスプローラー   | データ分類を扱う                               |
| —      | `ObjectExplorerClassifyServiceTest`       | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerClassifyService` のテスト       |
| —      | `ObjectExplorerController`                | ApexClass | オブジェクトエクスプローラー   | 画面からの要求を受け付ける                     |
| —      | `ObjectExplorerControllerTest`            | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerController` のテスト            |
| —      | `ObjectExplorerFieldService`              | ApexClass | オブジェクトエクスプローラー   | 項目情報を扱う                                 |
| —      | `ObjectExplorerFieldServiceTest`          | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerFieldService` のテスト          |
| —      | `ObjectExplorerOwnerService`              | ApexClass | オブジェクトエクスプローラー   | 所有者情報を扱う                               |
| —      | `ObjectExplorerOwnerServiceTest`          | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerOwnerService` のテスト          |
| —      | `ObjectExplorerSelector`                  | ApexClass | オブジェクトエクスプローラー   | データを照会する                               |
| —      | `ObjectExplorerSelectorTest`              | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerSelector` のテスト              |
| —      | `ObjectExplorerService`                   | ApexClass | オブジェクトエクスプローラー   | 機能の処理を実行する                           |
| —      | `ObjectExplorerServiceTest`               | ApexClass | オブジェクトエクスプローラー   | `ObjectExplorerService` のテスト               |
| —      | `OrgEnvironment`                          | ApexClass | 共通                           | 組織の環境を判定する                           |
| —      | `OrgEnvironmentTest`                      | ApexClass | 共通                           | `OrgEnvironment` のテスト                      |
| —      | `OrgExplorerAccessPolicy`                 | ApexClass | 組織エクスプローラー           | アクセス権を判定する                           |
| —      | `OrgExplorerAccessPolicyTest`             | ApexClass | 組織エクスプローラー           | `OrgExplorerAccessPolicy` のテスト             |
| —      | `OrgExplorerCapabilitiesResponse`         | ApexClass | 組織エクスプローラー           | 利用可能な機能の情報                           |
| —      | `OrgExplorerCapabilitiesResponseTest`     | ApexClass | 組織エクスプローラー           | `OrgExplorerCapabilitiesResponse` のテスト     |
| —      | `OrgExplorerController`                   | ApexClass | 組織エクスプローラー           | 画面からの要求を受け付ける                     |
| —      | `OrgExplorerControllerTest`               | ApexClass | 組織エクスプローラー           | `OrgExplorerController` のテスト               |
| —      | `OrgExplorerCursorCodec`                  | ApexClass | 組織エクスプローラー           | ページ移動用カーソルの変換                     |
| —      | `OrgExplorerCursorCodecTest`              | ApexClass | 組織エクスプローラー           | `OrgExplorerCursorCodec` のテスト              |
| —      | `OrgExplorerMemberService`                | ApexClass | 組織エクスプローラー           | メンバー情報を扱う                             |
| —      | `OrgExplorerMemberServiceTest`            | ApexClass | 組織エクスプローラー           | `OrgExplorerMemberService` のテスト            |
| —      | `OrgExplorerPageRequest`                  | ApexClass | 組織エクスプローラー           | ページの取得条件                               |
| —      | `OrgExplorerPageRequestTest`              | ApexClass | 組織エクスプローラー           | `OrgExplorerPageRequest` のテスト              |
| —      | `OrgExplorerPageResponse`                 | ApexClass | 組織エクスプローラー           | ページの取得結果                               |
| —      | `OrgExplorerPageResponseTest`             | ApexClass | 組織エクスプローラー           | `OrgExplorerPageResponse` のテスト             |
| —      | `OrgExplorerRequestService`               | ApexClass | 組織エクスプローラー           | 要求を処理する                                 |
| —      | `OrgExplorerRequestServiceTest`           | ApexClass | 組織エクスプローラー           | `OrgExplorerRequestService` のテスト           |
| —      | `OrgExplorerSearchRequest`                | ApexClass | 組織エクスプローラー           | 検索条件                                       |
| —      | `OrgExplorerSearchRequestTest`            | ApexClass | 組織エクスプローラー           | `OrgExplorerSearchRequest` のテスト            |
| —      | `OrgExplorerSelector`                     | ApexClass | 組織エクスプローラー           | データを照会する                               |
| —      | `OrgExplorerSelectorTest`                 | ApexClass | 組織エクスプローラー           | `OrgExplorerSelector` のテスト                 |
| —      | `OrgExplorerService`                      | ApexClass | 組織エクスプローラー           | 機能の処理を実行する                           |
| —      | `OrgExplorerServiceTest`                  | ApexClass | 組織エクスプローラー           | `OrgExplorerService` のテスト                  |
| —      | `SalesforceApiClient`                     | ApexClass | 共通                           | API を呼び出す                                 |
| —      | `SalesforceApiClientTest`                 | ApexClass | 共通                           | `SalesforceApiClient` のテスト                 |
| —      | `SalesforceApiProtocol`                   | ApexClass | 共通                           | API の応答を解析する                           |
| —      | `SalesforceApiProtocolTest`               | ApexClass | 共通                           | `SalesforceApiProtocol` のテスト               |
| —      | `SandboxMaskingBatch`                     | ApexClass | Sandboxマスキング              | マスキングを非同期で実行する                   |
| —      | `SandboxMaskingBatchSelector`             | ApexClass | Sandboxマスキング              | データを照会する                               |
| —      | `SandboxMaskingBatchSelectorTest`         | ApexClass | Sandboxマスキング              | `SandboxMaskingBatchSelector` のテスト         |
| —      | `SandboxMaskingBatchService`              | ApexClass | Sandboxマスキング              | 機能の処理を実行する                           |
| —      | `SandboxMaskingBatchServiceTest`          | ApexClass | Sandboxマスキング              | `SandboxMaskingBatchService` のテスト          |
| —      | `SandboxMaskingBatchTest`                 | ApexClass | Sandboxマスキング              | `SandboxMaskingBatch` のテスト                 |
| —      | `SandboxMaskingBatchWrapper`              | ApexClass | Sandboxマスキング              | 入出力データを保持する                         |
| —      | `SandboxMaskingBatchWrapperTest`          | ApexClass | Sandboxマスキング              | `SandboxMaskingBatchWrapper` のテスト          |
| —      | `SandboxMaskingController`                | ApexClass | Sandboxマスキング              | 画面からの要求を受け付ける                     |
| —      | `SandboxMaskingControllerTest`            | ApexClass | Sandboxマスキング              | `SandboxMaskingController` のテスト            |
| —      | `SandboxMaskingManualFieldService`        | ApexClass | Sandboxマスキング              | 手動指定の項目を扱う                           |
| —      | `SandboxMaskingManualFieldServiceTest`    | ApexClass | Sandboxマスキング              | `SandboxMaskingManualFieldService` のテスト    |
| —      | `SandboxMaskingObjectService`             | ApexClass | Sandboxマスキング              | 対象オブジェクトを扱う                         |
| —      | `SandboxMaskingObjectServiceTest`         | ApexClass | Sandboxマスキング              | `SandboxMaskingObjectService` のテスト         |
| —      | `SandboxMaskingPreviewWrapper`            | ApexClass | Sandboxマスキング              | 入出力データを保持する                         |
| —      | `SandboxMaskingPreviewWrapperTest`        | ApexClass | Sandboxマスキング              | `SandboxMaskingPreviewWrapper` のテスト        |
| —      | `SandboxMaskingSelector`                  | ApexClass | Sandboxマスキング              | データを照会する                               |
| —      | `SandboxMaskingSelectorTest`              | ApexClass | Sandboxマスキング              | `SandboxMaskingSelector` のテスト              |
| —      | `SandboxMaskingService`                   | ApexClass | Sandboxマスキング              | 機能の処理を実行する                           |
| —      | `SandboxMaskingServiceTest`               | ApexClass | Sandboxマスキング              | `SandboxMaskingService` のテスト               |
| —      | `SandboxMaskingStandardRules`             | ApexClass | Sandboxマスキング              | 標準のマスキングルール                         |
| —      | `SandboxMaskingStandardRulesTest`         | ApexClass | Sandboxマスキング              | `SandboxMaskingStandardRules` のテスト         |
| —      | `SandboxMaskingWrapper`                   | ApexClass | Sandboxマスキング              | 入出力データを保持する                         |
| —      | `SandboxMaskingWrapperTest`               | ApexClass | Sandboxマスキング              | `SandboxMaskingWrapper` のテスト               |
| —      | `SetupAuditTrailExplorerController`       | ApexClass | 設定変更履歴エクスプローラー   | 画面からの要求を受け付ける                     |
| —      | `SetupAuditTrailExplorerControllerTest`   | ApexClass | 設定変更履歴エクスプローラー   | `SetupAuditTrailExplorerController` のテスト   |
| —      | `SetupAuditTrailExplorerSelector`         | ApexClass | 設定変更履歴エクスプローラー   | データを照会する                               |
| —      | `SetupAuditTrailExplorerSelectorTest`     | ApexClass | 設定変更履歴エクスプローラー   | `SetupAuditTrailExplorerSelector` のテスト     |
| —      | `SetupAuditTrailExplorerService`          | ApexClass | 設定変更履歴エクスプローラー   | 機能の処理を実行する                           |
| —      | `SetupAuditTrailExplorerServiceTest`      | ApexClass | 設定変更履歴エクスプローラー   | `SetupAuditTrailExplorerService` のテスト      |
| —      | `SetupAuditTrailExplorerWrapper`          | ApexClass | 設定変更履歴エクスプローラー   | 入出力データを保持する                         |
| —      | `SetupAuditTrailExplorerWrapperTest`      | ApexClass | 設定変更履歴エクスプローラー   | `SetupAuditTrailExplorerWrapper` のテスト      |
| —      | `UserCreateAssistantController`           | ApexClass | ユーザー作成アシスタント       | 画面からの要求を受け付ける                     |
| —      | `UserCreateAssistantControllerTest`       | ApexClass | ユーザー作成アシスタント       | `UserCreateAssistantController` のテスト       |
| —      | `UserCreateAssistantFieldCatalog`         | ApexClass | ユーザー作成アシスタント       | ユーザー項目の定義                             |
| —      | `UserCreateAssistantFieldCatalogTest`     | ApexClass | ユーザー作成アシスタント       | `UserCreateAssistantFieldCatalog` のテスト     |
| —      | `UserCreateAssistantFieldInput`           | ApexClass | ユーザー作成アシスタント       | 項目の入力値を扱う                             |
| —      | `UserCreateAssistantFieldInputTest`       | ApexClass | ユーザー作成アシスタント       | `UserCreateAssistantFieldInput` のテスト       |
| —      | `UserCreateAssistantSelector`             | ApexClass | ユーザー作成アシスタント       | データを照会する                               |
| —      | `UserCreateAssistantSelectorTest`         | ApexClass | ユーザー作成アシスタント       | `UserCreateAssistantSelector` のテスト         |
| —      | `UserCreateAssistantService`              | ApexClass | ユーザー作成アシスタント       | 機能の処理を実行する                           |
| —      | `UserCreateAssistantServiceTest`          | ApexClass | ユーザー作成アシスタント       | `UserCreateAssistantService` のテスト          |
| —      | `UserCreateAssistantWrapper`              | ApexClass | ユーザー作成アシスタント       | 入出力データを保持する                         |
| —      | `UserCreateAssistantWrapperTest`          | ApexClass | ユーザー作成アシスタント       | `UserCreateAssistantWrapper` のテスト          |

### 外部ログイン情報

| ラベル                         | API名                      | 種別               | 対象機能                       | 備考                                 |
| ------------------------------ | -------------------------- | ------------------ | ------------------------------ | ------------------------------------ |
| 外部クライアントアプリ認証管理 | `ExternalClientAppManager` | ExternalCredential | 外部クライアントアプリ認証管理 | 同名の外部認証 ID プロバイダーを使用 |
| Salesforce API                 | `SalesforceApi`            | ExternalCredential | オブジェクトエクスプローラー   | 同名の外部認証 ID プロバイダーを使用 |

### 権限セット

| ラベル                                 | API名                            | 種別          | 対象機能                       | 備考                                                     |
| -------------------------------------- | -------------------------------- | ------------- | ------------------------------ | -------------------------------------------------------- |
| Admin Toolkit アプリケーション         | `AdminToolkitApplication`        | PermissionSet | 共通                           | アプリの表示のみ。タブ権限なし                           |
| Apexバッチエクスプローラーアクセス     | `ApexBatchExplorerAccess`        | PermissionSet | Apexバッチエクスプローラー     | タブ、Apex                                               |
| 外部クライアントアプリ認証管理アクセス | `ExternalClientAppManagerAccess` | PermissionSet | 外部クライアントアプリ認証管理 | タブ、Apex、プリンシパル、システム権限                   |
| ログイン履歴エクスプローラーアクセス   | `LoginHistoryExplorerAccess`     | PermissionSet | ログイン履歴エクスプローラー   | タブ、Apex、システム権限                                 |
| OAuth トークン発行アクセス             | `OAuthTokenIssuanceAccess`       | PermissionSet | OAuthトークン発行              | タブ、Apex                                               |
| オブジェクトエクスプローラーアクセス   | `ObjectExplorerAccess`           | PermissionSet | オブジェクトエクスプローラー   | タブ、Apex、オブジェクト参照、プリンシパル、システム権限 |
| 組織エクスプローラーアクセス           | `OrgExplorerAccess`              | PermissionSet | 組織エクスプローラー           | タブ、Apex                                               |
| Sandboxマスキングアクセス              | `SandboxMaskingAccess`           | PermissionSet | Sandboxマスキング              | タブ、Apex                                               |
| 設定変更履歴エクスプローラーアクセス   | `SetupAuditTrailExplorerAccess`  | PermissionSet | 設定変更履歴エクスプローラー   | タブ、Apex、システム権限                                 |
| ユーザー作成アシスタントアクセス       | `UserCreateAssistantAccess`      | PermissionSet | ユーザー作成アシスタント       | タブ、Apex                                               |

### 権限セットグループ

| ラベル                 | API名                | 種別               | 対象機能 | 備考                             |
| ---------------------- | -------------------- | ------------------ | -------- | -------------------------------- |
| Admin Toolkit アクセス | `AdminToolkitAccess` | PermissionSetGroup | 共通     | アプリ表示用1件と機能別9件を集約 |
