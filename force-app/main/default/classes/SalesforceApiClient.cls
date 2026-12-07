/**
 * 共通クラス: Salesforce API 通信
 */
public with sharing class SalesforceApiClient {

    private static final String NAMED_CREDENTIAL = 'InternalSalesforceApi';
    private static final String API_VERSION = '68.0';
    private static final Integer REQUEST_TIMEOUT_MS = 30000;
    private static final Long REQUEST_BUDGET_MS = 100000;
    private static final Long DEADLINE = DateTime.now().getTime() + REQUEST_BUDGET_MS;

    // 標準認証APIへの接続境界だけをテストで置換
    @TestVisible
    private static CredentialAccess credentialAccess = new CredentialAccess();

    /**
     * 共通クラス: Salesforce API 通信
     */
    public virtual class CredentialAccess {
        /**
         * 保存済みの認証状態
         * @return 標準APIの認証状態
         */
        public virtual ConnectApi.CredentialAuthenticationStatus getStatus() {
            // 本人用Principal以外の資格情報を取得しない
            return ConnectApi.NamedCredentials.getCredential(
                NAMED_CREDENTIAL, 'InternalSalesforceApiUserPrincipal', ConnectApi.CredentialPrincipalType.PerUserPrincipal
            )?.authenticationStatus;
        }

        /**
         * 本人の OAuth 認証 URL
         * @return 標準APIが生成した認証開始URL
         */
        public virtual String getUrl() {
            // 認証先と戻り先を既存の組織内設定へ固定
            ConnectApi.OAuthCredentialAuthUrlInput input = new ConnectApi.OAuthCredentialAuthUrlInput();
            // 同一組織API用の既存設定を使用
            input.externalCredential = NAMED_CREDENTIAL;
            // 利用者本人の資格情報へ保存
            input.principalType = ConnectApi.CredentialPrincipalType.PerUserPrincipal;
            // 戻り先は固定した組織内パス
            input.returnUrl = '/lightning/n/ObjectExplorer';
            // 認証フローをSalesforce標準機能へ委譲
            return ConnectApi.NamedCredentials.getOAuthCredentialAuthUrl(input)?.authenticationUrl;
        }

        /**
         * 本人の資格情報の解除
         */
        public virtual void revoke() {
            // 設定本体や他ユーザーのPrincipalへ変更を加えない
            ConnectApi.NamedCredentials.deleteCredential(NAMED_CREDENTIAL, 'InternalSalesforceApiUserPrincipal', ConnectApi.CredentialPrincipalType.PerUserPrincipal);
        }
    }

    /**
     * ユーザー別の認証状態
     * @return 認証値を含まない標準の状態
     */
    public ConnectApi.CredentialAuthenticationStatus getAuthenticationStatus() {
        // 対象を固定し、別利用者や共有Principalの認証情報を要求しない
        ConnectApi.CredentialAuthenticationStatus status;
        try {
            status = credentialAccess.getStatus();
        } catch (Exception unavailable) {
            // 保存状態を取得できない場合も、同じ指定ログイン情報で接続先を照合
            status = null;
        }
        if (status != null && status != ConnectApi.CredentialAuthenticationStatus.Configured) {
            return status;
        }
        verifyOrganization();
        return ConnectApi.CredentialAuthenticationStatus.Configured;
    }

    /**
     * 標準 OAuth 認証 URL
     * @return プラットフォームが生成した認証開始URL
     */
    public String getAuthenticationUrl() {
        // 標準 API の例外は、応答本文を含まない通信エラーに変換
        try {
            // 標準APIの接続境界から本人用URLを取得
            String authenticationUrl = credentialAccess.getUrl();
            // 必須URLがない状態で認証フローを開始しない
            if (String.isBlank(authenticationUrl)) {
                throw new IntegrationException('API認証の開始URLを確認できませんでした。');
            }
            return authenticationUrl;
        } catch (Exception error) {
            // 接続設定や資格情報を含めない固定案内だけを返す
            throw new IntegrationException('API認証を開始できませんでした。接続設定と権限を管理者に確認してください。');
        }
    }

    /**
     * 本人の同一組織 API 資格情報の削除
     */
    public void revokeAuthentication() {
        // 設定本体や共有Principalではなく、実行ユーザーの保存済み資格情報を対象にする
        try {
            // ユーザーや接続先を画面入力で切り替えさせない
            credentialAccess.revoke();
        } catch (Exception error) {
            // 標準APIの例外本文やトークン情報を公開しない
            throw new IntegrationException('API認証の解除結果を確認できませんでした。画面を再読み込みして確認してください。');
        }
    }

    /**
     * 指定ログイン情報による API 呼び出し
     * @param path 固定APIパス
     * @param method GETまたはPATCH
     * @param body 認証情報を含まない更新内容
     * @return JSON応答、本文のない成功時は空Map
     */
    public Map<String, Object> request(String path, String method, String body) {
        requireRequest(path, method);
        // JSONの文字列値を認証用の差し込み式として解釈させない
        String jsonBody = body?.replace('{!', '\\u007b!');
        HttpResponse response = sendRequest('/services/data/v' + API_VERSION + '/' + path, method, jsonBody);
        if (response.getStatusCode() / 100 != 2) {
            IntegrationException failure = new IntegrationException(SalesforceApiProtocol.httpMessage(response));
            // 更新要求の明示的な拒否だけを、結果不明と区別
            if (method == 'PATCH' && new Set<Integer>{400, 401, 403, 404, 409, 422, 429}.contains(response.getStatusCode())) {
                throw new RejectedUpdateException(failure.getMessage());
            }
            throw failure;
        }
        // API 応答を JSON オブジェクトとして検証
        return new SalesforceApiProtocol.RecordReader().readResponse(response.getBody());
    }

    /**
     * 組織内の API パスと操作の検証
     * @param path APIバージョン以降の固定相対パス
     * @param method GETまたはPATCH
     */
    private void requireRequest(String path, String method) {
        // 検索語をパスの禁止文字として扱わず、利用中の照会ルートと完全一致で照合
        String resourcePath = path?.substringBefore('?');
        if (!new Set<String>{'query/', 'tooling/query/'}.contains(resourcePath)) {
            throw new IntegrationException('Salesforce APIの要求形式が不正です。');
        }
        if (!new Set<String>{'GET', 'PATCH'}.contains(method)) {
            throw new IntegrationException('Salesforce APIの要求形式が不正です。');
        }
    }

    /**
     * REST・SOAP 共通の HTTP 通信
     * @param path 固定APIパス
     * @param method HTTPメソッド
     * @param body 認証値を含まない本文テンプレート
     * @return HTTP応答
     */
    private HttpResponse sendRequest(String path, String method, String body) {
        HttpRequest request = new HttpRequest();
        // 組織ごとの認証情報は共通名の指定ログイン情報で管理
        request.setEndpoint('callout:' + NAMED_CREDENTIAL + path);
        request.setMethod(method);
        Boolean soap = path.startsWith('/services/Soap/');
        request.setHeader('Content-Type', soap ? 'text/xml; charset=UTF-8' : 'application/json');
        if (soap) {
            request.setHeader('SOAPAction', 'updateMetadata');
        }
        Long remaining = DEADLINE - DateTime.now().getTime();
        if (remaining <= 0) {
            throw new IntegrationException('[OE-API-BUDGET] API待ち時間の上限に達しました。最新状態を再取得してください。');
        }
        request.setTimeout(Math.min(REQUEST_TIMEOUT_MS, remaining.intValue()));
        request.setBody(body ?? '');
        try {
            return new Http().send(request);
        }
        catch (CalloutException error) {
            // 本文の判定と公開可能な理由の作成を純粋な変換へ委譲する
            throw new IntegrationException(SalesforceApiProtocol.connectionMessage(error.getMessage()));
        }
    }

    /**
     * 接続先組織の確認
     */
    public void verifyOrganization() {
        Map<String, Object> response = request('query/?q=SELECT+Id+FROM+Organization', 'GET', null);
        // 認証先の組織IDを応答検証へ渡す
        try {
            // 現在組織と認証先の識別子だけを比較する
            new SalesforceApiProtocol.RecordReader().requireQueryRecord(response, 'Id', String.valueOf(UserInfo.getOrganizationId()));
        } catch (IntegrationException error) {
            // 識別子不一致と応答不備を区別し、組織IDは公開しない
            if (error.getMessage().startsWith('[OE-API-ID-MISMATCH]')) {
                throw new IntegrationException('[OE-ORG-MISMATCH] API接続先がこのSalesforce組織と一致しません。');
            }
            throw new IntegrationException('[OE-ORG-RESPONSE] API接続先の組織情報を確認できませんでした。');
        }

    }

    /**
     * 共通クラス: Salesforce API 通信
     */
    public class IntegrationException extends Exception {}

    /**
     * 共通クラス: Salesforce API 通信
     */
    public class RejectedUpdateException extends Exception {}
    /**
     * 同一組織への Metadata API 更新要求
     * @param body 認証値を含まないSOAP本文テンプレート
     * @return 検証対象のHTTP応答
     */
    public HttpResponse sendMetadataUpdate(String body) {
        return sendRequest('/services/Soap/m/' + API_VERSION, 'POST', body);
    }
}