/** ユーザー作成の複数エラーと重複照合条件の検証 */
@IsTest
private with sharing class UserCreateAssistantSaveErrorsTest {
    /** 既知の重複は再照合せず、同じ案内を二重表示しない */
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

    /** 個別の保存結果が取得できない DML 例外も案内へ変換 */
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
}
