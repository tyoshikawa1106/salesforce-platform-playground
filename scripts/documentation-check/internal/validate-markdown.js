// 実行方法: validate-docs.jsとテストスクリプトから読み込む。
// 用途: 1つのMarkdownの構造、ファイル名、安全でないコマンド例を検証する。

const path = require('node:path');

// 見出し直後は新しい段落またはコード例を開始できる。
const headingPattern = /^ {0,3}(#{1,6})[ \t]+(.+)$/;
const indentPattern = /^(?: {4}| {0,3}\t)/;

// Markdown内の記述場所にかかわらず拒否する文字列ルール。
const unsafeLineRules = Object.freeze([
    {
        message: 'WindowsのPythonインストール先を固定したPATH例にしないでください。',
        pattern: /(?:%LOCALAPPDATA%|\$env:LOCALAPPDATA)\\Programs\\Python\\Python313/i
    }
]);

// コードフェンスまたはインデントコード内だけで拒否するコマンドルール。
const unsafeCommandRules = Object.freeze([
    {
        message: 'setx PATH を実行例に使用しないでください。',
        pattern: /^setx(?:\.exe)?\s+"?path"?(?:\s|$)/i
    },
    {
        message: 'Salesforce CLIは公式Windowsインストーラーを案内してください。',
        pattern: /^winget\s+install\b.*\bSalesforce\.CLI\b/i
    },
    {
        message: 'Code Analyzerは公式のplugin名code-analyzerで導入してください。',
        pattern: /^sf\s+plugins\s+install\s+@salesforce\/plugin-code-analyzer(?:\s|$)/i
    },
    {
        message: 'winget管理対象全体ではなく更新対象を個別に指定してください。',
        pattern: /^winget\s+upgrade(?:\s+\S+)*\s+--all(?:\s|$)/i
    },
    {
        message: 'Homebrew管理対象全体を確認なしで変更しないでください。',
        pattern: /^brew\s+(?:upgrade|autoremove|cleanup)\s*$/i
    }
]);

// 検証結果のパス区切りをOSにかかわらずリポジトリ表記へ揃える。
function getRelativePath(projectRoot, filePath) {
    // OS固有区切りをslashへ変換し、検証メッセージを同じ表記に揃える。
    return path.relative(projectRoot, filePath).split(path.sep).join('/');
}

// GitHub Markdownと同じ形式で見出しアンカーを作り、同名見出しには連番を付ける。
function createHeadingAnchor(heading, anchorCounts, anchors) {
    // GitHubの見出し正規化順に、装飾、空白、記号を取り除く。
    const baseAnchor = heading
        .toLowerCase()
        // コード内の下線は強調記号として解釈しない。
        .replace(
            /(?<!`)(`+)(?!`)(.*?)(?<!`)\1(?!`)|(?<![\p{L}\p{N}_])(_{1,3})(?![_\s])(.+?)(?<!\s)\3(?![\p{L}\p{N}_])/gu,
            '$2$4'
        )
        .replace(/[`*~]/g, '')
        .trim()
        .replace(/\s/g, '-')
        .replace(/[^\p{L}\p{N}_-]/gu, '');
    // 連番付きの名前が別の見出しで使われている場合も衝突を避ける。
    let suffix = anchorCounts.get(baseAnchor) ?? 0;
    let anchor = baseAnchor;
    while (anchors.has(anchor)) {
        suffix++;
        anchor = baseAnchor + '-' + suffix;
    }
    anchorCounts.set(baseAnchor, suffix);
    return anchor;
}

// 山括弧内は空白と丸括弧もパスの一部として扱い、通常のパスだけ丸括弧の対応を追う。
function parseLinkDestination(line, start) {
    while (line[start] === ' ' || line[start] === '\t') start++;
    const enclosed = line[start] === '<';
    const first = enclosed ? start + 1 : start;
    let depth = 0;
    let end = first;
    for (; end < line.length; end++) {
        const char = line[end];
        if (char === '\\') {
            end++;
            continue;
        }
        if (enclosed) {
            if (char === '>') break;
            if (char === '<') return null;
        } else {
            if (/\s/.test(char) || (char === ')' && depth === 0)) break;
            if (char === '(') depth++;
            if (char === ')') depth--;
        }
    }
    if (end >= line.length || depth !== 0) return null;

    // タイトルとリンク末尾をまとめて読み飛ばし、後続リンクの開始位置を保つ。
    const suffix = /(?:[ \t]+(?:"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|\((?:\\.|[^()\\])*\)))?[ \t]*\)/y;
    suffix.lastIndex = enclosed ? end + 1 : end;
    if (!suffix.test(line)) return null;
    return {
        target: line.slice(first, end).replace(/\\([()<>\\])/g, '$1'),
        nextIndex: suffix.lastIndex
    };
}

// リンク先は元の行から読み取り、同じ行で閉じたコード例とエスケープだけを読み飛ばす。
function collectLocalLinks(line, lineNumber, localLinks) {
    // 見出しのアンカーにはリンク先とタイトルを含めず、ラベルを残す。
    let visibleText = '';
    let offset = 0;
    const tokens = /\\.|(`+)(?!`)(?:.*?(?<!`)\1(?!`))?|\[|\]/g;
    let depth = 0;
    let token;
    while ((token = tokens.exec(line)) !== null) {
        if (token[0] === '[') {
            depth++;
            continue;
        }
        if (token[0] !== ']' || depth === 0) continue;
        depth--;
        if (line[tokens.lastIndex] !== '(') continue;

        const destination = parseLinkDestination(line, tokens.lastIndex + 1);
        if (!destination) continue;
        const { target, nextIndex } = destination;
        visibleText += line.slice(offset, tokens.lastIndex);
        offset = nextIndex;
        tokens.lastIndex = nextIndex;
        if (!/^(https?:|mailto:)/i.test(target)) {
            localLinks.push({ line: lineNumber, target });
        }
    }
    return visibleText + line.slice(offset);
}

// 1つのMarkdownから、見出し、ローカルリンク、構造上の問題を収集する。
function parseMarkdown({ content, filePath, projectRoot, requireH1 }) {
    // 元の行番号を維持したまま、Markdownを1行ずつ解析する。
    const lines = content.split(/\r\n|[\r\n]/);
    // 同名見出しの連番と、リンク検証用のアンカー一覧を別々に保持する。
    const anchors = new Set();
    // アンカーごとの出現回数を保持し、重複suffixを決定する。
    const anchorCounts = new Map();
    // 構造問題とローカルリンクを呼び出し元でまとめて検証できる形にする。
    const issues = [];
    // 全ファイル解析後に存在確認するローカルリンクを保持する。
    const localLinks = [];
    // コード例を文書構造から除外するため、開いているフェンスの記号と長さを追跡する。
    let fenceMarker = null;
    // 閉じていないコードフェンスを開始位置付きで報告するため、開始行を保持する。
    let fenceStartLine = null;
    // H1件数と直前の見出しレベルを、文書全体を通した構造判定に使用する。
    let h1Count = 0;
    // 次の見出しが複数段飛んでいないか確認するため直前レベルを保持する。
    let previousHeadingLevel = 0;
    // インデントだけでは直前の段落を中断しない。
    let inParagraph = false;

    // 各行の元のindexを行番号へ利用しながら文書構造を収集する。
    lines.forEach((line, index) => {
        // 文書構造とコマンド例で同じ境界条件を使い、コードフェンスの状態を更新する。
        const fence = getNextFenceMarker(line, fenceMarker);
        // フェンス外から開始markerへ遷移した行を、未完了時の報告位置として保持する。
        if (fenceMarker === null && fence.marker !== null) {
            // 閉じ忘れの報告用に開始行を一始まりで保存
            fenceStartLine = index + 1;
        }
        // 短い同種markerでは閉じない状態を次の行へ引き継ぐ。
        fenceMarker = fence.marker;

        if (fence.isFenceLine || fenceMarker !== null || !line.trim()) {
            inParagraph = false;
            return;
        }
        if (!inParagraph && indentPattern.test(line)) return;

        const headingMatch = line.match(headingPattern);
        inParagraph = !headingMatch;

        // 見出しの場合だけレベル、H1件数、アンカーを更新する。
        if (headingMatch) {
            // #の数を見出しレベルとして構造判定へ使用する。
            const headingLevel = headingMatch[1].length;

            // 文書内でH1がちょうど1件かを最後に確認できるよう数える。
            if (headingLevel === 1) {
                // 文書末尾でH1が1件だけか判定できるよう検出数を残す。
                h1Count += 1;
            }

            // 見出しレベルが飛ぶと文書構造を追いにくいため問題として報告する。
            if (previousHeadingLevel > 0 && headingLevel > previousHeadingLevel + 1) {
                // 遷移元と遷移先のレベルを行番号付きで問題一覧へ追加する。
                issues.push(
                    `${getRelativePath(projectRoot, filePath)}:${index + 1}: 見出しが H${previousHeadingLevel} から H${headingLevel} へ飛んでいます。`
                );
            }

            // 次の見出しとのレベル差を確認できるよう現在値を保持する。
            previousHeadingLevel = headingLevel;
            // ローカルリンクの照合に使うGitHub形式アンカーを登録する。
            // 空白で区切られた末尾の # だけを閉じ記号として扱う。
            const heading = headingMatch[2].replace(/[ \t]+#+[ \t]*$/, '');
            const label = collectLocalLinks(heading, index + 1, localLinks);
            anchors.add(createHeadingAnchor(label, anchorCounts, anchors));
        } else {
            collectLocalLinks(line, index + 1, localLinks);
        }
    });

    // 文書末尾まで閉じられなかったコードフェンスを、開始行付きの構造問題として扱う。
    if (fenceMarker !== null) {
        // 開始行を添えて未閉鎖のコードフェンスを報告
        issues.push(
            `${getRelativePath(projectRoot, filePath)}:${fenceStartLine}: コードフェンスが閉じられていません。`
        );
    }

    // 通常文書では文書タイトルとなるH1を1件だけ必須にする。
    if (requireH1 && h1Count !== 1) {
        // 実際のH1件数を含め、追加または削除が必要なことを記録する。
        issues.push(`${getRelativePath(projectRoot, filePath)}: H1 は1つ必要です。現在は ${h1Count} 個です。`);
    }

    // ファイル間検証に必要なアンカー、問題、リンクをまとめて返す。
    return { anchors, issues, localLinks };
}

// docs配下のMarkdownファイル名をindexまたはkebab-caseへ統一する。
function validateFileName(filePath, projectRoot) {
    // 拡張子を除いた名前だけを命名規則と照合する。
    const fileName = path.basename(filePath, '.md');

    // indexを含む単語と、ハイフンで連結した名前を許可する。
    if (/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(fileName)) {
        // 呼び出し元へ追加すべき命名問題がないことを示す。
        return [];
    }

    // 命名規則に合わないファイルの相対パスを問題として返す。
    return [`${getRelativePath(projectRoot, filePath)}: ファイル名を kebab-case にしてください。`];
}

// コードフェンスの開始・終了を判定し、次の行で使用するmarkerを返す。
function getNextFenceMarker(line, currentMarker) {
    const match = line.match(/^ {0,3}(`{3,}|~{3,})(.*)$/);
    if (!match) return { isFenceLine: false, marker: currentMarker };

    const [, marker, rest] = match;
    if (currentMarker === null) {
        // バッククォートを含む情報文字列では同じ記号のフェンスを開始しない。
        if (marker[0] === '`' && rest.includes('`')) return { isFenceLine: false, marker: null };
        return { isFenceLine: true, marker };
    }

    // 開始時と同種で同じ長さ以上の記号に、空白かタブだけが続く場合に閉じる。
    const closesFence =
        currentMarker[0] === marker[0] && marker.length >= currentMarker.length && /^[ \t]*$/.test(rest);
    return { isFenceLine: closesFence, marker: closesFence ? null : currentMarker };
}

// 引用符内やエスケープされた区切りは引数の一部として残す。
function splitCommands(line) {
    // 行頭のシェルプロンプトを検査対象から外す。
    const text = line.trimStart().replace(/^(?:PS(?:\s+[^>]*)?>|[A-Z]:\\[^>]*>|\$)\s*/i, '');
    const commands = [];
    let start = 0;
    let quote = '';
    for (let index = 0; index < text.length; index++) {
        const char = text[index];
        // 単一引用符の中ではバックスラッシュもそのまま扱う。
        if (char === '\\' && quote !== "'") {
            index++;
            continue;
        }
        if (quote) {
            if (char === quote) quote = '';
        } else if (char === '"' || char === "'") {
            quote = char;
        } else if (char === '#' && (!index || /\s/.test(text[index - 1]))) {
            // コメント中のコマンド例は実行しない。
            commands.push(text.slice(start, index).trim());
            return commands.filter(Boolean);
        } else if (';&|'.includes(char)) {
            commands.push(text.slice(start, index).trim());
            start = index + 1;
        }
    }
    commands.push(text.slice(start).trim());
    return commands.filter(Boolean);
}

// 1行の内容に一致するルールを、行番号付きの問題へ変換する。
function collectRuleIssues({ filePath, index, projectRoot, rules, value }) {
    // 一致した全ルールを、修正位置を特定できるメッセージへ変換する。
    return rules
        .filter(({ pattern }) => pattern.test(value))
        .map(({ message }) => `${getRelativePath(projectRoot, filePath)}:${index + 1}: ${message}`);
}

// 端末環境や他ツールまで広く変更する危険なコマンド例が文書にないか確認する。
function validateUnsafeCommandExamples({ content, filePath, projectRoot }) {
    // 1ファイル内の違反をすべて収集し、最初の一致だけで終了しない。
    const issues = [];
    // コマンド限定ルールの適用範囲を判定するためフェンス状態を保持する。
    let fenceMarker = null;

    // 継続行のインデントをコード開始と誤認しない。
    let inParagraph = false;

    // 元の行番号を維持したまま全行の安全性を確認する。
    content.split(/\r\n|[\r\n]/).forEach((line, index) => {
        // 記述場所に依存しない危険な文字列は全行で確認する。
        issues.push(...collectRuleIssues({ filePath, index, projectRoot, rules: unsafeLineRules, value: line }));

        // 現在行を反映したフェンス状態を次行へ引き渡す。
        const fence = getNextFenceMarker(line, fenceMarker);
        // 次の行のコマンド判定に使用する現在のmarkerへ更新する。
        fenceMarker = fence.marker;

        // フェンスと空行は段落を終了する。
        if (fence.isFenceLine || !line.trim()) {
            inParagraph = false;
            return;
        }
        // 段落の途中ではインデントされた行も本文として読み進める。
        if (fenceMarker === null && (inParagraph || !indentPattern.test(line))) {
            inParagraph = !headingPattern.test(line);
            return;
        }
        // 同じ行の複数コマンドを元の行番号で報告する。
        for (const command of splitCommands(line)) {
            issues.push(
                ...collectRuleIssues({ filePath, index, projectRoot, rules: unsafeCommandRules, value: command })
            );
        }
    });

    // 全行から収集した安全性の問題を呼び出し元へ返す。
    return issues;
}

module.exports = {
    getRelativePath,
    parseMarkdown,
    validateFileName,
    validateUnsafeCommandExamples
};
