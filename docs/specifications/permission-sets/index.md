# 権限セット

| 権限セット                                                                                                                                                       | API 参照名                               |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------- |
| [取引先データ品質スキャンアクセス](account-data-quality-scan-access.md)                                                                                          | `AccountDataQualityScanAccess`           |
| [取引先一括削除アクセス](account-delete-access.md)                                                                                                               | `AccountDeleteAccess`                    |
| [取引先一括更新アクセス](account-mass-update-access.md)                                                                                                          | `AccountMassUpdateAccess`                |
| [取引先PDF出力アクセス](account-pdf-export-access.md)                                                                                                            | `AccountPdfExportAccess`                 |
| [ケースメール一覧アクセス](case-email-message-list-access.md)                                                                                                    | `CaseEmailMessageListAccess`             |
| [Herokuプレイグラウンド連携（本人認証）アクセス](../../../force-app/main/default/permissionsets/HerokuPlaygroundIntegrationPerUserAccess.permissionset-meta.xml) | HerokuPlaygroundIntegrationPerUserAccess |
| [Herokuプレイグラウンド連携アクセス](../../../force-app/main/default/permissionsets/HerokuPlaygroundIntegrationAccess.permissionset-meta.xml)                    | HerokuPlaygroundIntegrationAccess        |
| [外部クライアントアプリ認証管理アクセス](external-client-app-manager-access.md)                                                                                  | `ExternalClientAppManagerAccess`         |
| [OAuth トークン発行アクセス](oauth-token-issuance-access.md)                                                                                                     | `OAuthTokenIssuanceAccess`               |
| [オブジェクトエクスプローラーアクセス](object-explorer-access.md)                                                                                                | `ObjectExplorerAccess`                   |
| [オブジェクト件数サマリーアクセス](object-metrics-overview-access.md)                                                                                            | `ObjectMetricsOverviewAccess`            |
| [オブジェクトレコード検索アクセス](object-record-search-access.md)                                                                                               | `ObjectRecordSearchAccess`               |
| [組織エクスプローラーアクセス](org-explorer-access.md)                                                                                                           | `OrgExplorerAccess`                      |
| [サンプル連携（本人認証）アクセス](../../../force-app/main/default/permissionsets/SampleIntegrationPerUserAccess.permissionset-meta.xml)                         | SampleIntegrationPerUserAccess           |
| [サンプル連携アクセス](../../../force-app/main/default/permissionsets/SampleIntegrationAccess.permissionset-meta.xml)                                            | SampleIntegrationAccess                  |
| [テストデータ一括削除アクセス](test-data-delete-access.md)                                                                                                       | `TestDataDeleteAccess`                   |
| [ユーザー作成アシスタントアクセス](user-create-assistant-access.md)                                                                                              | `UserCreateAssistantAccess`              |
| [ユーザーロケール更新アクセス](user-locale-settings-access.md)                                                                                                   | `UserLocaleSettingsAccess`               |
| [Admin Toolkit アプリケーション](admin-toolkit-application.md)                                                                                                   | `AdminToolkitApplication`                |
| [Apexバッチエクスプローラーアクセス](apex-batch-explorer-access.md)                                                                                              | `ApexBatchExplorerAccess`                |
| [Sandboxマスキングアクセス](sandbox-masking-access.md)                                                                                                           | `SandboxMaskingAccess`                   |
| [設定変更履歴エクスプローラーアクセス](setup-audit-trail-explorer-access.md)                                                                                     | `SetupAuditTrailExplorerAccess`          |
| [ログイン履歴エクスプローラーアクセス](login-history-explorer-access.md)                                                                                         | `LoginHistoryExplorerAccess`             |
| [Salesforce アプリケーション](salesforce-application.md)                                                                                                         | `SalesforceApplication`                  |
| [Scratch Org Metadata Deployer](scratch-org-metadata-deployer.md)                                                                                                | `ScratchOrgMetadataDeployer`             |
| [SCRT2 Integration User](sfdc-internal-int-sfdc-scrt2.md)                                                                                                        | `sfdcInternalInt__sfdc_scrt2`            |

## 権限セットグループ

Admin Toolkit アプリケーションと各機能にアクセスするための権限セットグループ

[Admin Toolkit アクセス](../../../force-app/main/default/permissionsetgroups/AdminToolkitAccess.permissionsetgroup-meta.xml)（`AdminToolkitAccess`）には、次の権限セットが含まれる。

| グループに含む権限セット         |
| -------------------------------- |
| `AdminToolkitApplication`        |
| `ApexBatchExplorerAccess`        |
| `ExternalClientAppManagerAccess` |
| `LoginHistoryExplorerAccess`     |
| `OAuthTokenIssuanceAccess`       |
| `ObjectExplorerAccess`           |
| `OrgExplorerAccess`              |
| `SandboxMaskingAccess`           |
| `SetupAuditTrailExplorerAccess`  |
| `UserCreateAssistantAccess`      |
