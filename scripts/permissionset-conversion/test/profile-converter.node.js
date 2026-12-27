// 実行コマンド: node --test scripts/permissionset-conversion/test/profile-converter.node.js
// 用途: ローカルProfile XMLの変換、未対応設定のスキップ、不正入力の拒否を検証する。

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { XMLParser } = require('fast-xml-parser');
const {
    formatRunTimestamp,
    loadConfiguredProfiles,
    main,
    parseArguments,
    resolvePaths,
    resolveRunOutputDirectory,
    validateOutputTargets,
    writeConversionPlans
} = require('../convert-profile-to-permissionset');
const { convertProfile, supportedProfileElements } = require('../internal/profile-converter');
const {
    createPermissionSetLabel,
    createTemporaryPermissionSetApiName,
    decodeProfileFileName,
    getExcludedUserLicenseReason,
    isGuestUserLicense,
    maxUserLicenseApiNameLength,
    normalizeUserLicenseForApiName
} = require('../internal/profile-resolver');
const { getDeploymentCommand, getDryRunCommand, getVerificationCommand } = require('../internal/validation-runner');
const { orgTypes } = require('../../common/target-org');

// 実ファイルを使うテストで共通利用するリポジトリとfixtureのパスを定義する。
const repoRoot = path.resolve(__dirname, '../../..');
const fixturesDirectory = path.join(__dirname, 'fixtures');
const fixtureProfilePath = path.join(fixturesDirectory, 'profiles/Platform_Test.profile-meta.xml');
const fixtureObjectsDirectory = path.join(fixturesDirectory, 'objects');
const fixedRunAt = new Date(2026, 8, 2, 5, 19, 22, 123);
const fixedRunDirectoryName = '20260902-051922-123';
const fixedPlatformTemporaryApiName = 'ProfileConversion_SalesforcePlatform_20260902_051922_123_0001';
const fixedSecondPlatformTemporaryApiName = 'ProfileConversion_SalesforcePlatform_20260902_051922_123_0002';
const fixedPlatformTemporaryLabel = 'Platform_Test 20260902-051922-123 0001';
const xmlParser = new XMLParser({ ignoreAttributes: false, parseTagValue: false });
const userLicensesWithoutAssignedApps = [
    'Authenticated Website',
    'Customer Community',
    'Customer Community Login',
    'Customer Community Plus',
    'Customer Community Plus Login',
    'Customer Portal Manager Custom',
    'Customer Portal Manager Standard',
    'External Apps',
    'External Apps Login',
    'External Identity',
    'High Volume Customer Portal',
    'Overage Authenticated Website',
    'Overage Customer Portal Manager Custom',
    'Overage Customer Portal Manager Standard',
    'Overage High Volume Customer Portal',
    'Work.com Only'
];

// Salesforce CLIのJSON成功結果を子プロセスの戻り値形式で作成する。
function createSfResult(result) {
    return {
        status: 0,
        stderr: '',
        stdout: JSON.stringify({ status: 0, result })
    };
}

// Default Target Orgと認証済み組織一覧だけを返すCLI stubを作成する。
function createOrgCommand(type = orgTypes.SANDBOX) {
    const calls = [];
    const org = {
        alias: 'target-org',
        instanceUrl: 'https://example.my.salesforce.com',
        isSandbox: type === orgTypes.SANDBOX,
        orgEdition: type === orgTypes.DEVELOPER_EDITION ? 'Developer Edition' : 'Enterprise Edition',
        orgId: '00D000000000001',
        username: 'user@example.com'
    };

    return {
        calls,
        command(args) {
            calls.push(args);

            if (args[0] === 'config') {
                return createSfResult([{ name: 'target-org', success: true, value: 'target-org' }]);
            }

            if (args[0] === 'org') {
                return createSfResult({
                    nonScratchOrgs: [org],
                    sandboxes: type === orgTypes.SANDBOX ? [org] : [],
                    scratchOrgs: []
                });
            }

            throw new Error(`想定外のSalesforce CLI呼び出しです: ${args.join(' ')}`);
        }
    };
}

// 確認質問とcloseを記録し、指定した回答を順番に返すpromptを作成する。
function createPrompt(answers) {
    const questions = [];
    let closed = false;
    const prompt = {
        close() {
            closed = true;
        },
        async question(question) {
            questions.push(question);
            return answers.shift();
        }
    };

    return {
        factory: () => prompt,
        getQuestions: () => questions,
        isClosed: () => closed
    };
}

// XML parserが単一要素をobjectで返す場合も配列として比較できるようにする。
function toArray(value) {
    return Array.isArray(value) ? value : value === undefined ? [] : [value];
}

// 共通fixtureを既定のProfile情報でPermission Set候補へ変換する。
function convertFixture(profileXml = fs.readFileSync(fixtureProfilePath, 'utf8'), options = {}) {
    return convertProfile({
        objectsDirectory: fixtureObjectsDirectory,
        permissionSetApiName: 'Platform_Test',
        permissionSetLabel: 'Platform_Test',
        profileFullName: 'Platform_Test',
        profilePath: 'Platform_Test.profile-meta.xml',
        profileXml,
        ...options
    });
}

// Profile、設定ファイル、出力先を分離して検証できる一時プロジェクトを作成する。
function createTestProject({
    configLines = ['force-app/main/default/profiles/Platform_Test.profile-meta.xml'],
    fileName = 'Platform_Test.profile-meta.xml',
    profileXml = fs.readFileSync(fixtureProfilePath, 'utf8')
} = {}) {
    const projectRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'permissionset-conversion-'));
    const profilesDirectory = path.join(projectRoot, 'force-app/main/default/profiles');
    const configDirectory = path.join(projectRoot, 'scripts/permissionset-conversion');
    const configPath = path.join(configDirectory, 'profile-paths.config.txt');

    fs.mkdirSync(profilesDirectory, { recursive: true });
    fs.mkdirSync(configDirectory, { recursive: true });
    fs.writeFileSync(path.join(profilesDirectory, fileName), profileXml, 'utf8');
    fs.writeFileSync(configPath, `${configLines.join('\n')}\n`, 'utf8');

    return { configPath, profilePath: path.join(profilesDirectory, fileName), projectRoot };
}

// Profileで有効な権限が、明示した変換規則以外で欠落していないことを意味単位で確認する。
function assertProfilePermissionEquivalence({ conversion, profileXml }) {
    const profile = xmlParser.parse(profileXml).Profile;
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;
    const expectedApplications = toArray(profile.applicationVisibilities)
        .filter(({ visible }) => visible === 'true')
        .map(({ application, visible }) => ({ application, visible }))
        .sort((left, right) => left.application.localeCompare(right.application, 'en'));

    assert.deepEqual(toArray(permissionSet.applicationVisibilities), expectedApplications);
    const enabledSections = [
        ['agentAccesses', 'agentName', 'agentAccesses'],
        ['classAccesses', 'apexClass', 'classAccesses'],
        ['customMetadataTypeAccesses', 'name', 'customMetadataTypeAccesses'],
        ['customSettingAccesses', 'name', 'customSettingAccesses'],
        ['externalDataSourceAccesses', 'externalDataSource', 'externalDataSourceAccesses'],
        ['flowAccesses', 'flow', 'flowAccesses'],
        ['genComputingSummaryDefAccesses', 'configName', 'genComputingSummaryDefAccesses'],
        ['pageAccesses', 'apexPage', 'pageAccesses'],
        ['servicePresenceStatusAccesses', 'servicePresenceStatus', 'servicePresenceStatusAccesses'],
        ['userPermissions', 'name', 'userPermissions']
    ];

    for (const [sourceSection, identifier, targetSection] of enabledSections) {
        const sourceNames = toArray(profile[sourceSection])
            .filter(({ enabled }) => enabled === 'true')
            .map((entry) => entry[identifier])
            .sort();
        const targetNames = toArray(permissionSet[targetSection])
            .map((entry) => entry[identifier])
            .sort();

        assert.deepEqual(targetNames, sourceNames, sourceSection);
    }

    const omittedFields = new Set(
        conversion.report.requiresValidation
            .filter(({ action, sourceElement }) => sourceElement === 'fieldPermissions' && action === 'omitted')
            .map(({ name }) => name)
    );
    const normalizedFields = new Set(
        conversion.report.requiresValidation
            .filter(({ action, sourceElement }) => sourceElement === 'fieldPermissions' && action === 'normalized')
            .map(({ name }) => name)
    );
    const expectedFields = toArray(profile.fieldPermissions)
        .filter(({ field, readable }) => readable === 'true' && !omittedFields.has(field))
        .map(({ editable, field, readable }) => ({
            editable: normalizedFields.has(field) ? 'false' : editable,
            field,
            readable
        }))
        .sort((left, right) => left.field.localeCompare(right.field, 'en'));

    assert.deepEqual(toArray(permissionSet.fieldPermissions), expectedFields);

    const objectPermissionNames = [
        'allowCreate',
        'allowDelete',
        'allowEdit',
        'allowRead',
        'modifyAllRecords',
        'viewAllRecords'
    ];
    const expectedObjects = toArray(profile.objectPermissions)
        .filter(
            (entry) => objectPermissionNames.some((name) => entry[name] === 'true') || entry.viewAllFields === 'true'
        )
        .map((entry) => {
            const normalized = Object.fromEntries(
                objectPermissionNames.map((name) => [name, entry[name] === undefined ? 'false' : entry[name]])
            );
            normalized.object = entry.object;

            if (entry.viewAllFields !== undefined) {
                normalized.viewAllFields = entry.viewAllFields;
            }

            return normalized;
        })
        .sort((left, right) => left.object.localeCompare(right.object, 'en'));

    assert.deepEqual(toArray(permissionSet.objectPermissions), expectedObjects);
    assert.deepEqual(
        toArray(permissionSet.recordTypeVisibilities),
        toArray(profile.recordTypeVisibilities)
            .filter(({ visible }) => visible === 'true')
            .map(({ recordType, visible }) => ({ recordType, visible }))
            .sort((left, right) => left.recordType.localeCompare(right.recordType, 'en'))
    );
    assert.deepEqual(
        toArray(permissionSet.tabSettings),
        toArray(profile.tabVisibilities)
            .filter(({ visibility }) => visibility !== 'Hidden')
            .map(({ tab, visibility }) => ({
                tab,
                visibility: visibility === 'DefaultOn' ? 'Visible' : 'Available'
            }))
            .sort((left, right) => left.tab.localeCompare(right.tab, 'en'))
    );
}

test('有効なProfile権限だけをPermission Set候補へ変換する', () => {
    // 代表Profileを変換し、生成XMLを要素単位で比較できる形式へ解析する。
    const conversion = convertFixture();
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;

    // 基本属性と代表的なアクセス権がローカルProfileどおりに生成されることを確認する。
    assert.equal(conversion.canWrite, true);
    assert.equal(permissionSet.license, 'Salesforce Platform');
    assert.equal(permissionSet.customPermissions, undefined);
    assert.equal(permissionSet.description, 'Platform_Test Profileから生成した権限セット');
    assert.equal(permissionSet.label, 'Platform_Test');
    assert.deepEqual(permissionSet.applicationVisibilities, { application: 'Test_App', visible: 'true' });
    assert.deepEqual(permissionSet.classAccesses, { apexClass: 'EnabledController', enabled: 'true' });
    assert.deepEqual(permissionSet.pageAccesses, { apexPage: 'EnabledPage', enabled: 'true' });
    assert.deepEqual(permissionSet.userPermissions, { enabled: 'true', name: 'RunReports' });
    assert.equal(
        conversion.report.requiresValidation.some(({ action }) => action === 'confirmSourceCompleteness'),
        false
    );
    assert.doesNotMatch(JSON.stringify(conversion.report), /入力Profile XMLの権限網羅性/);
    assertProfilePermissionEquivalence({ conversion, profileXml: fs.readFileSync(fixtureProfilePath, 'utf8') });
});

test('Assigned Appsを許可しないUser LicenseではアプリアクセスをProfileへ残す', () => {
    const baseXml = fs.readFileSync(fixtureProfilePath, 'utf8');

    for (const userLicense of userLicensesWithoutAssignedApps) {
        const profileXml = baseXml.replace(
            '<userLicense>Salesforce Platform</userLicense>',
            `<userLicense>${userLicense}</userLicense>`
        );
        const conversion = convertFixture(profileXml);
        const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;

        assert.equal(permissionSet.applicationVisibilities, undefined, userLicense);
        assert.ok(
            conversion.report.retainedInProfile.some(
                ({ name, reason }) => name === 'Test_App' && reason === 'userLicenseDoesNotAllowAssignedApps'
            ),
            userLicense
        );
        assert.ok(
            conversion.report.requiresValidation.some(
                ({ name, reason }) => name === userLicense && reason === 'userLicenseDoesNotAllowAssignedApps'
            ),
            userLicense
        );
        assert.equal(
            conversion.report.requiresValidation.find(({ action }) => action === 'confirmProfileRetention').message,
            'このライセンスでは、権限セットの「割り当てアプリケーション」が許可されないため、アプリへのアクセス設定をXMLに含めていません。',
            userLicense
        );
    }
});

test('確認済みまたは公式Helpで同等のUser Licenseではアプリアクセスを維持する', () => {
    const baseXml = fs.readFileSync(fixtureProfilePath, 'utf8');

    for (const userLicense of [
        'Force.com - App Subscription',
        'Partner Community',
        'Salesforce Platform Login',
        'XOrg Proxy User'
    ]) {
        const profileXml = baseXml.replace(
            '<userLicense>Salesforce Platform</userLicense>',
            `<userLicense>${userLicense}</userLicense>`
        );
        const conversion = convertFixture(profileXml);
        const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;

        assert.equal(conversion.canWrite, true, userLicense);
        assert.deepEqual(
            permissionSet.applicationVisibilities,
            { application: 'Test_App', visible: 'true' },
            userLicense
        );
        assert.equal(
            conversion.report.retainedInProfile.some(({ reason }) => reason === 'userLicenseDoesNotAllowAssignedApps'),
            false,
            userLicense
        );
    }
});

test('Assigned Apps互換性が未確認のUser Licenseではfail closedにする', () => {
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace('<userLicense>Salesforce Platform</userLicense>', '<userLicense>Future User License</userLicense>');
    const conversion = convertFixture(profileXml);
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;

    assert.equal(conversion.canWrite, false);
    assert.equal(permissionSet.applicationVisibilities, undefined);
    assert.ok(
        conversion.report.unsupportedUnknown.some(
            ({ name, reason }) =>
                name === 'Future User License' && reason === 'userLicenseAssignedAppsCompatibilityUnknown'
        )
    );
    assert.ok(
        conversion.report.retainedInProfile.some(
            ({ name, reason }) => name === 'Test_App' && reason === 'userLicenseAssignedAppsCompatibilityUnknown'
        )
    );
});

test('Assigned Appsの移行対象がない未確認User Licenseではほかの権限を変換する', () => {
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace('<visible>true</visible>', '<visible>false</visible>')
        .replace('<userLicense>Salesforce Platform</userLicense>', '<userLicense>Future User License</userLicense>');
    const conversion = convertFixture(profileXml);
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;

    assert.equal(conversion.canWrite, true);
    assert.equal(permissionSet.applicationVisibilities, undefined);
    assert.equal(
        conversion.report.unsupportedUnknown.some(
            ({ reason }) => reason === 'userLicenseAssignedAppsCompatibilityUnknown'
        ),
        false
    );
});

test('Force.com App Subscriptionでは標準アプリとカスタムアプリを合算して拒否しない', () => {
    const secondVisibleApplication = [
        '    <applicationVisibilities>',
        '        <application>standard__Platform</application>',
        '        <default>false</default>',
        '        <visible>true</visible>',
        '    </applicationVisibilities>',
        ''
    ].join('\n');
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace('    <categoryGroupVisibilities>', `${secondVisibleApplication}    <categoryGroupVisibilities>`)
        .replace(
            '<userLicense>Salesforce Platform</userLicense>',
            '<userLicense>Force.com - App Subscription</userLicense>'
        );
    const conversion = convertFixture(profileXml);
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;

    assert.equal(conversion.canWrite, true);
    assert.deepEqual(
        toArray(permissionSet.applicationVisibilities)
            .map(({ application }) => application)
            .sort(),
        ['Test_App', 'standard__Platform']
    );
    assert.equal(conversion.report.unsupportedUnknown.length, 0);
    assert.equal(
        conversion.report.requiresValidation.some(({ action }) => action === 'confirmAssignedAppsLimits'),
        false
    );
});

test('XMLの文字参照を復号してから権限名とライセンスを生成する', () => {
    const baseXml = fs.readFileSync(fixtureProfilePath, 'utf8');
    const profileXml = baseXml
        .replace('EnabledController', 'Enabled&#67;ontroller')
        .replace('Example__c.Editable__c', 'Example__c.&#x45;ditable__c')
        .replace(
            '<userLicense>Salesforce Platform</userLicense>',
            '<userLicense>Salesforce &#80;latform</userLicense>'
        );
    const conversion = convertFixture(profileXml);
    assert.equal(conversion.canWrite, true);
    assert.equal(conversion.permissionSetXml, convertFixture(baseXml).permissionSetXml);
    assert.ok(conversion.report.converted.some(({ name }) => name === 'EnabledController'));
    assert.equal(conversion.report.source.userLicense, 'Salesforce Platform');
});

test('文字参照で表記した重複権限も復号後に拒否する', () => {
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace('DisabledController', 'Enabled&#67;ontroller');
    assert.throws(() => convertFixture(profileXml), /重複した設定.*EnabledController/);
});

test('DOCTYPEはProfileと関連CustomFieldの両方で解析前に拒否する', () => {
    const baseXml = fs.readFileSync(fixtureProfilePath, 'utf8');
    for (const declaration of [
        '<!DOCTYPE Profile [<!ENTITY license "Salesforce Platform">]>',
        '<!DOCTYPE Profile SYSTEM "https://example.com/metadata.dtd">'
    ]) {
        assert.throws(() => convertFixture(baseXml.replace('<Profile ', `${declaration}\n<Profile `)), /DOCTYPE/);
    }
    assert.throws(
        () =>
            convertFixture(baseXml, {
                existsSync: () => true,
                readFileSync: () =>
                    '<!DOCTYPE CustomField [<!ENTITY fieldType "Text">]><CustomField xmlns="http://soap.sforce.com/2006/04/metadata"><type>&fieldType;</type></CustomField>'
            }),
        /DOCTYPE/
    );
});

test('コメントやCDATA内のDOCTYPE文字列を宣言と誤認せず通常の文字参照を一度だけ復号する', () => {
    const baseXml = fs.readFileSync(fixtureProfilePath, 'utf8');
    const profileXml = baseXml
        .replace('<Profile ', '<!-- <!DOCTYPE Profile> -->\n<Profile ')
        .replace('変換テスト用Profile', '<![CDATA[<!DOCTYPE Profile>]]>');
    assert.equal(convertFixture(profileXml).permissionSetXml, convertFixture(baseXml).permissionSetXml);
    const literalReferenceXml = baseXml.replace('EnabledController', 'Enabled&amp;#67;ontroller');
    const permissionSet = xmlParser.parse(convertFixture(literalReferenceXml).permissionSetXml).PermissionSet;
    assert.equal(permissionSet.classAccesses.apexClass, 'Enabled&#67;ontroller');
});

test('Metadata API 67.0のProfile直下要素をすべて明示的に扱う', () => {
    // 取得済みProfile schemaから直下要素を抽出し、実装済み要素と比較する。
    const schemaPath = path.join(
        repoRoot,
        '.agents/skills/platform-metadata-api-context-get/assets/metadata_api/Profile.json'
    );
    const wsdl = JSON.parse(fs.readFileSync(schemaPath, 'utf8')).wsdl_segment;
    const typeStart = wsdl.indexOf('<xsd:complexType name="Profile">');
    const typeEnd = wsdl.indexOf('</xsd:complexType>', typeStart);
    const schemaElements = [...wsdl.slice(typeStart, typeEnd).matchAll(/<xsd:element name="([^"]+)"/g)].map(
        (match) => match[1]
    );
    const implementedElements = [...supportedProfileElements].filter((name) => name !== '@_xmlns').sort();

    assert.notEqual(typeStart, -1);
    assert.notEqual(typeEnd, -1);
    assert.deepEqual(implementedElements, schemaElements.sort());
});

test('生成要素をMetadata API 67.0の定義順に並べる', () => {
    // Permission Set schemaと生成XMLから直下要素の順序を取得する。
    const schemaPath = path.join(
        repoRoot,
        '.agents/skills/platform-metadata-api-context-get/assets/metadata_api/PermissionSet.json'
    );
    const wsdl = JSON.parse(fs.readFileSync(schemaPath, 'utf8')).wsdl_segment;
    const typeStart = wsdl.indexOf('<xsd:complexType name="PermissionSet">');
    const typeEnd = wsdl.indexOf('</xsd:complexType>', typeStart);
    const schemaElements = [...wsdl.slice(typeStart, typeEnd).matchAll(/<xsd:element name="([^"]+)"/g)].map(
        (match) => match[1]
    );
    const permissionSet = xmlParser.parse(convertFixture().permissionSetXml).PermissionSet;
    const generatedElements = Object.keys(permissionSet).filter((name) => name !== '@_xmlns');
    const schemaIndexes = generatedElements.map((name) => schemaElements.indexOf(name));

    assert.ok(schemaIndexes.every((index) => index >= 0));
    assert.deepEqual(
        schemaIndexes,
        [...schemaIndexes].sort((left, right) => left - right)
    );
});

test('objectPermissionsの子要素をMetadata API 67.0の定義順に並べる', () => {
    // Permission Set schemaと生成XMLからobjectPermissionsの子要素順を取得する。
    const schemaPath = path.join(
        repoRoot,
        '.agents/skills/platform-metadata-api-context-get/assets/metadata_api/PermissionSet.json'
    );
    const wsdl = JSON.parse(fs.readFileSync(schemaPath, 'utf8')).wsdl_segment;
    const typeStart = wsdl.indexOf('<xsd:complexType name="PermissionSetObjectPermissions">');
    const typeEnd = wsdl.indexOf('</xsd:complexType>', typeStart);
    const schemaElements = [...wsdl.slice(typeStart, typeEnd).matchAll(/<xsd:element name="([^"]+)"/g)].map(
        (match) => match[1]
    );
    const permissionSet = xmlParser.parse(convertFixture().permissionSetXml).PermissionSet;

    assert.notEqual(typeStart, -1);
    assert.notEqual(typeEnd, -1);
    assert.deepEqual(Object.keys(permissionSet.objectPermissions), schemaElements);
});

test('有効化形式の子要素を入力順に依存せずMetadata API順に並べる', () => {
    // classAccessesの入力順を逆転させ、出力側の子要素順を確認する。
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace(
            '        <apexClass>EnabledController</apexClass>\n        <enabled>true</enabled>',
            '        <enabled>true</enabled>\n        <apexClass>EnabledController</apexClass>'
        );
    const classAccess = xmlParser.parse(convertFixture(profileXml).permissionSetXml).PermissionSet.classAccesses;

    assert.deepEqual(Object.keys(classAccess), ['apexClass', 'enabled']);
});

test('ローカルmetadataに基づき必須・主従項目を除外し数式項目を正規化する', () => {
    // 項目種別を含むfixtureを変換し、生成されたfieldPermissionsを取得する。
    const conversion = convertFixture();
    const fieldPermissions = toArray(xmlParser.parse(conversion.permissionSetXml).PermissionSet.fieldPermissions);

    assert.deepEqual(
        fieldPermissions.map(({ field }) => field),
        ['Example__c.Editable__c', 'Example__c.Formula__c', 'Example__c.Missing__c']
    );
    assert.equal(fieldPermissions.find(({ field }) => field === 'Example__c.Formula__c').editable, 'false');
    assert.equal(
        fieldPermissions.some(({ field }) => field === 'Example__c.Master__c'),
        false
    );
    assert.equal(
        fieldPermissions.some(({ field }) => field === 'Example__c.Required__c'),
        false
    );
    assert.deepEqual(
        conversion.report.requiresValidation
            .filter(({ sourceElement }) => sourceElement === 'fieldPermissions')
            .map(({ action, name, reason }) => ({ action, name, reason })),
        [
            { action: 'normalized', name: 'Example__c.Formula__c', reason: undefined },
            { action: 'omitted', name: 'Example__c.Master__c', reason: 'masterDetail' },
            { action: 'omitted', name: 'Example__c.Required__c', reason: 'required' }
        ]
    );
});

test('fieldPermissionsの項目API名からobjectsディレクトリ外を参照させない', () => {
    // パスとして解釈できる文字列を有効な項目API名の位置へ差し込む。
    const baseXml = fs.readFileSync(fixtureProfilePath, 'utf8');
    const invalidFieldApiNames = [
        'Account.../../../../outside',
        'Account.Name/Outside',
        'Account.Name\\Outside',
        'Account.Name.Extra'
    ];

    // Unix、Windows、複数ドットの各表記を変換開始前に拒否する。
    for (const invalidFieldApiName of invalidFieldApiNames) {
        const profileXml = baseXml.replace('Example__c.Editable__c', invalidFieldApiName);

        assert.throws(() => convertFixture(profileXml), /fieldPermissions\.fieldの形式が不正です/);
    }
});

test('項目定義ファイルがなくても参照・編集権限を維持し、不足通知を記録しない', () => {
    // 1項目のローカルmetadataだけが存在しない状態を再現する。
    const conversion = convertFixture(undefined, {
        existsSync(metadataPath) {
            return metadataPath.endsWith('Missing__c.field-meta.xml') ? false : fs.existsSync(metadataPath);
        }
    });
    const fields = toArray(xmlParser.parse(conversion.permissionSetXml).PermissionSet.fieldPermissions);

    assert.equal(conversion.canWrite, true);
    assert.deepEqual(
        fields.find(({ field }) => field === 'Example__c.Missing__c'),
        {
            editable: 'true',
            field: 'Example__c.Missing__c',
            readable: 'true'
        }
    );
    assert.equal(conversion.permissionSetXml, convertFixture().permissionSetXml);
    assert.ok(conversion.report.converted.some(({ name }) => name === 'Example__c.Missing__c'));
    for (const category of ['requiresValidation', 'skippedDisabled', 'skippedUnsupported', 'unsupportedUnknown']) {
        assert.equal(
            conversion.report[category].some(({ name }) => name === 'Example__c.Missing__c'),
            false
        );
    }
});

test('fieldPermissionsで省略されたreadableをfalseとして扱う', () => {
    // 無効な項目権限からreadableを省略し、Permission Setへ出力されないことを確認する。
    const profileXml = fs.readFileSync(fixtureProfilePath, 'utf8').replace('        <readable>false</readable>\n', '');
    const conversion = convertFixture(profileXml);
    const fields = toArray(xmlParser.parse(conversion.permissionSetXml).PermissionSet.fieldPermissions);

    assert.equal(
        fields.some(({ field }) => field === 'Example__c.Unreadable__c'),
        false
    );
    assert.ok(conversion.report.skippedDisabled.some(({ name }) => name === 'Example__c.Unreadable__c'));
});

test('接続組織由来のオブジェクト権限を生成内容へ追加しない', () => {
    // 旧APIの組織権限入力を渡してもローカルProfileにないDocument権限を生成しないことを確認する。
    const conversion = convertFixture(undefined, {
        orgObjectPermissionsByApiName: new Map([
            ['Document', { allowCreate: true, allowRead: true, object: 'Document' }]
        ])
    });
    const objectPermissions = toArray(xmlParser.parse(conversion.permissionSetXml).PermissionSet.objectPermissions);

    assert.deepEqual(
        objectPermissions.map(({ object }) => object),
        ['Example__c']
    );
    assert.deepEqual(conversion.report.converted.find(({ name }) => name === 'Example__c').sources, ['profileXml']);
});

test('Profileで省略されたobjectPermissionsの必須booleanをfalseで補完する', () => {
    // Profileで省略可能なfalse値を削った入力を変換する。
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace('        <allowDelete>false</allowDelete>\n', '')
        .replace('        <modifyAllRecords>false</modifyAllRecords>\n', '')
        .replace('        <viewAllRecords>false</viewAllRecords>\n', '');
    const objectPermission = xmlParser.parse(convertFixture(profileXml).permissionSetXml).PermissionSet
        .objectPermissions;

    assert.equal(objectPermission.allowDelete, 'false');
    assert.equal(objectPermission.modifyAllRecords, 'false');
    assert.equal(objectPermission.viewAllRecords, 'false');
});

test('公開ドキュメント管理権限が要求するDocument CRUDを補完する', () => {
    // ProfileにEditPublicDocumentsだけがあり、依存するDocument権限が省略された状態を再現する。
    const baseXml = fs.readFileSync(fixtureProfilePath, 'utf8');
    const profileXml = baseXml.replace(
        '</Profile>',
        '    <userPermissions>\n        <enabled>true</enabled>\n        <name>EditPublicDocuments</name>\n    </userPermissions>\n</Profile>'
    );
    const conversion = convertFixture(profileXml);
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;
    const documentPermission = toArray(permissionSet.objectPermissions).find(({ object }) => object === 'Document');

    // Metadata APIが要求するDocumentの作成、削除、編集、参照を明示してdeploy可能な形にする。
    assert.deepEqual(documentPermission, {
        allowCreate: 'true',
        allowDelete: 'true',
        allowEdit: 'true',
        allowRead: 'true',
        modifyAllRecords: 'false',
        object: 'Document',
        viewAllRecords: 'false'
    });
    // Profileに明示されたEditPublicDocuments自体もPermission Setへ維持する。
    assert.ok(
        toArray(permissionSet.userPermissions).some(
            ({ enabled, name }) => enabled === 'true' && name === 'EditPublicDocuments'
        )
    );
    // 推測ではなくUser Permissionの依存補完として監査レポートへ残す。
    assert.ok(
        conversion.report.converted.some(
            ({ action, name, targetName }) =>
                action === 'addedDependency' && name === 'EditPublicDocuments' && targetName === 'Document'
        )
    );
});

test('既存Document権限が不足する場合だけ公開ドキュメント管理の依存権限を追加する', () => {
    // ProfileにDocumentの参照権限だけが明示されている状態を再現する。
    const baseXml = fs.readFileSync(fixtureProfilePath, 'utf8');
    const profileXml = baseXml.replace(
        '</Profile>',
        [
            '    <objectPermissions>',
            '        <allowCreate>false</allowCreate>',
            '        <allowDelete>false</allowDelete>',
            '        <allowEdit>false</allowEdit>',
            '        <allowRead>true</allowRead>',
            '        <modifyAllRecords>false</modifyAllRecords>',
            '        <object>Document</object>',
            '        <viewAllRecords>false</viewAllRecords>',
            '    </objectPermissions>',
            '    <userPermissions>',
            '        <enabled>true</enabled>',
            '        <name>EditPublicDocuments</name>',
            '    </userPermissions>',
            '</Profile>'
        ].join('\n')
    );
    const conversion = convertFixture(profileXml);
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;
    const documentPermission = toArray(permissionSet.objectPermissions).find(({ object }) => object === 'Document');
    const dependencyReport = conversion.report.converted.find(
        ({ action, name }) => action === 'addedDependency' && name === 'EditPublicDocuments'
    );

    // 既存の参照権限を維持し、不足する作成、削除、編集だけを追加する。
    assert.deepEqual(documentPermission, {
        allowCreate: 'true',
        allowDelete: 'true',
        allowEdit: 'true',
        allowRead: 'true',
        modifyAllRecords: 'false',
        object: 'Document',
        viewAllRecords: 'false'
    });
    assert.deepEqual(dependencyReport.addedPermissions, ['allowCreate', 'allowDelete', 'allowEdit']);
});

test('HTMLテンプレート編集権限が要求するDocument参照権限を補完する', () => {
    // ProfileにEditHtmlTemplatesだけがあり、依存するDocument参照権限が省略された状態を再現する。
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace(
            '</Profile>',
            '    <userPermissions>\n        <enabled>true</enabled>\n        <name>EditHtmlTemplates</name>\n    </userPermissions>\n</Profile>'
        );
    const conversion = convertFixture(profileXml);
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;
    const documentPermission = toArray(permissionSet.objectPermissions).find(({ object }) => object === 'Document');
    const dependencyReport = conversion.report.converted.find(
        ({ action, name }) => action === 'addedDependency' && name === 'EditHtmlTemplates'
    );

    // EditHtmlTemplatesの依存権限としてDocumentの参照だけを追加する。
    assert.deepEqual(documentPermission, {
        allowCreate: 'false',
        allowDelete: 'false',
        allowEdit: 'false',
        allowRead: 'true',
        modifyAllRecords: 'false',
        object: 'Document',
        viewAllRecords: 'false'
    });
    assert.deepEqual(dependencyReport.addedPermissions, ['allowRead']);
});

test('すべてのデータの参照権限が要求するDocumentの全レコード参照権限を補完する', () => {
    // ProfileにViewAllDataだけがあり、依存するDocumentのObject Permissionが省略された状態を再現する。
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace(
            '<enabled>false</enabled>\n        <name>ViewAllData</name>',
            '<enabled>true</enabled>\n        <name>ViewAllData</name>'
        );
    const conversion = convertFixture(profileXml);
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;
    const userPermissionNames = toArray(permissionSet.userPermissions).map(({ name }) => name);
    const documentPermission = toArray(permissionSet.objectPermissions).find(({ object }) => object === 'Document');
    const dependencyReport = conversion.report.converted.find(
        ({ action, name, targetName }) =>
            action === 'addedDependency' && name === 'ViewAllData' && targetName === 'Document'
    );

    // 未定義のUser Permissionを作らず、Documentの参照と全レコード参照を補完する。
    assert.equal(userPermissionNames.includes('ViewAllData'), true);
    assert.equal(userPermissionNames.includes('ViewAllDocuments'), false);
    assert.deepEqual(documentPermission, {
        allowCreate: 'false',
        allowDelete: 'false',
        allowEdit: 'false',
        allowRead: 'true',
        modifyAllRecords: 'false',
        object: 'Document',
        viewAllRecords: 'true'
    });
    assert.deepEqual(dependencyReport.addedPermissions, ['allowRead', 'viewAllRecords']);
});

test('Documentの全レコード参照権限が既にある場合は依存権限を重複追加しない', () => {
    // ProfileにViewAllDataと必要なDocumentのObject Permissionが両方ある状態を再現する。
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace(
            '<enabled>false</enabled>\n        <name>ViewAllData</name>',
            '<enabled>true</enabled>\n        <name>ViewAllData</name>'
        )
        .replace(
            '</Profile>',
            [
                '    <objectPermissions>',
                '        <allowCreate>false</allowCreate>',
                '        <allowDelete>false</allowDelete>',
                '        <allowEdit>false</allowEdit>',
                '        <allowRead>true</allowRead>',
                '        <modifyAllRecords>false</modifyAllRecords>',
                '        <object>Document</object>',
                '        <viewAllRecords>true</viewAllRecords>',
                '    </objectPermissions>',
                '</Profile>'
            ].join('\n')
        );
    const conversion = convertFixture(profileXml);
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;
    const documentPermissions = toArray(permissionSet.objectPermissions).filter(({ object }) => object === 'Document');

    // 既存の依存権限を維持し、追加依存のレポートは作らない。
    assert.equal(documentPermissions.length, 1);
    assert.equal(documentPermissions[0].viewAllRecords, 'true');
    assert.equal(
        conversion.report.converted.some(({ action, name }) => action === 'addedDependency' && name === 'ViewAllData'),
        false
    );
});

test('Entitlementの参照権限が要求するAccountの参照権限を補完する', () => {
    // ProfileにEntitlementの参照権限だけがあり、依存するAccount権限が省略された状態を再現する。
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace(
            '</Profile>',
            [
                '    <objectPermissions>',
                '        <allowCreate>false</allowCreate>',
                '        <allowDelete>false</allowDelete>',
                '        <allowEdit>false</allowEdit>',
                '        <allowRead>true</allowRead>',
                '        <modifyAllRecords>false</modifyAllRecords>',
                '        <object>Entitlement</object>',
                '        <viewAllRecords>false</viewAllRecords>',
                '    </objectPermissions>',
                '</Profile>'
            ].join('\n')
        );
    const conversion = convertFixture(profileXml);
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;
    const accountPermission = toArray(permissionSet.objectPermissions).find(({ object }) => object === 'Account');
    const entitlementPermission = toArray(permissionSet.objectPermissions).find(
        ({ object }) => object === 'Entitlement'
    );
    const dependencyReport = conversion.report.converted.find(
        ({ action, name, targetName }) =>
            action === 'addedDependency' && name === 'Entitlement' && targetName === 'Account'
    );

    // Entitlementの参照権限を維持し、Metadata APIが要求するAccountの参照権限を追加する。
    assert.equal(entitlementPermission.allowRead, 'true');
    assert.deepEqual(accountPermission, {
        allowCreate: 'false',
        allowDelete: 'false',
        allowEdit: 'false',
        allowRead: 'true',
        modifyAllRecords: 'false',
        object: 'Account',
        viewAllRecords: 'false'
    });
    assert.deepEqual(dependencyReport.addedPermissions, ['allowRead']);
});

test('Accountの参照権限が既にある場合はEntitlementの依存権限を重複追加しない', () => {
    // ProfileにEntitlementとAccountの参照権限が両方ある状態を再現する。
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace(
            '</Profile>',
            [
                '    <objectPermissions>',
                '        <allowCreate>false</allowCreate>',
                '        <allowDelete>false</allowDelete>',
                '        <allowEdit>false</allowEdit>',
                '        <allowRead>true</allowRead>',
                '        <modifyAllRecords>false</modifyAllRecords>',
                '        <object>Account</object>',
                '        <viewAllRecords>false</viewAllRecords>',
                '    </objectPermissions>',
                '    <objectPermissions>',
                '        <allowCreate>false</allowCreate>',
                '        <allowDelete>false</allowDelete>',
                '        <allowEdit>false</allowEdit>',
                '        <allowRead>true</allowRead>',
                '        <modifyAllRecords>false</modifyAllRecords>',
                '        <object>Entitlement</object>',
                '        <viewAllRecords>false</viewAllRecords>',
                '    </objectPermissions>',
                '</Profile>'
            ].join('\n')
        );
    const conversion = convertFixture(profileXml);
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;
    const accountPermissions = toArray(permissionSet.objectPermissions).filter(({ object }) => object === 'Account');

    // 既存のAccount参照権限を維持し、追加依存のレポートは作らない。
    assert.equal(accountPermissions.length, 1);
    assert.equal(accountPermissions[0].allowRead, 'true');
    assert.equal(
        conversion.report.converted.some(({ action, name }) => action === 'addedDependency' && name === 'Entitlement'),
        false
    );
});

test('Profile固有設定と無効権限を監査レポートへ分類する', () => {
    // 代表Profileを変換してProfile残置、無効、未知の分類を確認する。
    const { report } = convertFixture();

    assert.ok(report.retainedInProfile.some(({ sourceElement }) => sourceElement === 'layoutAssignments'));
    assert.ok(
        report.retainedInProfile.some(
            ({ name, sourceElement }) => sourceElement === 'applicationVisibilities' && name === 'Test_App'
        )
    );
    assert.ok(
        report.converted.some(
            ({ name, sourceElement }) => sourceElement === 'applicationVisibilities' && name === 'Test_App'
        )
    );
    assert.ok(
        report.skippedDisabled.some(
            ({ name, sourceElement }) => sourceElement === 'applicationVisibilities' && name === 'Hidden_App'
        )
    );
    assert.ok(report.skippedDisabled.some(({ name }) => name === 'DisabledController'));
    assert.ok(report.skippedDisabled.some(({ name }) => name === 'Hidden__c'));
    assert.equal(report.unsupportedUnknown.length, 0);
});

test('Chatter限定の制約を通常ライセンスへ適用しない', () => {
    // User Licenseとユーザー権限名を変更し、Profile XMLの付与内容が維持されることを確認する。
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace('<userLicense>Salesforce Platform</userLicense>', '<userLicense>Salesforce</userLicense>')
        .replace('<name>RunReports</name>', '<name>AssignTopics</name>');
    const permissionSet = xmlParser.parse(convertFixture(profileXml).permissionSetXml).PermissionSet;

    assert.equal(permissionSet.license, 'Salesforce');
    assert.equal(
        toArray(permissionSet.userPermissions).some(({ name }) => name === 'AssignTopics'),
        true
    );
    assert.equal(toArray(permissionSet.tabSettings).length, 2);
    assert.equal(toArray(permissionSet.fieldPermissions).length, 3);
    assert.deepEqual(permissionSet.pageAccesses, { apexPage: 'EnabledPage', enabled: 'true' });
});

test('Chatterは制約対象だけを省略し、その他の権限と依存ペアを維持する', () => {
    const names = [
        'AssignTopics',
        'CreateTopics',
        'EditTopics',
        'AddDirectMessageMembers',
        'RemoveDirectMessageMembers',
        'FuturePermission'
    ];
    const baseXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace(
            '</Profile>',
            `${names.map((name) => `<userPermissions><enabled>true</enabled><name>${name}</name></userPermissions>`).join('')}</Profile>`
        );
    const baseline = xmlParser.parse(convertFixture(baseXml).permissionSetXml).PermissionSet;
    for (const license of ['Chatter Free', 'Chatter External']) {
        const profileXml = baseXml.replace(
            '<userLicense>Salesforce Platform</userLicense>',
            `<userLicense>${license}</userLicense>`
        );
        const conversion = convertFixture(profileXml);
        const actual = xmlParser.parse(conversion.permissionSetXml).PermissionSet;
        const expected = { ...baseline, license };
        delete expected.applicationVisibilities;
        delete expected.fieldPermissions;
        delete expected.tabSettings;
        expected.userPermissions = expected.userPermissions.filter(
            ({ name }) => !['AssignTopics', 'CreateTopics', 'EditTopics'].includes(name)
        );
        assert.equal(conversion.canWrite, true);
        assert.deepEqual(actual, expected);
        assert.equal(conversion.report.summary.skippedUnsupported, 11);
        const profile = xmlParser.parse(profileXml).Profile;
        for (const skipped of conversion.report.skippedUnsupported) {
            assert.equal(skipped.reason, 'userLicenseDoesNotAllowPermission');
            assert.equal(skipped.userLicense, license);
            assert.ok(
                toArray(profile[skipped.sourceElement]).some(
                    (entry) => JSON.stringify(entry) === JSON.stringify(skipped.value)
                )
            );
            assert.equal(
                conversion.report.converted.some(
                    ({ sourceElement, name }) => sourceElement === skipped.sourceElement && name === skipped.name
                ),
                false
            );
        }
    }
});

test('Chatterの無効な設定はライセンス制約ではなく無効設定として分類する', () => {
    const xml =
        '<Profile xmlns="http://soap.sforce.com/2006/04/metadata"><userLicense>Chatter Free</userLicense><applicationVisibilities><application>Hidden_App</application><default>false</default><visible>false</visible></applicationVisibilities><fieldPermissions><field>Example__c.Hidden__c</field><editable>false</editable><readable>false</readable></fieldPermissions><tabVisibilities><tab>Hidden__c</tab><visibility>Hidden</visibility></tabVisibilities><userPermissions><name>AssignTopics</name><enabled>false</enabled></userPermissions></Profile>';
    const conversion = convertFixture(xml);
    assert.equal(conversion.canWrite, true);
    assert.equal(conversion.report.summary.skippedDisabled, 4);
    assert.equal(conversion.report.summary.skippedUnsupported, 0);
});

test('Chatterでも矛盾・不正値・重複をライセンススキップで隠さない', () => {
    const baseXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace('<userLicense>Salesforce Platform</userLicense>', '<userLicense>Chatter External</userLicense>');
    const contradiction = convertFixture(baseXml.replace('<readable>true</readable>', '<readable>false</readable>'));
    assert.equal(contradiction.canWrite, false);
    assert.ok(contradiction.report.unsupportedUnknown.some(({ name }) => name === 'Example__c.Editable__c'));
    assert.throws(
        () => convertFixture(baseXml.replace('<editable>true</editable>', '<editable>invalid</editable>')),
        /trueまたはfalse/
    );
    assert.throws(
        () =>
            convertFixture(
                baseXml.replace(
                    '</Profile>',
                    '<userPermissions><enabled>true</enabled><name>RunReports</name></userPermissions></Profile>'
                )
            ),
        /重複/
    );
    const invalidTab = convertFixture(baseXml.replace('<visibility>DefaultOn</visibility>', '<visibility/>'));
    assert.equal(invalidTab.canWrite, false);
});

test('Chatter OnlyとChatter PlusへFree・Externalの権限制約を拡大しない', () => {
    for (const license of ['Chatter Only', 'Chatter Plus']) {
        // Assigned Appsの別方針と混同せず、今回のFLS・タブ・システム権限制約だけを検証する。
        const xml = fs
            .readFileSync(fixtureProfilePath, 'utf8')
            .replace('<userLicense>Salesforce Platform</userLicense>', `<userLicense>${license}</userLicense>`)
            .replace(/<applicationVisibilities>[\s\S]*?<\/applicationVisibilities>/gu, '')
            .replace('<name>RunReports</name>', '<name>AssignTopics</name>');
        const conversion = convertFixture(xml);
        const actual = xmlParser.parse(conversion.permissionSetXml).PermissionSet;
        assert.equal(conversion.canWrite, true);
        assert.equal(conversion.report.summary.skippedUnsupported, 0);
        assert.equal(toArray(actual.fieldPermissions).length, 3);
        assert.equal(toArray(actual.tabSettings).length, 2);
        assert.equal(actual.userPermissions.name, 'AssignTopics');
    }
});

test('ApiUserOnlyが有効なProfileではVisualforceページアクセスをProfileへ残す', () => {
    // ライセンス名は変更せず、Profile XMLへAPI専用権限だけを追加する。
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace(
            '    <pageAccesses>\n        <apexPage>EnabledPage</apexPage>\n        <enabled>true</enabled>\n    </pageAccesses>',
            [
                '    <pageAccesses>',
                '        <apexPage>EnabledPage</apexPage>',
                '        <enabled>true</enabled>',
                '    </pageAccesses>',
                '    <pageAccesses>',
                '        <apexPage>DisabledPage</apexPage>',
                '        <enabled>false</enabled>',
                '    </pageAccesses>'
            ].join('\n')
        )
        .replace(
            '    <userPermissions>\n        <enabled>true</enabled>\n        <name>RunReports</name>\n    </userPermissions>',
            [
                '    <userPermissions>',
                '        <enabled>true</enabled>',
                '        <name>ApiUserOnly</name>',
                '    </userPermissions>',
                '    <userPermissions>',
                '        <enabled>true</enabled>',
                '        <name>RunReports</name>',
                '    </userPermissions>'
            ].join('\n')
        );
    const conversion = convertFixture(profileXml);
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;
    const omittedPage = conversion.report.retainedInProfile.find(
        ({ action, sourceElement }) => action === 'omitted' && sourceElement === 'pageAccesses'
    );

    // API専用権限とApexクラスは維持し、Visualforceページだけを除外する。
    assert.equal(
        toArray(permissionSet.userPermissions).some(({ name }) => name === 'ApiUserOnly'),
        true
    );
    assert.deepEqual(permissionSet.classAccesses, { apexClass: 'EnabledController', enabled: 'true' });
    assert.equal(permissionSet.pageAccesses, undefined);
    assert.equal(
        conversion.report.skippedDisabled.some(({ name, sourceElement }) => {
            return name === 'DisabledPage' && sourceElement === 'pageAccesses';
        }),
        true
    );
    assert.deepEqual(omittedPage, {
        action: 'omitted',
        message:
            'ApiUserOnly=trueのProfileではVisualforceページアクセスを利用できないためPermission Setへ出力しません。',
        name: 'EnabledPage',
        reason: 'apiUserOnly',
        sourceElement: 'pageAccesses'
    });
});

test('ApiUserOnlyが無効なProfileではVisualforceページアクセスを維持する', () => {
    // 無効なAPI専用権限を追加し、ライセンス名ではなく有効値で判定する。
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace(
            '    <userPermissions>\n        <enabled>true</enabled>\n        <name>RunReports</name>\n    </userPermissions>',
            [
                '    <userPermissions>',
                '        <enabled>false</enabled>',
                '        <name>ApiUserOnly</name>',
                '    </userPermissions>',
                '    <userPermissions>',
                '        <enabled>true</enabled>',
                '        <name>RunReports</name>',
                '    </userPermissions>'
            ].join('\n')
        );
    const conversion = convertFixture(profileXml);
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;

    assert.deepEqual(permissionSet.pageAccesses, { apexPage: 'EnabledPage', enabled: 'true' });
    assert.equal(
        conversion.report.skippedDisabled.some(({ name, sourceElement }) => {
            return name === 'ApiUserOnly' && sourceElement === 'userPermissions';
        }),
        true
    );
});

test('未対応のProfile要素と子要素だけをスキップし、既知の権限は同じXMLへ変換する', () => {
    // 未知の直下要素と未知の子要素をそれぞれ追加する。
    const baseXml = fs.readFileSync(fixtureProfilePath, 'utf8');
    const unknownElement = convertFixture(
        baseXml.replace(
            '<userLicense>',
            '<futurePermission><enabled>true</enabled></futurePermission>\n    <userLicense>'
        )
    );
    const unknownChild = convertFixture(
        baseXml.replace(
            '<visible>true</visible>',
            '<visible>true</visible>\n        <futureDefault>true</futureDefault>'
        )
    );

    const baseline = convertFixture(baseXml);
    for (const conversion of [unknownElement, unknownChild]) {
        assert.equal(conversion.canWrite, true);
        assert.equal(conversion.permissionSetXml, baseline.permissionSetXml);
        assert.equal(conversion.report.summary.skippedUnsupported, 1);
        assert.equal(conversion.report.summary.unsupportedUnknown, 0);
    }
    assert.equal(unknownElement.report.skippedUnsupported[0].sourceElement, 'futurePermission');
    assert.deepEqual(unknownElement.report.skippedUnsupported[0].value, { enabled: 'true' });
    assert.equal(unknownChild.report.skippedUnsupported[0].childElement, 'futureDefault');
    assert.equal(unknownChild.report.skippedUnsupported[0].value, 'true');
});

test('各権限分類の未対応子要素を省略しても、既知の設定値やカスタム項目権限を維持する', () => {
    const baseXml = fs.readFileSync(fixtureProfilePath, 'utf8');
    const baseline = convertFixture(baseXml);
    for (const section of [
        'applicationVisibilities',
        'classAccesses',
        'fieldPermissions',
        'objectPermissions',
        'pageAccesses',
        'recordTypeVisibilities',
        'tabVisibilities',
        'userPermissions'
    ]) {
        assert.ok(baseXml.includes(`<${section}>`), section);
        const conversion = convertFixture(
            baseXml.replace(
                `<${section}>`,
                `<${section}><futureSetting><customName>Arbitrary__c</customName></futureSetting>`
            )
        );
        assert.equal(conversion.canWrite, true, section);
        assert.equal(conversion.permissionSetXml, baseline.permissionSetXml, section);
        assert.equal(conversion.report.skippedUnsupported.length, 1, section);
        assert.equal(conversion.report.skippedUnsupported[0].sourceElement, section);
        assert.deepEqual(conversion.report.skippedUnsupported[0].value, { customName: 'Arbitrary__c' });
    }
});

test('未対応のタブ表示状態だけをスキップし、状態の欠落や不正な型はエラーにする', () => {
    const baseXml = fs.readFileSync(fixtureProfilePath, 'utf8');
    const conversion = convertFixture(
        baseXml.replace(
            '</Profile>',
            '<tabVisibilities><tab>Future__c</tab><visibility>FutureState</visibility></tabVisibilities></Profile>'
        )
    );
    assert.equal(conversion.canWrite, true);
    assert.equal(conversion.permissionSetXml, convertFixture(baseXml).permissionSetXml);
    assert.equal(conversion.report.skippedUnsupported[0].name, 'Future__c');
    assert.equal(conversion.report.skippedUnsupported[0].value, 'FutureState');
    for (const visibility of ['', '<visibility/>', '<visibility><nested>true</nested></visibility>']) {
        const invalid = convertFixture(
            baseXml.replace(
                '</Profile>',
                `<tabVisibilities><tab>Future__c</tab>${visibility}</tabVisibilities></Profile>`
            )
        );
        assert.equal(invalid.canWrite, false);
        assert.equal(invalid.report.summary.unsupportedUnknown, 1);
    }
});

test('スキップ対象と矛盾した項目権限が同居しても、矛盾による生成停止を維持する', () => {
    const baseXml = fs.readFileSync(fixtureProfilePath, 'utf8');
    const conversion = convertFixture(
        baseXml.replace(
            '</Profile>',
            '<futurePermission>true</futurePermission><fieldPermissions><editable>true</editable><field>Example__c.Invalid__c</field><readable>false</readable></fieldPermissions></Profile>'
        )
    );
    assert.equal(conversion.canWrite, false);
    assert.equal(conversion.report.summary.skippedUnsupported, 1);
    assert.equal(conversion.report.summary.unsupportedUnknown, 1);
    assert.match(conversion.report.unsupportedUnknown[0].message, /editable=trueかつreadable=false/);
});

test('不正XML、重複権限、API名とラベルの長さ違反を拒否する', () => {
    // 変換結果を曖昧にする入力を個別に与える。
    const duplicateXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace(
            '</Profile>',
            '    <userPermissions>\n        <enabled>true</enabled>\n        <name>RunReports</name>\n    </userPermissions>\n</Profile>'
        );

    assert.throws(() => convertFixture('<Profile>'), /XML形式が不正/);
    assert.throws(() => convertFixture(duplicateXml), /重複した設定があります: RunReports/);
    assert.throws(() => convertFixture(undefined, { permissionSetApiName: `A${'a'.repeat(80)}` }), /API名は80文字以内/);
    assert.throws(() => convertFixture(undefined, { permissionSetLabel: 'あ'.repeat(81) }), /ラベルは80文字以内/);
});

test('Metadata APIで必須のProfile default値がない入力を拒否する', () => {
    const baseXml = fs.readFileSync(fixtureProfilePath, 'utf8');
    const missingApplicationDefault = baseXml.replace(
        '        <default>true</default>\n        <visible>true</visible>',
        '        <visible>true</visible>'
    );
    const missingRecordTypeDefault = baseXml.replace(
        '    <recordTypeVisibilities>\n        <default>true</default>',
        '    <recordTypeVisibilities>'
    );

    assert.throws(
        () => convertFixture(missingApplicationDefault),
        /applicationVisibilities\.Test_App\.defaultはtrueまたはfalse/
    );
    assert.throws(
        () => convertFixture(missingRecordTypeDefault),
        /recordTypeVisibilities\.Example__c\.Business\.defaultはtrueまたはfalse/
    );
});

test('追加されたProfile権限を固定件数に依存せず内容比較する', () => {
    // Git管理fixtureへ有効なクラスアクセスを追加する。
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace(
            '</Profile>',
            '    <classAccesses>\n        <apexClass>AdditionalController</apexClass>\n        <enabled>true</enabled>\n    </classAccesses>\n</Profile>'
        );
    // 追加後のProfile XMLを同じ変換処理へ渡す。
    const conversion = convertFixture(profileXml);
    // 生成されたPermission Setを要素単位で確認できる形式へ解析する。
    const permissionSet = xmlParser.parse(conversion.permissionSetXml).PermissionSet;

    // 権限数を固定せず、追加した権限を含む入力全体との意味的一致を確認する。
    assert.equal(conversion.canWrite, true);
    assert.equal(conversion.report.schemaVersion, 3);
    assert.equal('profileId' in conversion.report.source, false);
    assert.equal(
        toArray(permissionSet.classAccesses).some(({ apexClass }) => apexClass === 'AdditionalController'),
        true
    );
    assertProfilePermissionEquivalence({ conversion, profileXml });
});

test('Profileファイル名とUser Licenseからmetadata名、仮API名、ラベルを組織非接続で生成する', () => {
    // percent encodingされたProfileファイル名を論理fullNameへ変換する。
    assert.equal(decodeProfileFileName('Custom%3A Sales Profile.profile-meta.xml'), 'Custom: Sales Profile');
    // User License、実行日時、Profile連番からSalesforceの制約を満たす仮API名を生成する。
    assert.equal(
        createTemporaryPermissionSetApiName({
            runIdentifier: fixedRunDirectoryName,
            sequence: 1,
            userLicense: 'Salesforce Platform'
        }),
        fixedPlatformTemporaryApiName
    );
    // 実行識別子が異なる場合は、前回のPermission Setと衝突しない仮API名を生成する。
    assert.notEqual(
        createTemporaryPermissionSetApiName({
            runIdentifier: `${fixedRunDirectoryName}-0001`,
            sequence: 1,
            userLicense: 'Salesforce Platform'
        }),
        fixedPlatformTemporaryApiName
    );
    // 同じ実行内の連番が異なる場合も別の仮API名を生成する。
    assert.notEqual(
        createTemporaryPermissionSetApiName({
            runIdentifier: fixedRunDirectoryName,
            sequence: 2,
            userLicense: 'Salesforce Platform'
        }),
        fixedPlatformTemporaryApiName
    );
    // 不正な実行識別子とProfile連番を仮API名へ使用しない。
    assert.throws(
        () =>
            createTemporaryPermissionSetApiName({
                runIdentifier: 'invalid',
                sequence: 1,
                userLicense: 'Salesforce'
            }),
        /実行識別子が不正/
    );
    assert.throws(
        () =>
            createTemporaryPermissionSetApiName({
                runIdentifier: fixedRunDirectoryName,
                sequence: 0,
                userLicense: 'Salesforce'
            }),
        /1以上9999以下/
    );
    assert.throws(
        () =>
            createTemporaryPermissionSetApiName({
                runIdentifier: fixedRunDirectoryName,
                sequence: 10_000,
                userLicense: 'Salesforce'
            }),
        /1以上9999以下/
    );
    // User License内の空白と記号を除去し、API名の区切りと混同させない。
    assert.equal(normalizeUserLicenseForApiName('Work.com Only'), 'WorkcomOnly');
    assert.equal(
        createTemporaryPermissionSetApiName({
            runIdentifier: fixedRunDirectoryName,
            sequence: 1,
            userLicense: 'Salesforce Integration'
        }),
        'ProfileConversion_SalesforceIntegration_20260902_051922_123_0001'
    );
    // 空またはAPI名へ変換できないUser Licenseを推測で補正しない。
    assert.throws(
        () =>
            createTemporaryPermissionSetApiName({
                runIdentifier: fixedRunDirectoryName,
                sequence: 1,
                userLicense: ''
            }),
        /User Licenseを指定/
    );
    assert.throws(() => normalizeUserLicenseForApiName('日本語'), /API名へ変換できません/);
    // 長いUser Licenseは32文字へ制限し、出力先重複連番を含む最長形式も80文字以内にする。
    assert.equal(maxUserLicenseApiNameLength, 32);
    assert.equal(normalizeUserLicenseForApiName('A'.repeat(50)), 'A'.repeat(32));
    assert.equal(
        createTemporaryPermissionSetApiName({
            runIdentifier: `${fixedRunDirectoryName}-0001`,
            sequence: 9_999,
            userLicense: 'A'.repeat(50)
        }).length,
        80
    );
    // User License内のアンダースコアも区切りとして残さない。
    assert.equal(normalizeUserLicenseForApiName('Salesforce_Platform'), 'SalesforcePlatform');
    // Guest User Licenseを汎用Permission Setの移行対象外として判定する。
    assert.equal(isGuestUserLicense('Guest User License'), true);
    assert.equal(isGuestUserLicense('GuestUserLicence'), true);
    assert.equal(isGuestUserLicense('Field Service Guest User'), false);
    // ChatterはProfile全体ではなく、変換時に制約対象の権限だけを省略する。
    assert.equal(getExcludedUserLicenseReason('Chatter Free'), undefined);
    assert.equal(getExcludedUserLicenseReason('Salesforce Platform'), undefined);
    // Profile metadata fullNameへ実行識別子と連番を加えて表示ラベルも一意にする。
    assert.equal(
        createPermissionSetLabel({
            profileFullName: 'Admin',
            runIdentifier: fixedRunDirectoryName,
            sequence: 1
        }),
        'Admin 20260902-051922-123 0001'
    );
    assert.equal(
        createPermissionSetLabel({
            profileFullName: '日本語プロファイル',
            runIdentifier: fixedRunDirectoryName,
            sequence: 2
        }),
        '日本語プロファイル 20260902-051922-123 0002'
    );
    // 長いProfile名は一意なsuffixを維持したまま80文字へ収める。
    const longLabel = createPermissionSetLabel({
        profileFullName: 'あ'.repeat(81),
        runIdentifier: `${fixedRunDirectoryName}-0001`,
        sequence: 9_999
    });
    assert.equal(longLabel.length, 80);
    assert.equal(longLabel.endsWith(' 20260902-051922-123-0001 9999'), true);
});

test('Profile全体除外を特定ライセンスだけへ限定し理由を簡潔に明示する', () => {
    for (const license of ['Guest User License', 'GuestUserLicence']) {
        const reason = getExcludedUserLicenseReason(license);
        assert.match(reason, /対象外です。$/);
        assert.doesNotMatch(reason, /未検証|確認できない|維持してください/);
    }

    // 名前の一部が似ていても、別製品や別ライセンスを一律除外しない。
    for (const license of [
        'Chatter Free',
        'Chatter External',
        'Chatter Only',
        'Chatter Plus',
        'Field Service Guest User',
        'Field Service Guest User License',
        'Salesforce',
        'Salesforce Platform',
        'Salesforce Integration',
        'Customer Community'
    ]) {
        assert.equal(getExcludedUserLicenseReason(license), undefined, license);
    }
});

test('CLI引数とProfileパス設定を限定する', () => {
    // 対応引数だけを受け付け、廃止済みの組織指定を拒否する。
    assert.deepEqual(parseArguments([]), { dryRun: false });
    assert.deepEqual(parseArguments(['--dry-run']), { dryRun: true });
    assert.equal(parseArguments(['--config', 'profiles.txt']).configPath, 'profiles.txt');
    assert.equal(parseArguments(['--objects-dir', 'objects']).objectsDirectory, 'objects');
    assert.throws(() => parseArguments(['--compatibility-rules', 'rules.json']), /未対応の引数/);
    assert.throws(() => parseArguments(['--target-org', 'org']), /未対応の引数/);
    assert.throws(() => parseArguments(['--profile-id', '00e000000000001']), /未対応の引数/);
    assert.throws(() => parseArguments(['--overwrite']), /未対応の引数/);
});

test('設定ファイルのコメントと空行を無視してローカルProfileを解決する', () => {
    // コメント付き設定を読み込み、ファイル名をpercent decodeしたfullNameへ変換する。
    const project = createTestProject({
        configLines: ['# 1行に1つ指定', '', 'force-app/main/default/profiles/Custom%3A Sales Profile.profile-meta.xml'],
        fileName: 'Custom%3A Sales Profile.profile-meta.xml'
    });

    try {
        const profiles = loadConfiguredProfiles({
            configPath: project.configPath,
            profileRoot: path.join(project.projectRoot, 'force-app/main/default/profiles'),
            projectRoot: project.projectRoot,
            readFileSync: fs.readFileSync
        });

        assert.equal(profiles.length, 1);
        assert.equal(profiles[0].fullName, 'Custom: Sales Profile');
    } finally {
        fs.rmSync(project.projectRoot, { force: true, recursive: true });
    }
});

test('設定ファイルの空入力、範囲外、重複Profileを組織接続前に拒否する', () => {
    // 入力パスの境界条件をそれぞれ一時プロジェクトで再現する。
    const emptyProject = createTestProject({ configLines: ['# empty'] });
    const duplicateProject = createTestProject({
        configLines: [
            'force-app/main/default/profiles/Platform_Test.profile-meta.xml',
            'force-app/main/default/profiles/Platform_Test.profile-meta.xml'
        ]
    });

    try {
        const load = (project) =>
            loadConfiguredProfiles({
                configPath: project.configPath,
                profileRoot: path.join(project.projectRoot, 'force-app/main/default/profiles'),
                projectRoot: project.projectRoot,
                readFileSync: fs.readFileSync
            });

        assert.throws(() => load(emptyProject), /変換対象のProfileパスが設定されていません/);
        assert.throws(() => load(duplicateProject), /同じProfileパスが複数行/);
    } finally {
        fs.rmSync(emptyProject.projectRoot, { force: true, recursive: true });
        fs.rmSync(duplicateProject.projectRoot, { force: true, recursive: true });
    }
});

test('実行日時ごとに一意な出力フォルダを選ぶ', () => {
    // ローカル時刻の形式と同一ミリ秒時の連番を確認する。
    assert.equal(formatRunTimestamp(fixedRunAt), fixedRunDirectoryName);
    const outputRoot = path.join(repoRoot, 'scripts/permissionset-conversion/outputs');
    const first = path.join(outputRoot, fixedRunDirectoryName);
    const second = `${first}-0001`;

    assert.equal(
        resolveRunOutputDirectory({
            existsSync: (candidate) => candidate === first,
            projectRoot: repoRoot,
            runAt: fixedRunAt
        }),
        second
    );
});

test('出力先の衝突と入力Profileの上書きを拒否する', () => {
    // XMLとレポートの衝突、既存出力、入力上書きを個別に確認する。
    assert.throws(
        () => validateOutputTargets({ existsSync: () => false, outputPath: '/tmp/same', reportPath: '/tmp/same' }),
        /異なる出力先/
    );
    assert.throws(
        () =>
            validateOutputTargets({
                existsSync: (targetPath) => targetPath.endsWith('.permissionset-meta.xml'),
                outputPath: '/tmp/Expected.permissionset-meta.xml',
                reportPath: '/tmp/Expected.json'
            }),
        /既存ファイル/
    );
    assert.throws(
        () =>
            validateOutputTargets({
                existsSync: () => true,
                outputPath: '/tmp/Expected.permissionset-meta.xml',
                protectedPaths: ['/tmp/Input.profile-meta.xml'],
                reportPath: '/tmp/Input.profile-meta.xml',
                writePermissionSet: false
            }),
        /入力ファイルを出力先として上書きできません/
    );
});

test('最終存在確認の直後に作られたXML・レポートを上書きせず競合時は自分の出力だけ戻す', () => {
    for (const collisionTarget of ['xml', 'report']) {
        const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'profile-output-race-'));
        const outputPath = path.join(directory, 'Expected.permissionset-meta.xml');
        const reportPath = path.join(directory, 'Expected.json');
        const collisionPath = collisionTarget === 'xml' ? outputPath : reportPath;
        let reportChecks = 0;
        try {
            assert.throws(
                () =>
                    writeConversionPlans({
                        plans: [
                            {
                                conversion: {
                                    canWrite: true,
                                    permissionSetXml: 'generated XML',
                                    report: { generated: true }
                                },
                                paths: {
                                    outputPath,
                                    reportPath,
                                    profilePath: path.join(directory, 'Input.profile-meta.xml')
                                }
                            }
                        ],
                        existsSync(targetPath) {
                            const exists = fs.existsSync(targetPath);
                            // 最後の存在確認がfalseを返した直後に別実行のファイルを置く。
                            if (targetPath === reportPath && ++reportChecks === 2) {
                                fs.writeFileSync(collisionPath, 'other execution', { flag: 'wx' });
                            }
                            return exists;
                        }
                    }),
                { code: 'EEXIST' }
            );
            assert.equal(fs.readFileSync(collisionPath, 'utf8'), 'other execution');
            assert.deepEqual(fs.readdirSync(directory), [path.basename(collisionPath)]);
        } finally {
            fs.rmSync(directory, { recursive: true, force: true });
        }
    }
});

test('既存の一時ファイルと競合しても削除せず、自分が作成した一時ファイルだけ戻す', () => {
    const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'profile-temp-race-'));
    const outputPath = path.join(directory, 'Expected.permissionset-meta.xml');
    const reportPath = path.join(directory, 'Expected.json');
    const existingTemporaryPath = `${reportPath}.tmp-fixed`;
    try {
        fs.writeFileSync(existingTemporaryPath, 'other execution');
        assert.throws(
            () =>
                writeConversionPlans({
                    plans: [
                        {
                            conversion: { canWrite: true, permissionSetXml: 'new XML', report: {} },
                            paths: {
                                outputPath,
                                reportPath,
                                profilePath: path.join(directory, 'Input.profile-meta.xml')
                            }
                        }
                    ],
                    randomUUID: () => 'fixed'
                }),
            { code: 'EEXIST' }
        );
        assert.equal(fs.readFileSync(existingTemporaryPath, 'utf8'), 'other execution');
        assert.deepEqual(fs.readdirSync(directory), [path.basename(existingTemporaryPath)]);
    } finally {
        fs.rmSync(directory, { recursive: true, force: true });
    }
});

test('一時書き込み・排他的配置・一時名の削除が失敗しても今回の出力を回収する', () => {
    for (const failure of ['write', 'link', 'unlink']) {
        const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'profile-output-failure-'));
        let injected = false;
        try {
            assert.throws(
                () =>
                    writeConversionPlans({
                        plans: [
                            {
                                conversion: { canWrite: true, permissionSetXml: 'new XML', report: {} },
                                paths: {
                                    outputPath: path.join(directory, 'Expected.permissionset-meta.xml'),
                                    reportPath: path.join(directory, 'Expected.json'),
                                    profilePath: path.join(directory, 'Input.profile-meta.xml')
                                }
                            }
                        ],
                        writeFileSync(descriptor, content, options) {
                            if (failure === 'write' && !injected) {
                                injected = true;
                                fs.writeFileSync(descriptor, 'partial');
                                throw new Error('injected write failure');
                            }
                            fs.writeFileSync(descriptor, content, options);
                        },
                        linkSync(source, target) {
                            if (failure === 'link') throw new Error('injected link failure');
                            fs.linkSync(source, target);
                        },
                        unlinkSync(target) {
                            if (failure === 'unlink' && !injected) {
                                injected = true;
                                throw new Error('injected unlink failure');
                            }
                            fs.unlinkSync(target);
                        }
                    }),
                new RegExp(`injected ${failure} failure`)
            );
            assert.deepEqual(fs.readdirSync(directory), []);
        } finally {
            fs.rmSync(directory, { recursive: true, force: true });
        }
    }
});

test('出力途中の失敗時にXMLとレポートを残さない', () => {
    // レポート配置だけを失敗させ、先に配置されたXMLもrollbackされることを確認する。
    const temporaryDirectory = fs.mkdtempSync(path.join(os.tmpdir(), 'profile-permission-set-rollback-'));
    const outputPath = path.join(temporaryDirectory, 'Rollback.permissionset-meta.xml');
    const reportPath = path.join(temporaryDirectory, 'Rollback.conversion-report.json');

    try {
        assert.throws(
            () =>
                writeConversionPlans({
                    plans: [
                        {
                            conversion: { canWrite: true, permissionSetXml: 'new xml', report: { status: 'new' } },
                            paths: {
                                outputPath,
                                reportPath,
                                profilePath: path.join(temporaryDirectory, 'Input.profile-meta.xml')
                            }
                        }
                    ],
                    randomUUID: () => 'transaction',
                    linkSync(sourcePath, targetPath) {
                        if (targetPath === reportPath) {
                            throw new Error('report install failed');
                        }

                        fs.linkSync(sourcePath, targetPath);
                    }
                }),
            /report install failed/
        );
        assert.deepEqual(fs.readdirSync(temporaryDirectory), []);
    } finally {
        fs.rmSync(temporaryDirectory, { force: true, recursive: true });
    }
});

test('複数Profileの途中失敗時にbatch全体をrollbackする', () => {
    // 2件目のレポート配置だけを失敗させるbatchを用意する。
    const temporaryDirectory = fs.mkdtempSync(path.join(os.tmpdir(), 'profile-permission-set-batch-'));
    const createPlan = (name) => ({
        conversion: { canWrite: true, permissionSetXml: name, report: { name } },
        paths: {
            outputPath: path.join(temporaryDirectory, `${name}.permissionset-meta.xml`),
            profilePath: path.join(temporaryDirectory, `${name}.profile-meta.xml`),
            reportPath: path.join(temporaryDirectory, `${name}.conversion-report.json`)
        }
    });
    const plans = [createPlan('First'), createPlan('Second')];

    try {
        assert.throws(
            () =>
                writeConversionPlans({
                    plans,
                    randomUUID: () => 'batch',
                    linkSync(sourcePath, targetPath) {
                        if (targetPath === plans[1].paths.reportPath) {
                            throw new Error('second report failed');
                        }

                        fs.linkSync(sourcePath, targetPath);
                    }
                }),
            /second report failed/
        );
        assert.deepEqual(fs.readdirSync(temporaryDirectory), []);
    } finally {
        fs.rmSync(temporaryDirectory, { force: true, recursive: true });
    }
});

test('CLIはDefault Target Orgを確認してローカルmetadataとレポートを生成する', async () => {
    // 認証済みSandboxと承認回答を用意して通常生成を実行する。
    const project = createTestProject();
    const lines = [];
    const orgCommand = createOrgCommand();
    const prompt = createPrompt(['y']);

    try {
        const status = await main({
            argv: ['--objects-dir', fixtureObjectsDirectory],
            createPrompt: prompt.factory,
            now: () => fixedRunAt,
            projectRoot: project.projectRoot,
            runSfWithOutputCommand: orgCommand.command,
            writeLine: (line) => lines.push(line)
        });
        const outputDirectory = path.join(
            project.projectRoot,
            'scripts/permissionset-conversion/outputs',
            fixedRunDirectoryName
        );
        const xmlPath = path.join(
            outputDirectory,
            `permissionsets/${fixedPlatformTemporaryApiName}.permissionset-meta.xml`
        );
        const reportPath = path.join(
            outputDirectory,
            `reports/${fixedPlatformTemporaryApiName}.conversion-report.json`
        );
        const report = JSON.parse(fs.readFileSync(reportPath, 'utf8'));

        assert.equal(status, 0);
        assert.equal(orgCommand.calls.length, 2);
        assert.deepEqual(orgCommand.calls[0], ['config', 'get', 'target-org', '--json']);
        assert.deepEqual(orgCommand.calls[1], ['org', 'list', '--json', '--skip-connection-status']);
        assert.deepEqual(prompt.getQuestions(), [
            'この接続組織を確認し、1件のローカルProfile XMLからPermission Set metadataを生成しますか？ [y/N]: '
        ]);
        assert.equal(prompt.isClosed(), true);
        assert.equal(fs.existsSync(xmlPath), true);
        assert.equal(report.schemaVersion, 3);
        assert.equal(report.permissionSet.apiName, fixedPlatformTemporaryApiName);
        assert.equal(report.permissionSet.label, fixedPlatformTemporaryLabel);
        assert.equal('profileId' in report.source, false);
        assert.ok(lines.includes('接続組織を確認してください。'));
        assert.ok(lines.includes('※接続組織の情報はPermission Setの変換内容に使用していません。'));
        assert.ok(lines.includes('※生成したPermission SetのAPI名は仮名です。'));
        assert.ok(
            lines.includes(
                '※保存結果確認後に、Salesforce設定画面の「プロパティを編集」から最終API名へ変更してください。'
            )
        );
        assert.ok(lines.some((line) => line.startsWith('sf project deploy start --dry-run --source-dir')));
        assert.equal(
            lines.some((line) => line.includes('--test-level')),
            false
        );
    } finally {
        fs.rmSync(project.projectRoot, { force: true, recursive: true });
    }
});

test('同じUser Licenseの複数Profileへ実行順の異なる仮API名を生成する', async () => {
    // 同じUser Licenseを持つ2件のProfileを同じ実行へ設定する。
    const secondProfilePath = 'force-app/main/default/profiles/Platform_Second.profile-meta.xml';
    const project = createTestProject({
        configLines: ['force-app/main/default/profiles/Platform_Test.profile-meta.xml', secondProfilePath]
    });
    fs.writeFileSync(
        path.join(project.projectRoot, secondProfilePath),
        fs.readFileSync(fixtureProfilePath, 'utf8'),
        'utf8'
    );
    const orgCommand = createOrgCommand();
    const prompt = createPrompt(['y']);

    try {
        const status = await main({
            argv: ['--objects-dir', fixtureObjectsDirectory],
            createPrompt: prompt.factory,
            now: () => fixedRunAt,
            projectRoot: project.projectRoot,
            runSfWithOutputCommand: orgCommand.command,
            writeLine() {}
        });
        const permissionsetsDirectory = path.join(
            project.projectRoot,
            'scripts/permissionset-conversion/outputs',
            fixedRunDirectoryName,
            'permissionsets'
        );

        // 共通のUser Licenseと実行日時を維持しながら末尾連番で重複を防ぐ。
        assert.equal(status, 0);
        assert.deepEqual(fs.readdirSync(permissionsetsDirectory).sort(), [
            `${fixedPlatformTemporaryApiName}.permissionset-meta.xml`,
            `${fixedSecondPlatformTemporaryApiName}.permissionset-meta.xml`
        ]);
        const generatedLabels = fs
            .readdirSync(permissionsetsDirectory)
            .map((fileName) => xmlParser.parse(fs.readFileSync(path.join(permissionsetsDirectory, fileName), 'utf8')))
            .map(({ PermissionSet }) => PermissionSet.label);
        assert.deepEqual(generatedLabels.sort(), [
            'Platform_Second 20260902-051922-123 0002',
            fixedPlatformTemporaryLabel
        ]);
        assert.equal(new Set(generatedLabels).size, 2);
    } finally {
        fs.rmSync(project.projectRoot, { force: true, recursive: true });
    }
});

test('Guest User LicenseのProfileを除外し、生成対象だけへ連番を付ける', async () => {
    // Guest User Licenseと通常Profileを同じ実行へ設定する。
    const guestProfilePath = 'force-app/main/default/profiles/Guest_Test.profile-meta.xml';
    const platformProfilePath = 'force-app/main/default/profiles/Platform_Test.profile-meta.xml';
    const guestProfileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace('<userLicense>Salesforce Platform</userLicense>', '<userLicense>Guest User License</userLicense>');
    const project = createTestProject({
        configLines: [guestProfilePath, platformProfilePath],
        fileName: 'Guest_Test.profile-meta.xml',
        profileXml: guestProfileXml
    });
    fs.writeFileSync(
        path.join(project.projectRoot, platformProfilePath),
        fs.readFileSync(fixtureProfilePath, 'utf8'),
        'utf8'
    );
    const lines = [];
    const orgCommand = createOrgCommand();
    const prompt = createPrompt(['y']);

    try {
        const status = await main({
            argv: ['--objects-dir', fixtureObjectsDirectory],
            createPrompt: prompt.factory,
            now: () => fixedRunAt,
            projectRoot: project.projectRoot,
            runSfWithOutputCommand: orgCommand.command,
            writeLine: (line) => lines.push(line)
        });
        const permissionsetsDirectory = path.join(
            project.projectRoot,
            'scripts/permissionset-conversion/outputs',
            fixedRunDirectoryName,
            'permissionsets'
        );

        // Guest ProfileのXMLを生成せず、通常Profileを0001から生成する。
        assert.equal(status, 0);
        assert.deepEqual(fs.readdirSync(permissionsetsDirectory), [
            `${fixedPlatformTemporaryApiName}.permissionset-meta.xml`
        ]);
        assert.ok(lines.includes('・Profile Metadata Name: Guest_Test'));
        assert.ok(lines.includes('・理由: Guest User Licenseは本スクリプトの変換対象外です。'));
        assert.ok(lines.includes('Permission Set metadata生成結果: 生成1件、対象外1件、要修正0件'));
    } finally {
        fs.rmSync(project.projectRoot, { force: true, recursive: true });
    }
});

test('CLIでChatterも生成し、ライセンスによるスキップをレポートへ保存する', async () => {
    // Chatter External、Chatter Free、通常Profileを同じ実行へ設定する。
    const chatterExternalPath = 'force-app/main/default/profiles/Chatter_External.profile-meta.xml';
    const chatterFreePath = 'force-app/main/default/profiles/Chatter_Free.profile-meta.xml';
    const platformProfilePath = 'force-app/main/default/profiles/Platform_Test.profile-meta.xml';
    const baseProfileXml = fs.readFileSync(fixtureProfilePath, 'utf8');
    const chatterExternalXml = baseProfileXml.replace(
        '<userLicense>Salesforce Platform</userLicense>',
        '<userLicense>Chatter External</userLicense>'
    );
    const chatterFreeXml = baseProfileXml.replace(
        '<userLicense>Salesforce Platform</userLicense>',
        '<userLicense>Chatter Free</userLicense>'
    );
    const project = createTestProject({
        configLines: [chatterExternalPath, chatterFreePath, platformProfilePath],
        fileName: 'Chatter_External.profile-meta.xml',
        profileXml: chatterExternalXml
    });
    fs.writeFileSync(path.join(project.projectRoot, chatterFreePath), chatterFreeXml, 'utf8');
    fs.writeFileSync(path.join(project.projectRoot, platformProfilePath), baseProfileXml, 'utf8');
    const lines = [];
    const orgCommand = createOrgCommand();
    const prompt = createPrompt(['y']);

    try {
        const status = await main({
            argv: ['--objects-dir', fixtureObjectsDirectory],
            createPrompt: prompt.factory,
            now: () => fixedRunAt,
            projectRoot: project.projectRoot,
            runSfWithOutputCommand: orgCommand.command,
            writeLine: (line) => lines.push(line)
        });
        const permissionsetsDirectory = path.join(
            project.projectRoot,
            'scripts/permissionset-conversion/outputs',
            fixedRunDirectoryName,
            'permissionsets'
        );

        // 通常の入口でChatterを含む全件を生成し、後加工なしのXMLとレポートを確認する。
        assert.equal(status, 0);
        assert.deepEqual(fs.readdirSync(permissionsetsDirectory), [
            'ProfileConversion_ChatterExternal_20260902_051922_123_0001.permissionset-meta.xml',
            'ProfileConversion_ChatterFree_20260902_051922_123_0002.permissionset-meta.xml',
            'ProfileConversion_SalesforcePlatform_20260902_051922_123_0003.permissionset-meta.xml'
        ]);
        for (const file of fs.readdirSync(permissionsetsDirectory).slice(0, 2)) {
            const permissionSet = xmlParser.parse(
                fs.readFileSync(path.join(permissionsetsDirectory, file), 'utf8')
            ).PermissionSet;
            const report = JSON.parse(
                fs.readFileSync(
                    path.join(
                        permissionsetsDirectory,
                        '../reports',
                        file.replace('.permissionset-meta.xml', '.conversion-report.json')
                    ),
                    'utf8'
                )
            );
            assert.equal(permissionSet.applicationVisibilities, undefined);
            assert.equal(permissionSet.fieldPermissions, undefined);
            assert.equal(permissionSet.tabSettings, undefined);
            assert.deepEqual(permissionSet.userPermissions, { enabled: 'true', name: 'RunReports' });
            assert.equal(report.summary.skippedUnsupported, 8);
            assert.equal(report.summary.unsupportedUnknown, 0);
            assert.equal(report.source.userLicense, permissionSet.license);
        }
        assert.equal(lines.filter((line) => line === '・結果: 生成成功・スキップあり。').length, 2);
        assert.ok(lines.includes('Permission Set metadata生成結果: 生成3件、対象外0件、要修正0件'));
        assert.equal(orgCommand.calls.length, 2);
    } finally {
        fs.rmSync(project.projectRoot, { force: true, recursive: true });
    }
});

test('全ProfileがGuest User Licenseの場合は出力と後続コマンドを作らない', async () => {
    // Guest User Licenseだけを設定し、生成対象が0件になる実行を再現する。
    const guestProfileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace('<userLicense>Salesforce Platform</userLicense>', '<userLicense>Guest User License</userLicense>');
    const project = createTestProject({ profileXml: guestProfileXml });
    const lines = [];
    const orgCommand = createOrgCommand();
    const prompt = createPrompt(['y']);

    try {
        const status = await main({
            argv: ['--objects-dir', fixtureObjectsDirectory],
            createPrompt: prompt.factory,
            now: () => fixedRunAt,
            projectRoot: project.projectRoot,
            runSfWithOutputCommand: orgCommand.command,
            writeLine: (line) => lines.push(line)
        });
        const outputDirectory = path.join(project.projectRoot, 'scripts/permissionset-conversion/outputs');

        // 対象外だけの実行は正常終了し、空の出力や実行不能な後続コマンドを残さない。
        assert.equal(status, 0);
        assert.equal(fs.existsSync(outputDirectory), false);
        assert.ok(lines.includes('Permission Set metadata生成結果: 生成0件、対象外1件、要修正0件'));
        assert.equal(lines.includes('Permission Setのデプロイコマンド:'), false);
    } finally {
        fs.rmSync(project.projectRoot, { force: true, recursive: true });
    }
});

test('CLIのdry-runもDefault Target Orgを確認してファイルを生成しない', async () => {
    // 認証済みSandboxと承認回答を用意してdry-runを実行する。
    const project = createTestProject();
    const orgCommand = createOrgCommand();
    const prompt = createPrompt(['y']);

    try {
        const status = await main({
            argv: ['--objects-dir', fixtureObjectsDirectory, '--dry-run'],
            createPrompt: prompt.factory,
            now: () => fixedRunAt,
            projectRoot: project.projectRoot,
            runSfWithOutputCommand: orgCommand.command,
            writeLine() {}
        });
        const outputDirectory = path.join(project.projectRoot, 'scripts/permissionset-conversion/outputs');

        assert.equal(status, 0);
        assert.equal(orgCommand.calls.length, 2);
        assert.deepEqual(prompt.getQuestions(), [
            'この接続組織を確認し、1件のローカルProfile XMLの変換結果をdry-runで確認しますか？ [y/N]: '
        ]);
        assert.equal(prompt.isClosed(), true);
        assert.equal(fs.existsSync(outputDirectory), false);
    } finally {
        fs.rmSync(project.projectRoot, { force: true, recursive: true });
    }
});

test('接続組織を承認しない場合はPermission Setを生成しない', async () => {
    // 認証済みSandboxに対する確認を拒否する回答を用意する。
    const project = createTestProject();
    const orgCommand = createOrgCommand();
    const prompt = createPrompt(['n']);

    try {
        // 接続組織の表示後に拒否し、出力を開始しないことを確認する。
        const status = await main({
            argv: ['--objects-dir', fixtureObjectsDirectory],
            createPrompt: prompt.factory,
            projectRoot: project.projectRoot,
            runSfWithOutputCommand: orgCommand.command,
            writeLine() {}
        });
        const outputDirectory = path.join(project.projectRoot, 'scripts/permissionset-conversion/outputs');

        assert.equal(status, 0);
        assert.equal(orgCommand.calls.length, 2);
        assert.equal(prompt.getQuestions().length, 1);
        assert.equal(prompt.isClosed(), true);
        assert.equal(fs.existsSync(outputDirectory), false);
    } finally {
        fs.rmSync(project.projectRoot, { force: true, recursive: true });
    }
});

test('本番環境の追加確認を承認しない場合はPermission Setを生成しない', async () => {
    // 本番環境の通常確認だけを承認し、追加確認を拒否する回答を用意する。
    const project = createTestProject();
    const orgCommand = createOrgCommand(orgTypes.PRODUCTION);
    const prompt = createPrompt(['y', 'n']);

    try {
        // 二段階目で拒否し、本番環境向けの出力を開始しないことを確認する。
        const status = await main({
            argv: ['--objects-dir', fixtureObjectsDirectory],
            createPrompt: prompt.factory,
            projectRoot: project.projectRoot,
            runSfWithOutputCommand: orgCommand.command,
            writeLine() {}
        });
        const outputDirectory = path.join(project.projectRoot, 'scripts/permissionset-conversion/outputs');

        assert.equal(status, 0);
        assert.deepEqual(prompt.getQuestions(), [
            'この接続組織を確認し、1件のローカルProfile XMLからPermission Set metadataを生成しますか？ [y/N]: ',
            '本番環境です。1件のローカルProfile XMLからPermission Set metadataを生成してよろしいですか？ [y/N]: '
        ]);
        assert.equal(prompt.isClosed(), true);
        assert.equal(fs.existsSync(outputDirectory), false);
    } finally {
        fs.rmSync(project.projectRoot, { force: true, recursive: true });
    }
});

test('CLIは未対応要素をスキップしてXMLとレポートを保存し、後続コマンドを表示する', async () => {
    // 未知要素を追加したローカルProfileを一時プロジェクトへ配置する。
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace('<userLicense>', '<futurePermission><enabled>true</enabled></futurePermission>\n    <userLicense>');
    const project = createTestProject({
        configLines: ['force-app/main/default/profiles/Unknown.profile-meta.xml'],
        fileName: 'Unknown.profile-meta.xml',
        profileXml
    });
    const orgCommand = createOrgCommand();
    const prompt = createPrompt(['y']);
    const lines = [];

    try {
        const status = await main({
            argv: ['--objects-dir', fixtureObjectsDirectory],
            createPrompt: prompt.factory,
            now: () => fixedRunAt,
            projectRoot: project.projectRoot,
            runSfWithOutputCommand: orgCommand.command,
            writeLine(line) {
                lines.push(line);
            }
        });
        const outputDirectory = path.join(
            project.projectRoot,
            'scripts/permissionset-conversion/outputs',
            fixedRunDirectoryName
        );
        const temporaryApiName = fixedPlatformTemporaryApiName;
        const xmlPath = path.join(outputDirectory, `permissionsets/${temporaryApiName}.permissionset-meta.xml`);
        const reportPath = path.join(outputDirectory, `reports/${temporaryApiName}.conversion-report.json`);

        assert.equal(status, 0);
        assert.equal(fs.existsSync(xmlPath), true);
        const report = JSON.parse(fs.readFileSync(reportPath, 'utf8'));
        assert.equal(report.summary.skippedUnsupported, 1);
        assert.equal(report.summary.unsupportedUnknown, 0);
        assert.equal(report.skippedUnsupported[0].sourceElement, 'futurePermission');
        assert.doesNotMatch(fs.readFileSync(xmlPath, 'utf8'), /futurePermission/);
        assert.ok(lines.includes('・結果: 生成成功・スキップあり。'));
        assert.ok(lines.includes('Permission Setのdry-runコマンド:'));
        const verificationHeadingIndex = lines.indexOf('デプロイ後の保存結果確認コマンド:');
        assert.ok(verificationHeadingIndex >= 0);
        assert.notEqual(lines[verificationHeadingIndex + 1], '');
        assert.equal(lines[verificationHeadingIndex + 2], '');
        assert.equal(
            lines[verificationHeadingIndex + 3],
            '※各コマンドはSalesforce CLIのDefault Target Orgを対象にします。'
        );
        assert.deepEqual(
            orgCommand.calls.map((args) => args.slice(0, 2)),
            [
                ['config', 'get'],
                ['org', 'list']
            ]
        );
    } finally {
        fs.rmSync(project.projectRoot, { force: true, recursive: true });
    }
});

test('CLIのdry-runはスキップがあっても正常終了し、ファイルや後続コマンドを生成しない', async () => {
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace('</Profile>', '<futurePermission>true</futurePermission></Profile>');
    const project = createTestProject({
        configLines: ['force-app/main/default/profiles/Unknown.profile-meta.xml'],
        fileName: 'Unknown.profile-meta.xml',
        profileXml
    });
    const orgCommand = createOrgCommand();
    const prompt = createPrompt(['y']);
    const lines = [];
    try {
        const status = await main({
            argv: ['--dry-run', '--objects-dir', fixtureObjectsDirectory],
            createPrompt: prompt.factory,
            now: () => fixedRunAt,
            projectRoot: project.projectRoot,
            runSfWithOutputCommand: orgCommand.command,
            writeLine(line) {
                lines.push(line);
            }
        });
        assert.equal(status, 0);
        assert.ok(lines.includes('・結果: 変換可能・スキップあり（dry-runのためファイルを生成していません）。'));
        assert.equal(lines.includes('Permission Setのdry-runコマンド:'), false);
        assert.equal(
            fs.existsSync(
                path.join(project.projectRoot, 'scripts/permissionset-conversion/outputs', fixedRunDirectoryName)
            ),
            false
        );
    } finally {
        fs.rmSync(project.projectRoot, { force: true, recursive: true });
    }
});

test('CLIでスキップと矛盾した設定が同居するProfileはレポートだけを保存して異常終了する', async () => {
    const profileXml = fs
        .readFileSync(fixtureProfilePath, 'utf8')
        .replace(
            '</Profile>',
            '<futurePermission>true</futurePermission><fieldPermissions><editable>true</editable><field>Example__c.Invalid__c</field><readable>false</readable></fieldPermissions></Profile>'
        );
    const project = createTestProject({
        configLines: ['force-app/main/default/profiles/Invalid.profile-meta.xml'],
        fileName: 'Invalid.profile-meta.xml',
        profileXml
    });
    const orgCommand = createOrgCommand();
    const prompt = createPrompt(['y']);
    const lines = [];
    try {
        const status = await main({
            argv: ['--objects-dir', fixtureObjectsDirectory],
            createPrompt: prompt.factory,
            now: () => fixedRunAt,
            projectRoot: project.projectRoot,
            runSfWithOutputCommand: orgCommand.command,
            writeLine(line) {
                lines.push(line);
            }
        });
        const output = path.join(
            project.projectRoot,
            'scripts/permissionset-conversion/outputs',
            fixedRunDirectoryName
        );
        assert.equal(status, 1);
        assert.equal(
            fs.existsSync(
                path.join(output, 'permissionsets', `${fixedPlatformTemporaryApiName}.permissionset-meta.xml`)
            ),
            false
        );
        const report = JSON.parse(
            fs.readFileSync(
                path.join(output, 'reports', `${fixedPlatformTemporaryApiName}.conversion-report.json`),
                'utf8'
            )
        );
        assert.equal(report.summary.skippedUnsupported, 1);
        assert.equal(report.summary.unsupportedUnknown, 1);
        assert.equal(lines.includes('Permission Setのdry-runコマンド:'), false);
        assert.equal(lines.includes('・結果: 生成成功・スキップあり。'), false);
    } finally {
        fs.rmSync(project.projectRoot, { force: true, recursive: true });
    }
});

test('生成後の手動dry-run、deploy、保存結果確認コマンドを限定scopeで作る', () => {
    // 日時別Permission Set出力をすべての後続コマンドへ同じscopeで渡す。
    const sourceDirectory = path.join(
        repoRoot,
        'scripts/permissionset-conversion/outputs/20260902-091924-927/permissionsets'
    );
    const relative = 'scripts/permissionset-conversion/outputs/20260902-091924-927/permissionsets';

    assert.equal(
        getDryRunCommand({ projectRoot: repoRoot, sourceDirectory }),
        `sf project deploy start --dry-run --source-dir ${relative} --wait 30`
    );
    assert.equal(
        getDeploymentCommand({ projectRoot: repoRoot, sourceDirectory }),
        `sf project deploy start --source-dir ${relative} --wait 30`
    );
    assert.equal(
        getVerificationCommand({ projectRoot: repoRoot, sourceDirectory }),
        `npm run sf:verify:permissionsets -- --source-dir ${relative}`
    );
    assert.throws(
        () => getDeploymentCommand({ projectRoot: repoRoot, sourceDirectory: '/tmp/permissionsets' }),
        /リポジトリ配下ではありません/
    );
});

test('出力パスは日時別フォルダ内でmetadataとレポートを分離する', () => {
    // 指定した仮API名を維持した2種類の出力先を解決する。
    const runOutputDirectory = path.join(repoRoot, 'scripts/permissionset-conversion/outputs', fixedRunDirectoryName);
    const paths = resolvePaths({
        objectsDirectory: fixtureObjectsDirectory,
        permissionSetApiName: 'Expected',
        profilePath: fixtureProfilePath,
        profilesDirectory: path.dirname(fixtureProfilePath),
        runOutputDirectory
    });

    assert.equal(paths.outputPath, path.join(runOutputDirectory, 'permissionsets/Expected.permissionset-meta.xml'));
    assert.equal(paths.reportPath, path.join(runOutputDirectory, 'reports/Expected.conversion-report.json'));
});
