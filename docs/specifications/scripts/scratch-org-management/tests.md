# Scratch Org管理スクリプトのテストコード

[機能仕様に戻る](index.md)

## 確認する振る舞い

Scratch Org の準備から各工程の実行まで、対象の取り違えや失敗後の続行を防ぐ。

---

## テストコード一覧

| テストコード                                                                                      | 確認内容                                                                                                                                                                                                                              |
| ------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [command.node.js](../../../../scripts/scratch-org/test/command.node.js)                           | 引数なしの場合は既定aliasで処理を実行する。--aliasで指定したaliasを実処理へ渡す。                                                                                                                                                     |
| [context.node.js](../../../../scripts/scratch-org/test/context.node.js)                           | リポジトリルートとScratch Org設定の参照先を解決できる。反映実行者の権限セットはポリシー反映に必要な権限だけを含む。                                                                                                                   |
| [external-client-apps.node.js](../../../../scripts/scratch-org/test/external-client-apps.node.js) | Scratch Orgでない対象には変換・反映・OAuthログイン情報の登録を実行しない。全Client Credentials Flowを管理者へ置換し、ファイル名やアプリ名を固定しない。<br>事前承認は機能別の権限セットに置換し、複数指定と未定義時の停止を確認する。 |
| [manifest.node.js](../../../../scripts/scratch-org/test/manifest.node.js)                         | 再構築manifestの全metadata typeに検証方針がありmemberが固定されている。CustomApplicationのユーザー作成sourceと、CustomLabelの全fullNameをそれぞれmanifestのmemberと双方向に照合する。                                                 |
| [setup.node.js](../../../../scripts/scratch-org/test/setup.node.js)                               | 作成結果のusernameで後続のScratch Org準備手順を順番に実行する。準備手順が失敗した場合は後続処理を実行しない。                                                                                                                         |
| [steps.node.js](../../../../scripts/scratch-org/test/steps.node.js)                               | Scratch Orgを設定ファイルの内容で作成する。Scratch Orgの実行者に反映権限を用意してからmanifestをNoTestRunで反映する。                                                                                                                 |

---

## 主なテストケース

| 項目       | 内容                                                                 |
| ---------- | -------------------------------------------------------------------- |
| 単体テスト | `scripts/scratch-org/test/*.node.js`                                 |
| 入力       | alias、help、Salesforce CLI 引数、設定参照                           |
| 実行       | ステップ順、例外、失敗時の停止                                       |
| 反映       | 権限の範囲、権限準備から manifest 反映までの順序と各段階の失敗時停止 |
| 整合性     | 再構築 manifest と Git 管理ソースを照合                              |

```sh
node --test scripts/scratch-org/test/*.node.js
```
