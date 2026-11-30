# Sandboxマスキング

## 機能の用途

管理者がスクラッチ組織または Sandbox で検証用のデータを用意するとき、対象項目をまとめて置換します。実行者には `LwcSandboxMasking` と、対象データの参照・更新権限が必要です。

## 対象メタデータ

`Salesforce` アプリの `SandboxMasking` タブが `sandboxMasking` LWC を表示します。`RunSandboxMasking` は実行用カスタム権限です。`OrgEnvironment.isSandbox()` は実行先組織を判定します。

| Apex                       | テスト                         |
| -------------------------- | ------------------------------ |
| `SandboxMaskingController` | `SandboxMaskingControllerTest` |
| `SandboxMaskingService`    | `SandboxMaskingServiceTest`    |
| `SandboxMaskingSelector`   | `SandboxMaskingSelectorTest`   |
| `SandboxMaskingWrapper`    | `SandboxMaskingWrapperTest`    |

## アクセスするデータ・項目

取引先・取引先責任者・リードの適用項目・置換方法を読み取り専用で表示します。取引先には個人取引先を含みます。件数はユーザーモードの `SELECT COUNT() FROM Account`、`SELECT COUNT() FROM Contact`、`SELECT COUNT() FROM Lead` で集計します。個人取引先有効組織では Contact に `WHERE IsPersonAccount = false` を付けます。

## 操作

1. 画面を開き、3対象の件数と固定ルールを確認します。置換方法はデータ型別に通常幅で2列表示します。
2. 「マスキングを実行」を一度押します。サーバーが固定ルールを適用し、全対象の終了時に実行者へ結果を通知します。

## エラー判定

組織・カスタム権限・項目・指定方法の検証に失敗するとジョブを受け付けません。対象件数が 0 のときは実行ボタンを無効にします。画面を離れても、受付済みのジョブは継続します。

## 処理詳細

初期表示で3対象の項目と件数を取得し、実行操作でバッチを登録します。取得中は操作を無効にし、再接続前の応答を破棄します。バッチは開始時に対象を取り直すため、確認後に追加されたレコードも対象になり得ます。項目の置換内容、集計方法、メールの範囲は[マスキングバッチ](../../apex/batches/sandbox-masking/index.md)を参照してください。

リードは姓をレコードID、入力済みの名を `****`、Street を `◯◯◯◯ ◯◯◯◯`、電話を `03` で始まる10桁の連番、対象メールを架空アドレスにします。会社名・市区町村・都道府県・郵便番号は保持します。標準の1回の受付で全対象を順に処理し、実行ユーザーへ送信するメールにオブジェクト別の成功・エラー件数と全体の確定件数を記載します。スコープ全体の失敗は未集計ブロックとして区別します。
