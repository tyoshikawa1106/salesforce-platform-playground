/**
 * ユーザー作成アシスタント画面
 */
@IsTest
private with sharing class UserCreateAssistantWrapperTest {

    private static User testAdminUser = new User(Id = UserInfo.getUserId());

    /**
     * ユーザー未取得の表示項目は空で初期化
     */
    @IsTest
    static void testUserCreateAssistantWrapper() {
        System.runAs(testAdminUser) {
            Test.startTest();
            UserCreateAssistantWrapper form = new UserCreateAssistantWrapper();
            Test.stopTest();
            Assert.isFalse(form.deactivateSource);
            Assert.isTrue(form.copyPermissionSets);
            Assert.isTrue(form.copyPermissionSetGroups);
            Assert.isTrue(form.fields.isEmpty());
        }
    }

    /**
     * ユーザー登録エラーの組み合わせに応じてユーザー名の再確認要否を判定
     */
    @IsTest
    static void testNeedsUsernameCheck1() {
        System.runAs(testAdminUser) {
            UserCreateAssistantWrapper.SaveContext errors = new UserCreateAssistantWrapper.SaveContext('target');
            Database.SaveResult result = (Database.SaveResult)JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"LICENSE_LIMIT_EXCEEDED","message":"license limit reached"},' +
                '{"statusCode":"DUPLICATE_USERNAME","message":"username already in use"}]}', Database.SaveResult.class
            );
            Test.startTest();
            errors.addUserError(result.getErrors()[0]);
            Assert.isTrue(errors.needsUsernameCheck());
            errors.addUserError(result.getErrors()[1]);
            errors.addUserError(result.getErrors()[0]);
            Assert.isFalse(errors.needsUsernameCheck());
            Test.stopTest();
        }
    }

    /**
     * 登録と権限割り当てのエラー本文を保持し、重複を除外
     */
    @IsTest
    static void testCreateException() {
        System.runAs(testAdminUser) {
            Test.startTest();
            // ライセンス上限とユーザー名重複のエラーを改行して順番に通知
            UserCreateAssistantWrapper.SaveContext errors = new UserCreateAssistantWrapper.SaveContext('target');
            Database.SaveResult result = (Database.SaveResult)JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"LICENSE_LIMIT_EXCEEDED","message":"license limit reached"},' +
                '{"statusCode":"DUPLICATE_USERNAME","message":"username already in use"}]}', Database.SaveResult.class
            );
            errors.addUserError(result.getErrors()[0]);
            errors.addUserError(result.getErrors()[1]);
            errors.addUserError(result.getErrors()[0]);
            List<String> lines = errors.createException().getMessage().split('\n');
            Assert.areEqual(2, lines.size());
            Assert.isTrue(lines[0].contains('license limit reached'));
            Assert.isTrue(lines[1].contains('username already in use'));

            // Salesforce が項目一覧を返さず本文だけで重複項目を示した場合
            Database.SaveResult rejected = (Database.SaveResult)JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"DUPLICATE_VALUE","message":"duplicate value found: FirstKey__c","fields":[]},' +
                '{"statusCode":"DUPLICATE_VALUE","message":"duplicate value found: SecondKey__c","fields":[]}]}',
                Database.SaveResult.class
            );
            UserCreateAssistantWrapper.SaveContext userIssues = new UserCreateAssistantWrapper.SaveContext('target');
            UserCreateAssistantWrapper.SaveContext grantIssues = new UserCreateAssistantWrapper.SaveContext('grant');
            for (Database.Error failure : rejected.getErrors()) {
                userIssues.addUserError(failure);
                grantIssues.addGrantError(null, failure);
            }
            List<String> userLines = userIssues.createException().getMessage().split('\n');
            List<String> grantLines = grantIssues.createException().getMessage().split('\n');
            Assert.areEqual(2, userLines.size());
            Assert.areEqual(2, grantLines.size());
            for (Integer i = 0; i < rejected.getErrors().size(); i++) {
                String original = rejected.getErrors()[i].getMessage();
                Assert.isTrue(userLines[i].contains(original));
                Assert.isTrue(grantLines[i].contains(original));
            }
            Test.stopTest();
        }
    }

    /**
     * 個別の保存結果が取得できない DML 例外も案内へ変換
     */
    @IsTest
    static void testCreateSaveException() {
        System.runAs(testAdminUser) {
            User missingId = new User(LastName = '試験');
            Test.startTest();
            try {
                update as user missingId;
                Assert.fail();
            } catch (DmlException e) {
                UserCreateAssistantWrapper.SaveContext errors = new UserCreateAssistantWrapper.SaveContext('source');
                AuraHandledException guidance = errors.createSaveException(e, new List<PermissionSetAssignment>());
                Assert.isTrue(guidance.getMessage().contains('コピー元を更新できません'));
                Assert.isTrue(guidance.getMessage().contains(e.getDmlMessage(0)));
            }
            Test.stopTest();
        }
    }

    /**
     * コピー元ユーザーの更新失敗時は新規ユーザー名の照合を省略
     */
    @IsTest
    static void testNeedsUsernameCheck2() {
        System.runAs(testAdminUser) {
            UserCreateAssistantWrapper.SaveContext errors = new UserCreateAssistantWrapper.SaveContext('source');
            Test.startTest();
            try {
                update as user new User(LastName = '試験');
                Assert.fail();
            } catch (DmlException e) {
                errors.createSaveException(e, new List<PermissionSetAssignment>());
                Assert.isFalse(errors.needsUsernameCheck());
            }
            Test.stopTest();
        }
    }
}