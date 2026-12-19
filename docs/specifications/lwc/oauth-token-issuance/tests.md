# OAuthトークン発行のテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

認可操作ごとに要求と応答を対応付け、取得したトークンを読み取り専用で表示する。

---

## テストコード一覧

| テストコード                                                                                                                           | 確認内容                                                                                                                  |
| -------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| [oauthTokenIssuance.test.js](../../../../force-app/main/default/lwc/oauthTokenIssuance/__tests__/oauthTokenIssuance.test.js)           | 認可を始める前に API 接続先と現在のログインユーザーを確認できる。PKCE の準備をやり直すときは取得済みの API 接続先を使う。 |
| [oauthTokenIssuanceLogic.test.js](../../../../force-app/main/default/lwc/oauthTokenIssuance/__tests__/oauthTokenIssuanceLogic.test.js) | 認可操作ごとに独立した S256 の検証値 を生成する。スコープの指定を省き、公開用の PKCE 値を認可に渡す。                     |
| [OAuthTokenIssuanceControllerTest.cls](../../../../force-app/main/default/classes/OAuthTokenIssuanceControllerTest.cls)                | 公開メソッドの入力と応答                                                                                                  |
| [OAuthTokenIssuanceServiceTest.cls](../../../../force-app/main/default/classes/OAuthTokenIssuanceServiceTest.cls)                      | 業務処理の判定と実行結果                                                                                                  |
| [OAuthTokenIssuanceResultTest.cls](../../../../force-app/main/default/classes/OAuthTokenIssuanceResultTest.cls)                        | 認可結果の保持                                                                                                            |

---

## 主なテストケース

| 検証内容                                                                                                                                                                                                                                |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [画面の Jest](../../../../force-app/main/default/lwc/oauthTokenIssuance/__tests__/oauthTokenIssuance.test.js) と [認可処理の Jest](../../../../force-app/main/default/lwc/oauthTokenIssuance/__tests__/oauthTokenIssuanceLogic.test.js) |
| [Controller の Apex テスト](../../../../force-app/main/default/classes/OAuthTokenIssuanceControllerTest.cls) と [Service の Apex テスト](../../../../force-app/main/default/classes/OAuthTokenIssuanceServiceTest.cls)                  |
| [OAuthTokenIssuanceResultTest](../../../../force-app/main/default/classes/OAuthTokenIssuanceResultTest.cls) で発行前のトークン、接続情報、エラーはすべて未設定。                                                                        |
| 組織では両種別のアプリで、登録済みコールバックから未使用のコードを回収し、リフレッシュトークンを表示できることを確認する。                                                                                                              |

各トークンの値が読み取り専用欄に表示され、コピーボタンがないことを確認する。
