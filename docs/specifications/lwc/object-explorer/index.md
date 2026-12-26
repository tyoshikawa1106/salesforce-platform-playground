# オブジェクトエクスプローラー

## 機能の用途

| 項目               | 内容                                                                 |
| ------------------ | -------------------------------------------------------------------- |
| 構造の確認         | 参照可能な標準・カスタムオブジェクトの直接の関係を図と項目一覧で表示 |
| データ分類設定     | 標準・未管理カスタム項目の分類を編集する試作機能                     |
| 初期表示           | 未選択で自動取得なし。選択後に参照元・参照先をたどって項目を確認     |
| 候補の取得失敗     | 候補を閉じ、再検索時に候補のエラーを解除                             |
| 未処理の Apex 例外 | 操作別に案内                                                         |

### 権限・実行条件

画面利用には「設定・定義を参照」が必要。画面の認証開始前と各Apex入口で確認。

| 項目         | 内容                                     |
| ------------ | ---------------------------------------- |
| 導入先で設定 | タブと Controller のアクセス             |
| 共通アプリ   | `SalesforceApplication` でアクセスを付与 |
| 候補         | 利用者が参照可能な通常オブジェクトのみ   |
| 構造情報     | Describe で参照可能な範囲に限定          |

### Salesforce API連携の準備

| 項目                   | 内容                                                                                                                                                                                                                                                                          |
| ---------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 組織内のLWC            | 組織内LWCからApex Controllerを経由して同じ組織のAPIへ接続する。                                                                                                                                                                                                               |
| 組織内のLWC            | 共通の`SalesforceApiClient`と`SalesforceApiProtocol`は認証・HTTP通信・共通応答検証を担当し、`@AuraEnabled`や`@RestResource`では公開しない。                                                                                                                                   |
| 組織内のLWC            | Controllerで実効権限と入力を検証し、機能固有の項目分類操作は`ObjectExplorerApiClient`と`ObjectExplorerApiProtocol`へ分離する。<br>外部システム用の画面から呼び出すApexメソッドは設けない。                                                                                    |
| 組織内のLWC            | 既存の診断コードは画面との互換性のため維持する。<br>REST照会は`query/`と`tooling/query/`の固定パスを完全一致で確認し、検索条件内の文字はパスの不正判定に含めない。                                                                                                            |
| 外部クライアントアプリ | 外部クライアントアプリケーション・External Auth Identity Provider・External Credential・Named CredentialのAPI名は`SalesforceApi`。                                                                                                                                            |
| 外部クライアントアプリ | Apexがトークンを直接管理しない構成とする。<br>OAuth 2.0のBrowser FlowとPer User Principalを使用し、利用者本人がOAuth認証したアカウントの権限でAPIを呼び出す。                                                                                                                 |
| 外部クライアントアプリ | 固定の実行ユーザーを使うクライアント資格情報フローと、証明書を使うJWT Bearer Flowは使用しない。                                                                                                                                                                               |
| 設定値                 | 外部クライアントアプリケーションは「管理者が承認したユーザーは事前承認済み」とし、標準の［システム管理者］プロファイルを指定する。<br>事前承認は利用許可であり、利用者ごとのOAuthトークン取得を代替しない。                                                                   |
| 設定値                 | 各利用者は個人設定の「外部ログイン情報」などから、自分のアカウントで認証する。<br>有効な更新トークンがある場合はプラットフォームが更新し、期限切れ・取り消しなどで更新できない場合は再認証が必要。                                                                            |
| 外部ログイン情報       | External CredentialのPer User Principalは`SalesforceApiUserPrincipal`。<br>Principalアクセスは`ObjectExplorerAccess`で付与する。                                                                                                                                              |
| 外部ログイン情報       | Scratch Org 初期構築では、接続定義と同じ段階で反映して作成ユーザーに割り当てる。<br>`ObjectExplorerAccess`はControllerとタブへのアクセス、および取引先と取引先責任者の参照権限を付与する。                                                                                    |
| 外部ログイン情報       | 個別の項目の参照範囲は導入先で利用者に付与した項目権限に従う。導入と Apex テストに特定のカスタム項目は必要ない。                                                                                                                                                              |
| 外部ログイン情報       | ObjectExplorerAccess で API の有効化を付与。設定参照権限と分類編集権限は別途管理。<br>APIは認証した利用者の実効権限で実行される。                                                                                                                                             |
| 外部ログイン情報       | `SalesforceApiClient` で組織IDとユーザーIDの両方を照合し、別アカウントで認証した場合は処理を拒否する。                                                                                                                                                                        |
| コンシューマー情報     | Consumer KeyとConsumer SecretはExternal Auth Identity Providerの認証情報管理に登録する。<br>ソース、Apex、文書には実値を保存しない。                                                                                                                                          |
| コンシューマー情報     | 接続先は導入先組織のMy Domainを使い、Named Credentialの「HTTP 本文の数式を許可」を有効にする。<br>Scratch Org 初期構築には、組織固有値を実行時に設定する再現用定義を使用。<br>設定方法は[Scratch Org セットアップ](../../../operations/scratch-org-setup.md#個別実行)を参照。 |

### 新しい組織への設定順序

| 順番                 | 操作・確認内容                                                                                                                                                                                                                            |
| -------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1                    | 参照機能・分類処理・タブを限定scopeで反映する。タブ・Controllerの公開には既存の入口権限設定を使用。                                                                                                                                       |
| 2                    | 外部クライアントアプリケーション`SalesforceApi`を作成し、OAuthスコープをAPI、更新トークン、OpenIDに設定する。<br>クライアント資格情報フローは無効にし、固定の実行ユーザーを使用しない。<br>事前承認の対象に ObjectExplorerAccess を指定。 |
| 3.1 認証設定         | External Auth Identity ProviderをAuthorization Code方式で作成する。                                                                                                                                                                       |
| 3.2 エンドポイント   | 認可・トークンのエンドポイントは接続先組織のMy Domainにある`/services/oauth2/authorize`と`/services/oauth2/token`。                                                                                                                       |
| 3.3 PKCE             | 「Proof Key for Code Exchange (PKCE) 拡張を使用」を有効にする。                                                                                                                                                                           |
| 3.4 アプリケーション | アプリケーション側のPKCE必須設定を維持し、認可要求でコードチャレンジを送信する。                                                                                                                                                          |
| 3.5 クライアント認証 | クライアント認証は`ClientSecretPost`とし、アプリケーションのConsumer Key・Consumer Secretを認証情報管理に登録する。                                                                                                                       |
| 4                    | プロバイダーの詳細画面に表示されたコールバックURLを、外部クライアントアプリケーションのコールバックURLへ登録する。コールバックURLを推測で組み立てない。                                                                                   |
| 5                    | OAuth Browser FlowのExternal Credentialを作成し、プロバイダーと関連付ける。<br>スコープを`api refresh_token openid`、Per User Principalを`SalesforceApiUserPrincipal`とする。<br>Named Principalは使用しない。                            |
| 6                    | 現在の組織を接続先とするNamed Credentialを`SalesforceApi`として作成し、External Credentialへ関連付ける。<br>「認証ヘッダーを生成」と「HTTP 本文の数式を許可」を有効にする。                                                               |
| 7                    | 利用者に`ObjectExplorerAccess`を割り当てる。<br>権限セットで`SalesforceApi-SalesforceApiUserPrincipal`の利用を許可する。<br>アプリの事前承認は［システム管理者］プロファイルに設定する。                                                  |
| 8                    | 利用者本人がOAuth認証し、Named Credential経由の取得、分類保存・再取得を確認。<br>本人以外のアカウントで認証しない。<br>権限不足の場合は固定ユーザーへ切り替えず、操作を失敗させる。                                                       |

| 項目             | 内容                                                                                                                                                                                                                                                                                                                |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 既存の設定       | 既存のNamed Principalから切り替える場合、共有トークンを利用者のトークンとして移行しない。<br>切り替え前に関連設定とPrincipal権限を確認し、利用者の認証が済むまではAPI機能を利用できないことを周知する。                                                                                                             |
| 既存の設定       | 失敗した場合は認証方式、コールバックURL、認証情報、Principalアクセス、認証ユーザーの権限を確認。<br>切り替えを取り消す場合は、組織管理者が変更前の設定と権限参照を復元する。<br>固定ユーザー実行へ戻す場合は、その実行権限の違いを確認したうえで判断する。                                                          |
| 項目検索         | 項目検索は「項目名」の1入力欄とし、どちらかに部分一致する項目を表示。検索は前後空白・大文字小文字を区別せず、データ型の条件と組み合わせる。                                                                                                                                                                         |
| CSV出力          | 両モードのCSVダウンロードは設定変更履歴と共通の確認画面に対象と明細数を表示し、「出力」で開始する。<br>作成中は「CSVを作成中（N件取得済み）」に、見出しを除いてCSVに追加した累積明細数を表示。                                                                                                                      |
| CSV出力          | キャンセルや画面離脱では部分ファイルを保存せず、取得失敗時は同じ確認画面から再試行できる。確認中に対象やモードが変わった場合は出力しない。                                                                                                                                                                          |
| CSV出力          | オブジェクト構造では一致した項目の項目ラベル・API名・データ型・カスタム・項目変更履歴・説明・ヘルプテキスト・コンプライアンス分類・データ機密度・項目の利用状況・データ所有者ID・作成日・作成者・最終更新日・最終更新者をこの順に出力する。<br>説明とヘルプテキストは改行を含む全文を出力し、未設定値は空欄にする。 |
| CSV出力          | 確認後に保存済み分類を取得して追加4列へ反映し、取得処理の失敗時はダウンロードを中止して画面内へエラーを表示。構造CSVは分類の編集権限がなくても出力できる。                                                                                                                                                          |
| CSV出力          | 両モードとも確認画面を開いた時点のデータ型・項目名の検索条件を適用し、全ページの一致項目を一覧順に出力する。0件なら見出しだけを出力。                                                                                                                                                                               |
| 項目名           | 項目名の入力ヒントは「ラベルまたはAPI名で検索」とし、データ型と項目名は左から横に並べ、CSV操作を右側に配置する。幅が足りない場合は折り返す。                                                                                                                                                                        |
| 参照型           | 参照型のデータ型表示では末尾の空括弧だけを除去する。<br>「参照関係()」は「参照関係」とし、参照先を含む括弧は保持する。<br>オブジェクト構造・データ分類設定・項目定義CSVに同じ表記を適用。                                                                                                                           |
| ID型             | ID型は「ID」と表示する。<br>CSV出力ヘッダーは日本語とし、分類CSVは「オブジェクトラベル・オブジェクトAPI名・項目ラベル・項目API名・コンプライアンス分類・データ機密度・項目の利用状況・データ所有者ID」を使用。                                                                                                      |
| ID型             | インポートはこの日本語ヘッダーと既存APIヘッダーを固定対応で受け付け、同じ列の二重指定は拒否する。                                                                                                                                                                                                                   |
| ID型             | 項目定義CSVは「項目ラベル・API名・データ型・カスタム・項目変更履歴・説明・ヘルプテキスト・コンプライアンス分類・データ機密度・項目の利用状況・データ所有者ID・作成日・作成者・最終更新日・最終更新者」を使用。                                                                                                      |
| 分類の編集       | 分類専用の編集可否フラグを公開Describeから取得できないため、標準項目の`Id`、`IsDeleted`、`SystemModstamp`、`CreatedById`、`LastModifiedById`、`MasterRecordId`はAPI名の固定集合で分類編集対象から除外する。                                                                                                         |
| 分類の編集       | この制御はレコード値に対する`isUpdateable()`や`isPermissionable()`の流用ではない。<br>`CreatedDate`、`LastModifiedDate`は分類更新できるため除外しない。                                                                                                                                                             |
| 分類の編集       | 同じ判定を分類一覧・分類CSV出力・CSV取込の編集対象と保存入口に適用する。構造参照では項目を保持する。                                                                                                                                                                                                                |
| 権限             | 対象組織の権限・設定・API差異による追加の拒否は保存結果で処理する。                                                                                                                                                                                                                                                 |
| 権限             | SOAP拒否の`statusCode`が`INVALID_OR_NULL_FOR_RESTRICTED_PICKLIST`、`fields`が`FieldOrColumn`の場合は、対象項目が分類更新対象として拒否された旨を表示し、分類値や権限不足とは区別する。                                                                                                                              |
| 権限             | 拒否された項目の入力を保持し、他項目の保存は個別に継続する。                                                                                                                                                                                                                                                        |
| エラー表示       | 画面エラーはヘッダー直下の一つのSLDS通知にまとめる。<br>分類CSVの取込時は概要に続けて行番号と理由を、分類の保存時は失敗した項目と理由を表示。<br>通知の明細は合わせて先頭5件までとし、6件以上の場合は総件数を併記する。                                                                                             |
| 保存確認         | 保存確認でOKを選択してから保存が完了または失敗するまで、ヘッダー右側にスピナーを表示し、直下に保存中の案内と処理済み項目数を表示。<br>開始時にページ先頭へスクロールし、確認待ち・キャンセル時は表示しない。<br>部分失敗では失敗項目の入力を保持して再操作を許可する。                                              |
| コンプライアンス | コンプライアンス分類の選択済み表示は、組織から取得した選択リストの順序に揃える。<br>候補から削除された既存値は末尾に保持する。<br>変更・競合判定用の値は従来どおり文字順へ正規化し、表示順の変更だけで未保存扱いにはしない。                                                                                        |

---

## 対象メタデータ

| 補助 LWC                                                                                              | 役割                                                                    |
| ----------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------- |
| [salesforceApiUtils](../../../../force-app/main/default/lwc/salesforceApiUtils/salesforceApiUtils.js) | API 応答や入力エラーを画面の通知用に整形                                |
| [lookupObjectIcon](../../../../force-app/main/default/lwc/lookupObjectIcon/lookupObjectIcon.js)       | 参照先のアイコンを表示。UI API で取得できない場合は SLDS アイコンを使用 |

| 担当・参照先                                                                                          | 役割                                                                                                                                                                                                                                                                                                                                                                                                                      |
| ----------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [lwcDiagnosticUtils](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/lwcDiagnosticUtils.js) | 例外の種類を判定し、処理場所とスタック位置を整形。直前と同じ診断なら画面の更新を省略                                                                                                                                                                                                                                                                                                                                      |
| 各画面                                                                                                | 処理場所を指定し、画面固有の案内・復旧操作・表示状態を管理。診断情報と API 応答本文はコンソールに出力しない                                                                                                                                                                                                                                                                                                               |
| 検証                                                                                                  | [対応テスト](../../../../force-app/main/default/lwc/lwcDiagnosticUtils/__tests__/lwcDiagnosticUtils.test.js)で例外の分類、スタックの整形、更新条件を確認。画面側のテストで表示を確認                                                                                                                                                                                                                                      |
| 認証                                                                                                  | API認証状態の表示変換と標準認証URLの検証は[ObjectExplorerAuthenticationService](../../../../force-app/main/default/classes/ObjectExplorerAuthenticationService.cls)へ集約し、[ObjectExplorerAuthenticationServiceTest](../../../../force-app/main/default/classes/ObjectExplorerAuthenticationServiceTest.cls)で公開状態・固定案内・接続先の許可範囲を確認。<br>Controllerは標準APIの呼び出し順序と例外の捕捉を担当する。 |
| [画面・帳票の構成一覧](../../screen-and-report-components.md)                                         | 各機能の入口・テストと共通部品の利用範囲                                                                                                                                                                                                                                                                                                                                                                                  |

### 画面・JavaScript

対象の解除時には構造・監査・分類設定の取得診断を解除する。起点の構造を取得できなかった場合も、モード切り替え時に旧モードの取得診断を解除する。参照元の種類を切り替えて起点に戻るときは、関連カードの取得エラーを解除する。

所有者候補は同じ項目の検索成功時、CSV出力はファイル作成成功時、CSV取込は新しい取込開始時に前回の該当診断を解除する。認証解除や編集破棄の確認画面を表示できなかった場合は、同じ確認を再試行するときに該当診断を解除する。これらの操作では別の処理の診断を維持する。

| 種別 | 実装・設定                                                                                                  | 役割                                                               |
| ---- | ----------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| LWC  | [objectExplorer](../../../../force-app/main/default/lwc/objectExplorer/objectExplorer.js)                   | LWCと同BundleのLogic・CSV・分類入力・項目整形モジュール、HTML・CSS |
| LWC  | [objectExplorerLookup](../../../../force-app/main/default/lwc/objectExplorerLookup/objectExplorerLookup.js) | LWC（対象候補の表示と値だけの操作通知）                            |
| LWC  | [csvExportModal](../../../../force-app/main/default/lwc/csvExportModal/csvExportModal.js)                   | 設定変更履歴と共通のCSV出力確認・進捗・再試行                      |

### Apexコードと対応テスト

| Apex本体                                                                                                      | 役割                                                                                                                           | 対応するテストクラス                                                                                                  |
| ------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------- |
| [ObjectExplorerAccessPolicy](../../../../force-app/main/default/classes/ObjectExplorerAccessPolicy.cls)       | データ分類操作の権限と参照対象を検証。標準の分類変更・カスタマイズ権限・項目編集可否                                           | [ObjectExplorerAccessPolicyTest](../../../../force-app/main/default/classes/ObjectExplorerAccessPolicyTest.cls)       |
| [ObjectExplorerClassifyService](../../../../force-app/main/default/classes/ObjectExplorerClassifyService.cls) | 分類編集の権限・入力・競合と表示モデルの生成。分類編集の基準値・競合判定・更新値・項目別結果                                   | [ObjectExplorerClassifyServiceTest](../../../../force-app/main/default/classes/ObjectExplorerClassifyServiceTest.cls) |
| [ObjectExplorerController](../../../../force-app/main/default/classes/ObjectExplorerController.cls)           | オブジェクト構造探索と項目分類の参照・保存の入口。対象候補・構造・分類・所有者・項目型・作成更新情報の取得と分類保存の処理順序 | [ObjectExplorerControllerTest](../../../../force-app/main/default/classes/ObjectExplorerControllerTest.cls)           |
| [ObjectExplorerFieldService](../../../../force-app/main/default/classes/ObjectExplorerFieldService.cls)       | 項目定義の型・分類・作成更新情報の可視表示モデル。項目の型表記・分類一覧・作成更新情報と可視Userの対応付け                     | [ObjectExplorerFieldServiceTest](../../../../force-app/main/default/classes/ObjectExplorerFieldServiceTest.cls)       |
| [ObjectExplorerOwnerService](../../../../force-app/main/default/classes/ObjectExplorerOwnerService.cls)       | データ分類の所有者ID照合・候補表示・API参照値の生成。所有者候補・ID照合・Metadata API用の所有者参照値                          | [ObjectExplorerOwnerServiceTest](../../../../force-app/main/default/classes/ObjectExplorerOwnerServiceTest.cls)       |
| [ObjectExplorerSelector](../../../../force-app/main/default/classes/ObjectExplorerSelector.cls)               | `with sharing`で項目定義・分類と所有者候補を読み取る。項目定義・User・Group・実効権限をUSER_MODEで照会                         | [ObjectExplorerSelectorTest](../../../../force-app/main/default/classes/ObjectExplorerSelectorTest.cls)               |
| [ObjectExplorerService](../../../../force-app/main/default/classes/ObjectExplorerService.cls)                 | Describeに基づくオブジェクト・項目・直接参照の表示モデル。対象候補と直接関連の構造モデル                                       | [ObjectExplorerServiceTest](../../../../force-app/main/default/classes/ObjectExplorerServiceTest.cls)                 |
| [SalesforceApiClient](../../../../force-app/main/default/classes/SalesforceApiClient.cls)                     | 同一組織のREST・Tooling・Metadata API共通通信と接続先確認                                                                      | [SalesforceApiClientTest](../../../../force-app/main/default/classes/SalesforceApiClientTest.cls)                     |
| [SalesforceApiProtocol](../../../../force-app/main/default/classes/SalesforceApiProtocol.cls)                 | 共通HTTP応答・接続先の検証、固定診断、公開コードの許可一覧                                                                     | [SalesforceApiProtocolTest](../../../../force-app/main/default/classes/SalesforceApiProtocolTest.cls)                 |
| [MetadataApiSoapCodec](../../../../force-app/main/default/classes/MetadataApiSoapCodec.cls)                   | Metadata SOAPのXML生成・応答形式・項目の完全名を検証。SOAP XML生成と項目完全名による応答照合                                   | [MetadataApiSoapCodecTest](../../../../force-app/main/default/classes/MetadataApiSoapCodecTest.cls)                   |
| [ObjectExplorerApiClient](../../../../force-app/main/default/classes/ObjectExplorerApiClient.cls)             | 項目監査のTooling照会・分類のREST照会とMetadata定義読取・更新                                                                  | [ObjectExplorerApiClientTest](../../../../force-app/main/default/classes/ObjectExplorerApiClientTest.cls)             |
| [ObjectExplorerApiProtocol](../../../../force-app/main/default/classes/ObjectExplorerApiProtocol.cls)         | 分類応答・カスタム項目XMLの保持・保存状態の変換                                                                                | [ObjectExplorerApiProtocolTest](../../../../force-app/main/default/classes/ObjectExplorerApiProtocolTest.cls)         |

テストでは現在の実行ユーザーを直接取得し、共通の`TestDataFactory`には依存しない。

### 設定・権限

| 種別     | 実装・設定                                                                | 役割                                                        |
| -------- | ------------------------------------------------------------------------- | ----------------------------------------------------------- |
| 設定     | `ObjectExplorer`                                                          | タブ、`Salesforce`アプリ、`SalesforceApplication`権限セット |
| 設定     | `SalesforceApi`                                                           | 外部クライアントアプリケーションとOAuth設定                 |
| Manifest | [Scratch Org再構築manifest](../../../../manifest/rebuild-scratch-org.xml) | 機能構成の再現                                              |

### 構成上の補足

| 項目               | 内容                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 所有者ID           | 所有者IDの照合・候補表示・Metadata API参照値への変換は[ObjectExplorerOwnerService](../../../../force-app/main/default/classes/ObjectExplorerOwnerService.cls)に集約し、権限・要求検証と分類値の競合・更新処理から分離する。                                                                                                                                                                                                                                                                                                                                   |
| 所有者ID           | 分類Serviceの内部状態に編集対象・分類基準値・所有者・送信状態・確定結果をまとめ、入力状態を変更せず次段の状態を返す。                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| Controller         | ControllerはAPI通信と保存の順序を管理し、SOAPのXML生成・応答検証は[MetadataApiSoapCodec](../../../../force-app/main/default/classes/MetadataApiSoapCodec.cls)、HTTP認証・待ち時間は[SalesforceApiClient](../../../../force-app/main/default/classes/SalesforceApiClient.cls)に分離する。<br>一覧と保存には共通のオブジェクト参照権限チェックを適用。                                                                                                                                                                                                          |
| 標準項目           | 標準項目の一括更新に失敗した場合は、Controllerで例外を捕捉し、既存の`ObjectExplorerClassifyService.SaveResults`で送信対象と同じ選別規則を適用。                                                                                                                                                                                                                                                                                                                                                                                                               |
| 標準項目           | 未確定結果の失敗変換を再利用し、完全名で対応付けて入力順へ戻すことで、カスタム項目・変更なし項目・確定済み結果を維持する。                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| 画面からの呼び出し | 画面から呼び出すApexメソッドは構造・分類の参照と分類保存を一つの[ObjectExplorerController](../../../../force-app/main/default/classes/ObjectExplorerController.cls)へ集約する。<br>照会は[ObjectExplorerSelector](../../../../force-app/main/default/classes/ObjectExplorerSelector.cls)、表示と業務判定はステートレスなServiceで扱い、Controllerで処理順序を追える構成とする。                                                                                                                                                                               |
| 作成・更新情報     | 作成・最終更新の日時は同じ組織のTooling APIから取得し、人物名とリンクは実行ユーザーが参照できるUserのID・Nameだけから生成する。<br>不可視の人物は名前・IDを返さず日時だけを表示。                                                                                                                                                                                                                                                                                                                                                                             |
| 作成・更新情報     | 保存要求・CSV所有者要求は入力サイズ・JSON配列形式を共通の境界で確認し、JSON解析の詳細や入力本文を例外へ含めない。<br>桁数・必須・参照先の廃止済み表示専用値は返却しない。                                                                                                                                                                                                                                                                                                                                                                                     |
| オブジェクト       | オブジェクト詳細の取得要求には表示モードを渡す。<br>`reference`は項目と直接参照関係を取得し、`classify`とカード選択用の`fields`は項目だけを取得して参照元・参照先の探索とモデル生成を省略する。                                                                                                                                                                                                                                                                                                                                                               |
| オブジェクト       | モード省略時は構造表示と同じ範囲にし、不明なモードは拒否する。<br>項目の参照可否と型表示は各取得範囲で共通。<br>カード選択時も作成・更新情報は取得し、「このオブジェクトを中心に表示」では関連情報を改めて取得する。                                                                                                                                                                                                                                                                                                                                          |
| 保存結果           | 保存結果の反映では、編集状態と保存済み分類の全体コピーをバッチごとに一度だけ作る。<br>API名・所有者IDを行ごとに照合し、全結果の検証が終わった場合だけ返却する。<br>途中の照合エラーでは元の状態を変更しない。                                                                                                                                                                                                                                                                                                                                                 |
| 分類モード         | 分類モードでは一覧の最低高さをフォーカス状態に依存させず、絞り込みで少数行になった場合も候補クリック中に一覧を縮めない。                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| 分類一覧           | 分類一覧は表示中のページだけをキャッシュし、項目定義・分類値・編集状態が変わった行だけ表示モデルを再生成する。<br>候補定義・編集権限の変更時は表示行を再生成し、ページ移動時は前ページのキャッシュを解放する。<br>所有者検索・候補開閉・分類入力でも、変更のない行の選択肢や表示値を再利用する。                                                                                                                                                                                                                                                              |
| 日付               | 構造一覧の日時・ユーザー名は、対象項目・絞り込み・表示言語・タイムゾーンが変わった時だけ整形する。<br>関連カードの再描画やページ移動では整形済みの行を再利用し、一覧を再整列しない。<br>CSVは絞り込み・整列済みの一覧を使い、同じ整形関数を使用。                                                                                                                                                                                                                                                                                                             |
| 日付               | 保存要求では、Controllerで参照可否を確認したオブジェクトDescribeと項目Mapを全対象で共用する。<br>項目ごとの参照権限・編集対象判定・重複・所有者の検証は省略しない。<br>日時取得と分類一覧でも同じ要求のDescribeを再利用する。                                                                                                                                                                                                                                                                                                                                 |
| 分類値と所有者     | 分類値・所有者・入力エラーの変更、分類の取得、CSV反映、保存結果の反映、未保存変更の破棄で件数を明示的に更新する。<br>表示行は編集状態の置き換え時に更新する。<br>項目名・データ型の絞り込みやページ移動では件数を再集計しない。                                                                                                                                                                                                                                                                                                                               |
| 分類値と所有者     | 保存結果は保存済み分類を先に更新してから編集状態を反映し、表示行の更新を一度にまとめる。                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| 候補の操作         | 候補の開閉・検索語・所有者表示名だけの更新では、変更件数と入力エラー件数を再集計しない。<br>再集計の要否を判定するための全項目比較は行わない。<br>所有者検索は入力とクリックで同じ処理を使用し、候補の解除と検索開始を一度の状態更新で反映する。                                                                                                                                                                                                                                                                                                              |
| 候補の操作         | 空欄への入力変更では古い要求を無効化して候補を閉じ、空欄のクリックでも検索しない。                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| 閲覧権限           | 分類編集権限がない場合も構造CSVを出力可能。<br>CSVインポートと保存は標準の分類変更またはカスタマイズ権限を必須とする。<br>所有者検索の失敗時は検索済み状態を解除し、入力値を変えずにクリックで再試行できる。                                                                                                                                                                                                                                                                                                                                                  |
| 閲覧権限           | 古い要求の失敗では現在の候補を閉じない。                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| 対象の検索         | 対象オブジェクトの読み込み中状態と分類の初期化は`loadRoot`が管理し、分類取得の成否によらず同じ終了処理で操作を再開する。<br>`loadClassifyData`は分類取得と結果・エラー表示を担当する。                                                                                                                                                                                                                                                                                                                                                                        |
| 対象の検索         | 保存確認前に送信内容を固定し、確認中から保存終了まで編集を禁止する。確認後は対象の有効性を確認して固定済みの内容を送信し、同じ編集内容の再生成・JSON比較は行わない。                                                                                                                                                                                                                                                                                                                                                                                          |
| 作成者と更新者     | 作成者・最終更新者の関連はApexで項目名を判別した時点で除外し、参照先・相手オブジェクトの追加Describeと関連モデルの生成・集約・転送を省略する。                                                                                                                                                                                                                                                                                                                                                                                                                |
| 作成者と更新者     | 標準項目の`CreatedById`と`LastModifiedById`だけが対象で、所有者と業務上のユーザー参照は維持する。<br>項目一覧の監査項目と作成・更新情報は従来どおり取得する。                                                                                                                                                                                                                                                                                                                                                                                                 |
| 作成者と更新者     | LWCでは監査関連の再除外を行わず、参照元の通常参照・多態参照を切り替える。                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| 一覧表示           | 構造と分類一覧はServiceが組み立てたMapを直接返し、属性を持ち直すためだけのWrapperは設けない。<br>候補・日時・保存結果は構造化したListまたはMapを返し、LWCはJSON文字列を再解析しない。                                                                                                                                                                                                                                                                                                                                                                         |
| 一覧表示           | 保存要求とCSV所有者要求のJSON配列は[ObjectExplorerAccessPolicy](../../../../force-app/main/default/classes/ObjectExplorerAccessPolicy.cls)が大きさ・構文・型を検証し、編集行の属性・対象項目・項目定義の完全IDは、既存の`ObjectExplorerAccessPolicy.RequestValidator`が確認する。                                                                                                                                                                                                                                                                             |
| 分類候補           | 分類候補のDescribeと既存値保持・選択値検証は既存の[ObjectExplorerAccessPolicy](../../../../force-app/main/default/classes/ObjectExplorerAccessPolicy.cls)が担当する。                                                                                                                                                                                                                                                                                                                                                                                         |
| Apex権限           | 利用者のApexクラスの実行クラスへの実行アクセスは導入先で設定する。<br>特定の権限セットの割り当ては機能の利用条件にしない。<br>入力・権限の案内とAPI接続のエラーは、既存のAccessPolicy・Clientの境界で処理する。                                                                                                                                                                                                                                                                                                                                               |
| ルックアップ       | 対象ルックアップは`objectExplorerLookup`がSLDS表示、フォーカスとスクロールのDOM操作を担当する。<br>親は対象候補の照会・要求世代・選択後の画面遷移を管理し、子との受け渡しには候補のAPI名と座標などの値だけを使用。                                                                                                                                                                                                                                                                                                                                            |
| ルックアップ       | CSVの解析・反映は[objectExplorerCsv.js](../../../../force-app/main/default/lwc/objectExplorer/objectExplorerCsv.js)、分類入力の検証は[objectExplorerClassifyLogic.js](../../../../force-app/main/default/lwc/objectExplorer/objectExplorerClassifyLogic.js)、項目型と日時の整形は[objectExplorerFieldLogic.js](../../../../force-app/main/default/lwc/objectExplorer/objectExplorerFieldLogic.js)に置き、[objectExplorerLogic.js](../../../../force-app/main/default/lwc/objectExplorer/objectExplorerLogic.js)が画面単位の表示・変更・保存結果を組み立てる。 |

### 関連コンポーネント

組織エクスプローラーの画面構成を参考にした独立したLWC。

---

## アクセスするデータ・項目

| 項目             | 内容                                                                                                                                                                                                                                                         |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| オブジェクト     | オブジェクトラベル、API名、項目型・桁数・定義上の必須・参照先を表示。                                                                                                                                                                                        |
| オブジェクト     | 型の一覧表示と絞り込み候補には`EntityParticle.FieldDefinition.DataType`を使用し、Salesforceが利用者の言語で返す設定画面用の表記を、桁数・参照先などの補足も含めて表示する。<br>コード内の翻訳対応表は使用しない。                                            |
| オブジェクト     | 構成項目は対応する親のFieldDefinitionの型表記になる。<br>内部のSchema型とは分けて保持し、表記を取得できない項目は取得不能と明示する。<br>参照関係・主従関係の種別は各カードの関連項目に文字で表示する。                                                      |
| オブジェクト     | 参照モードはオブジェクト定義・レコードを更新しない。<br>分類設定モードの更新対象は、標準・未管理カスタム項目のコンプライアンス分類・データ機密度・項目の利用状況・ユーザーまたは公開グループの所有者だけ。                                                   |
| 保存時           | 保存ボタンを押した時点で処理中にし、確認ダイアログの表示中から対象・モード・入力・絞り込み・ページ切り替え・CSV操作・二重保存を無効化する。<br>キャンセル・確認失敗・保存完了時には操作を再開する。                                                          |
| 保存時           | 保存の確認には更新する項目数だけを表示し、変更内容の明細は出さない。<br>確認前の対象と変更内容を固定し、OK後にも画面の接続・対象・取得世代・入力の一致を確認。<br>画面離脱や対象変更があった場合は更新要求を開始しない。<br>保存ボタンは一覧右下へ配置する。 |
| 保存時           | 変更の取り消しボタン・変更項目だけの絞り込み・変更件数表示は用意しない。<br>未保存の変更と入力エラーは保存可否と画面切り替え前の確認に使用する。<br>項目一覧は領域内で縦横にスクロールし、列ヘッダーを上端へ固定する。                                       |
| 保存時           | 各見出しの右端をドラッグすると、その列の幅を調整できる。Tabキーで境界に移動し、左右の矢印キーでも調整できる。                                                                                                                                                |
| コンプライアンス | コンプライアンス分類は複数選択のドロップダウンで、候補を開いても行の高さを変えない。入力欄の幅は選択数によらず固定し、収まらない選択値は末尾を省略する。                                                                                                     |
| コンプライアンス | 機密度と利用状況の候補は自動配置し、選択リストや所有者候補を操作している間は少数行でも表内に表示領域を確保する。<br>データ機密度と項目の利用状況の選択リストには他の候補と同じ1行表示の「-- なし --」を用意し、空値へ戻せるようにする。                      |
| コンプライアンス | 空値を選んだ入力欄は候補ラベルを表示せず空欄にし、保存要求では空文字を明示する。編集可能な項目の未設定の分類は空表示とし、編集不可・分類情報がない項目は一覧へ表示しない。                                                                                   |
| 検索             | 対象オブジェクトとデータ所有者の検索は日本語のIME変換中も入力のたびに実行し、フォーカスを外した時には検索しない。<br>変換中のEnterは候補の選択に使用しない。<br>古い検索応答は反映せず、行ごとの最新の検索結果だけを採用する。                               |
| 検索             | 所有者候補はフォーカス移動だけでは表示せず、クリックまたは文字入力で開く。<br>空欄への入力変更では閉じる。<br>強調した候補、または唯一の候補をEnterで確定する。<br>選択済みの場合は候補を開かず、×またはDeleteキーで解除して選び直す。                       |
| 検索             | データ所有者の選択を解除すると、同じ項目行の空の検索欄にフォーカスが戻り、次の検索語を続けて入力できる。<br>データ所有者は対象オブジェクトと同じSLDSルックアップ形式とし、未選択時は右端の検索アイコンを表示し、入力欄のプレースホルダーは空文字にする。     |
| 検索             | ユーザー・公開グループの候補を上段の名前と下段のユーザー名・グループAPI名の2段で表示する。「ユーザー：」「グループ：」や括弧は付けない。                                                                                                                     |
| 選択後           | 選択後は名前を1行で表示し、左にユーザー／公開グループのアイコン、右に標準のボタンアイコンを使った解除ボタンを配置する。<br>選択済みコンテナーと入力欄に対象オブジェクトと同じSLDSクラスを適用し、枠線を統一する。                                            |
| 選択後           | 候補は上下矢印・Enterで選択し、Escまたはフォーカスの移動で閉じる。<br>検索結果と選択値は行ごとに保持し、表示名ではなく候補のIDで確定する。<br>未保存変更の確認中はモード・種別の選択表示と一覧を維持し、OKを選んだ後に切り替える。                           |
| 対象の変更       | 対象オブジェクトとデータ所有者の選択済み表示は、SLDSの単一選択Comboboxの構造を使う。<br>解除ボタンは `lightning-button-icon` に任せ、×またはDeleteキーで既存の解除処理を実行。                                                                               |
| 対象の変更       | コンプライアンス分類の複数選択はCombobox with a DialogとPopoverの構造を使い、チェックボックスと候補の上下配置を維持する。<br>入力枠・解除アイコン・候補枠の色や大きさを独自CSSで上書きしない。                                                               |

### SOQLで参照するデータ

```sql
SELECT QualifiedApiName, DurableId
FROM FieldDefinition
WHERE EntityDefinition.QualifiedApiName = :objectName
WITH USER_MODE
```

```sql
SELECT QualifiedApiName, FieldDefinition.DataType, FieldDefinition.Description, FieldDefinition.IsFieldHistoryTracked
FROM EntityParticle
WHERE EntityDefinition.QualifiedApiName = :objectName
WITH USER_MODE
```

```sql
SELECT QualifiedApiName, DurableId, ComplianceGroup, SecurityClassification, BusinessStatus, BusinessOwnerId
FROM FieldDefinition
WHERE EntityDefinition.QualifiedApiName = :objectName
WITH USER_MODE
```

```sql
SELECT Id, Name
FROM User
WHERE Id IN :ids
WITH USER_MODE
```

```sql
SELECT Id, Name, Username, IsActive
FROM User
WHERE Id IN :ids
WITH USER_MODE
```

```sql
SELECT Id, Name, DeveloperName
FROM Group
WHERE Id IN :ids AND Type = 'Regular'
WITH USER_MODE
```

```sql
SELECT Id, Name, Username
FROM User
WHERE IsActive = true AND (Name LIKE :pattern OR Email LIKE :pattern)
WITH USER_MODE
ORDER BY Name, Id
LIMIT 20
```

```sql
SELECT Id, Name, DeveloperName
FROM Group
WHERE Type = 'Regular' AND Name LIKE :pattern
WITH USER_MODE
ORDER BY Name, Id
LIMIT 20
```

```sql
SELECT QualifiedApiName, DurableId, ComplianceGroup, SecurityClassification, BusinessStatus, BusinessOwnerId
FROM FieldDefinition
WHERE EntityDefinition.QualifiedApiName = :objectName AND QualifiedApiName IN :fieldNames
WITH USER_MODE
```

```sql
SELECT PermissionsViewSetup, PermissionsModifyDataClassification, PermissionsCustomizeApplication
FROM UserPermissionAccess
WITH USER_MODE
LIMIT 1
```

### クエリの組み立て

項目定義や所有者候補の取得項目と検索条件は[ObjectExplorerSelector.cls](../../../../force-app/main/default/classes/ObjectExplorerSelector.cls)、項目の作成・更新情報を取得するクエリは[ObjectExplorerFieldService.cls](../../../../force-app/main/default/classes/ObjectExplorerFieldService.cls)で確認できる。

---

## 操作

| 項目           | 内容                                                                                                                                                                                                                                                                   |
| -------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| モード切り替え | 表示モードの選択肢と画面上部の見出しは「オブジェクト構造」「データ分類設定」で統一する。<br>下部の一覧見出しも「【オブジェクト構造】オブジェクトラベル (API名)」または「【データ分類設定】オブジェクトラベル (API名)」とし、選択中のモードを示す。                     |
| 共通操作       | 両モードで対象オブジェクトの検索欄をツールバー左側へ配置する。標準・カスタムの種別切り替えは設けず、組織で参照・クエリ可能な対象をまとめてラベル・API名で検索する。                                                                                                    |
| 共通操作       | オブジェクト構造モードの「通常の参照／多態参照」はツールバー右側へ配置し、参照元だけの表示を切り替える。<br>対象オブジェクトは空欄でも明示的にクリックすると候補を開き、検索語の入力後は入力に応じた候補をAPI名順に最大2000件表示する。                                |
| 検索条件       | 検索語の変更だけでは起点を変更せず、候補の確定時に切り替える。<br>関連カードからも対象を切り替えられる。<br>項目ラベル・項目API名・データ型を個別に指定し、AND条件で一覧を自動的に絞り込む。                                                                           |
| 検索条件       | ラベル・API名は大文字小文字を区別しない部分一致で、データ型候補は選択先に存在する型だけを表示。<br>候補は桁数・精度・参照先の違いをまとめ、「テキスト」「参照関係」「主従関係」などの種類で絞り込む。                                                                  |
| 検索条件       | 暗号化テキストや複数選択など型そのものの違いは維持し、項目一覧にはSalesforceの元の詳細な型表記を表示。                                                                                                                                                                 |
| 関連の表示     | 関連は上部のカード一覧で確認し、下部は選択したオブジェクトの項目一覧を常に表示する。<br>関連一覧とのタブ切り替え・カードの追加／解除は用意しない。<br>対象選択は組織エクスプローラーと同じSLDSルックアップ形式で表示し、選択済みの名称・解除ボタンを入力内へまとめる。 |
| 関連の表示     | 選択先のAPI名でUI APIのオブジェクト定義を参照し、名称の左に組織で設定されたアイコンを表示。<br>定義やアイコンを取得できない場合は代替アイコンを表示。<br>候補一覧は上段に名称、下段に括弧なしのAPI名を表示。<br>選択後は名称だけの1行表示とし、API名は表示しない。     |
| 関連の表示     | 独立した「選択中」の表示は出さない。<br>候補は最大2000件を取得し、スクロール位置付近の最大40行だけを描画する。<br>候補行はSLDSの自然な高さで表示し、実測した行高を仮想表示の余白とキー移動のスクロール計算に使用する。                                                 |
| 関連の表示     | ブラウザの丸めによる1px未満の位置差では強調を解除しない。キーボードの末尾移動でも全件をDOMへ展開せず、全候補中の位置を読み上げへ渡す。                                                                                                                                 |
| 候補の表示     | 候補はラベルとAPI名を分けたリストボックスにし、入力へフォーカスを残したまま上下矢印で移動し、Enterで確定、Escで閉じる。<br>ラベル右側のヘルプアイコンで、ラベル・API名による検索、選び直し、キーボード操作を説明する。                                                 |
| 候補の表示     | 選択済みの対象をクリックしたり矢印キーを押したりしても候補は開かない。<br>選び直す場合は解除ボタンまたはDeleteキーを使用。<br>解除が確定すると空の検索欄にフォーカスが戻り、次の検索語を続けて入力できる。                                                             |
| 候補の表示     | 対象の解除時は未保存変更の破棄を確認し、図・項目一覧を空にして必須対象の再選択を促す。候補の外へフォーカスを移すと未確定の検索を閉じる。                                                                                                                               |

---

## エラー判定

| 判定と動作                                                                                                                                                               |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| カスタム項目の定義取得でSOAP FaultまたはHTTP拒否が発生した場合は、項目定義の取得失敗として案内し、その項目を更新しない。<br>更新要求を送信した後の確認不能とは区別する。 |
| 取得に失敗した場合は画面上へ案内を表示。古い詳細・検索の応答を新しい選択へ反映しない。                                                                                   |
| 項目の作成・更新情報の取得失敗は、対象確認・API接続先確認・項目情報取得・人物参照と照合の段階と、安全に公開できる理由を上部へ表示する。                                  |
| 共通APIクライアントの例外は画面から呼び出すApexメソッドでAuraHandledExceptionへ変換し、想定外の例外本文は固定メッセージへ置き換える。                                    |
| 構造の閲覧は継続する。                                                                                                                                                   |
| 分類の保存失敗は、集計に加え項目ラベル・API名・理由を一覧表示する。                                                                                                      |
| 検索・ページ位置で失敗行が非表示でも理由を確認でき、失敗項目の入力は保持する。                                                                                           |
| 所有者検索欄のプレースホルダーは「検索」とし、検索対象を列挙する説明は表示しない。                                                                                       |

---

## 処理詳細

| 項目         | 内容                                                                                                                                                                                                                                                             |
| ------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ヘッダー     | ページヘッダーはSLDSのPage Headerに統一し、左に機能アイコンとタイトル、右に既存の操作を配置する。幅が足りない場合は操作を折り返す。                                                                                                                              |
| 保存         | 保存処理は変更行の生成・確認画面の表示・保存APIの実行を同じ`try/catch`で扱い、失敗段階と保存の実行有無を画面へ表示する。<br>診断情報はエラー時だけ表示する。                                                                                                     |
| 保存         | 画面内にファイル名・処理名・段階・例外種別を表示し、コンソールへ診断情報やスタック情報を出力しない。入力値・認証情報・API応答本文・組織URLはログへ出さない。                                                                                                     |
| イベント     | 画面イベントと描画後処理は入口の`try/catch`、子コンポーネントの描画・宣言的イベントは`errorCallback`で捕捉し、このLWC内のエラー表示へ変換する。                                                                                                                  |
| イベント     | 非同期処理は呼び出し先の完了を待って捕捉し、利用者の確認前や処理失敗後に保存を自動実行しない。Salesforce基盤自体で発生する例外はこの捕捉範囲に含まない。                                                                                                         |
| 接続状態     | 画面の接続状態は`connectedCallback`と`disconnectedCallback`で管理する。<br>DOMの`isConnected`プロパティの公開有無に依存せず保存確認と非同期応答を受け付け、確認中に画面が破棄された場合は保存しない。                                                            |
| 表示幅       | 表示幅の監視には、利用可能な環境では`ResizeObserver`を使用。<br>生成またはDOMへの監視登録が利用できない場合は、生成済みの監視を解放し、ウィンドウのリサイズ時と再描画時に表示幅を確認して列数とカード高さを更新。                                                |
| 表示幅       | 解除済みの監視から届いた通知は反映しない。<br>この代替方式では、再描画を伴わない親要素だけの幅変更は即時検知しない。<br>外部ライブラリの導入や組織のセキュリティ設定変更は不要。<br>モード切り替えと画面破棄時に監視を解除する。                                 |
| Schema       | Schema Describeで取得し、オブジェクト・項目の参照可否を確認。<br>参照元を左2列、起点を中央上部、参照先を右2列へ配置する。<br>起点・関連項目・左右の検索条件・表示幅が変わった場合に全カードの自然な高さを測定し、最大値へ揃える。                                |
| Schema       | カード選択によるハイライト変更だけでは再測定しない。<br>項目一覧だけの入力・ページ移動では再測定しない。<br>カードは最小高さ6remに1行分を加え、内側余白0.5rem・文字0.75remを基準にコンパクトに表示する。<br>下側にも1行分の余白を確保する。                      |
| Schema       | 長い名称・API名・関連項目は折り返さず末尾を省略し、マウスを重ねると全文を確認できる。                                                                                                                                                                            |
| 関連の起点   | 参照元・起点・参照先の高さは、表示中の全カードの自然な高さの最大値に揃え、検索条件や画面幅が変わった場合は再計測する。<br>左右は独立した検索・縦スクロールを持ち、表示領域が狭い場合は各1列へ切り替える。                                                        |
| 関連の起点   | 関連カードの追加や画面幅の変更でも、起点は中央上部に維持する。<br>「対象オブジェクト」は列見出しだけに表示し、カード内は名称とAPI名だけにする。<br>カード選択は組織エクスプローラーと同じ背景色・文字色で示し、通常のカード枠は維持する。                        |
| 関連の起点   | 選択専用の青い枠や起点上部の青い線は表示しない。<br>キーボード操作時だけ内側のフォーカス枠を表示。<br>下部の全体件数表示・接続線の凡例は表示しない。<br>カード同士の接続線は表示しない。<br>ズーム・背景ドラッグ操作は用意しない。                               |
| 参照元の種類 | 参照元の種類は上部ツールバー左側の「通常の参照／多態参照」の排他的なボタンで切り替え、初期値は通常の参照。参照先にはこの絞り込みを適用せず、通常・多態参照を両方表示する。                                                                                       |
| 参照元の種類 | 多態参照はSchema Describeの参照先が複数の項目として判定し、参照元は選択した種類の関連項目だけでカードを構成する。<br>両方の種類を持つオブジェクトはそれぞれ対応する項目だけを表示し、該当項目がないカードは表示しない。                                          |
| 参照元の種類 | 切り替え時はカード選択を起点へ戻し、参照元の検索条件だけを解除し、参照先の検索条件は維持する。<br>同じ相手への複数の参照を方向ごとにまとめる。<br>参照元は、その項目の参照先に起点が含まれる直接の関係に限定し、個人取引先による間接的な子関係を除く。           |
| カードの表示 | カードには関連項目のラベル・API名を最大2件と残件数を表示し、選択したカードの関連項目は下部詳細ですべて表示する。<br>同じ相手でも参照元・参照先の選択を区別する。<br>対象オブジェクト・カードの選択時には項目一覧へ移動する。<br>初期表示では図の位置を維持する。 |
| カードの表示 | 起点変更時に図・項目一覧・分類情報を消し、図の枠内中央にスピナーを表示する。構造取得後すぐに参照元と参照先を表示し、検索を受け付ける。取得失敗時は古い一覧を戻さずエラーを表示する。                                                                             |
| カードの表示 | 項目の作成・更新情報とデータ分類は並行して取得し、図の下に読み込み状況を表示する。取得完了までカード選択とCSV出力を無効にする。図の枠内にスピナーを表示している間を除き、取得中はヘッダー右側に青いスピナーを表示する。                                          |
| 選択         | カード選択は下部詳細だけを変更し、「このオブジェクトを中心に表示」で起点を変更する。この操作の成功時は項目一覧への自動移動を行わず、画面上部へスクロールする。                                                                                                   |
| 選択         | モード切り替え時は対象オブジェクト・関連カード・項目一覧・分類情報・検索条件をクリアし、対象未選択の初期状態へ戻す。<br>種別は標準、参照元の種類は通常の参照へ戻す。<br>切り替えだけでは対象の取得や候補表示を開始しない。                                       |

### 分類の取得と保存

| 項目             | 内容                                                                                                                                                                                                                                                                                                                      |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 一覧と選択肢     | 分類一覧と選択肢は`FieldDefinition`をUSER_MODEで取得する。<br>コンプライアンス分類は複数値、データ機密度と利用状況は組織の有効な選択肢を使用。<br>所有者は有効ユーザーの氏名・メールアドレスと公開グループ名を前方一致で検索する。                                                                                        |
| 一覧と選択肢     | 標準項目も編集対象。管理パッケージ・設定用項目、および分類取得不能な項目は編集しない。                                                                                                                                                                                                                                    |
| 分類の編集       | 分類編集・CSVインポート・所有者検索・保存は、標準の「データ分類の変更」または「アプリケーションのカスタマイズ」の実効権限を画面とApexの両方で確認する。                                                                                                                                                                   |
| 分類の編集       | Apexは現在ユーザーのUserPermissionAccessを参照し、カスタム権限や特定の権限セット割り当ては判定に使わない。<br>分類参照は対象のオブジェクト・項目の参照権限に従う。<br>分類編集権限がない場合は［データ分類設定］を非表示。［オブジェクト構造］での分類参照は維持。                                                        |
| 分類の編集       | 編集入力と保存操作は提供せず、保存済みの値を「設定不可」へ置き換えない。                                                                                                                                                                                                                                                  |
| 認証確認         | データ分類で認証状態の確認中と認証開始URLの取得中は、ヘッダー右側に青いスピナーを表示。<br>保存済みの認証状態を取得できない場合は、指定ログイン情報で現在の組織と実行ユーザーを照合する。                                                                                                                                 |
| 認証確認         | 認証開始URLの取得に失敗した場合や時間切れになった場合も、先に判明した接続エラーを表示する。<br>認証開始URLを取得したときだけ［認証］を表示。<br>期限を設定できるブラウザでは、状態確認とURL取得を合わせて30秒以内に応答がなければ再読み込みを案内する。                                                                   |
| 認証確認         | 期限設定APIを利用できない環境では、Salesforceから応答が届くまで待つ。個人設定でアクセスを許可した後は、ページを再読み込みして照合する。                                                                                                                                                                                   |
| 認証開始URL      | 認証開始URLは外側のエンコードを復元して現在組織のHTTPS接続先と照合する。<br>組織またはユーザーの不一致とAPIのアクセス拒否（HTTP 403）は、それぞれの確認先を画面に表示する。                                                                                                                                               |
| API認証          | API認証のプリンシパル利用権限は、External Credentialの作成後に導入先で設定する。<br>現在ユーザーの操作権限とAPI接続先の実行ユーザーの権限は別々に必要。                                                                                                                                                                   |
| Apex             | Apexは固定名`SalesforceApi`でNamed Credentialを参照する。Consumer Secretやアクセストークンを読み出さない。                                                                                                                                                                                                                |
| Apex             | 認証状態の確認、項目監査の開始、分類保存要求の開始時にRESTのバージョンルートでトークンの標準更新を先に行う。                                                                                                                                                                                                              |
| Apex             | 続いて `/services/oauth2/userinfo` の `organization_id` と `user_id` を実行組織・ユーザーのIDと照合する。<br>不一致・照合不能なら処理を中止し、応答は保存、ログ出力、画面返却しない。                                                                                                                                     |
| Apex             | 401とUserInfoの明示的なトークン失効時は再認証を案内する。                                                                                                                                                                                                                                                                 |
| 保存前の照合     | 保存前の分類3属性と所有者IDは、対象識別用のネイティブ`FieldDefinition`照会で同時に取得し、REST APIの重複照会を省く。                                                                                                                                                                                                      |
| 保存前の照合     | 保存後は同一Apexトランザクションの照会で更新前の値が返るため、別のREST API要求で最大10項目まとめて再取得する。<br>要求した項目API名・完全なDurableId・必要属性・件数を照合し、欠落や重複を未設定値として扱わない。                                                                                                        |
| 保存前の照合     | 標準項目はSOAP Metadata APIの`updateMetadata`で最大10項目まとめて更新し、分類5属性と検証済みの`fullName`だけを送信する。                                                                                                                                                                                                  |
| 保存前の照合     | 変更するカスタム項目はMetadata APIの`readMetadata`で最新のCustomField定義を最大10項目まとめて取得する。<br>取得後に分類5属性だけを書き換え、標準項目と同じ`updateMetadata`要求で合計最大10項目を一括更新する。                                                                                                            |
| 保存前の照合     | 取得・更新の応答は順序ではなく完全名で照合する。`AllOrNoneHeader=false`を明示し、個別に拒否された項目だけを失敗にする。                                                                                                                                                                                                   |
| 保存前の照合     | 分類以外の定義はXMLの要素順序・繰り返し要素・名前空間属性を保持して送信し、ルックアップ検索条件、参照先、説明、数式、選択値などを書き換えない。<br>分類の解除は空のXML要素で明示する。                                                                                                                                    |
| 保存前の照合     | 読取定義は同じ保存要求内だけで保持し、完全名が一致する項目以外の更新には使用しない。<br>更新結果は応答順ではなく完全名で照合し、別のAPI要求で再取得した分類値と所有者IDが一致した項目だけを成功とする。                                                                                                                   |
| 指定ログイン情報 | Named Credentialでは「HTTP 本文の数式を許可」を有効にする。<br>SOAPのSessionHeaderへSalesforce管理のOAuthトークンを差し込むテンプレートを使用し、Apexからトークンを読み出したりログへ出したりしない。                                                                                                                     |
| 指定ログイン情報 | 分類値中の数式開始文字はXML文字参照へ変換し、RESTのJSON本文でも文字列中の開始文字をUnicodeエスケープする。<br>APIが解釈する元の文字列を維持し、認証欄以外を差し込み対象にしない。                                                                                                                                         |
| 一覧の取得       | 分類一覧の取得時に分類3属性とネイティブの所有者IDを基準値として保持し、編集可能な全行に入力欄を表示。<br>編集ボタン・更新状態列は設けない。<br>コンプライアンス分類は折りたたみ式の複数選択、機密度と利用状況は選択リスト、所有者は名前検索とIDに結び付いた選択肢を使用。                                                 |
| 一覧の取得       | 未設定など参照表示の値はセルの縦中央に配置する。<br>変更・入力エラーのある行は背景色で強調し、元の値へ戻した行は強調と保存対象から外す。<br>ページ移動・絞り込みでは入力を保持する。<br>「保存」一回の操作で全変更行を順番に保存する。                                                                                    |
| 一覧の取得       | 分類モードは8列、構造モードは15列。<br>所有者は表示名からIDへの逆引きを行わず、一覧取得時と検索応答のID・表示名を同じ候補として保持する。<br>検索応答は行ごとに管理し、候補外のIDや入力の暗黙的な解除は保存しない。                                                                                                       |
| 所有者ID         | 保存する所有者は候補のIDだけで指定し、変更後のユーザー名・グループAPI名・表示名を保存要求に含めない。<br>サーバーはIDで所有者を再取得し、対象の種類、参照可否、有効性を検証した後、同じレコードからMetadata API用の値を生成する。                                                                                         |
| 所有者ID         | 対応がない場合は更新を拒否し、表示名による検索や他候補・旧値への補完は行わない。未設定は空のIDを明示的に選択した場合だけ受け付ける。                                                                                                                                                                                      |
| 所有者ID         | 更新前は所有者IDとメタデータ参照値の整合性を確認し、保存後は別のAPI要求で取得したBusinessOwnerIdとの一致も確認する。<br>所有者確認の応答ではDurableIdも照合し、別の項目の応答を採用しない。                                                                                                                               |
| 分割保存         | 変更行は最大10項目ずつ別のApex要求で順番に保存する。<br>総更新項目数には固定の上限を設けない。<br>前の一括結果をAPI名と所有者IDで照合した後に次の要求へ進み、結果の件数違い・重複・別項目への対応付けは拒否する。                                                                                                         |
| 分割保存         | 同じ要求内の対象定義と所有者レコードはまとめて取得し、項目ごとのSOQLを実行しない。<br>`saveClassifyData` は一括要求ごとにApex内で一度本人確認し、失敗時は更新せず後続バッチも中断する。                                                                                                                                   |
| 分割保存         | 標準項目の正常時は更新確認・本人照合・一括更新・保存後の分類再取得で計4回のHTTP通信。<br>カスタム項目の定義取得が必要なら一括取得を加えて5回。<br>項目単位での本人確認や画面からの保存直前の重複照会は行わない。                                                                                                          |
| 分割保存         | 変更なし・事前確認失敗のカスタム項目は定義取得へ含めない。<br>定義応答の欠落・重複・別項目混入など一括照合に失敗した場合は、その取得要求に含むカスタム項目を更新せず、事前確認済み標準項目の処理は続ける。                                                                                                                |
| 分割保存         | 全項目が更新前確認やAPI拒否で失敗確定した場合は、保存後の再取得を省略する。                                                                                                                                                                                                                                               |
| カスタム項目     | カスタム項目はAPIの更新契約上、分類以外の定義も送信する。<br>定義取得から更新までの間に設定画面などで項目定義が同時編集された場合、その変更を上書きする可能性がある。<br>項目定義の編集と分類の一括保存を同時に実行しない。<br>自動復元・自動再試行は行わない。                                                           |
| Apex要求         | 同じApexトランザクション内で100秒の実時間予算を共有し、各HTTP要求は30秒と残り予算の小さい方を上限にする。<br>予算切れでは新しい要求を送信しない。更新要求の送信前なら更新前の失敗、送信後の再取得時なら更新結果未確認とする。<br>各項目は最新の分類と所有者IDを編集開始時の値と比較し、競合があればその項目を更新しない。 |
| Apex要求         | 複数選択値は順序を正規化して比較する。<br>一括更新の一部が拒否された場合は項目別に失敗を返し、成功した項目は保存後の確認を続ける。<br>更新後の再取得まで成功した項目だけoriginalを置き換え、失敗・確認不能の項目は入力を保持して自動再試行しない。                                                                        |
| データ所有者     | データ所有者は有効ユーザーの氏名・メールアドレス、公開グループの名称を前方一致で検索する。<br>入力した`%`と`_`はワイルドカードとして扱わない。<br>候補検索は、空白を除いて1文字以上の検索語がある場合だけ実行する。                                                                                                       |
| データ所有者     | 空欄クリックや空白だけの入力では検索せず、候補を閉じる。検索中は取得中の案内を表示し、完了後に候補または該当なしを表示。                                                                                                                                                                                                  |

### CSVによる分類の一括入力

| 項目       | 内容                                                                                                                                                                                                                                                      |
| ---------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 数式対策   | 文字列が `=`、`+`、`-`、`@` または全角の `＝`、`＋`、`－`、`＠` で始まる場合（先頭の空白を含む）、または先頭がタブ・改行の場合は、CSV出力時に先頭にシングルクォートを付けて数式としての解釈を防ぐ。<br>数値には付けない。                                 |
| 数式対策   | セル内のカンマ、引用符、改行を維持し、Salesforceの値は変更しない。<br>分類CSVでは元から先頭にあるシングルクォートを二重化する。<br>日本語見出しのファイルを取り込むときに保護した一文字だけを除いてから候補値と照合する。                                 |
| 数式対策   | 旧API名見出しのCSVは従来どおり読み込む。                                                                                                                                                                                                                  |
| データ分類 | データ分類設定モードで選択中の1オブジェクトを対象に、現在の入力値の「CSVダウンロード」とローカルCSVの「CSVインポート」を提供する。<br>分類の画面一覧・型候補・件数・ページ分割とCSV出力は、分類情報を取得でき、項目自体が編集可能なものだけを対象にする。 |
| データ分類 | 編集不可・分類未取得の項目は表示・出力しない。<br>分類CSVには検索に一致した編集可能な項目の現在の入力値を出力。<br>構造CSVでは検索に一致した編集不可の項目も出力する。<br>過去のCSVにある設定不可行は4欄が「設定不可」のままであれば読み飛ばす。          |
| 文字コード | CSVはUTF-8（BOMあり・なし）を使用し、5MiB以下、データ10000行以内とする。<br>単一セルは4096文字以内とし、大きな本文を誤って列へ貼り付けたCSVを拒否する。<br>分類更新用の6列が必須で、表示用の「オブジェクトラベル」「項目ラベル」は省略可能。              |
| 文字コード | 出力はラベルを含む8列とし、列順は変更できる。ラベルは照合や更新には使用しない。余分な列・列名の重複は受け付けない。                                                                                                                                       |

| 列                     | 内容                                                                                      |
| ---------------------- | ----------------------------------------------------------------------------------------- |
| `オブジェクトラベル`   | オブジェクトの表示ラベル。取り込み時の照合には使用しない。                                |
| `項目ラベル`           | 項目の表示ラベル。取り込み時の照合には使用しない。                                        |
| `オブジェクトAPI名`    | 選択中オブジェクトの正式API名。別オブジェクトの同名項目へ反映しないため、全行で照合する。 |
| `項目API名`            | 編集対象の項目API名。重複、未存在、編集対象外を拒否する。                                 |
| `コンプライアンス分類` | SalesforceのAPI値。複数値は`;`区切り。                                                    |
| `データ機密度`         | データ機密度のAPI値。                                                                     |
| `項目の利用状況`       | 項目の利用状況のAPI値。                                                                   |
| `データ所有者ID`       | ユーザーまたは公開グループの18桁ID。表示名やユーザー名による逆引きはしない。              |

| 項目             | 内容                                                                                                                                                                                                                                                                                                               |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 読み取り専用行   | 読取専用の行は4欄が「設定不可」のままの場合にスキップする。<br>旧形式のCSVも保存済みの分類・所有者IDと同じ場合にスキップし、変更されている場合はエラーにする。<br>未取得の項目をCSVで補完することはできない。<br>分類・所有者の空欄は未設定への明示変更。                                                          |
| 読み取り専用行   | CSVにない項目の入力は維持する。引用符、引用符内の改行・カンマ、二重引用符のエスケープを扱い、壊れた引用や列数の不一致は拒否する。                                                                                                                                                                                  |
| ファイル読み込み | ファイルの読取・形式検証はブラウザ内で行い、Salesforce FilesなどへCSV自体を保存しない。<br>CSV操作はデータ型と項目名の検索欄の右側に配置し、ファイルの上限・空欄・複数分類・所有者IDの説明は「CSVインポート」ラベルの隣のヘルプアイコンへまとめる。                                                                |
| 新しい指定       | 新しく指定した所有者IDは`ObjectExplorerController.resolveClassifyOwners`から、既存SelectorのID条件・利用者権限・公開グループ条件を用いて最大500件ずつ順番に取得する。                                                                                                                                              |
| 新しい指定       | 一つでも照合できないバッチがあれば入力へ反映しない。サーバーの一要求上限はCSV全体の行数とは分離する。                                                                                                                                                                                                              |
| 新しい指定       | `ObjectExplorerOwnerService.CsvOwners`が要求の形式・件数と候補表示を担当し、同じレコードのID・表示名・有効状態を返す。<br>新規の無効ユーザー指定、取得できないID、要求と異なるIDの応答は反映しない。                                                                                                               |
| 新しい指定       | CSV取り込みでも分類編集と同じ標準の分類変更またはカスタマイズ権限を必須にする。                                                                                                                                                                                                                                    |
| 全行の検証後     | 全行の検証が完了するまで、一件も既存の入力を変更しない。<br>引用符の不正を含む行エラーはCSVレコード番号と理由を表示し、ファイル全体のエラーには行番号を付けない。<br>既存の未保存入力がある場合は、CSV対象項目の入力を置き換える前に確認する。<br>対象変更・画面終了前のファイル読取や所有者取得応答は採用しない。 |
| 取込成功時       | 取り込み成功時は既存の入力欄へ反映し、通常と同じ行ハイライトとページをまたぐ編集保持を使用。<br>この段階では分類を更新しない。<br>「保存」で既存の最大10項目ずつの更新・競合確認・再取得処理を実行。<br>CSVの出力・検証・所有者照合ではMetadata APIを呼ばない。                                                    |

### 項目定義の作成・最終更新情報

| 項目           | 内容                                                                                                                                                                                                                                                                                                                                                                                  |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| オブジェクト   | オブジェクト構造の項目一覧では「作成日」「作成者」「最終更新日」「最終更新者」を別々の列に表示する。<br>日時は利用者のタイムゾーンと言語に従う。<br>レコードの作成・更新日時ではなく、項目定義の情報。                                                                                                                                                                                |
| オブジェクト   | 標準項目は取得対象外のため「—」とし、カスタム項目のみTooling APIのCustomFieldから取得する。<br>構造CSVも画面と同じく各日時の直後にユーザー名を独立した列で出力する。                                                                                                                                                                                                                  |
| 項目API名      | 項目API名と識別子はネイティブFieldDefinition・Describeの可視性から取得し、Tooling応答の同じ項目IDへ対応付ける。名前による推測はしない。                                                                                                                                                                                                                                               |
| 項目API名      | 読み取りは既存のNamed Credentialで同一組織・本人を確認後、200項目ごとに1クエリで実行する。<br>取得済みの項目一覧に可視カスタム項目がない場合は、日時取得のApex要求自体を省略する。                                                                                                                                                                                                    |
| 項目API名      | ある場合だけ日時取得を要求し、ある場合のHTTP数はトークン更新確認と本人照合の2回＋200件ごとのクエリ回数。<br>Metadata APIは使用しない。<br>データ分類設定モードではこの読取を実行しない。                                                                                                                                                                                              |
| 項目API名      | 欠落・重複・別ID・未完了の応答は日時取得失敗として案内し、構造自体の閲覧は維持する。標準項目の取得対象外と取得失敗を同じ成功扱いにしない。                                                                                                                                                                                                                                            |
| 構造一覧       | 構造一覧では「桁数」「定義上の必須」「参照先」を表示しない。<br>構造一覧と構造CSVは作成日の直前に保存済みの分類4列を配置した15列。画面で分類の取得に失敗した場合はエラーを表示し、分類欄を空にして項目の閲覧を継続する。<br>分類値はAPI値、所有者はIDで出力する。                                                                                                                     |
| 構造一覧       | 検索条件に一致した編集不可の項目も含め、分類情報がない項目の追加4列は空欄にする。<br>日時の言語・タイムゾーンと取得対象外の「—」は画面と揃え、項目ラベル昇順で出力する。<br>分類CSVのインポート用列構成は維持する。                                                                                                                                                                   |
| 作成者・更新者 | 作成者・最終更新者のユーザー名は、Tooling API応答のCreatedById・LastModifiedByIdを実行ユーザー権限でUserへ照会し、参照できる同じIDのユーザーレコードへリンクする。                                                                                                                                                                                                                    |
| 作成者・更新者 | 名前からIDを逆引きせず、有効なユーザーIDを取得できない場合は文字列だけを表示。CSVは日時とユーザー名の文字列だけを出力し、URLやハイパーリンク式は含めない。                                                                                                                                                                                                                            |
| カスタム列     | 両モードの項目一覧は日本語の項目ラベル昇順で並べ、同じラベルの場合だけAPI名順で順序を固定する。CSVも項目ラベル昇順とする。                                                                                                                                                                                                                                                            |
| 対象           | 対象オブジェクトとデータ所有者の選択済みルックアップは、SLDS標準の二重線を使用。<br>候補には対象オブジェクト、ユーザー、または公開グループのアイコンを表示。<br>選択後は名称をテキストで表示するため、クリックしても入力カーソルは出ない。                                                                                                                                            |
| 背景           | 画面外側の背景は透過とし、配置先の背景を表示。<br>対象未選択時の案内を含む参照図の領域は従来の背景色を維持する。<br>カード・テーブル・固定ヘッダー・候補一覧には読みやすさを保つため背景色を設ける。                                                                                                                                                                                  |
| 項目一覧       | 両モードの項目一覧はデータ型の右に「カスタム」列を設け、DescribeのisCustom()の値を該当する項目に枠なしのチェックアイコンを表示し、該当しない項目は空欄にする。<br>読み上げではカスタム項目・標準項目を区別する。<br>項目API名の末尾からは推測しない。                                                                                                                                 |
| 項目一覧       | オブジェクト構造の一覧では「カスタム」の右隣に「項目変更履歴」「説明」「ヘルプテキスト」をこの順で表示する。                                                                                                                                                                                                                                                                          |
| 項目一覧       | 既存の EntityParticle 照会で取得した FieldDefinition.IsFieldHistoryTracked が真ならチェック、偽なら空欄、未取得なら「—」を表示。<br>構造CSVにはそれぞれ true、false、空欄を出力。                                                                                                                                                                                                     |
| 項目一覧       | 項目名の右に「標準」「カスタム」「項目変更履歴」を配置。標準・カスタムの片方を選ぶとその区分に限定し、両方未選択（初期状態）または両方選択で全区分を表示する。項目変更履歴・項目名・データ型の条件と併用でき、構造CSVにも適用する。<br>説明は型表記と同じ照会で取得した項目定義の値、ヘルプテキストはDescribeの `getInlineHelpText()` の値。<br>それぞれ未設定のセルには「—」を表示。 |
| 項目一覧       | 説明とヘルプテキストは初期状態で折り返し、改行を含めて5行まで表示する。6行目以降はセル内で縦にスクロールできる。列ごとに1行の切り詰め表示にも切り替えられる。<br>構造CSVは同じ位置にカスタム列を追加し、チェックありを「True」、なしを「false」で出力する。<br>分類CSVの入力用列は維持する。                                                                                          |
| CSV            | CSVファイル名は`オブジェクトAPI名-fields_YYYYMMDDHHmmssSSS.csv`または`オブジェクトAPI名-classify_YYYYMMDDHHmmssSSS.csv`とする。                                                                                                                                                                                                                                                       |
| CSV            | 日時は確認画面で「出力」を選択した後の出力時点を、Salesforce利用者のタイムゾーンでミリ秒まで使用する。                                                                                                                                                                                                                                                                                |

### 制約・注意事項

| 制約・注意点                                                                                                                                                     |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 旧`MetadataApiIntegration`からは、新しい認証設定を構成して接続先組織・REST照会・Tooling照会・Metadata読取を確認した後、PrincipalアクセスとApex参照を切り替える。 |
| 切替後に同一scopeの取得比較と旧名への依存を確認して旧クラス・旧認証設定を削除。                                                                                  |
| 認証情報の自動コピーや旧名へのフォールバックは本体へ実装しない。                                                                                                 |
| 認証失敗時は旧設定を削除せず、新設定を修正するか切替前の参照へ戻す。                                                                                             |
| 秘密情報を含む設定はGit管理対象にしない。                                                                                                                        |

表示中と同じオブジェクトのカードを選択した場合は、取得済みの項目一覧を再利用する。参照方向・選択表示・一覧への移動は反映し、日時取得に失敗している場合は再取得する。

オブジェクトラベルが`__MISSING LABEL__`で始まる場合は、検索候補・関連カード・見出しにAPI名を表示。検索も補完後の名称を使用し、正常なラベルは維持する。

| 項目               | 内容                                                                                                                                                                                                                                               |
| ------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 検索上限           | オブジェクト検索候補は2000件まで、項目はオブジェクト構造・データ分類設定ともに1ページ最大1,000件。表内のスクロールに応じて50行ずつ表示し、前後のページへ移動すると表内の先頭に戻る。                                                               |
| 一覧の高さ         | 表の高さはウインドウ高から本文上部の実測値と9.875remを引き、最小18.75remとする。列幅はドラッグで調整でき、文字列の列は列見出しから折り返しを切り替えられる。                                                                                       |
| 整列               | 全項目の整列・検索用文字列・型名の加工は項目定義の取得時に行う。                                                                                                                                                                                   |
| 条件変更           | 条件変更時は整列済みの索引を絞り込み、ページ移動では必要な行だけを切り出す。                                                                                                                                                                       |
| 候補の表示         | 候補の表示行・上下余白は同じモデルを共有し、描画範囲と強調状態が変わらないスクロールでは再描画しない。                                                                                                                                             |
| 関連候補           | 関連候補の絞り込み・整列と検索用文字列の生成は、起点または参照元の種類を変更した時に行う。                                                                                                                                                         |
| 検索入力           | 左右の検索入力では生成済みの文字列を使ってカード一覧を絞り込む。                                                                                                                                                                                   |
| Describe           | Describe応答は選択オブジェクト単位で取得する。1,000項目以上の実組織での性能は未計測。                                                                                                                                                              |
| 直接の関連         | 自己参照・作成者・最終更新者を除く、参照元は選択した種類、参照先は種類を問わず、参照可能な直接の関連をすべてカード一覧に表示する。<br>方向ごとの件数制限は設けない。<br>多数表示した場合も文字サイズを縮小せず、左右の検索・スクロールで確認する。 |
| 自己参照           | 自己参照はカード一覧の対象外。                                                                                                                                                                                                                     |
| 作成者・最終更新者 | 作成者・最終更新者の参照は関連図・関連一覧の対象外。表示切り替えは用意しない。                                                                                                                                                                     |
| 必須項目           | オブジェクト定義上の必須を表示し、入力規則やページレイアウトの必須は判定しない。                                                                                                                                                                   |
| 編集範囲           | 管理パッケージ・設定用の項目は参照のみ。複数階層の一括展開と使用箇所解析は含まない。                                                                                                                                                               |

### 制約と認証の再設定

| 項目             | 内容                                                                                                                                                                                                                                                                                                                                                                                       |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 保存処理         | 現在の保存はブラウザからの非同期要求を順番に実行する方式。<br>画面を離れると確認待ちと未送信の後続保存を中断し、同じ画面部品へ復帰しても古い確認・応答から処理を再開しない。<br>送信済みの要求は取り消せず完了する場合がある。<br>保存処理中に離脱した場合は、再選択時に送信済みの要求の完了を待つ。最新状態を取得するまで再保存を許可しない。<br>永続的な進捗・監査履歴、処理再開はない。 |
| 競合             | 最新取得と更新要求の間を原子的にロックする機能はない。この間に行われた別の管理者の変更を完全に防止できる保証はない。                                                                                                                                                                                                                                                                       |
| 大量保存         | 大量項目を連続保存する場合の実測は未確認。                                                                                                                                                                                                                                                                                                                                                 |
| 指定ログイン情報 | Named Credential・External Credentialのエンドポイント、OAuth実行ユーザー、秘密値は組織固有。<br>新しい組織では接続設定を再作成し、専用権限セットへプリンシパルの利用権限を設定する。<br>これらの値をソースへ固定しない。                                                                                                                                                                   |
| ECA              | ECA関連の定義はリポジトリのGit除外対象。アプリ作成済みの組織の状態と、Gitからの再現性は同一ではない。                                                                                                                                                                                                                                                                                      |

### 既知の差異・確認事項

差異なし。[Issue #849](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/849)、[Issue #1265](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/1265) と照合し、オブジェクトの参照関係の表示、項目の絞り込み、データ分類の一括設定とページ送りを確認した。

| 項目     | 内容                                                                                                                                                                                                                                         |
| -------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 承認状況 | 承認済みの試作範囲が対象。大規模組織でのDescribe応答時間、複雑な多態参照・管理パッケージの表示は実対象での確認が必要。                                                                                                                       |
| API失敗  | 項目監査・分類保存で本人照合が不一致の場合は `OE-IDENTITY-MISMATCH` を表示する。<br>API失敗には固定の診断コードとHTTP番号を表示し、Salesforceのエラーコードは標準の`System.StatusCode`列挙値と固定のRESTコードに含まれるものだけを公開する。 |
| 未登録   | 未登録コードは`UNRECOGNIZED_API_ERROR_CODE`とし、Salesforceが返したコードと区別する。                                                                                                                                                        |
| 応答     | 応答の自由文は公開しない。                                                                                                                                                                                                                   |
| HTTP     | HTTP応答前の接続失敗は認証失敗と断定せず、既知のタイムアウトは別コードにする。                                                                                                                                                               |
| 取得時   | API取得後のJS加工は応答の型を検証し、API認証と区別する。                                                                                                                                                                                     |
| 保存結果 | 保存結果は更新前確認・明示拒否・送信後の結果未確認を区別し、不明な結果を未保存と断定しない。                                                                                                                                                 |

### 画面共通のAPI認証

| 項目             | 内容                                                                                                                                                                                                                                                                   |
| ---------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 確認中の画面遷移 | 確認中に画面を離れると、認証解除・未保存入力の破棄・CSVの取込は中断する。<br>同じ対象に戻っても元の入力を保持し、改めて操作できる。<br>送信済みの認証解除は完了を待って認証状態を再確認する。                                                                          |
| 実行ユーザー     | 実行ユーザーのPer User の認証情報で同一組織・本人の接続を確認してから、探索と分類編集の画面を開く。<br>接続確認中は進行状況を示し、標準認証URLを取得したときだけ［認証］を表示。                                                                                       |
| 構造タブ         | 認証確認中・未認証・確認不能でも検索、関連図、項目定義を利用できる。未認証・確認不能の場合はカスタム項目の作成・更新情報を取得せず空欄にする。                                                                                                                         |
| データ分類タブ   | 未認証・確認不能の場合は検索と編集を非表示にし、このタブだけに認証案内を表示する。認証状態の確認や認証開始URLの取得に失敗した場合は赤い通知にエラー理由を表示し、URLを取得できた場合は白背景の認証案内を併記する。構造タブには戻れる。手動の再確認ボタンは表示しない。 |
| 認証ボタン       | 認証ボタンはSalesforce標準の認証URLを同じタブで開き、利用者自身が認証する。<br>標準APIの`returnUrl`を`/lightning/n/ObjectExplorer`に固定し、認証情報の保存後はオブジェクトエクスプローラーへ戻す。                                                                     |
| 認証ボタン       | 画面の再生成時に状態を確認し、認証済みならボタンを隠して操作領域を表示。<br>認証案内の表示中は分類を編集できない。<br>認証URLや認証情報はログへ出力しない。<br>個人設定の外部ログイン情報も標準の管理経路として利用できる。                                            |
| 認証ボタン       | 独自のユーザーID照合は追加しない。                                                                                                                                                                                                                                     |
| 認証済み         | 認証済みの場合は画面タイトル右側に「認証解除」を表示。<br>確認後に標準APIで実行ユーザー本人の`SalesforceApi`のPer User の認証情報だけを削除し、オブジェクト構造の初期表示へ戻す。                                                                                      |
| 認証済み         | 外部ログイン情報の設定本体やSalesforceへのログイン状態は変更しない。保存・取得・確認中はボタンを無効化し、未保存変更がある場合は確認文に破棄されることを表示。                                                                                                         |
| 認証済み         | キャンセル時は認証情報と入力を維持し、解除の結果が確認できない場合はデータ分類の操作領域を非表示にする。                                                                                                                                                               |

### テストコード

[テストコードと確認内容](tests.md)
