import SwiftUI
import UIKit

/// Renders the content format's prose: inline `code`, **bold**, blank-line paragraphs.
/// Hand-rolled rather than Markdown so `List<int>` or `a * b` never get eaten.
enum Prose {
    /// Topic id -> title, filled in when the content loads. `{{topic-id}}` in prose is
    /// shown as that lesson's title and opens the lesson when tapped.
    static var topicTitles: [String: String] = [:]
    static let linkScheme = "algoreps"

    static func url(forTopic id: String) -> URL? {
        URL(string: "\(linkScheme)://topic/\(id)")
    }

    /// The topic id a lesson link points at, or nil for any other URL.
    static func topicID(from url: URL) -> String? {
        guard url.scheme == linkScheme, url.host == "topic" else { return nil }
        return url.lastPathComponent
    }

    /// Splits text around `{{topic-id}}` and `{{topic-id|label}}` lesson links.
    static func linkSegments(_ text: String) -> [(text: String, topic: String?)] {
        var out: [(String, String?)] = []
        var rest = Substring(text)
        while let open = rest.range(of: "{{"), let close = rest[open.upperBound...].range(of: "}}") {
            let inner = rest[open.upperBound..<close.lowerBound]
            let parts = inner.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            let id = String(parts[0]).trimmingCharacters(in: .whitespaces)
            let isID = id.first?.isLowercase == true
                && id.allSatisfy { $0.isLowercase || $0.isNumber || $0 == "-" }
            guard isID else {
                // Not a link: keep the braces as ordinary text and move on.
                out.append((String(rest[..<open.upperBound]), nil))
                rest = rest[open.upperBound...]
                continue
            }
            if open.lowerBound > rest.startIndex { out.append((String(rest[..<open.lowerBound]), nil)) }
            let label = parts.count > 1 ? String(parts[1]) : (topicTitles[id] ?? id)
            out.append((label, id))
            rest = rest[close.upperBound...]
        }
        if !rest.isEmpty { out.append((String(rest), nil)) }
        return out
    }

    /// The text with every lesson link replaced by its label, for copying or sending on.
    static func plain(_ text: String) -> String {
        text.contains("{{") ? linkSegments(text).map(\.text).joined() : text
    }

    static func attributed(_ text: String) -> AttributedString {
        var out = AttributedString()
        for (i, segment) in text.components(separatedBy: "`").enumerated() {
            if i % 2 == 1 {
                var a = AttributedString(segment)
                // A text style, not a point size, so it follows the system Text Size.
                a.font = .system(.subheadline, design: .monospaced)
                a.backgroundColor = Color.primary.opacity(0.08)
                out.append(a)
            } else {
                for (j, part) in segment.components(separatedBy: "**").enumerated() {
                    for piece in linkSegments(part) {
                        var a = AttributedString(piece.text)
                        if j % 2 == 1 { a.inlinePresentationIntent = .stronglyEmphasized }
                        if let id = piece.topic, let url = url(forTopic: id) {
                            a.link = url
                            a.foregroundColor = Theme.accent
                            a.underlineStyle = .single
                        }
                        out.append(a)
                    }
                }
            }
        }
        return out
    }
}

/// Makes lesson links in prose open the lesson they name, as a sheet over whatever
/// screen the reader is on. Applied at the root of every screen that shows prose.
struct TopicLinks: ViewModifier {
    @Environment(AppModel.self) private var app
    @State private var linked: Topic?

    func body(content: Content) -> some View {
        content
            .environment(\.openURL, OpenURLAction { url in
                guard let id = Prose.topicID(from: url) else { return .systemAction }
                linked = app.content.topic(id)
                return .handled
            })
            .sheet(item: $linked) { topic in
                NavigationStack {
                    TopicDetailView(topic: topic, embedded: true)
                }
            }
    }
}

extension View {
    func topicLinks() -> some View { modifier(TopicLinks()) }
}

struct ProseText: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(Prose.attributed(text))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Prose you can select part of and copy (SwiftUI `Text` only copies all of it on iOS and
/// the Mac app). Read-only; `code` and **bold** are styled, lesson links show their label.
struct SelectableProse: UIViewRepresentable {
    let text: String
    var style: UIFont.TextStyle = .callout

    func makeUIView(context: Context) -> UITextView {
        let view = NoLookupTextView()
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.adjustsFontForContentSizeCategory = true
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let styled = Self.attributed(text, style: style)
        if view.attributedText != styled { view.attributedText = styled }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 320
        let fit = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(fit.height))
    }

    static func attributed(_ text: String, style: UIFont.TextStyle) -> NSAttributedString {
        let body = UIFont.preferredFont(forTextStyle: style)
        let bold = UIFont(descriptor: body.fontDescriptor.withSymbolicTraits(.traitBold) ?? body.fontDescriptor,
                          size: 0)
        let code = UIFontMetrics(forTextStyle: style)
            .scaledFont(for: .monospacedSystemFont(ofSize: body.pointSize - 1, weight: .regular))
        let out = NSMutableAttributedString()
        for (i, segment) in Prose.plain(text).components(separatedBy: "`").enumerated() {
            if i % 2 == 1 {
                out.append(NSAttributedString(string: segment, attributes: [
                    .font: code, .foregroundColor: UIColor.label,
                    .backgroundColor: UIColor.label.withAlphaComponent(0.08)]))
            } else {
                for (j, part) in segment.components(separatedBy: "**").enumerated() {
                    out.append(NSAttributedString(string: part, attributes: [
                        .font: j % 2 == 1 ? bold : body, .foregroundColor: UIColor.label]))
                }
            }
        }
        return out
    }
}

/// A read-only text view without macOS's Look Up: on the Mac, clicking a word (force click or
/// a three-finger tap) otherwise pops up the dictionary. Selecting and copying still work.
final class NoLookupTextView: UITextView {
    private static let lookupGesture = "UITextInteractionNameLookup"

    override func addGestureRecognizer(_ gesture: UIGestureRecognizer) {
        super.addGestureRecognizer(gesture)
        if gesture.name == Self.lookupGesture { gesture.isEnabled = false }
    }

    override func addInteraction(_ interaction: UIInteraction) {
        // UIRevealInteraction shows the Look Up panel.
        if String(describing: type(of: interaction)).contains("Reveal") { return }
        super.addInteraction(interaction)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        for g in gestureRecognizers ?? [] where g.name == Self.lookupGesture { g.isEnabled = false }
        for i in interactions where String(describing: type(of: i)).contains("Reveal") { removeInteraction(i) }
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        let name = NSStringFromSelector(action).lowercased()
        if name.contains("define") || name.contains("lookup") { return false }
        return super.canPerformAction(action, withSender: sender)
    }
}

/// A bulleted list of prose strings with a leading SF Symbol.
struct BulletList: View {
    let items: [String]
    var symbol = "circle.fill"
    var color = Theme.accent
    var small = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: symbol)
                        .font(.system(size: small && symbol == "circle.fill" ? 6 : 13, weight: .semibold))
                        .foregroundStyle(color)
                        .frame(width: 16)
                    ProseText(item)
                }
            }
        }
    }
}

/// Renders model output: prose with fenced ``` code blocks.
struct RichText: View {
    let text: String

    private struct Chunk: Identifiable {
        let id: Int
        let isCode: Bool
        let text: String
    }

    private var chunks: [Chunk] {
        var out: [Chunk] = []
        for (i, part) in text.components(separatedBy: "```").enumerated() {
            if i % 2 == 1 {
                // Drop the language tag on the fence line.
                var lines = part.components(separatedBy: "\n")
                if let first = lines.first, !first.contains(" "), first.count < 12 { lines.removeFirst() }
                let code = lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
                if !code.isEmpty { out.append(Chunk(id: i, isCode: true, text: code)) }
            } else {
                let prose = part.trimmingCharacters(in: .whitespacesAndNewlines)
                if !prose.isEmpty { out.append(Chunk(id: i, isCode: false, text: prose)) }
            }
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(chunks) { chunk in
                if chunk.isCode {
                    CodeBlock(code: chunk.text, copyable: true, language: "Code")
                } else {
                    ProseText(chunk.text)
                }
            }
        }
    }
}
