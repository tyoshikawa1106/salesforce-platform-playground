/**
 * 組織エクスプローラー画面
 */
@IsTest
private with sharing class OrgExplorerCursorCodecTest {
    private static OrgExplorerService service = new OrgExplorerService();

    private static OrgExplorerCursorCodec codec = new OrgExplorerCursorCodec();
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * カーソルの期限・用途・閲覧者・発行状態を照合
     */
    @IsTest
    static void testMatches() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 期限と用途が一致する継続位置だけを受け入れる
            // 継続値の期限・利用者・目的を毎回照合
            OrgExplorerCursorCodec.Cursor expected = new OrgExplorerCursorCodec.Cursor();
            expected.purpose = 'PAGE';
            OrgExplorerCursorCodec.Cursor issuedActual = new OrgExplorerCursorCodec.Cursor();
            issuedActual.purpose = 'PAGE';
            issuedActual.viewerId = testAdminUser.Id;

            Boolean issuedValid = codec.matches(codec.decode(codec.encode(issuedActual)), expected);
            issuedActual.expiresAt = System.now().addMinutes(-1);
            Boolean expired = codec.matches(issuedActual, expected);
            issuedActual.expiresAt = System.now().addMinutes(9);
            issuedActual.purpose = 'SEARCH';
            Boolean crossPurpose = codec.matches(issuedActual, expected);

            Assert.isTrue(issuedValid);
            Assert.isFalse(expired);
            Assert.isFalse(crossPurpose);

            // 十分以内を超える有効期間の改変を拒否
            issuedActual = new OrgExplorerCursorCodec.Cursor();
            issuedActual.viewerId = testAdminUser.Id;
            issuedActual.expiresAt = issuedActual.issuedAt.addMinutes(11);

            issuedValid = codec.matches(issuedActual, new OrgExplorerCursorCodec.Cursor());

            Assert.isFalse(issuedValid);

            issuedActual = new OrgExplorerCursorCodec.Cursor();
            issuedActual.viewerId = testAdminUser.Id;
            issuedActual.issuedAt = System.now().addMinutes(1);
            issuedActual.expiresAt = issuedActual.issuedAt.addMinutes(1);

            issuedValid = codec.matches(issuedActual, new OrgExplorerCursorCodec.Cursor());

            Assert.isFalse(issuedValid);

            // 別の閲覧者のカーソルと未発行の継続値を拒否
            // 発行先が異なる継続情報を拒否
            OrgExplorerCursorCodec.Cursor invalidActual = new OrgExplorerCursorCodec.Cursor();
            invalidActual.viewerId = null;

            Boolean invalidValid = codec.matches(invalidActual, new OrgExplorerCursorCodec.Cursor());

            Assert.isFalse(invalidValid);

            // 未発行の継続カーソルの拒否
            invalidValid = codec.matches(null, new OrgExplorerCursorCodec.Cursor());

            Assert.isFalse(invalidValid);
            Test.stopTest();
        }
    }

    /**
     * 一覧の種類と一致しない境界IDを拒否
     */
    @IsTest
    static void testIsPagePositionValid() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 異種IDへ改変したページ境界を照会前に拒否
            OrgExplorerPageRequest request = new OrgExplorerPageRequest();
            request.requestId = 'cursor-type';
            request.mode = 'ROLE';
            request.scope = 'ROLE_STRUCTURE';
            OrgExplorerCursorCodec.Cursor cursor = service.createPageCursor(request);
            cursor.lastId = testAdminUser.Id;
            request.cursor = codec.encode(cursor);

            Boolean valid = codec.isPagePositionValid(request.cursor, cursor, UserRole.SObjectType);

            Assert.isFalse(valid);

            // 構造カーソルの閲覧者・期限・用途・対象型の変更を拒否
            request = managerStructureRequest();
            cursor = service.createPageCursor(request);

            cursor.lastId = Id.valueOf(
                UserRole.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
            );
            request.cursor = codec.encode(cursor);
            Boolean wrongType = codec.isPagePositionValid(request.cursor, cursor, User.SObjectType);

            Assert.isFalse(wrongType);
            Test.stopTest();
        }
    }

    /**
     * 不明なカーソルと閲覧条件の不一致を拒否
     */
    @IsTest
    static void testDecodeMatching() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 未知の継続情報を公開エラーへ統一
            OrgExplorerPageRequest unknownRequest = new OrgExplorerPageRequest();
            unknownRequest.requestId = 'cursor-unknown';
            unknownRequest.mode = 'ROLE';
            unknownRequest.scope = 'ROLE_STRUCTURE';
            OrgExplorerCursorCodec.Cursor unknownCursor = service.createPageCursor(unknownRequest);
            String jsonValue = JSON.serialize(unknownCursor);
            unknownRequest.cursor = EncodingUtil.base64Encode(
                Blob.valueOf(jsonValue.substring(0, jsonValue.length() - 1) + ',"unexpected":true}')
            );
            OrgExplorerCursorCodec.Cursor decoded = codec.decodeMatching(unknownRequest.cursor, unknownCursor);
            Assert.isNull(decoded);

            // 構造カーソルの閲覧者・期限・用途・対象型の変更を拒否
            OrgExplorerPageRequest mismatchRequest = managerStructureRequest();
            OrgExplorerCursorCodec.Cursor mismatchCursor = service.createPageCursor(mismatchRequest);
            mismatchCursor.lastId = UserInfo.getUserId();
            mismatchCursor.viewerId = Id.valueOf(
                User.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
            );
            mismatchRequest.cursor = codec.encode(mismatchCursor);
            OrgExplorerCursorCodec.Cursor otherViewer = codec.decodeMatching(
                mismatchRequest.cursor,
                service.createPageCursor(mismatchRequest)
            );
            mismatchCursor = service.createPageCursor(mismatchRequest);
            mismatchCursor.lastId = UserInfo.getUserId();
            mismatchCursor.issuedAt = System.now().addMinutes(-11);
            mismatchCursor.expiresAt = System.now().addMinutes(-1);
            mismatchRequest.cursor = codec.encode(mismatchCursor);
            OrgExplorerCursorCodec.Cursor expired = codec.decodeMatching(
                mismatchRequest.cursor,
                service.createPageCursor(mismatchRequest)
            );
            mismatchCursor = service.createPageCursor(mismatchRequest);
            mismatchCursor.lastId = Id.valueOf(
                UserRole.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
            );
            mismatchRequest.cursor = codec.encode(mismatchCursor);
            mismatchCursor = service.createPageCursor(mismatchRequest);
            mismatchCursor.lastId = UserInfo.getUserId();
            mismatchCursor.scope = 'ROLE_STRUCTURE';
            mismatchRequest.cursor = codec.encode(mismatchCursor);
            OrgExplorerCursorCodec.Cursor wrongScope = codec.decodeMatching(
                mismatchRequest.cursor,
                service.createPageCursor(mismatchRequest)
            );
            Assert.isNull(otherViewer);
            Assert.isNull(expired);
            Assert.isNull(wrongScope);
            Test.stopTest();
        }
    }

    /**
     * 旧クラスで発行した継続情報のJSON形式を維持
     */
    @IsTest
    static void testEncode() {
        System.runAs(testAdminUser) {
            String legacyJson =
                '{"v":1,"purpose":"PAGE","viewerId":null,"mode":"ROLE",' +
                '"scope":"ROLE_STRUCTURE","parentId":null,"includeInactive":true,"lastId":null,' +
                '"issuedAt":"2026-01-01T00:00:00.000Z","expiresAt":"2026-01-01T00:10:00.000Z"}';
            Test.startTest();
            OrgExplorerCursorCodec.Cursor value = codec.decode(EncodingUtil.base64Encode(Blob.valueOf(legacyJson)));
            String actualJson = EncodingUtil.base64Decode(codec.encode(value)).toString();
            Test.stopTest();
            Assert.areEqual(JSON.deserializeUntyped(legacyJson), JSON.deserializeUntyped(actualJson));
        }
    }

    /**
     * カーソルのバージョン、用途、閲覧者の初期値を確認
     */
    @IsTest
    static void testCursor() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 未発行の継続位置を初期化
            OrgExplorerCursorCodec.Cursor value = new OrgExplorerCursorCodec.Cursor();

            Assert.areEqual(1, value.v);
            Assert.areEqual('', value.purpose);
            Assert.isNull(value.viewerId);
            Assert.areEqual('', value.mode);
            Assert.areEqual('', value.scope);
            Assert.isNull(value.parentId);
            Assert.areEqual(false, value.includeInactive);
            Assert.isNull(value.lastId);

            // 継続値の期限を発行時刻から正確に設定
            OrgExplorerCursorCodec.Cursor cursor = new OrgExplorerCursorCodec.Cursor();

            Assert.areEqual(cursor.issuedAt.addMinutes(10), cursor.expiresAt);
            Test.stopTest();
        }
    }

    /**
     * 上司階層のカーソル照合に使う要求
     * @return 上司階層のカーソル照合に使う要求
     */
    private static OrgExplorerPageRequest managerStructureRequest() {
        OrgExplorerPageRequest request = new OrgExplorerPageRequest();
        request.requestId = 'manager-cursor';
        request.mode = 'MANAGER';
        request.scope = 'MANAGER_STRUCTURE';
        return request;
    }
}