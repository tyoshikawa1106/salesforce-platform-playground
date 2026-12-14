/**
 * 組織エクスプローラー画面
 */
@IsTest
private with sharing class OrgExplorerCursorCodecTest {

    private static OrgExplorerCursorCodec codec = new OrgExplorerCursorCodec();
    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * 期限と用途が一致する継続位置だけを受け入れる
     */
    @IsTest
    static void testMatches1() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 継続値の期限・利用者・目的を毎回照合
            OrgExplorerCursorCodec.Cursor expected = new OrgExplorerCursorCodec.Cursor();
            expected.purpose = 'PAGE';
            OrgExplorerCursorCodec.Cursor actual = new OrgExplorerCursorCodec.Cursor();
            actual.purpose = 'PAGE';
            actual.viewerId = testAdminUser.Id;

            Boolean valid = codec.matches(codec.decode(codec.encode(actual)), expected);
            actual.expiresAt = System.now().addMinutes(-1);
            Boolean expired = codec.matches(actual, expected);
            actual.expiresAt = System.now().addMinutes(9);
            actual.purpose = 'SEARCH';
            Boolean crossPurpose = codec.matches(actual, expected);

            Assert.isTrue(valid);
            Assert.isFalse(expired);
            Assert.isFalse(crossPurpose);

            // 十分以内を超える有効期間の改変を拒否
            actual = new OrgExplorerCursorCodec.Cursor();
            actual.viewerId = testAdminUser.Id;
            actual.expiresAt = actual.issuedAt.addMinutes(11);

            valid = codec.matches(actual, new OrgExplorerCursorCodec.Cursor());

            Assert.isFalse(valid);

            actual = new OrgExplorerCursorCodec.Cursor();
            actual.viewerId = testAdminUser.Id;
            actual.issuedAt = System.now().addMinutes(1);
            actual.expiresAt = actual.issuedAt.addMinutes(1);

            valid = codec.matches(actual, new OrgExplorerCursorCodec.Cursor());

            Assert.isFalse(valid);
            Test.stopTest();
        }
    }

    /**
     * 別の閲覧者のカーソルと未発行の継続値を拒否
     */
    @IsTest
    static void testMatches2() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // 発行先が異なる継続情報を拒否
            OrgExplorerCursorCodec.Cursor actual = new OrgExplorerCursorCodec.Cursor();
            actual.viewerId = null;

            Boolean valid = codec.matches(actual, new OrgExplorerCursorCodec.Cursor());

            Assert.isFalse(valid);

            // 未発行の継続カーソルの拒否
            valid = codec.matches(null, new OrgExplorerCursorCodec.Cursor());

            Assert.isFalse(valid);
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
            OrgExplorerCursorCodec.Cursor cursor = new OrgExplorerService().createPageCursor(request);
            cursor.lastId = testAdminUser.Id;
            request.cursor = codec.encode(cursor);

            Boolean valid = codec.isPagePositionValid(request.cursor, cursor, UserRole.SObjectType);

            Assert.isFalse(valid);

            // 構造カーソルの閲覧者・期限・用途・対象型の変更を拒否
            request = managerStructureRequest();
            OrgExplorerService service = new OrgExplorerService();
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
     * 未知の継続情報を公開エラーへ統一
     */
    @IsTest
    static void testDecodeMatching1() {
        System.runAs(testAdminUser) {
            OrgExplorerPageRequest request = new OrgExplorerPageRequest();
            request.requestId = 'cursor-unknown';
            request.mode = 'ROLE';
            request.scope = 'ROLE_STRUCTURE';
            OrgExplorerCursorCodec.Cursor cursor = new OrgExplorerService().createPageCursor(request);
            String jsonValue = JSON.serialize(cursor);
            request.cursor = EncodingUtil.base64Encode(
                Blob.valueOf(jsonValue.substring(0, jsonValue.length() - 1) + ',"unexpected":true}')
            );
            Test.startTest();
            OrgExplorerCursorCodec.Cursor decoded = codec.decodeMatching(request.cursor, cursor);
            Test.stopTest();
            Assert.isNull(decoded);
        }
    }

    /**
     * 構造カーソルの閲覧者・期限・用途・対象型の変更を拒否
     */
    @IsTest
    static void testDecodeMatching2() {
        System.runAs(testAdminUser) {
            OrgExplorerPageRequest request = managerStructureRequest();
            OrgExplorerService service = new OrgExplorerService();
            OrgExplorerCursorCodec.Cursor cursor = service.createPageCursor(request);
            cursor.lastId = UserInfo.getUserId();
            cursor.viewerId = Id.valueOf(
                User.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
            );
            request.cursor = codec.encode(cursor);
            Test.startTest();
            OrgExplorerCursorCodec.Cursor otherViewer = codec.decodeMatching(request.cursor, service.createPageCursor(request));
            cursor = service.createPageCursor(request);
            cursor.lastId = UserInfo.getUserId();
            cursor.issuedAt = System.now().addMinutes(-11);
            cursor.expiresAt = System.now().addMinutes(-1);
            request.cursor = codec.encode(cursor);
            OrgExplorerCursorCodec.Cursor expired = codec.decodeMatching(request.cursor, service.createPageCursor(request));
            cursor = service.createPageCursor(request);
            cursor.lastId = Id.valueOf(
                UserRole.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
            );
            request.cursor = codec.encode(cursor);
            cursor = service.createPageCursor(request);
            cursor.lastId = UserInfo.getUserId();
            cursor.scope = 'ROLE_STRUCTURE';
            request.cursor = codec.encode(cursor);
            OrgExplorerCursorCodec.Cursor wrongScope = codec.decodeMatching(request.cursor, service.createPageCursor(request));
            Test.stopTest();
            Assert.isNull(otherViewer);
            Assert.isNull(expired);
            Assert.isNull(wrongScope);
        }
    }

    /**
     * 旧クラスで発行した継続情報のJSON形式を維持
     */
    @IsTest
    static void testEncode() {
        System.runAs(testAdminUser) {
            String legacyJson = '{"v":1,"purpose":"PAGE","viewerId":null,"mode":"ROLE",' +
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