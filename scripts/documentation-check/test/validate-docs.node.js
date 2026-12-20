// 実行コマンド: node --test scripts/documentation-check/test/validate-docs.node.js
// 用途: 文書間リンクとdocs索引からの到達性を検証する。

const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { validateDocumentation } = require('../internal/validate-docs');

// テスト用Markdownの絶対パスを組み立てる基準にする。
const projectRoot = path.resolve('/repository');

test('リンク、アンカー、docs indexからの到達性をまとめて検証する', () => {
    // 索引から辿れる文書と辿れない文書をメモリ上に用意する。
    const docsIndex = path.join(projectRoot, 'docs/index.md');
    const linkedFile = path.join(projectRoot, 'docs/linked.md');
    const unreachableFile = path.join(projectRoot, 'docs/unreachable.md');
    const files = new Map([
        [docsIndex, '# Index\n\n[Linked](linked.md#詳細)'],
        [linkedFile, '# Linked\n\n## 詳細'],
        [unreachableFile, '# Unreachable']
    ]);

    // 実ファイルを変更せず、用意した文書一式を検証する。
    const issues = validateDocumentation({
        docsIndex,
        docsMarkdownFiles: [...files.keys()],
        fileExists: (filePath) => files.has(filePath),
        fragmentMarkdownFiles: [],
        markdownFiles: [...files.keys()],
        projectRoot,
        readFile: (filePath) => files.get(filePath)
    });

    // 索引から辿れない文書だけが報告されることを確認する。
    assert.deepEqual(issues, ['docs/unreachable.md: docs/index.md から辿れません。']);
});

test('二つ目の#以降も含めてアンカーを照合する', () => {
    const docsIndex = path.join(projectRoot, 'docs/index.md');
    const issues = validateDocumentation({
        docsIndex,
        docsMarkdownFiles: [docsIndex],
        fileExists: (file) => file === docsIndex,
        fragmentMarkdownFiles: [],
        markdownFiles: [docsIndex],
        projectRoot,
        readFile: () => '# Index\n[正](#index) [誤](#index#typo)'
    });
    assert.deepEqual(issues, ['docs/index.md:2: アンカーがありません: #index#typo']);
});

test('不正なURLエンコードをリンク元の問題として報告する', () => {
    // 不正なURLエンコードを含むリンクをメモリ上に用意する。
    const docsIndex = path.join(projectRoot, 'docs/index.md');
    const files = new Map([[docsIndex, '# Index\n\n[Invalid](missing%zz.md)']]);

    const issues = validateDocumentation({
        docsIndex,
        docsMarkdownFiles: [...files.keys()],
        fileExists: (filePath) => files.has(filePath),
        fragmentMarkdownFiles: [],
        markdownFiles: [...files.keys()],
        projectRoot,
        readFile: (filePath) => files.get(filePath)
    });

    assert.deepEqual(issues, ['docs/index.md:3: URLエンコードを解析できません: missing%zz.md']);
});

test('山括弧内の片側の丸括弧をパスに含め、リンク切れと後続リンクを検査する', () => {
    const docsIndex = path.join(projectRoot, 'docs/index.md');
    const issues = validateDocumentation({
        docsIndex,
        docsMarkdownFiles: [docsIndex],
        fileExists: (file) => file === docsIndex,
        fragmentMarkdownFiles: [],
        markdownFiles: [docsIndex],
        projectRoot,
        readFile: () => '# Index\n[開](<missing (draft.md>) [閉](<missing )draft.md>) [後続](next.md)'
    });
    assert.deepEqual(issues, [
        'docs/index.md:2: リンク先がありません: missing (draft.md',
        'docs/index.md:2: リンク先がありません: missing )draft.md',
        'docs/index.md:2: リンク先がありません: next.md'
    ]);
});

test('改行形式を変えてもコード例と有効な参照を除き、実際のリンク切れだけを報告する', () => {
    const docsIndex = path.join(projectRoot, 'docs/index.md');
    const lines = [
        '# Index #',
        '## Item',
        '## Item-1',
        '## Item',
        '~~~md',
        '~~~js',
        '[例](skip.md)',
        '~~~',
        '    [例](skip.md)',
        '[見出し](#item-2) [外部](HTTPS://example.com)',
        '[詳細 [API]](<missing (v1.md> "title")'
    ];

    for (const eol of ['\n', '\r\n', '\r']) {
        const issues = validateDocumentation({
            docsIndex,
            docsMarkdownFiles: [docsIndex],
            fileExists: (file) => file === docsIndex,
            fragmentMarkdownFiles: [],
            markdownFiles: [docsIndex],
            projectRoot,
            readFile: () => lines.join(eol)
        });
        assert.deepEqual(issues, ['docs/index.md:11: リンク先がありません: missing (v1.md']);
    }
});
