/**
 * OAuth トークン発行画面
 */
public with sharing class OAuthTokenIssuanceController {

    private static final OAuthTokenIssuanceService SERVICE = new OAuthTokenIssuanceService();

    /**
     * 現在の組織の認可先オリジン
     * @return この組織の My Domain オリジン
     */
    @AuraEnabled
    public static String getAuthorizationOrigin() {
        // 認可先をトークン交換先と同じ組織に統一
        String origin = Url.getOrgDomainUrl().toExternalForm();
        // 画面の認可リクエスト組み立てに利用
        return origin;
    }

    /**
     * 認可コードのトークン交換
     * @param authorization 認可開始時のクライアント、コールバック、コードと PKCE 検証値、必要な場合はシークレット
     * @return 応答に含まれるトークンと関連情報または失敗理由
     */
    @AuraEnabled
    public static OAuthTokenIssuanceResult exchangeCode(Map<String, String> authorization) {
        OAuthTokenIssuanceResult wrapper;
        try {
            // 一度限りのコードをこの組織のトークンエンドポイントへ渡す
            wrapper = SERVICE.exchangeCode(authorization);
        } catch (CalloutException e) {
            // 送信先や認証情報を含む可能性がある例外の詳細は公開しない
            wrapper = new OAuthTokenIssuanceResult();
            wrapper.errorMessage = 'トークン交換先に接続できませんでした。組織の通信許可を確認してください。';
        } catch (JSONException e) {
            // 解析できない応答本文を利用者に露出しない
            wrapper = new OAuthTokenIssuanceResult();
            wrapper.errorMessage = 'トークン交換で有効な応答を受け取れませんでした。';
        }
        return wrapper;
    }
}