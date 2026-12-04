/**
 * ユーザー作成の複数エラーと重複照合条件の検証
 */
@IsTest
private with sharing class UserCreateAssistantSaveErrorsTest {
    /**
     * 検出済みの重複に対する再照合・重複表示の抑止
     */
    @IsTest
    static void testNeedsUsernameCheck1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            UserCreateAssistantSaveErrors errors = new UserCreateAssistantSaveErrors('target');
            Database.SaveResult result = (Database.SaveResult)JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"LICENSE_LIMIT_EXCEEDED","message":"license limit reached"},' +
                '{"statusCode":"DUPLICATE_USERNAME","message":"username already in use"}]}', Database.SaveResult.class
            );
            errors.addUserError(result.getErrors()[0]);
            Assert.isTrue(errors.needsUsernameCheck(), 'ライセンス枠で止まった作成は名前を照合');
            errors.addUserError(result.getErrors()[1]);
            errors.addUserError(result.getErrors()[0]);
            Assert.isFalse(errors.needsUsernameCheck(), '重複の報告済みなら追加照会は不要');
        }
    }

    /**
     * 検出済みの重複に対する再照合・重複表示の抑止
     */
    @IsTest
    static void testToException1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            UserCreateAssistantSaveErrors errors = new UserCreateAssistantSaveErrors('target');
            Database.SaveResult result = (Database.SaveResult)JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"LICENSE_LIMIT_EXCEEDED","message":"license limit reached"},' +
                '{"statusCode":"DUPLICATE_USERNAME","message":"username already in use"}]}', Database.SaveResult.class
            );
            errors.addUserError(result.getErrors()[0]);
            errors.addUserError(result.getErrors()[1]);
            errors.addUserError(result.getErrors()[0]);
            List<String> lines = errors.toException().getMessage().split('\n');
            Assert.areEqual(2, lines.size(), '同じ修正方法を重複させない');
            Assert.isTrue(lines[0].contains('license limit reached'), '最初の理由を保持');
            Assert.isTrue(lines[1].contains('username already in use'), '次の理由を保持');
        }
    }

    /**
     * 個別の保存結果が取得できない DML 例外も案内へ変換
     */
    @IsTest
    static void testFromException() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            User missingId = new User(LastName = '試験');
            try {
                update as user missingId;
                Assert.fail('ID のない更新は拒否する');
            } catch (DmlException e) {
                UserCreateAssistantSaveErrors errors = new UserCreateAssistantSaveErrors('source');
                AuraHandledException guidance = errors.fromException(e, new List<PermissionSetAssignment>());
                Assert.isTrue(guidance.getMessage().contains('コピー元を更新できません'), 'コピー元の失敗を特定');
                Assert.isTrue(guidance.getMessage().contains(e.getDmlMessage(0)), 'Salesforce が返した行別の原文を表示');
            }
        }
    }

    /**
     * 1 行に複数の理由がある部分成功形式を確認
     */
    @IsTest
    static void testDescribe1() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Database.SaveResult result = (Database.SaveResult) JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"REQUIRED_FIELD_MISSING","message":"Name is required","fields":["Name"]},' +
                '{"statusCode":"REQUIRED_FIELD_MISSING","message":"Name is required","fields":["Name"]},' +
                '{"statusCode":"REQUIRED_FIELD_MISSING","message":"A different reason for the same code","fields":[]}]}', Database.SaveResult.class
            );
            UserCreateAssistantSaveErrors.RecordErrors issues = new UserCreateAssistantSaveErrors.RecordErrors(Account.SObjectType, '保存条件を確認してください。');
            Test.startTest();
            List<String> reasons = issues.describe(result.getErrors()).split('\n');
            Test.stopTest();
            Assert.areEqual(2, reasons.size(), '同じ項目の同じ理由は一度だけ表示');
            Assert.isTrue(reasons[0].contains(Account.Name.getDescribe().getLabel()), '表示可能な項目のラベルを案内');
            Assert.isTrue(reasons[1].contains('A different reason for the same code'), '後続の拒否理由も案内');
            Assert.isTrue(reasons[0].contains('Name is required'), '最初の原文も保持');
        }
    }

    /**
     * Salesforce が項目一覧を返さず本文だけで重複項目を示した場合
     */
    @IsTest
    static void testToException2() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Database.SaveResult rejected = (Database.SaveResult)JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"DUPLICATE_VALUE","message":"duplicate value found: FirstKey__c","fields":[]},' +
                '{"statusCode":"DUPLICATE_VALUE","message":"duplicate value found: SecondKey__c","fields":[]}]}',
                Database.SaveResult.class
            );
            UserCreateAssistantSaveErrors userIssues = new UserCreateAssistantSaveErrors('target');
            UserCreateAssistantSaveErrors grantIssues = new UserCreateAssistantSaveErrors('grant');
            for (Database.Error failure : rejected.getErrors()) {
                userIssues.addUserError(failure);
                grantIssues.addGrantError(null, failure);
            }
            List<String> userLines = userIssues.toException().getMessage().split('\n');
            List<String> grantLines = grantIssues.toException().getMessage().split('\n');
            Assert.areEqual(2, userLines.size(), '同じコードでも別の項目の原文を残す');
            Assert.areEqual(2, grantLines.size(), '権限割り当ての両方の原文を残す');
            for (Integer i = 0; i < rejected.getErrors().size(); i++) {
                String original = rejected.getErrors()[i].getMessage();
                Assert.isTrue(userLines[i].contains(original), 'ユーザーの行別原文を保持');
                Assert.isTrue(grantLines[i].contains(original), '割り当ての行別原文を保持');
            }
        }
    }

    /**
     * 全件を拒否した DML 例外も同じ案内に変換
     */
    @IsTest
    static void testDescribe2() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            UserCreateAssistantSaveErrors.RecordErrors issues = new UserCreateAssistantSaveErrors.RecordErrors(Account.SObjectType, '保存条件を確認してください。');
            Test.startTest();
            try {
                insert as user new Account();
                Assert.fail('必須項目がない取引先を拒否する');
            } catch (DmlException e) {
                Assert.isTrue(issues.describe(e).contains(e.getDmlMessage(0)), 'DML 例外の修正方法を返す');
            }
            Test.stopTest();
        }
    }

    /**
     * コピー元ユーザーの更新失敗時は新規ユーザー名の照合を省略
     */
    @IsTest
    static void testNeedsUsernameCheck2() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            UserCreateAssistantSaveErrors errors = new UserCreateAssistantSaveErrors('source');
            try {
                update as user new User(LastName = '試験');
                Assert.fail('ID のない更新は拒否する');
            } catch (DmlException e) {
                errors.fromException(e, new List<PermissionSetAssignment>());
                Assert.isFalse(errors.needsUsernameCheck(), 'コピー元更新で新規側の名前を照合しない');
            }
        }
    }
}