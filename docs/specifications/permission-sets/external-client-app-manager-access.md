# 外部クライアントアプリ認証管理アクセス

外部クライアントアプリ認証管理機能にアクセスするための権限セット

API 参照名　[ExternalClientAppManagerAccess](../../../force-app/main/default/permissionsets/ExternalClientAppManagerAccess.permissionset-meta.xml)

| 付与内容                       | 対象                                                                                                                 |
| ------------------------------ | -------------------------------------------------------------------------------------------------------------------- |
| Apex 実行                      | `ExternalClientAppManagerController`                                                                                 |
| カスタム権限                   | 外部クライアントアプリ認証管理（`ManageExternalClientAppCredentials`）                                               |
| 外部ログイン情報のプリンシパル | `ExternalClientAppManager-ExternalClientAppManagerUserPrincipal`                                                     |
| タブ（表示）                   | 外部クライアントアプリ認証管理（`ExternalClientAppManager`）                                                         |
| システム権限                   | すべての外部クライアントアプリケーションの表示、その設定の表示、およびそのポリシーの編集（`ExternalClientAppAdmin`） |
| システム権限                   | 外部クライアントアプリケーションの作成、編集、削除（`ExternalClientAppDeveloper`）                                   |
| システム権限                   | すべての外部クライアントアプリケーションの表示（`ExternalClientAppViewer`）                                          |
| システム権限                   | メタデータの外部クライアントアプリケーションのコンシューマーの秘密を表示（`ViewClientSecret`）                       |
