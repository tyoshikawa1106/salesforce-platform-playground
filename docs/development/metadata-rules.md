# メタデータ管理ルール

Salesforce メタデータを取得・参照・編集・反映するときの実務ルールです。

## 基本方針

- 独自に定義する権限セットと権限セットグループ、自由にAPI名を定義できるカスタムタブ、カスタム権限のAPI名は、単語の先頭を大文字にして連結し、アンダースコアで区切らない。Salesforceやパッケージが管理する名前空間、カスタムオブジェクト・項目の`__c`などプラットフォーム所定の接尾辞は維持する。
- カスタムオブジェクトタブのAPI名は、対象オブジェクトのAPI名と一致させる。この命名規則に合わせる目的で、既存オブジェクトのAPI名を変更しない。
- `manifest/retrieve-profile.xml` は、Profileの権限設定を取得するため、Profileと関連メタデータを同じretrieve要求に含める専用scopeとして扱う。
- applicationとorganizationのメタデータは、1回のretrieveが10,000ファイルを超えないよう、責務別のretrieve用manifestに分ける。分割manifestを取得定義の正本とし、実行順は`scripts/metadata/retrieve/retrieve.js`を基準にする。
- `npm run sf:retrieve` は、orgへ接続する前に、すべての分割manifestが存在して取得対象を持ち、API versionが`sfdx-project.json`と一致することをローカルで確認する。
- `manifest/package.xml` は、Apex、Aura、LWC、静的リソース、Flowを手動で取得する作業用 manifest として扱う。
- retrieve / package manifest は Git 管理対象一覧ではない。Git 管理対象は `.gitignore`、deploy scope は deploy 用 manifest または `--metadata` で別に判断する。
- 組織から retrieve したメタデータは、コミット前または反映前に差分を確認する。

## 権限セットと権限セットグループの命名

独自に定義する機能別・アプリケーション別のアクセス権限に適用します。

| 用途                                     | 表示名                        | API 参照名                     | 説明                                                                        |
| ---------------------------------------- | ----------------------------- | ------------------------------ | --------------------------------------------------------------------------- |
| 機能別の権限セット                       | 〈機能名〉アクセス            | `〈機能のAPI名〉Access`        | 〈機能名〉機能にアクセスするための権限セット                                |
| アプリケーションの表示用権限セット       | 〈アプリ名〉 アプリケーション | `〈アプリのAPI名〉Application` | 〈アプリ名〉 アプリケーションにアクセスするための権限セット                 |
| アプリケーション単位の権限セットグループ | 〈アプリ名〉 アクセス         | `〈アプリのAPI名〉Access`      | 〈アプリ名〉 アプリケーションと各機能にアクセスするための権限セットグループ |

| 表示名の例                           | API 参照名の例               |
| ------------------------------------ | ---------------------------- |
| ログイン履歴エクスプローラーアクセス | `LoginHistoryExplorerAccess` |
| ユーザーロケール更新アクセス         | `UserLocaleSettingsAccess`   |
| Admin Toolkit アプリケーション       | `AdminToolkitApplication`    |
| Admin Toolkit アクセス               | `AdminToolkitAccess`         |

- 機能名は機能仕様書の名称を使います。画面のタイトルと異なる場合があります。表示名に「LWC：」、API 参照名に `Lwc` を付けません。
- 説明は用途を一文で示し、「権限セット」または「権限セットグループ」で終えます。機能数や操作の詳細は含めません。
- アプリケーションの表示権限だけをアプリケーション用の権限セットに設定します。タブと機能の利用権限は機能別の権限セットに設定し、グループに両方の権限セットを含めます。
- Salesforce やパッケージが管理する名称は維持します。標準オブジェクトの参照権限なども含む `SalesforceApplication` とデプロイ用の `ScratchOrgMetadataDeployer` は上表の対象外です。

## 取得対象

- retrieve 対象の指定がない場合は、`npm run sf:retrieve`を使い、Salesforce CLIに設定されているDefault Target Orgから`scripts/metadata/retrieve/retrieve.js`に定義したretrieve用manifestを順に取得する。
- 通常の一括retrieveではorg API呼び出しを追加せず、既存の責務別manifestを1回ずつ取得する。org全体のmetadata typeやcomponent一覧との棚卸しは、必要性と負荷を確認した別タスクとして扱う。
- `Translations` は同じretrieve要求に含めた関連メタデータの翻訳だけが返るため、`retrieve-translations.xml` 内で関連メタデータと同時に取得する。
- 対象 metadata type や名前が指定されている場合は、`manifest/package.xml`、作業対象 manifest、または `--metadata` で必要な範囲に絞って取得する。
- 既存 manifest に含まれない metadata が必要な場合は、`--metadata`、一時 manifest、または org から生成した manifest で追加取得する。
- retrieve 前に、対象 Salesforce 組織の alias、取得方法、既存ファイルへの上書き影響、権限系メタデータへの影響を確認する。
- 一括取得では、スクリプトが表示するdefault target orgのユーザー名、URL、種別を確認してから続行する。

## Git 管理対象

- 自動生成に見える差分や権限系の広い差分は、必要性を確認してから残す。
- Git 管理対象外の metadata でも、タスクに必要な場合は retrieve して参照してよい。編集や反映は依頼範囲に含まれる場合だけ行う。
- Git 管理対象にする metadata type は、原則として type 単位で扱う。個別ファイルを部分選別する場合は、Git の再現性が崩れない理由を確認する。
- 組織依存、権限、認証、通知、ユーザー参照、機密情報を含み得る metadata は、Git 管理や反映対象にする前に必要性を確認する。

### Profileの管理方針

- `force-app/main/default/profiles/`はGit管理対象とする。標準システム管理者プロファイルは権限最小化の対象から除き、権限セットへの移行作業で変更しない。
- その他のProfileは、変更可能な業務権限を持たない基本設定として管理する。追加の業務権限はPermission Setで付与し、標準Profileの固定権限やライセンス必須権限、API限定などの認証制限は維持する。
- アプリケーションは自作の`Salesforce`を表示し、デフォルトにする。標準システム管理者プロファイルでは`AdminToolkit`も表示する。その他のプロファイルでは従来どおり`Salesforce`だけを表示する。カスタムアプリを利用できないライセンスではこの設定を強制せず、プラットフォームが許可する設定を維持する。
- Metadata APIが変更不可と判定するタブ定義は、更新用のProfileソースへ含めない。設定の無効化を送信してもサーバーが維持した標準権限は、除外済みと扱わず実際の取得値を管理する。
- retrieveでは、非表示タブや無効化済み権限が省略されることがある。Git上の明示的な非表示・無効設定が消える差分は、単なる取得差分として承認せず、権限を再付与しないことを確認する。
- ProfileをGit管理していても、Scratch Org初期反映の対象へ自動追加しない。ライセンス・機能・参照先が組織ごとに異なるため、適用先に合わせた限定scopeで検証する。

## 取得後確認

Salesforce 組織から取得した値を正とし、取得結果をそのまま保持します。取得後の差分を消すために、取得済みファイルを Git 上の値やプレースホルダーで上書きしません。Git 管理に含めるべきでないメタデータは、ユーザーの明示指示に基づき、取得値を保持したまま `.gitignore` の対象にします。追跡済みの場合は、ローカルファイルを保持したまま Git の追跡を外します。

ignoreされているmetadataはGit差分に出ないことがあるため、必要に応じて対象ファイルやretrieve結果を個別に確認します。

`npm run sf:retrieve` は各manifestを`--wait 120 --json`で実行し、取得component数、source形式の取得ファイル数、Metadata APIの取得ファイル数、metadata type別のAPIファイル数、所要時間をmanifest単位で表示します。長時間のretrieveでは30秒ごとに経過時間を表示します。

Salesforce CLIのwarningとMetadata APIの取得warningは表示して後続manifestを取得します。取得warningがあるmanifestと、Metadata APIの取得ファイル数が1回の上限10,000件に達したmanifestは要確認として最後にまとめ、全manifest実行後に非0で終了します。未完了status、非0の終了状態、解析できない応答など、retrieveを継続できない失敗はそのmanifestで停止します。自動retryや確認目的の再retrieveは行いません。

各manifestは独立したretrieveとして順次ローカルファイルを更新します。一括トランザクションではないため、途中で失敗しても、それ以前に完了したmanifestの取得結果はローカルに残ります。失敗後は再実行前にGit差分を確認します。

広い manifest で retrieve すると、Salesforce CLI の結果表では `Changed` が多数表示されることがあります。コミット判断では、CLI の表示だけでなく Git の差分を基準にします。

### deploy と retrieve の往復で発生する差分

Metadata API は、deploy した XML を常に同じ表現で返すとは限りません。retrieve 後は、次のような意味を変えない差分が発生することがあります。

- 同じ要素が複数ある metadata の並び替え
- deploy 時に省略した既定値の明示
- ファイル末尾の改行の削除
- API version の更新で追加された設定項目の明示

たとえば標準オブジェクトの `actionOverrides` は、Metadata API が端末種別ごとの要素を再配置し、省略されていた `skipRecordTypeSelect` の既定値 `false` を補って返すことがあります。これは画面設定の変更ではなく、Salesforce 側のシリアライズ結果による差分です。

往復差分を確認するときは、要素の順序だけでなく、識別子と値の組み合わせを比較します。既定値の補完や順序変更だけであれば正規化差分として扱い、設定値、参照先、対象 metadata が変わっている場合は実際の組織差分として扱います。

retrieve 後の表現を安定して保持する Salesforce ソースは `.prettierignore` の対象にします。Visualforce ページを含め、formatter で整形すると次回の retrieve で同じ差分が再発するファイルは、取得結果を優先します。

空の SharingRules で Metadata API が末尾空行を保持する既知のファイルは、対象ファイルを限定した `.gitattributes` の whitespace 例外で許容します。広いパターンで末尾空行の検査を無効にしません。

## 作業報告

Git管理対象外のmetadataを扱った場合は、対象metadata、対象org、反映方法、Gitに残さない理由を報告します。
