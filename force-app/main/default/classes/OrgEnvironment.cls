/**
 * 共通クラス: Salesforce 組織の環境判定
 */
public with sharing class OrgEnvironment {

    // 同一トランザクション内で Sandbox 判定を取得済みかどうか
    private static Boolean hasCachedIsSandbox = false;
    // 同一トランザクション内の重複問い合わせを避ける Sandbox 判定結果
    private static Boolean cachedIsSandbox = false;
    // テスト内で許可・拒否を個別に再現
    @TestVisible
    private static Boolean sandboxOverride;

    /**
     * Sandbox の判定
     *
     * Organization の Sandbox 区分は呼び出しユーザー権限に依存させずシステムモードで取得
     *
     * @return Sandbox の場合 true、それ以外の場合 false
     */
    public static Boolean isSandbox() {
        if (Test.isRunningTest() && sandboxOverride != null) {
            return sandboxOverride;
        }
        // 未取得の場合だけ現在組織の Sandbox 区分を問い合わせ
        if (!hasCachedIsSandbox) {
            // 判定に必要な組織情報を 1 件取得
            List<Organization> organizations = [
                SELECT
                     IsSandbox
                FROM
                    Organization
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            // 後続呼び出しで再利用する判定結果を保持
            cachedIsSandbox = organizations.size() == 1 && organizations[0].IsSandbox == true;
            hasCachedIsSandbox = true;
        }
        // 現在組織の Sandbox 判定結果を返却
        return cachedIsSandbox;
    }
}