# Salesforce の自動プロセスユーザー（Automated Process）

調査日：2026年12月3日

`Automated Process` は、Salesforce が一部のバックグラウンド処理を実行するときに使うシステムユーザーです。たとえば、プラットフォームイベントを人が発行しても、既定設定の購読 Apex トリガーは別のトランザクションで動きます。そのトリガーが作成したレコードには、自動プロセスユーザーが作成者として記録されます。[Salesforce 開発者ガイド：プラットフォームイベントの Apex トリガー](https://developer.salesforce.com/docs/platform/platform-events/guide/platform-events-subscribe-apex.html)

## 管理者権限とロール

**自動プロセスユーザーに、標準の「システム管理者」と同じ権限が一律に付くわけではありません。** Salesforce は、このユーザーがアクセスできるオブジェクトや機能に制限があると明記しています。監査項目に表示される実行者名だけでは、その処理が読み書きできるデータの範囲は判断できません。[Salesforce Apex リファレンス：自動プロセスユーザーのアクセス制限](https://developer.salesforce.com/docs/platform/apex-ref/references/apex-ref/apex-interface-system-sandboxpostcopy.html)

| 確認したいこと | 判断に使う情報 |
| --- | --- |
| 誰が実行したか | Apex では `UserInfo.getUserId()` が現在の実行者を、`UserInfo.getUserType()` がユーザー種別を返す。自動プロセスの種別は `AutomatedProcess`。 |
| ロールは何か | `User.UserRoleId` でロール階層上の割り当てを確認する。調査した Developer Edition 組織では、この種別のユーザーはすべてロール未割り当てだった。 |
| どのプロファイルか | 同じ組織では `ProfileId` に値があり、関連項目の `Profile.Name` は取得結果で空だった。この結果からプロファイル名や個別の権限は特定できない。 |
| Apex でどのデータを扱えるか | ユーザーモードのデータ操作では実行者のオブジェクト権限・項目権限・レコード共有を適用する。システムモードではオブジェクト権限・項目権限のチェックを省き、レコード共有はクラスの共有宣言に従う。 |

`without sharing` はレコード共有の適用範囲を指定する宣言です。これを指定しても、実行ユーザー、プロファイル、ロールは変わりません。[Salesforce Apex リファレンス：AccessLevel](https://developer.salesforce.com/docs/platform/apex-ref/references/apex-ref/apex-class-system-accesslevel.html)

## どの自動処理で使われるか

| 処理 | 実行ユーザーの決まり方 |
| --- | --- |
| プラットフォームイベントを購読する Apex トリガー | 既定は自動プロセスユーザー。`PlatformEventSubscriberConfig` で購読側の実行ユーザーを指定できる。発行者と購読側の実行者は別々に確認する。[Salesforce 開発者ガイド](https://developer.salesforce.com/docs/platform/platform-events/guide/platform-events-subscribe-apex.html) |
| スケジュールトリガーフロー | フローの API バージョンが 52.0 以前なら自動プロセスユーザー。53.0 以降は［プロセスの自動化設定］の［デフォルトのワークフローユーザー］を確認する。[Salesforce ヘルプ](https://help.salesforce.com/s/articleView?id=002471425&language=en_US&type=1) |

## 組織で確認する方法

ユーザー種別に該当するレコードとロールの割り当ては、ユーザーを参照できるアカウントで次の SOQL を実行すると確認できます。`UserRoleId` が `null` なら、そのユーザーのロールは未割り当てです。調査した組織では同じ種別に複数のレコードが該当したため、特定の更新の実行者を調べるときは、更新レコードの `LastModifiedById` と照合します。

```sql
SELECT Id, UserType, UserRoleId, ProfileId
FROM User
WHERE UserType = 'AutomatedProcess'
```

プラットフォームイベントの購読トリガーを調査する場合は、［設定］→［デバッグログ］→［新規］で、追跡対象の種別に［自動プロセス］を選び、取得期間とデバッグレベルを指定します。購読側の実行ユーザーを変更している場合は、そのユーザーを追跡します。[Salesforce 開発者ガイド：イベント購読のデバッグログ](https://developer.salesforce.com/docs/platform/platform-events/guide/platform-events-subscribe-debug.html)
