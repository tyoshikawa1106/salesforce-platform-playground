# 取引先データ品質スキャンアクセス

スキャンの管理を担当する管理者にだけ割り当てる。非同期処理が利用者権限で進捗と失敗結果を保存するため、管理レコードを直接作成・編集する権限も含む。実行中は管理項目を手動で変更しない。

API 参照名　[AccountDataQualityScanAccess](../../../force-app/main/default/permissionsets/AccountDataQualityScanAccess.permissionset-meta.xml)

| 付与内容         | 対象                                                                                                                                                                      |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Apex 実行        | `AccountDataQualityScanController`、`AccountDataQualityScanQueueable`、`AccountDataQualityScanSelector`、`AccountDataQualityScanService`、`AccountDataQualityScanWrapper` |
| 項目の参照       | 取引先：取引先番号（`Account.AccountNumber`）                                                                                                                             |
| 項目の参照       | 取引先：住所(請求先)（`Account.BillingAddress`）                                                                                                                          |
| 項目の参照       | 取引先：業種（`Account.Industry`）                                                                                                                                        |
| 項目の参照       | 取引先：取引先 電話（`Account.Phone`）                                                                                                                                    |
| 項目の参照       | 取引先：Web サイト（`Account.Website`）                                                                                                                                   |
| 項目の参照・編集 | データ品質スキャン：実行中キー（`DataQualityScan__c.ActiveKey__c`）                                                                                                       |
| 項目の参照・編集 | データ品質スキャン：終了日時（`DataQualityScan__c.CompletedAt__c`）                                                                                                       |
| 項目の参照・編集 | データ品質スキャン：最終エラー（`DataQualityScan__c.ErrorMessage__c`）                                                                                                    |
| 項目の参照・編集 | データ品質スキャン：取引先番号なし件数（`DataQualityScan__c.MissingAccountNumberCount__c`）                                                                               |
| 項目の参照・編集 | データ品質スキャン：請求先住所不足件数（`DataQualityScan__c.MissingAddressCount__c`）                                                                                     |
| 項目の参照・編集 | データ品質スキャン：業種なし件数（`DataQualityScan__c.MissingIndustryCount__c`）                                                                                          |
| 項目の参照・編集 | データ品質スキャン：電話番号なし件数（`DataQualityScan__c.MissingPhoneCount__c`）                                                                                         |
| 項目の参照・編集 | データ品質スキャン：Webサイトなし件数（`DataQualityScan__c.MissingWebsiteCount__c`）                                                                                      |
| 項目の参照・編集 | データ品質スキャン：処理済み件数（`DataQualityScan__c.ProcessedCount__c`）                                                                                                |
| 項目の参照・編集 | データ品質スキャン：実行要求者（`DataQualityScan__c.RequestedBy__c`）                                                                                                     |
| 項目の参照・編集 | データ品質スキャン：開始日時（`DataQualityScan__c.StartedAt__c`）                                                                                                         |
| 項目の参照・編集 | データ品質スキャン：ステータス（`DataQualityScan__c.Status__c`）                                                                                                          |
| 項目の参照・編集 | データ品質スキャン：対象オブジェクト（`DataQualityScan__c.TargetObject__c`）                                                                                              |
| 項目の参照・編集 | データ品質スキャン：対象総件数（`DataQualityScan__c.TotalCount__c`）                                                                                                      |
| オブジェクト     | 取引先（参照）（`Account`）                                                                                                                                               |
| オブジェクト     | 取引先責任者（参照）（`Contact`）                                                                                                                                         |
| オブジェクト     | データ品質スキャン（参照・作成・編集）（`DataQualityScan__c`）                                                                                                            |
