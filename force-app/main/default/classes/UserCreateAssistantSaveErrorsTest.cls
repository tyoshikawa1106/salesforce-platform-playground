/**
 * ユーザー作成の複数エラーと重複照合条件の検証
 */
@IsTest
private with sharing class UserCreateAssistantSaveErrorsTest {
    /**
     * 検出済みの重複に対する再照合・重複表示の抑止
     */
    @IsTest
    static void keepsDistinctGuidanceInReportedOrder() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            UserCreateAssistantSaveErrors errors = new UserCreateAssistantSaveErrors('target');
            errors.addUserError('LICENSE_LIMIT_EXCEEDED', null);
            Assert.isTrue(errors.needsUsernameCheck(), 'ライセンス枠で止まった作成は名前を照合');
            errors.addUserError('DUPLICATE_USERNAME', null);
            errors.addUserError('LICENSE_LIMIT_EXCEEDED', null);
            Assert.isFalse(errors.needsUsernameCheck(), '重複の報告済みなら追加照会は不要');
            List<String> lines = errors.toException().getMessage().split('\n');
            Assert.areEqual(2, lines.size(), '同じ修正方法を重複させない');
            Assert.isTrue(lines[0].contains('ライセンス'), '最初の理由を保持');
            Assert.isTrue(lines[1].contains('ユーザー名'), '次の理由を保持');
        }
    }

    /**
     * 個別の保存結果が取得できない DML 例外も案内へ変換
     */
    @IsTest
    static void explainsStatementFailure() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            User missingId = new User(LastName = '試験');
            try {
                update as user missingId;
                Assert.fail('ID のない更新は拒否する');
            } catch (DmlException e) {
                UserCreateAssistantSaveErrors errors = new UserCreateAssistantSaveErrors('source');
                AuraHandledException guidance = errors.fromException(e, new List<PermissionSetAssignment>());
                Assert.isTrue(guidance.getMessage().contains('コピー元を更新できません'), 'コピー元の失敗を特定');
                Assert.isFalse(errors.needsUsernameCheck(), 'コピー元更新で新規側の名前を照合しない');
            }
        }
    }

    /**
     * 1 行に複数の理由がある部分成功形式を確認
     */
    @IsTest
    static void displaysDistinctReasonsInOrder() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Database.SaveResult result = (Database.SaveResult) JSON.deserialize(
                '{"success":false,"errors":[' +
                '{"statusCode":"REQUIRED_FIELD_MISSING","message":"private","fields":["Name"]},' +
                '{"statusCode":"REQUIRED_FIELD_MISSING","message":"private","fields":["Name"]},' +
                '{"statusCode":"UNABLE_TO_LOCK_ROW","message":"private","fields":[]}]}', Database.SaveResult.class
            );
            UserCreateAssistantSaveErrors.RecordErrors issues = new UserCreateAssistantSaveErrors.RecordErrors(Account.SObjectType, '保存条件を確認してください。');
            Test.startTest();
            List<String> reasons = issues.describe(result.getErrors()).split('\n');
            Test.stopTest();
            Assert.areEqual(2, reasons.size(), '同じ項目の同じ理由は一度だけ表示');
            Assert.isTrue(reasons[0].contains(Account.Name.getDescribe().getLabel()), '表示可能な項目のラベルを案内');
            Assert.isTrue(reasons[1].contains('ほかの更新'), '後続の拒否理由も案内');
            Assert.isFalse(String.join(reasons, '').contains('private'), '内部メッセージを公開しない');
        }
    }

    /**
     * 全件を拒否した DML 例外も同じ案内に変換
     */
    @IsTest
    static void describesDmlException() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            UserCreateAssistantSaveErrors.RecordErrors issues = new UserCreateAssistantSaveErrors.RecordErrors(Account.SObjectType, '保存条件を確認してください。');
            Test.startTest();
            try {
                insert as user new Account();
                Assert.fail('必須項目がない取引先を拒否する');
            } catch (DmlException e) {
                Assert.isTrue(issues.describe(e).contains('必須項目'), 'DML 例外の修正方法を返す');
            }
            Test.stopTest();
        }
    }
}
