# ユーザーロケール更新

## 機能の用途

| 項目       | 内容                                                                            |
| ---------- | ------------------------------------------------------------------------------- |
| 表示名     | Lightning ホームのカードと Lightning アプリケーションビルダーでは「言語・地域」 |
| 対象       | ログインユーザーの表示言語と地域（日付・数値の形式）をホームで確認・変更        |
| 言語の選択 | 日本語と英語を先頭に表示。言語変更時に地域の初期値を設定                        |

### 権限・実行条件

| 項目       | 内容                                                                                                          |
| ---------- | ------------------------------------------------------------------------------------------------------------- |
| 権限セット | `UserLocaleSettingsAccess` は `UserLocaleSettingsController` のアクセスのみ付与。ユーザー管理権限は追加しない |
| 実行権限   | `with sharing`、`WITH USER_MODE`、`AccessLevel.USER_MODE` を適用                                              |
| 編集可否   | Describe で User と対象 2 項目の更新権限を確認。不足時は編集不可。保存時も再確認                              |
| ホーム     | 既存の `HomeFlexiPage` に配置                                                                                 |

---

## 対象メタデータ

| 補助 LWC                                                                                              | 役割                                     |
| ----------------------------------------------------------------------------------------------------- | ---------------------------------------- |
| [salesforceApiUtils](../../../../force-app/main/default/lwc/salesforceApiUtils/salesforceApiUtils.js) | API 応答や入力エラーを画面の通知用に整形 |

| 実装・設定                                                                                                                    | 役割                                                       |
| ----------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------- |
| [userLocaleSettings.js](../../../../force-app/main/default/lwc/userLocaleSettings/userLocaleSettings.js)                      | 取得・編集・保存・再読み込みと画面状態の制御               |
| [userLocaleSettingsLogic.js](../../../../force-app/main/default/lwc/userLocaleSettings/userLocaleSettingsLogic.js)            | 候補の表示順、言語から地域への対応、表示値と保存要求の生成 |
| [userLocaleSettings.html](../../../../force-app/main/default/lwc/userLocaleSettings/userLocaleSettings.html)                  | 参照・編集・失敗時の表示                                   |
| [userLocaleSettings.js-meta.xml](../../../../force-app/main/default/lwc/userLocaleSettings/userLocaleSettings.js-meta.xml)    | Lightningホームへの公開                                    |
| [UserLocaleSettingsController](../../../../force-app/main/default/classes/UserLocaleSettingsController.cls)                   | 公開API、取得・検証の順序、本人設定のDML                   |
| [UserLocaleSettingsService](../../../../force-app/main/default/classes/UserLocaleSettingsService.cls)                         | 選択肢、権限・入力検証、更新レコードの生成                 |
| [UserLocaleSettingsSelector](../../../../force-app/main/default/classes/UserLocaleSettingsSelector.cls)                       | 本人の設定取得                                             |
| [UserLocaleSettingsWrapper](../../../../force-app/main/default/classes/UserLocaleSettingsWrapper.cls)                         | 現在値、選択肢、編集可否、処理結果                         |
| [UserLocaleSettingsAccess](../../../../force-app/main/default/permissionsets/UserLocaleSettingsAccess.permissionset-meta.xml) | 公開Controllerへのアクセス                                 |
| [HomeFlexiPage](../../../../force-app/main/default/flexipages/HomeFlexiPage.flexipage-meta.xml)                               | ホームのsidebar領域でアシスタントの直後に配置              |

### 関連コンポーネント

| 構成要素                                                             |
| -------------------------------------------------------------------- |
| Salesforce標準のUser、Lightningホーム、Lightning基本コンポーネント。 |
| [LWC機能仕様一覧](../index.md)。                                     |

### 対応するApexテスト

| テスト対象のApexクラス         | テストクラス                                                                                                        |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------- |
| `UserLocaleSettingsController` | [UserLocaleSettingsControllerTest](../../../../force-app/main/default/classes/UserLocaleSettingsControllerTest.cls) |
| `UserLocaleSettingsSelector`   | [UserLocaleSettingsSelectorTest](../../../../force-app/main/default/classes/UserLocaleSettingsSelectorTest.cls)     |
| `UserLocaleSettingsService`    | [UserLocaleSettingsServiceTest](../../../../force-app/main/default/classes/UserLocaleSettingsServiceTest.cls)       |
| `UserLocaleSettingsWrapper`    | [UserLocaleSettingsWrapperTest](../../../../force-app/main/default/classes/UserLocaleSettingsWrapperTest.cls)       |

---

## アクセスするデータ・項目

| 対象データと操作範囲                                                       |
| -------------------------------------------------------------------------- |
| 更新対象は本人の`User.LanguageLocaleKey`と`User.LocaleSidKey`。            |
| タイムゾーン、通貨、メール文字コード、他ユーザーの設定は更新しない。       |
| 参照時は現在値の表示名を出し、候補から外れた値もコードを表示して保持する。 |

### SOQLで参照するデータ

```sql
SELECT Id, LanguageLocaleKey, LocaleSidKey
FROM User
WHERE Id = :currentUserId
WITH USER_MODE
LIMIT 1
```

---

## 操作

| 操作と結果                                                                            |
| ------------------------------------------------------------------------------------- |
| 編集、言語・地域の選択、保存、キャンセル、取得失敗後の再読み込み。                    |
| 言語と地域の候補はUser項目のDescribe結果のうち有効な値。                              |
| 保存処理の入力は言語コードと地域コードだけ。ユーザーIDや更新用SObjectは受け取らない。 |

---

## エラー判定

| 判定と動作                                                                                                                               |
| ---------------------------------------------------------------------------------------------------------------------------------------- |
| 取得失敗はエラーと再読み込みボタンを表示し、編集を禁止する。                                                                             |
| 不正な候補・未入力・権限不足は更新前に拒否する。                                                                                         |
| 保存失敗は同じカード内に表示し、編集内容を保持して再試行できる。                                                                         |
| 言語と地域の保存時に複数の理由が返った場合は、入力値を保持して各理由を一覧表示する。内部例外の本文・スタックトレースを表示・記録しない。 |
| 保存成功後の再読み込みだけが失敗した場合は、保存済みであることと手動再読み込みの案内を表示。                                             |

---

## 処理詳細

| 手順 | 操作・確認内容                                                                                                                                                |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1    | 接続時に`getSettings`で本人の最新設定を取得し、参照表示する。取得応答のクライアントキャッシュは使用しない。                                                   |
| 2    | 編集時に保存値を編集用の値へコピーする。現在の言語と地域の組み合わせは変更しない。                                                                            |
| 3    | 言語を変更するとLogicの対応表、地域コードとの完全一致、一意な同言語の地域候補の順に初期値を決める。候補が決まらない場合は地域を未選択にし、明示選択を求める。 |
| 4    | 地域は候補全体から個別に選択できる。言語と地域の組み合わせを保存時の制約にはしない。同じ言語の変更通知では手動選択した地域を保持する。                        |
| 5    | 保存時は画面とサーバーの両方で候補を検証する。サーバーで更新対象をログインユーザーに固定し、言語・地域を同時に更新する。                                      |
| 6    | 保存成功後に参照表示へ戻し、標準画面へ反映するためページを再読み込みする。                                                                                    |
| 7    | キャンセル時は編集値を破棄する。保存中はキャンセル・入力・再保存を禁止する。                                                                                  |

日本語と英語を優先し、ほかの言語は表示名順に並べる。言語から地域への初期値は`userLocaleSettingsLogic.js`を正とし、有効な地域候補に存在する場合だけ設定する。

### 状態遷移

| 項目   | 内容                                                                                                                                                                                                                                                           |
| ------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 取得中 | 取得中は編集不可。<br>取得成功後は参照から編集へ進み、保存失敗では入力値を保持した編集状態、保存成功またはキャンセルでは参照状態になる。<br>切断後の古い応答は採用せず、再接続時は現在値を取得し直す。<br>切断前にサーバーへ送信された保存自体は取り消さない。 |
| 保存中 | 保存中に同じコンポーネントが再接続された場合は、保存の成功・拒否・通信失敗の応答を待ってから現在値を取得。<br>待機中は編集を禁止し、再接続を繰り返しても最新の接続だけが取得を開始する。<br>切断前の保存応答によるページの再読み込みは行わない。               |
| 保存後 | 本人の設定を保存できない場合は、Salesforce が返した各 DML メッセージの原文、ステータスコード、参照可能な対象項目を表示。                                                                                                                                       |

### 制約・注意事項

| 制約・注意点                                                                                                                            |
| --------------------------------------------------------------------------------------------------------------------------------------- |
| 画面の固定ラベルと案内は日本語。選択肢の表示名はSalesforceの返却値を使用。                                                              |
| 組織で有効な言語だけを選べる。この機能は組織の言語設定を変更しない。                                                                    |
| 言語と地域の対応はこの画面の初期値補完。標準個人設定などからの更新に同じ対応を強制しない。                                              |
| 保存は本人の2項目を同時に上書きする。別画面で同時に変更した場合の競合検知は行わない。                                                   |
| Apex Controllerの想定外例外の捕捉経路は、通常の管理者テストで再現できる障害を前提にしていない。カバレッジのための本体分岐は追加しない。 |

### 既知の差異・確認事項

差異なし。[Issue #956](https://github.com/tyoshikawa1106/salesforce-platform-playground/issues/956) と照合し、ログインユーザー本人の言語・地域の編集と保存後の再読み込みを確認した。

| 項目       | 内容                                                                                       |
| ---------- | ------------------------------------------------------------------------------------------ |
| 管理者以外 | 管理者以外のプロファイル・ライセンスによる自己更新の可否は、対象利用者の権限で確認が必要。 |

### テストコード

[テストコードと確認内容](tests.md)
