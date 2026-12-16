/**
 * 外部クライアントアプリ認証管理画面
 */
public with sharing class ExternalClientAppManagerApiClient {

    // 標準認証APIの境界だけをテストで置き換える
    @TestVisible
    private static CredentialAccess credentialAccess = new CredentialAccess();

    /**
     * 外部クライアントアプリ認証管理画面
     */
    public virtual class CredentialAccess {

        /**
         * 本人の認証状態
         * @return 標準APIの認証状態
         */
        public virtual ConnectApi.CredentialAuthenticationStatus getStatus() {
            return ConnectApi.NamedCredentials.getCredential(
                    'ExternalClientAppManager',
                    'ExternalClientAppManagerUserPrincipal',
                    ConnectApi.CredentialPrincipalType.PerUserPrincipal
                )
                ?.authenticationStatus;
        }

        /**
         * 標準認証 URL
         * @return 現在組織の認証開始URL
         */
        public virtual String getUrl() {
            ConnectApi.OAuthCredentialAuthUrlInput input = new ConnectApi.OAuthCredentialAuthUrlInput();
            input.externalCredential = 'ExternalClientAppManager';
            input.principalType = ConnectApi.CredentialPrincipalType.PerUserPrincipal;
            input.returnUrl = '/lightning/n/ExternalClientAppManager';
            return ConnectApi.NamedCredentials.getOAuthCredentialAuthUrl(input)?.authenticationUrl;
        }

        /**
         * 本人の管理用資格情報の解除
         */
        public virtual void revoke() {
            ConnectApi.NamedCredentials.deleteCredential(
                'ExternalClientAppManager',
                'ExternalClientAppManagerUserPrincipal',
                ConnectApi.CredentialPrincipalType.PerUserPrincipal
            );
        }
    }

    /**
     * 管理対象アプリの検索と選択済み ID の照合
     * @param term ラベルまたはAPI名の検索語
     * @param appId 選択済みアプリのID。未選択時はnull
     * @return 加工前のアプリ一覧
     */
    public Map<String, Object> listApplications(String term, String appId) {
        String query = 'SELECT' +
            ' Id' +
            ',DeveloperName' +
            ',MasterLabel' +
            ',DistributionState ' +
            'FROM' +
            ' ExternalClientApplication'
            +
                ' WHERE' +
                ' DistributionState = \'Local\' ' +
                'AND' +
                ' DeveloperName != \'ExternalClientAppManager\'';
        // 更新時と再接続時は検索候補の表示範囲にかかわらず対象IDを照合
        if (String.isNotBlank(appId)) {
            query += ' AND' +
                ' Id = \'' + String.escapeSingleQuotes(appId) + '\'';
        } else if (String.isNotBlank(term)) {
            // 検索語の記号をSOQL構文やワイルドカードとして扱わない
            String pattern = '%' + String.escapeSingleQuotes(term.trim()).replace('%', '\\%').replace('_', '\\_') + '%';
            query += ' AND' +
                ' (MasterLabel LIKE \'' + pattern + '\' OR DeveloperName LIKE \'' + pattern + '\')';
        }
        query += ' ORDER BY DeveloperName ' +
            'LIMIT 200';
        return request(
            '/services/data/v68.0/tooling/query/?q=' + EncodingUtil.urlEncode(query, 'UTF-8'),
            'GET',
            null
        );
    }

    /**
     * 対象アプリのコンシューマー一覧
     * @param appId 所属確認済みのアプリID
     * @return 加工前のコンシューマー一覧
     */
    public Map<String, Object> readConsumers(String appId) {
        return request('/services/data/v68.0/apps/oauth/credentials/' + appId, 'GET', null);
    }

    /**
     * 管理用接続の認証状態と本人確認
     * @return 認証済み・未認証・確認不能の区分
     */
    public String getAuthenticationStatus() {
        try {
            // 保存状態ではなく自動更新後の実接続で本人性を確認
            verifyIdentity();
            return 'AUTHENTICATED';
        } catch (CalloutException error) {
            // 標準の自動更新後も明示的に拒否される接続だけを再認証へ案内
            if (new Set<String>{ 'HTTP 401', 'AUTHENTICATION_REQUIRED' }.contains(error.getMessage())) {
                return 'REQUIRED';
            }
            // 接続失敗時だけ未登録と通信・権限の問題を区別
            return credentialAccess.getStatus() == ConnectApi.CredentialAuthenticationStatus.NotConfigured
                ? 'REQUIRED'
                : 'UNAVAILABLE';
        }
    }

    /**
     * 標準 OAuth 認証 URL
     * @return 現在組織のHTTPS認証開始URL
     */
    public String getAuthenticationUrl() {
        // 同じ組織の認証開始先に限定
        String authenticationUrl = SalesforceApiProtocol.getOrganizationAuthenticationUrl(credentialAccess.getUrl());
        // 認証先を任意の外部ホストへ差し替えさせない
        if (authenticationUrl == null) {
            throw new CalloutException('認証開始URLを確認できません。');
        }
        return authenticationUrl;
    }

    /**
     * 本人の管理用接続の解除
     */
    public void revokeAuthentication() {
        // 接続設定や他ユーザーの資格情報を変更しない
        credentialAccess.revoke();
    }

    /**
     * 指定ログイン情報による API 呼び出し
     * @param path 固定の組織内APIパス
     * @param method GET、POST、PATCH、DELETE
     * @param body 秘密を含まない操作内容
     * @return JSONオブジェクト
     */
    public Map<String, Object> request(String path, String method, String body) {
        // パスと操作の検証を送信前に完了
        requireRequest(path, method);
        // 本人の資格情報をSalesforce側で付与
        HttpRequest request = new HttpRequest();
        // ローテーション対象と認証元を分離する専用接続を使用
        request.setEndpoint('callout:ExternalClientAppManager' + path);
        // 固定操作とJSON形式で送信
        request.setMethod(method);
        // JSON応答を明示
        request.setHeader('Accept', 'application/json');
        // 空の生成要求もJSONで統一
        request.setHeader('Content-Type', 'application/json');
        // 無応答時は更新要求を自動再送しない
        request.setTimeout(30000);
        // トークンや秘密の本文差し込みは使用しない
        if (body != null) {
            request.setBody(body);
        }
        // 応答本文と例外は公開入口で機密情報を除去
        HttpResponse response = new Http().send(request);
        // UserInfoが403で返す明示的なトークン失効だけを再認証へ分類
        if (
            path == '/services/oauth2/userinfo' &&
            response.getStatusCode() == 403 &&
            new Set<String>{ 'Bad_OAuth_Token', 'Missing_OAuth_Token' }.contains(response.getBody()?.trim())
        ) {
            throw new CalloutException('AUTHENTICATION_REQUIRED');
        }
        // APIの自由文を例外へ含めない
        if (response.getStatusCode() / 100 != 2) {
            throw new CalloutException('HTTP ' + response.getStatusCode());
        }
        // 更新成功でも本文がない場合は後続の状態確認で判定
        return parseResponse(response.getBody());
    }

    /**
     * 外部クライアントアプリAPIの応答解析
     * @param body HTTP応答本文
     * @return 外部クライアントアプリAPIの応答解析
     */
    private Map<String, Object> parseResponse(String body) {
        // 本文のない成功は呼び出し側の状態確認へ委ねる
        if (String.isBlank(body)) {
            return new Map<String, Object>();
        }
        try {
            Object value = JSON.deserializeUntyped(body);
            // nullや配列をオブジェクト応答として扱わない
            if (value instanceof Map<String, Object>) {
                return (Map<String, Object>) value;
            }
        } catch (JSONException error) {
            // JSON解析エラーの本文断片を公開しない
            throw new CalloutException('API応答の形式を確認できません。');
        }
        throw new CalloutException('API応答の形式を確認できません。');
    }

    /**
     * 接続先組織と実行ユーザーの照合
     */
    public void verifyIdentity() {
        // 期限切れ時に401を返すREST APIで標準トークン更新を先に実行
        request('/services/data/v68.0/', 'GET', null);
        // 更新後もPer User接続で別アカウントを選んだ場合は拒否
        Map<String, Object> identity = request('/services/oauth2/userinfo', 'GET', null);
        // 組織とユーザーの両方を検証
        if (
            !String.valueOf(UserInfo.getOrganizationId()).equals(identity.get('organization_id')) ||
            !String.valueOf(UserInfo.getUserId()).equals(identity.get('user_id'))
        ) {
            throw new CalloutException('API認証の組織またはユーザーが一致しません。');
        }
    }

    /**
     * アクセス拒否と通信エラーの表示
     * @param error API処理の例外
     * @return 秘密を含まない固定の案内
     */
    public static String getAccessFailureMessage(Exception error) {
        if (error.getMessage() == 'HTTP 403') {
            return 'REST APIからの資格情報へのアクセスが拒否されました。設定 → 外部クライアントアプリケーション → 設定で「REST APIを使用した外部クライアントアプリケーションのコンシューマーの秘密へのアクセスを許可」をオンにしてください。既にオンの場合は、External Client App DeveloperとView Client Secretの権限を確認してください。';
        }
        return '資格情報へのアクセスを確認できません。管理用API認証と接続先・管理権限を確認してください。';
    }

    /**
     * 操作要求の必須項目の検証
     * @param path APIのリクエストパス
     * @param method HTTPメソッド
     */
    private void requireRequest(String path, String method) {
        // 検索条件を除き、この機能が使用する固定のAPIパスと照合
        String resourcePath = path?.substringBefore('?');
        Boolean fixedPath = new Set<String>{
            '/services/data/v68.0/',
            '/services/oauth2/userinfo',
            '/services/data/v68.0/tooling/query/'
        }.contains(resourcePath);
        // 資格情報APIは固定ルート内のSalesforce IDだけを可変部分として許可
        Boolean credentialPath = resourcePath != null && Pattern.matches(
            '/services/data/v68[.]0/apps/oauth/credentials/0xI[a-zA-Z0-9]{12}([a-zA-Z0-9]{3})?'
                + '(/888[a-zA-Z0-9]{12}([a-zA-Z0-9]{3})?/staged(/0ug[a-zA-Z0-9]{12}([a-zA-Z0-9]{3})?)?)?',
            resourcePath
        );
        if (!fixedPath && !credentialPath) {
            throw new CalloutException('APIパスが不正です。');
        }
        // 管理操作に使うHTTPメソッドを限定
        if (!new Set<String>{ 'GET', 'POST', 'PATCH', 'DELETE' }.contains(method)) {
            throw new CalloutException('API操作が不正です。');
        }
    }
}