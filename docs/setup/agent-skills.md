# AI エージェントスキル

リポジトリに含まれる Salesforce スキルの参照先と利用条件を示す。

## forcedotcom/sf-skills

| 項目       | 内容                                                                                        |
| ---------- | ------------------------------------------------------------------------------------------- |
| 配布元     | [forcedotcom/sf-skills](https://github.com/forcedotcom/sf-skills)                           |
| 用途       | Apex、Apex テスト、Flow、SOQL、オブジェクト、項目、権限セット、入力規則、デプロイの参考情報 |
| 導入       | Git 管理済み。リポジトリ取得後の追加インストールは不要。                                    |
| 本体       | `.agents/skills/` の各スキルの `SKILL.md`                                                   |
| 取得記録   | `skills-lock.json`                                                                          |
| 更新・削除 | [Salesforce Agent Skills のメンテナンス](../development/agent-skills-maintenance.md)        |

---

## 参照時の扱い

スキルの選定、規定の優先順位、実行権限、原本の管理は [AGENTS.md の外部 Skills の扱い](../../AGENTS.md#外部skillsの扱い)に従う。

| 項目       | ルール                                             |
| ---------- | -------------------------------------------------- |
| 外部取得物 | スキル本体と取得記録は整形・文書検証で変更しない。 |
