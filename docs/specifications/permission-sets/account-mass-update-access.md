# 取引先一括更新アクセス

取引先一括更新機能にアクセスするための権限セット

API 参照名　[AccountMassUpdateAccess](../../../force-app/main/default/permissionsets/AccountMassUpdateAccess.permissionset-meta.xml)

| 付与内容         | 対象                                    |
| ---------------- | --------------------------------------- |
| Apex 実行        | `AccountMassUpdateController`           |
| 項目の参照・編集 | 取引先：業種（`Account.Industry`）      |
| 項目の参照・編集 | 取引先：取引先 評価（`Account.Rating`） |
| 項目の参照・編集 | 取引先：取引先 種別（`Account.Type`）   |
| オブジェクト     | 取引先（参照・編集）（`Account`）       |
| タブ（表示）     | 取引先一括更新（`AccountMassUpdate`）   |
| システム権限     | 所有権の移行（`TransferAnyEntity`）     |
