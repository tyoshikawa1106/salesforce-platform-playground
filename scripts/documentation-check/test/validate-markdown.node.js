// 実行コマンド: node --test scripts/documentation-check/test/validate-markdown.node.js
// 用途: 1つのMarkdownの解析、構造、危険なコマンド例を検証する。

const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { parseMarkdown, validateUnsafeCommandExamples } = require('../internal/validate-markdown');

// テスト用Markdownの絶対パスを組み立てる基準にする。
const projectRoot = path.resolve('/repository');

// 1つのMarkdownを共通のテストファイルとして危険コマンド検査へ渡す。
function validateUnsafeContent(content, relativePath = 'docs/example.md') {
    return validateUnsafeCommandExamples({
        content,
        filePath: path.join(projectRoot, relativePath),
        projectRoot
    });
}

test('Markdownの見出し、重複アンカー、ローカルリンクを解析する', () => {
    // 重複見出しとローカルリンクを含むMarkdownを解析する。
    const filePath = path.join(projectRoot, 'docs/example.md');
    const parsed = parseMarkdown({
        content: '# 見出し\n\n## 同じ\n\n## 同じ\n\n[詳細](target.md#対象)',
        filePath,
        projectRoot,
        requireH1: true
    });

    // アンカー、リンク、問題一覧が期待どおりであることを確認する。
    assert.deepEqual([...parsed.anchors], ['見出し', '同じ', '同じ-1']);
    assert.deepEqual(parsed.localLinks, [{ line: 7, target: 'target.md#対象' }]);
    assert.deepEqual(parsed.issues, []);
});

test('API参照名のアンダースコアを保持し、インラインコードの外のリンクだけを抽出する', () => {
    const parsed = parseMarkdown({
        content: [
            '# `Account__c`',
            '## _Account__c_',
            '`[例](missing.md)` [`項目`](#account__c) ```x` [例](other.md) ```',
            '[詳細](#account__c-1)'
        ].join('\n'),
        filePath: path.join(projectRoot, 'docs/example.md'),
        projectRoot,
        requireH1: true
    });

    assert.deepEqual([...parsed.anchors], ['account__c', 'account__c-1']);
    assert.deepEqual(parsed.localLinks, [
        { line: 3, target: '#account__c' },
        { line: 4, target: '#account__c-1' }
    ]);
});

test('コード内の下線と括弧を含むリンク先を保ち、後続リンクも抽出する', () => {
    const parsed = parseMarkdown({
        content: '# ``_key_`` と _強調_\n[画像](files/a(b(c)).png) [次](<#_key_-と-強調>)',
        filePath: path.join(projectRoot, 'docs/example.md'),
        projectRoot,
        requireH1: true
    });
    assert.deepEqual([...parsed.anchors], ['_key_-と-強調']);
    assert.deepEqual(parsed.localLinks, [
        { line: 2, target: 'files/a(b(c)).png' },
        { line: 2, target: '#_key_-と-強調' }
    ]);
});

test('コードフェンス内の見出しを無視し、見出しレベルの飛びを報告する', () => {
    // コードフェンスとH1からH3への見出しレベル飛びを含むMarkdownを解析する。
    const filePath = path.join(projectRoot, 'docs/example.md');
    const parsed = parseMarkdown({
        content: '# 見出し\n\n~~~md\n### 対象外\n~~~\n\n### 飛んだ見出し',
        filePath,
        projectRoot,
        requireH1: true
    });

    // コード内の見出しを除外し、見出しレベルの問題を検出することを確認する。
    assert.deepEqual([...parsed.anchors], ['見出し', '飛んだ見出し']);
    assert.match(parsed.issues[0], /H1 から H3/);
});

const longFenceCases = [
    { close: '````', name: 'backtick', open: '````md', shorterMarker: '```' },
    { close: '~~~~', name: 'tilde', open: '~~~~md', shorterMarker: '~~~' }
];

for (const { close, name, open, shorterMarker } of longFenceCases) {
    test(`長い${name}フェンス内の短いmarker、見出し、リンクを無視する`, () => {
        // 外側より短い同種markerを含むコードブロックと、通常の文書見出しを解析する。
        const filePath = path.join(projectRoot, 'docs/example.md');
        const parsed = parseMarkdown({
            content: [
                '# 見出し',
                '',
                open,
                '## 対象外',
                shorterMarker,
                '### まだ対象外',
                '[対象外リンク](missing.md)',
                close,
                '',
                '## 対象'
            ].join('\n'),
            filePath,
            projectRoot,
            requireH1: true
        });

        // 長いフェンスの外側にある文書構造だけを収集することを確認する。
        assert.deepEqual([...parsed.anchors], ['見出し', '対象']);
        assert.deepEqual(parsed.localLinks, []);
        assert.deepEqual(parsed.issues, []);
    });
}

for (const { name, open } of longFenceCases) {
    test(`閉じていない${name}フェンスを開始行付きで報告する`, () => {
        const filePath = path.join(projectRoot, 'docs/example.md');
        const parsed = parseMarkdown({
            content: ['# 見出し', '', open, '[対象外リンク](missing.md)'].join('\n'),
            filePath,
            projectRoot,
            requireH1: true
        });

        assert.deepEqual(parsed.localLinks, []);
        assert.deepEqual(parsed.issues, ['docs/example.md:3: コードフェンスが閉じられていません。']);
    });
}

test('コードブロック内のsetx PATHを拒否し、注意書きでの言及は許可する', () => {
    // 注意書きと実行例の両方にsetx PATHを含むMarkdownを検証する。
    const issues = validateUnsafeContent(
        '# Example\n\n`setx PATH` は使用しません。\n\n```powershell\nsetx PATH "$env:PATH;C:\\Tools"\n```'
    );

    // 実行例だけが問題として報告されることを確認する。
    assert.deepEqual(issues, ['docs/example.md:6: setx PATH を実行例に使用しないでください。']);
});

test('インデント形式とshell prompt付きのsetx PATHを拒否する', () => {
    // 複数形式のsetx PATH実行例を含むMarkdownを検証する。
    const issues = validateUnsafeContent(
        '# Example\n\n    setx PATH "C:\\Tools"\n\n```powershell\nPS> setx.exe "PATH" "C:\\Tools"\nPS C:\\Users\\Example> setx PATH "C:\\Tools"\n```\n\n```bat\nC:\\>setx PATH "C:\\Tools"\n```'
    );

    // すべての実行例が行番号付きで報告されることを確認する。
    assert.deepEqual(issues, [
        'docs/example.md:3: setx PATH を実行例に使用しないでください。',
        'docs/example.md:6: setx PATH を実行例に使用しないでください。',
        'docs/example.md:7: setx PATH を実行例に使用しないでください。',
        'docs/example.md:11: setx PATH を実行例に使用しないでください。'
    ]);
});

const unsafeCommandCases = [
    {
        command: 'winget install --id Salesforce.CLI -e',
        message: 'Salesforce CLIは公式Windowsインストーラーを案内してください。',
        name: 'Salesforce CLIのwinget導入'
    },
    {
        command: 'sf plugins install @salesforce/plugin-code-analyzer',
        message: 'Code Analyzerは公式のplugin名code-analyzerで導入してください。',
        name: '廃止したCode Analyzer plugin名'
    },
    {
        command: 'winget upgrade --all',
        message: 'winget管理対象全体ではなく更新対象を個別に指定してください。',
        name: 'wingetの全体更新'
    },
    {
        command: 'brew upgrade',
        message: 'Homebrew管理対象全体を確認なしで変更しないでください。',
        name: 'Homebrewの全体更新'
    },
    {
        command: 'brew autoremove',
        message: 'Homebrew管理対象全体を確認なしで変更しないでください。',
        name: 'Homebrewの一括削除'
    },
    {
        command: 'brew cleanup',
        message: 'Homebrew管理対象全体を確認なしで変更しないでください。',
        name: 'Homebrewの一括cleanup'
    }
];

for (const { command, message, name } of unsafeCommandCases) {
    test(`${name}をコード例では拒否する`, () => {
        const issues = validateUnsafeContent(`# Example\n\n\`\`\`sh\n${command}\n\`\`\``);

        assert.deepEqual(issues, [`docs/example.md:4: ${message}`]);
    });

    test(`${name}への説明文での言及は許可する`, () => {
        assert.deepEqual(validateUnsafeContent(`# Example\n\n\`${command}\` は実行しません。`), []);
    });
}

test('固定したWindows Python PATHはコード例以外でも拒否する', () => {
    const issues = validateUnsafeContent('# Example\n\n- `%LOCALAPPDATA%\\Programs\\Python\\Python313`');

    assert.deepEqual(issues, ['docs/example.md:3: WindowsのPythonインストール先を固定したPATH例にしないでください。']);
});

const allowedCommandCases = ['brew cleanup --dry-run', 'brew upgrade git gh', 'winget upgrade Git.Git'];

for (const command of allowedCommandCases) {
    test(`対象を限定したコマンドを許可する: ${command}`, () => {
        assert.deepEqual(validateUnsafeContent(`# Example\n\n\`\`\`sh\n${command}\n\`\`\``), []);
    });
}

test('タイトル内の括弧を無視し、リンク先とアンカーだけを取り出す', () => {
    const parsed = parseMarkdown({
        content: `# Index
[資料](<file name.md#章> "補足 (") [別](a(b).md '補足 )') [次](next.md (資料))`,
        filePath: path.join(projectRoot, 'docs/index.md'),
        projectRoot,
        requireH1: true
    });
    assert.deepEqual(parsed.localLinks, [
        { line: 2, target: 'file name.md#章' },
        { line: 2, target: 'a(b).md' },
        { line: 2, target: 'next.md' }
    ]);
});

test('角括弧のエスケープを区別し、通常のリンクと画像を残す', () => {
    const parsed = parseMarkdown({
        content: String.raw`# Index
\[例](skip.md) [項目\]名](guide.md) ![画像](a\(b.png) \\[次](next.md)`,
        filePath: path.join(projectRoot, 'docs/index.md'),
        projectRoot,
        requireH1: true
    });
    assert.deepEqual(parsed.localLinks, [
        { line: 2, target: 'guide.md' },
        { line: 2, target: 'a(b.png' },
        { line: 2, target: 'next.md' }
    ]);
});

// 入力ごとに行番号とリンク先を確認し、別のリンクの誤検出で成功しないようにする。
function parseExample(content) {
    return parseMarkdown({
        content,
        filePath: path.join(projectRoot, 'docs/example.md'),
        projectRoot,
        requireH1: true
    });
}

test('改行コードにかかわらず見出し、リンク、未閉鎖の開始行を維持する', () => {
    const lines = ['# Index', '## Title', '[参照](#title)', '~~~', '例'];
    const expected = parseExample(lines.join('\n'));
    for (const eol of ['\r\n', '\r']) {
        assert.deepEqual(parseExample(lines.join(eol)), expected);
    }
});

test('入れ子の角括弧、コード、エスケープを含むラベルのリンクと後続画像を検査する', () => {
    const parsed = parseExample('# Index\n[詳細 [API [v1]] `]` \\]](missing.md) ![例 [図]](next.png)');
    assert.deepEqual(parsed.localLinks, [
        { line: 2, target: 'missing.md' },
        { line: 2, target: 'next.png' }
    ]);
});

test('文字が続くフェンスでは閉じず、内部の禁止コマンドは検出する', () => {
    for (const fence of ['~~~', '```']) {
        const input = [
            '# Index',
            fence + 'md',
            fence + 'js',
            '[例](skip.md)',
            'setx PATH x',
            fence + '  ',
            '[後続](next.md)'
        ].join('\r\n');
        const parsed = parseExample(input);
        assert.deepEqual(parsed.issues, []);
        assert.deepEqual(parsed.localLinks, [{ line: 7, target: 'next.md' }]);
        assert.match(validateUnsafeContent(input)[0], /:5: setx PATH/);
    }
});

test('インデントコード内のリンクとフェンスを除外し、段落の継続行は検査する', () => {
    const parsed = parseExample('# Index\n\n    [例](skip.md)\n\t~~~\n\n本文\n    [参照](next.md)');
    assert.deepEqual(parsed.localLinks, [{ line: 7, target: 'next.md' }]);
    assert.deepEqual(parsed.issues, []);
});

test('見出し末尾の閉じ記号だけを外し、本文に続く記号は区別する', () => {
    const parsed = parseExample('# Index #\n## Title ###  \n## C#\n## Title#End');
    assert.deepEqual([...parsed.anchors], ['index', 'title', 'c', 'titleend']);
});

test('大小文字が混じった外部スキームをローカルリンクとして扱わない', () => {
    const parsed = parseExample(
        '# Index\n[a](HTTPS://example.com) [b](Http://example.com) [c](MAILTO:a@example.com) [d](http.md)'
    );
    assert.deepEqual(parsed.localLinks, [{ line: 2, target: 'http.md' }]);
});

test('コード例を無視しても実際のリンク先のバッククォートは保持する', () => {
    const parsed = parseExample('# Index\n`[例](skip.md)` [資料](<file `x`.md>) [次](a`b`.md)');
    assert.deepEqual(parsed.localLinks, [
        { line: 2, target: 'file `x`.md' },
        { line: 2, target: 'a`b`.md' }
    ]);
});

test('連番と同じ見出しが先にある場合と後にある場合の両方でアンカーを一意にする', () => {
    const parsed = parseExample('# Index\n## Item\n## Item-1\n## Item\n## Item-2\n## Item');
    assert.deepEqual([...parsed.anchors], ['index', 'item', 'item-1', 'item-2', 'item-2-1', 'item-3']);
});

test('リンク付き見出しは表示文字で連番を付け、リンク先も検査する', () => {
    const parsed = parseExample(
        '# Index\n## [Apexバッチエクスプローラー](lwc/apex-batch-explorer/index.md)\n## Apexバッチエクスプローラー\n## [A [B]](<a (b.md> "説明") と [C](https://example.org)'
    );
    assert.deepEqual(
        [...parsed.anchors],
        ['index', 'apexバッチエクスプローラー', 'apexバッチエクスプローラー-1', 'a-b-と-c']
    );
    assert.deepEqual(parsed.localLinks, [
        { line: 2, target: 'lwc/apex-batch-explorer/index.md' },
        { line: 4, target: 'a (b.md' }
    ]);
});

test('段落継続中の注意書きを除外し、空行と見出しに続くコード例は検出する', () => {
    const text = '本文\n    setx PATH は使用しない。[詳細](next.md)\n\n    setx PATH x\n## 例\n\tsetx PATH y';
    assert.deepEqual(parseExample(text).localLinks, [{ line: 2, target: 'next.md' }]);
    assert.deepEqual(
        validateUnsafeContent(text).map((issue) => issue.split(':')[1]),
        ['4', '6']
    );
});

test('一括更新を引数順とコマンド連結にかかわらず検出し、引用文と個別更新を除外する', () => {
    const text = [
        '~~~sh',
        'winget upgrade --silent --all',
        'brew update && brew upgrade',
        'echo "x && brew upgrade"',
        'brew upgrade node',
        'winget upgrade --id Example',
        'brew cleanup; echo done',
        'echo x || brew autoremove',
        '~~~'
    ].join('\n');
    assert.deepEqual(
        validateUnsafeContent(text).map((issue) => issue.split(':')[1]),
        ['2', '3', '7', '8']
    );
});
