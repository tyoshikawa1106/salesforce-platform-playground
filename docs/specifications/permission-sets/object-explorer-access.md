# オブジェクトエクスプローラーアクセス

オブジェクトエクスプローラー機能にアクセスするための権限セット

API 参照名　[ObjectExplorerAccess](../../../force-app/main/default/permissionsets/ObjectExplorerAccess.permissionset-meta.xml)

| 付与内容                       | 対象                                             |
| ------------------------------ | ------------------------------------------------ |
| Apex 実行                      | `ObjectExplorerController`                       |
| 外部ログイン情報のプリンシパル | `SalesforceApi-SalesforceApiUserPrincipal`       |
| オブジェクト                   | 取引先（参照）（`Account`）                      |
| オブジェクト                   | 取引先責任者（参照）（`Contact`）                |
| タブ（表示）                   | オブジェクトエクスプローラー（`ObjectExplorer`） |
| システム権限                   | API の有効化（`ApiEnabled`）                     |

この権限セットの XML に、ユーザー外部ログイン情報（`UserExternalCredential`）の参照・作成・編集・削除権限は定義されていない。利用者の実効権限は対象組織で確認する。

「設定・定義を参照」は別途必要。［データ分類設定］は「データ分類の変更」または「アプリケーションのカスタマイズ」を持つ利用者にのみ表示。
