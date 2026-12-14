# 取引先一括削除アクセス

取引先一括削除機能にアクセスするための権限セット

API 参照名　[AccountDeleteAccess](../../../force-app/main/default/permissionsets/AccountDeleteAccess.permissionset-meta.xml)

| 付与内容     | 対象                                                                                                                                                                                                  |
| ------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Apex 実行    | `AccountDeleteBatch`、`AccountDeleteBatchSelector`、`AccountDeleteBatchService`、`AccountDeleteController`、`AccountDeleteSelector`、`AccountDeleteService`、`AccountDeleteWrapper`、`OrgEnvironment` |
| カスタム権限 | 取引先一括削除を実行（`RunAccountDelete`）                                                                                                                                                            |
| オブジェクト | 取引先（参照・編集・削除）（`Account`）                                                                                                                                                               |
| タブ（表示） | 取引先一括削除（`AccountDelete`）                                                                                                                                                                     |
