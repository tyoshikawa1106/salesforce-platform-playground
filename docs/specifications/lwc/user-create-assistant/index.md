# ユーザー作成アシスタント

## 機能の用途

Salesforce アプリと Admin Toolkit の［ユーザー作成アシスタント］タブから開く、新規ユーザーの作成画面です。コピー元の情報を見ながら入力し、そのユーザーに割り当てられた権限セットや権限セットグループを引き継げます。

［ユーザーを作成］ボタンは、コピー元と新規ユーザーの両列を横断する白いフッターの右端に表示します。

同じユーザーライセンス・ロール・プロファイルで新しい利用者を登録するときに使用します。既存ユーザーを置き換える場合は、元ユーザーの編集と無効化も同時に行えます。

### 権限・実行条件

[SalesforceApplicationUser](../../../../force-app/main/default/permissionsets/SalesforceApplicationUser.permissionset-meta.xml) がタブ表示を、[UserCreateAssistantAccess](../../../../force-app/main/default/permissionsets/UserCreateAssistantAccess.permissionset-meta.xml) がタブ表示と Apex の入口へのアクセスを付与します。画面を開くとき、コピー元を読み込むとき、保存するときに、Apex は実行者の実効権限を取得し、「設定・定義を参照」→「ユーザーの管理」→ User オブジェクトの参照 → 作成 → 編集の順に確認します。権限が不足するとフォームを閉じ、最初に不足した権限名を表示します。実効権限の取得に失敗した場合や結果が 0 件の場合は「実行ユーザーのシステム権限を取得できませんでした。」と表示します。権限セットとグループの割り当てには、実行者が組織ですでに持つ割り当て権限を使用します。サーバーでも固定項目と書き込み可能な項目を検証します。

## 対象メタデータ

| 実装                                                                                                                                                                                                                                                                                                 | 役割                                               |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------- |
| [画面](../../../../force-app/main/default/lwc/userCreateAssistant/userCreateAssistant.html)・[Controller](../../../../force-app/main/default/lwc/userCreateAssistant/userCreateAssistant.js)・[表示ロジック](../../../../force-app/main/default/lwc/userCreateAssistant/userCreateAssistantLogic.js) | コピー元選択、左右のフォーム、入力検証、保存       |
| [UserCreateAssistantController](../../../../force-app/main/default/classes/UserCreateAssistantController.cls)                                                                                                                                                                                        | 元ユーザーの変更、新規作成、権限割り当ての一括保存 |
| [UserCreateAssistantService](../../../../force-app/main/default/classes/UserCreateAssistantService.cls)・[Selector](../../../../force-app/main/default/classes/UserCreateAssistantSelector.cls)・[Wrapper](../../../../force-app/main/default/classes/UserCreateAssistantWrapper.cls)                | 表示項目、保存要求、ユーザー・割り当ての取得       |
| [タブ](../../../../force-app/main/default/tabs/UserCreateAssistant.tab-meta.xml)・[Salesforce アプリ](../../../../force-app/main/default/applications/Salesforce.app-meta.xml)・[Admin Toolkit](../../../../force-app/main/default/applications/AdminToolkit.app-meta.xml)                           | ナビゲーションからの起動                           |

[UserCreateAssistantFieldCatalog](../../../../force-app/main/default/classes/UserCreateAssistantFieldCatalog.cls) が項目定義と参照範囲を決定し、[UserCreateAssistantFieldInput](../../../../force-app/main/default/classes/UserCreateAssistantFieldInput.cls) が保存値の検証と型変換を担当します。

### 関連コンポーネント

対象ユーザーの検索に標準レコードピッカーを使用します。フォームでは入力型と選択肢を User の項目定義から決定し、参照先のオブジェクト情報をピッカーで取得できない場合はレコード ID を入力します。

### 対応するApexテスト

| テスト対象のApexクラス            | テストクラス                                                                                                              |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| `UserCreateAssistantController`   | [UserCreateAssistantControllerTest](../../../../force-app/main/default/classes/UserCreateAssistantControllerTest.cls)     |
| `UserCreateAssistantFieldCatalog` | [UserCreateAssistantFieldCatalogTest](../../../../force-app/main/default/classes/UserCreateAssistantFieldCatalogTest.cls) |
| `UserCreateAssistantFieldInput`   | [UserCreateAssistantFieldInputTest](../../../../force-app/main/default/classes/UserCreateAssistantFieldInputTest.cls)     |
| `UserCreateAssistantSaveErrors`   | [UserCreateAssistantSaveErrorsTest](../../../../force-app/main/default/classes/UserCreateAssistantSaveErrorsTest.cls)     |
| `UserCreateAssistantSelector`     | [UserCreateAssistantSelectorTest](../../../../force-app/main/default/classes/UserCreateAssistantSelectorTest.cls)         |
| `UserCreateAssistantService`      | [UserCreateAssistantServiceTest](../../../../force-app/main/default/classes/UserCreateAssistantServiceTest.cls)           |
| `UserCreateAssistantWrapper`      | [UserCreateAssistantWrapperTest](../../../../force-app/main/default/classes/UserCreateAssistantWrapperTest.cls)           |

## アクセスするデータ・項目

確認画面で［保存］を押すと User を作成します。作成後はページ見出しの直下に SLDS の成功通知を表示し、通知内のリンクから作成したユーザーを開けます。無効化を選んだ場合は元ユーザーの指定項目と有効状態を更新します。引き継ぎの対象は PermissionSetAssignment です。

### SOQLで参照するデータ

```sql
SELECT PermissionsViewSetup, PermissionsManageUsers
FROM UserPermissionAccess
WITH USER_MODE
LIMIT 1
```

```sql
SELECT Id
FROM Profile
WHERE UserType = 'Standard' OR (UserType = 'CsnOnly' AND UserLicense.LicenseDefinitionKey = 'CSN_User')
WITH USER_MODE
```

```sql
SELECT PermissionSetId, PermissionSetGroupId, ExpirationDate
FROM PermissionSetAssignment
WHERE AssigneeId = :userId AND IsActive = TRUE AND IsRevoked = FALSE AND (PermissionSetGroupId != NULL OR PermissionSet.IsOwnedByProfile = FALSE)
WITH USER_MODE
```

### クエリの組み立て

取得項目や検索条件を指定する実装は、[UserCreateAssistantSelector.cls](../../../../force-app/main/default/classes/UserCreateAssistantSelector.cls)で確認できます。

## 操作

- 地理位置情報は緯度と経度を個別の数値で表示・入力します。複数選択リストは選択済みの値を表示し、編集時は各パネルの横幅を使い、「選択可能」と「選択済み」の間で候補を移動します。
- 連動選択リストの候補は左右それぞれの制御項目に従います。コピー先に引き継げない選択値は「選択対象外」と表示し、選び直すか解除してから確認画面に進みます。確認中に候補が更新され、選択値が対象外になった場合もフォームに戻ります。
- 権限確認・取得・入力・保存のエラーは、画面見出し直下の共通の通知枠に表示します。
- リッチテキストは書式付きで表示・編集し、元の本文に含まれる画像もコピーします。保存前のファイルアップロードを防ぐため、ツールバーの画像・リンク挿入ボタンを非表示にします。
- 氏名・ユーザー名からコピー元を選びます。新規側の編集可能項目には、選択時点の元ユーザーの値を設定します。空欄にできる項目は、コピー元が空欄なら新規側にも空欄を引き継ぎます。ユーザーライセンス・ロール・プロファイルは両側とも参照専用です。
- ユーザー名、ニックネーム、一意設定のカスタム項目は、コピー元と新規側の値がどちらも空欄でなく一致する間、新規側の入力ボックスを黄色にし、欄の下に「コピー元と同じ値です」と表示します。コピー元を無効化する場合は、元側も編集可能な入力ボックスを黄色にし、「新規ユーザーと同じ値です」と表示します。左右どちらを編集しても一致しなくなれば両側の強調を解除します。無効化を取り消すと元の値で比較します。
- コピー元の無効化は初期状態でオフです。ログイン中の本人を選ぶと、無効化はオフのまま操作できず、本人をコピー元として新規ユーザーを作成できます。他のユーザーを選んで無効化をオンにすると元側の編集可能項目を変更できます。オフに戻すと元側の編集を取り消し、新規側の入力は保持します。
- 検索・読み込み・保存の対象は、取引先責任者に紐づかない標準ユーザーと社内の Chatter Free ユーザーです。External Identity と Chatter External のユーザーはコピー元にできません。取引先責任者 ID はフォームに表示しません。
- 代理承認者はユーザーまたはグループのレコード ID を指定できます。SAML 統合 ID はテキスト入力です。
- 「有効」を含むチェックボックス型の項目は、両側ともチェックボックスで表示します。新規側の「有効」はチェック済みの参照専用項目です。コピー元の状態にかかわらず、有効なユーザーを作成します。
- 暗号化項目は両側とも対象外です。Apex はコピー元の取得と保存に使用する項目一覧から除外し、保存要求で指定された場合も拒否します。
- 権限セットと権限セットグループの引き継ぎは、ともに初期状態でオンです。個別に解除できます。
- 「パスワードリセットメールを送信」はコピー元を選ぶたびにオンになります。確認画面の「新規ユーザー」欄に「送信する」または「送信しない」と表示します。オンの場合は、作成・権限割り当ての成功後に新規ユーザーへのリセット通知を要求します。

## エラー判定

- 作成前の確認画面は「コピー元ユーザー」「新規ユーザー」「権限の引き継ぎ」の順に表示します。両側に氏名・メール・ユーザー名を示し、作成後の状態は「有効」の読み取り専用チェックボックスで示します。新規側にはリセットメールの送信有無を表示します。［保存］、［キャンセル］、Esc で確認画面を閉じるとページ先頭に戻ります。利用権限の確認中、コピー元ユーザーの読み込み中、保存中は、見出しの直下に青いスピナーと通常の太さの本文を背景色なしで表示します。作成結果も同じ位置に表示します。キャンセルした場合は入力内容を保持します。
- 確認画面で保存を確定したとき、一致している一意項目があれば対象項目と理由を通知し、作成要求を止めます。エラーの概要はページ見出しの直下に表示し、通知へフォーカスを移します。エラー通知の上下には 1.5rem の余白を設けます。
- 編集可能な必須欄が空の場合は入力欄を黄色にし、「必須項目です。入力してください。」と表示します。確認画面を開く前に未入力の欄をコピー元・新規の区別と項目名で通知します。コピー元のその他の入力形式は変更した欄で検証し、新規側はすべての編集欄を検証します。
- 元ユーザーの更新、新規作成、権限割り当ては同じトランザクションで行います。どれかが失敗すると、元ユーザーの無効化を含めて取り消します。
- 確認画面の確定から保存要求を1回送ります。確認画面は項目ごとに行を分けて表示し、確定すると入力エラー、保存中、または保存結果を表示します。保存結果にユーザー ID がない場合、通信が切れた場合は、再実行前に設定のユーザー一覧で作成結果を確認するよう案内します。応答を待っている間は再送を防ぎ、その後に確定結果が届けば画面に反映します。保存失敗時は入力とチェック状態を保持します。権限割り当てでライセンスが不足した場合は、該当する引き継ぎをオフにして再試行できます。ユーザーライセンス自体の枠不足はユーザー作成時に通知します。
- ユーザー保存を Salesforce が拒否した場合は、失敗した操作、Salesforce が返した DML メッセージの原文とステータスコードを表示します。本文の `<BR>` は同じ理由の中で改行して表示します。権限割り当ての失敗も同じ形式で表示します。同じコードでも本文が異なる場合は、通知にそれぞれの理由を表示します。新規作成がライセンス枠不足で拒否された場合は、コピー元の更新後、ロールバック前に、実行者から見える同じ組織のユーザー名と照合します。使用中であれば重複も併記します。対象項目を特定できた場合は参照可能な表示ラベルを使います。未処理例外や汎用のサーバーエラーを受け取った場合は、再実行前に設定のユーザー一覧で作成結果を確認するよう案内します。
- コピー元の切り替え中は前の取得結果を無視します。保存中はフォームをロックし、二重送信を防ぎます。保存中のテキストエリアをクリックしても文字カーソルは表示されません。保存中に連動候補の取得が失敗しても、作成に成功した場合は成功結果だけを表示します。保存も失敗した場合はフォームを閉じ、保存と候補取得の両方のエラーを同じ通知に表示します。

## 処理詳細

1. コピー元を選択すると、現在の組織の User 項目定義と実行者の項目権限から表示項目を生成します。標準項目はユーザー編集画面の各行を左から右へ読んだ順に並べ、同画面にない項目は「その他の標準項目」にまとめます。カスタム項目は日本語の表示ラベル順に並べ、4 項目ごとに次の項目との間に区切り線を表示します。
2. コピー元と新規側を別々のボックスに並べ、各ボックス内の項目を2列に揃えます。住所は郵便番号、都道府県、市区郡、町名・番地、国の順です。スマートフォンの幅では項目を1列にします。狭い画面ではコピー元、新規側の順に縦に表示します。
3. 保存時に元ユーザーのプロファイルとロールを再取得します。無効化を選んだ場合は元側の変更を保存してから新規ユーザーを作成します。
4. 有効な直接割り当てとグループ割り当てのうち選んだ種類を、元の有効期限で付与します。グループはグループ単位で付与し、新規側にすでにある割り当てを重複登録しません。

### 制約・注意事項

- 元ユーザーのユーザー名を新規側で再利用する場合、元のユーザー名を変更し、組織の一意制約を満たす必要があります。組織の入力規則で変更が禁止されている場合は、新規側に別のユーザー名を入力します。
- 表示名の五十音順には日本語ロケールの照合順を使用します。漢字の表示ラベルに対する読み仮名の推定は行いません。
- 利用可能な項目・選択肢・ライセンス・ロールの条件は組織と実行ユーザーによって異なります。

### 既知の差異・確認事項

標準項目のグループと表示順は設定画面を参考にした画面定義です。Salesforce の設定画面に対する組織別のレイアウト変更をそのまま再現する構成ではありません。

### テストコード

[テストコードと確認内容](tests.md)
