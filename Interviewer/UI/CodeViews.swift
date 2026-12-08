import SwiftUI
import UIKit

/// Minimal C# syntax colouring for short interview snippets.
enum CSharp {
    static let keywords: Set<String> = [
        "abstract", "as", "base", "break", "case", "catch", "class", "const", "continue",
        "default", "do", "else", "enum", "false", "finally", "for", "foreach", "if", "in",
        "interface", "internal", "is", "new", "null", "out", "override", "private",
        "protected", "public", "readonly", "ref", "return", "sealed", "static", "struct",
        "switch", "this", "throw", "true", "try", "using", "virtual", "while", "yield",
        "var", "void", "int", "long", "bool", "string", "char", "double", "float", "byte",
        "short", "uint", "ulong", "object", "decimal", "params", "where", "get", "set",
    ]

    static func font(_ size: CGFloat) -> Font { .system(size: size, design: .monospaced) }

    static func highlight(_ code: String, size: CGFloat = Theme.codeSize) -> AttributedString {
        var out = AttributedString()
        let chars = Array(code)
        let font = font(size)
        var i = 0
        var lastSignificant: Character = " "

        func emit(_ s: String, _ color: Color) {
            var a = AttributedString(s)
            a.font = font
            a.foregroundColor = color
            out.append(a)
        }

        while i < chars.count {
            let c = chars[i]
            var j = i + 1
            if c == "/", j < chars.count, chars[j] == "/" {
                while j < chars.count, chars[j] != "\n" { j += 1 }
                emit(String(chars[i..<j]), Theme.comment)
            } else if c == "\"" {
                while j < chars.count, chars[j] != "\"", chars[j] != "\n" {
                    j += chars[j] == "\\" ? 2 : 1
                }
                j = min(chars.count, j + 1)
                emit(String(chars[i..<j]), Theme.string)
            } else if c == "'" {
                // 'a' or '\n'
                let end = (j < chars.count && chars[j] == "\\") ? i + 3 : i + 2
                if end < chars.count, chars[end] == "'" {
                    j = end + 1
                    emit(String(chars[i..<j]), Theme.string)
                } else {
                    emit("'", Theme.plain)
                }
            } else if c.isNumber {
                while j < chars.count, chars[j].isNumber || chars[j].isLetter || chars[j] == "_" || chars[j] == "." {
                    // stop at a member access such as 5.ToString (rare) or range `..`
                    if chars[j] == ".", j + 1 < chars.count, !chars[j + 1].isNumber { break }
                    j += 1
                }
                emit(String(chars[i..<j]), Theme.number)
            } else if c.isLetter || c == "_" {
                while j < chars.count, chars[j].isLetter || chars[j].isNumber || chars[j] == "_" { j += 1 }
                let word = String(chars[i..<j])
                if keywords.contains(word) {
                    emit(word, Theme.keyword)
                } else if c.isUppercase, lastSignificant != "." {
                    emit(word, Theme.type)
                } else {
                    emit(word, Theme.plain)
                }
            } else {
                while j < chars.count, !(chars[j].isLetter || chars[j].isNumber || "_\"'/".contains(chars[j])) { j += 1 }
                emit(String(chars[i..<j]), Theme.plain)
            }
            if let sig = chars[i..<j].last(where: { !$0.isWhitespace }) { lastSignificant = sig }
            i = j
        }
        return out
    }
}

/// Resolves code font sizes: the base size, times the in-app code size setting, times
/// the system Dynamic Type scale, so code follows the iPhone's Text Size like prose does.
struct CodeFont: DynamicProperty {
    @Environment(AppModel.self) private var app
    @ScaledMetric(relativeTo: .body) private var dynamic: CGFloat = 1

    /// Combined multiplier applied to every code font.
    var scale: CGFloat { dynamic * app.settings.codeScale }
    var wraps: Bool { app.settings.wrapCode }

    func size(_ base: CGFloat) -> CGFloat { (base * scale * 2).rounded() / 2 }
}

/// One logical line of code. Its indentation is drawn as leading padding rather than
/// spaces, so when the line wraps the continuation hangs under the line's own first
/// character instead of falling back to the left margin.
struct HangingLine: View {
    let text: AttributedString
    let indent: Int
    let fontSize: CGFloat
    /// When false the line shrinks slightly to stay on one row instead of wrapping.
    var wraps = true

    /// Splits leading spaces off a line of code.
    static func split(_ line: String) -> (indent: Int, body: String) {
        let indent = line.prefix { $0 == " " }.count
        return (indent, String(line.dropFirst(indent)))
    }

    var body: some View {
        // SF Mono advances 0.6 em per character.
        Text(text)
            .lineLimit(wraps ? nil : 1)
            .minimumScaleFactor(wraps ? 1 : 0.8)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, CGFloat(indent) * fontSize * 0.6)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Highlighted code without a background: wrapped line by line with hanging indents,
/// or on long lines that scroll sideways, depending on the reader's setting.
struct CodeBody: View {
    let code: String
    var size: CGFloat = Theme.codeSize
    private var font = CodeFont()

    init(_ code: String, size: CGFloat = Theme.codeSize) {
        self.code = code
        self.size = size
    }

    var body: some View {
        let fontSize = font.size(size)
        if font.wraps {
            VStack(alignment: .leading, spacing: fontSize * 0.22) {
                ForEach(Array(code.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                    let parts = HangingLine.split(line)
                    HangingLine(text: CSharp.highlight(parts.body.isEmpty ? " " : parts.body, size: fontSize),
                                indent: parts.indent, fontSize: fontSize)
                }
            }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                Text(CSharp.highlight(code, size: fontSize)).fixedSize(horizontal: true, vertical: true)
            }
        }
    }
}

/// Copies text to the clipboard and confirms with a tick for a moment.
struct CopyButton: View {
    private let text: () -> String
    private let label: String?
    private let name: String
    @State private var copied = false

    /// `label` is the visible caption (icon only when nil); `name` is what VoiceOver reads.
    init(_ text: @autoclosure @escaping () -> String, label: String? = nil, name: String = "Copy") {
        self.text = text
        self.label = label
        self.name = name
    }

    var body: some View {
        Button {
            UIPasteboard.general.string = text()
            Haptics.tap()
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                copied = false
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                if let label { Text(copied ? "Copied" : label) }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(copied ? Theme.good : Color.secondary)
            .padding(.horizontal, 8).padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(copied ? "Copied" : name)
    }
}

/// A block of highlighted code on the code background. `copyable` adds a header strip
/// with a Copy button; every block also offers Copy on a long press.
struct CodeBlock: View {
    let code: String
    var size: CGFloat = Theme.codeSize
    var copyable = false
    var language = "C#"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if copyable {
                HStack {
                    Text(language).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    Spacer()
                    CopyButton(code, label: "Copy", name: "Copy code")
                }
                .padding(.leading, 12).padding(.trailing, 4)
            }
            CodeBody(code, size: size)
                .padding(.horizontal, 12).padding(.bottom, 12).padding(.top, copyable ? 2 : 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.codeBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contextMenu {
            Button {
                UIPasteboard.general.string = code
            } label: {
                Label("Copy code", systemImage: "doc.on.doc")
            }
        }
    }
}

/// Plain monospace text (traces, tables, pictures). Never wrapped, because wrapping
/// would break the alignment; it scrolls sideways when it does not fit.
struct FigureBlock: View {
    let text: String
    private var font = CodeFont()

    init(_ text: String) { self.text = text }

    var body: some View {
        let fontSize = font.size(Theme.codeSize)
        ScrollView(.horizontal, showsIndicators: false) {
            Text(text)
                .font(CSharp.font(fontSize))
                .lineSpacing(fontSize * 0.22)
                .foregroundStyle(Theme.plain)
                .fixedSize(horizontal: true, vertical: true)
                .padding(12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.codeBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contextMenu {
            Button {
                UIPasteboard.general.string = text
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
        }
    }
}

enum BlankState {
    case empty, active, filled, correct, wrong
}

struct BlankDisplay {
    var text: String?
    var state: BlankState
}

/// Code with `[[n]]` placeholders rendered as inline blanks.
struct ClozeCode: View {
    let code: String
    let blanks: [BlankDisplay]
    private var font = CodeFont()

    init(code: String, blanks: [BlankDisplay]) {
        self.code = code
        self.blanks = blanks
    }

    var body: some View {
        let fontSize = font.size(Theme.codeSize)
        Group {
            if font.wraps {
                VStack(alignment: .leading, spacing: fontSize * 0.22) {
                    ForEach(Array(code.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                        let parts = HangingLine.split(line)
                        HangingLine(text: attributed(parts.body.isEmpty ? " " : parts.body, size: fontSize),
                                    indent: parts.indent, fontSize: fontSize)
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(attributed(code, size: fontSize)).fixedSize(horizontal: true, vertical: true)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.codeBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// Splits around `[[1]]`, `[[2]]`, ... in order.
    static func pieces(of code: String, blankCount: Int) -> [String] {
        var rest = code
        var pieces: [String] = []
        for i in 1...max(1, blankCount) {
            let marker = "[[\(i)]]"
            guard let r = rest.range(of: marker) else { break }
            pieces.append(String(rest[..<r.lowerBound]))
            rest = String(rest[r.upperBound...])
        }
        pieces.append(rest)
        return pieces
    }

    static func filled(_ code: String, with texts: [String]) -> String {
        var out = code
        for (i, t) in texts.enumerated() {
            out = out.replacingOccurrences(of: "[[\(i + 1)]]", with: t)
        }
        return out
    }

    /// Splits text into code and placeholder numbers: "a[[[2]]]" -> code "a[", blank 2, code "]".
    static func segments(of text: String) -> [(code: String, blank: Int?)] {
        var out: [(String, Int?)] = []
        var rest = Substring(text)
        while let open = rest.range(of: "[[") {
            let after = rest[open.upperBound...]
            let digits = after.prefix { $0.isNumber }
            if !digits.isEmpty, after.dropFirst(digits.count).hasPrefix("]]"), let n = Int(digits) {
                out.append((String(rest[..<open.lowerBound]), n))
                rest = after.dropFirst(digits.count + 2)
            } else {
                // Not a placeholder (e.g. the first bracket of `a[[[1]]]`): keep one
                // character and look again, so a blank used as an index is still found.
                let next = rest.index(after: open.lowerBound)
                out.append((String(rest[..<next]), nil))
                rest = rest[next...]
            }
        }
        out.append((String(rest), nil))
        return out
    }

    private func attributed(_ text: String, size: CGFloat) -> AttributedString {
        var out = AttributedString()
        for segment in Self.segments(of: text) {
            if !segment.code.isEmpty { out.append(CSharp.highlight(segment.code, size: size)) }
            guard let n = segment.blank, blanks.indices.contains(n - 1) else { continue }
            let b = blanks[n - 1]
            var a = AttributedString(" " + (b.text ?? "  \(n)  ") + " ")
            a.font = CSharp.font(size).weight(.semibold)
            switch b.state {
            case .empty:
                a.foregroundColor = Theme.accent
                a.backgroundColor = Theme.accent.opacity(0.14)
            case .active:
                a.foregroundColor = .white
                a.backgroundColor = Theme.accent
            case .filled:
                a.foregroundColor = Theme.accent
                a.backgroundColor = Theme.accent.opacity(0.14)
                a.underlineStyle = .single
            case .correct:
                a.foregroundColor = .white
                a.backgroundColor = Theme.good
            case .wrong:
                a.foregroundColor = .white
                a.backgroundColor = Theme.bad
            }
            out.append(a)
        }
        return out
    }
}

/// One line of code inside a tappable row. With wrapping on, or once the reader has
/// asked for larger text, it keeps its size and wraps with a hanging indent; otherwise
/// it shrinks a little to stay on one row.
struct CodeLine: View {
    let line: String
    var size: CGFloat = Theme.rowCodeSize
    private var font = CodeFont()

    init(line: String, size: CGFloat = Theme.rowCodeSize) {
        self.line = line
        self.size = size
    }

    var body: some View {
        let fontSize = font.size(size)
        let parts = HangingLine.split(line)
        HangingLine(text: CSharp.highlight(parts.body.isEmpty ? " " : parts.body, size: fontSize),
                    indent: parts.indent, fontSize: fontSize,
                    wraps: font.wraps || font.scale > 1.02)
    }
}
