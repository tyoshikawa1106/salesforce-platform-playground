# 取引先一括削除バッチ

## 機能の用途

開発環境で、実行ユーザーが参照できる法人・個人取引先を2000件単位で通常削除し、成功件数と失敗件数を実行者へメール通知します。

Scratch Org、Developer Edition、Sandboxの検証用取引先を整理します。

## 対象メタデータ

### Apexコードと対応テスト

| Apex本体                                                                                                   | 役割                                                                             | 対応するテストクラス                                                                                               |
| ---------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| [AccountDeleteBatch](../../../../../force-app/main/default/classes/AccountDeleteBatch.cls)                 | 分割実行、削除DML、`Database.Stateful`による集計状態の保持                       | [AccountDeleteBatchTest](../../../../../force-app/main/default/classes/AccountDeleteBatchTest.cls)                 |
| [AccountDeleteBatchService](../../../../../force-app/main/default/classes/AccountDeleteBatchService.cls)   | 環境・権限判定、削除結果の集計、メール通知                                       | [AccountDeleteBatchServiceTest](../../../../../force-app/main/default/classes/AccountDeleteBatchServiceTest.cls)   |
| [AccountDeleteBatchSelector](../../../../../force-app/main/default/classes/AccountDeleteBatchSelector.cls) | Accountと標準`AsyncApexJob`の検索                                                | [AccountDeleteBatchSelectorTest](../../../../../force-app/main/default/classes/AccountDeleteBatchSelectorTest.cls) |
| [AccountDeleteBatchWrapper](../../../../../force-app/main/default/classes/AccountDeleteBatchWrapper.cls)   | 成功・失敗件数、コード別の件数と中止コード、実行可否のエラーメッセージの受け渡し | [AccountDeleteBatchWrapperTest](../../../../../force-app/main/default/classes/AccountDeleteBatchWrapperTest.cls)   |
| [OrgEnvironment](../../../../../force-app/main/default/classes/OrgEnvironment.cls)                         | 組織種別の判定                                                                   | [OrgEnvironmentTest](../../../../../force-app/main/default/classes/OrgEnvironmentTest.cls)                         |

- `RunAccountDelete` CustomPermission、`AccountDeleteAccess` PermissionSet: 機能利用権限

カスタムオブジェクトへの実行履歴保存は行いません。画面側のクラス構成は[画面仕様](../../../lwc/account-delete/index.md)を参照してください。

### 関連コンポーネント

- [取引先一括削除画面](../../../lwc/account-delete/index.md)

## アクセスするデータ・項目

Accountを通常削除します。ごみ箱の完全削除は行いません。メールには確定済み成功・失敗件数、ジョブID、エラーコード別の件数と、実行可能な環境、必要な権限、削除対象の範囲、削除時の権限適用、通常削除であることを記載します。宛先は実行ユーザーのUser IDです。バッチ開始後に対象が0件でも通知します。

画面に表示する標準ジョブの完了は、全Accountの削除成功を意味しません。個別の削除結果はメールで確認します。

### 削除対象の取得

対象取得が許可された場合に、実行ユーザーが参照できる取引先を取得します。

```sql
SELECT Id FROM Account
```

取得処理は[AccountDeleteBatchSelector.cls](../../../../../force-app/main/default/classes/AccountDeleteBatchSelector.cls)を参照してください。

## 起動条件・入力

画面で削除を確定すると、`AccountDeleteController`が`Database.executeBatch(new AccountDeleteBatch(), 2000)`を呼び出します。スコープサイズは2000件です。対象条件や通知先を外部入力から受け取りません。

### 権限・実行条件

`OrgEnvironment`による開発環境判定と、`RunAccountDelete`、Accountの参照・削除権限を必須にします。専用権限セットはAccountの参照・編集・削除権限を付与します。レコード単位の権限はUSER_MODEで適用します。

## エラー判定

削除結果が失敗のAccountを失敗一件とします。複数のエラーがあっても重複計上しません。未処理例外が発生したscopeの件数は推測せず、`AsyncApexJob.NumberOfErrors`にエラーがあれば理由コード`JOB_NOT_FULLY_PROCESSED`をメールに含めます。他の完了済みscopeの結果は維持されます。

executeの権限確認で拒否された場合は削除を行わず、`scope.size()`を失敗件数へ加算します。startでの開始拒否は対象取得前のため件数を推測せず、拒否理由を通知します。未処理例外は捕捉して成功扱いにせず、Salesforceのトランザクションロールバックに委ねます。

ジョブの検索結果はリストのままBatchServiceへ渡します。nullまたは空の場合は先頭要素を参照せず通知不可を返します。BatchServiceはメール送信の受付結果を返し、例外の捕捉・変換を行いません。受付結果が失敗の場合はBatchのfinishで例外として扱い、想定外の送信例外はそのまま伝播させます。いずれも標準ジョブのエラーとして扱います。完了済みexecuteの削除は戻りません。メールの自動再送や永続的な件数保存は行いません。

## 処理詳細

1. 画面のControllerで環境、機能利用権限、Accountの参照・削除権限を確認します。
2. 組織内の取引先をID昇順で1件選び、`FOR UPDATE`でロックして受付を直列化します。取引先がない場合は行ロックを省略し、選択した行がロック前に消えた場合は登録しません。`AsyncApexJob`に同機能の実行中ジョブがあれば受付を拒否します。
3. `Database.executeBatch(..., 2000)`で起動します。
4. `start`でも環境と権限を確認し、自身以外の実行中の同機能ジョブがあれば空のカーソルを返します。開始できる場合は`USER_MODE`のQueryLocatorで参照可能なAccountを取得します。
5. `execute`ごとにBatchServiceで環境と権限を再確認し、拒否時は失敗件数・理由・`errorMessage`を設定したWrapperを返します。Batchは`errorMessage`があれば終了し、実行可能な場合にBatch内で`Database.delete(..., false, AccessLevel.USER_MODE)`を実行します。削除結果と現在のWrapperをBatchServiceへ渡し、1回の走査で集計した新しいWrapperを戻り値として受け取ります。ServiceではDMLを実行しません。
6. Batch自身のフィールドに成功・失敗件数とエラーコード別の件数を持つWrapperを保持し、`Database.Stateful`でトランザクション間に引き継ぎます。ServiceとSelectorは状態を保持せず、引数と戻り値で受け渡します。
7. `finish`からServiceにジョブ情報とBatchの集計値を引数で渡して通知します。ジョブの`Completed`への遷移を待つ追加非同期処理は登録しません。

個人取引先も同じAccountとして削除します。対応Contactの連動削除は標準動作に任せ、件数はAccount単位で集計します。依存レコードの先行削除や削除制限の回避は行いません。

### 制約・注意事項

- 受付時のロックはジョブ登録のトランザクションが終わるまで保持します。ロック中はその取引先への更新が待機する場合があります。取引先がない場合、画面外から直接起動した場合、先頭行が入れ替わる場合に備え、バッチ開始時にも重複を確認します。
- 開始失敗や手動中断でfinishが呼ばれない場合、完了メールは送信しません。標準Apexジョブで状態を確認します。
- 履歴を永続保存しないため、メール送信失敗後に確定件数を画面から復元できません。
- トリガーやFlowの連動処理によって2000件scopeが制限超過になる場合があります。自動再試行やscope縮小は行いません。
- 開始時の検索対象に含まれない新規Accountは次回の対象です。

### 既知の差異・確認事項

Issue #772の履歴保存・履歴ベースの排他・補完処理は採用していません。複数scopeの実動作、実メール到達、Chromeでの削除操作は別途検証が必要です。

メールは「【集計結果】」「【実行条件】」「【エラーコード別の件数】」の順に構成します。取引先名・取引先ID・DMLメッセージは集計に保持せず、通知にも含めません。失敗した取引先ごとに同じコードを一度だけ数え、全スコープの合計をコード順に表示します。異なるコードが複数あると、コード別の件数の合計が失敗件数を超えることがあります。

実行時の拒否は `EXECUTION_BLOCKED` に対象件数を加算します。開始拒否（`START_BLOCKED`）と未処理例外（`JOB_NOT_FULLY_PROCESSED`）は件数を推測せずコードだけを表示します。

### テストコードと確認内容

[テストコードと確認内容](tests.md)
