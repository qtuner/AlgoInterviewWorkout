import SwiftUI
import UIKit

/// A plain code editor: monospaced, no autocorrect or smart punctuation, Tab inserts four
/// spaces, Return keeps the indent (one level deeper after `{`), and `}` typed on an
/// empty line steps back one level.
struct CodeEditor: UIViewRepresentable {
    @Binding var text: String
    var placeholder = ""
    var fontSize: CGFloat = 15
    var focusOnAppear = true

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
        view.autocorrectionType = .no
        view.autocapitalizationType = .none
        view.spellCheckingType = .no
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.smartInsertDeleteType = .no
        view.inlinePredictionType = .no
        view.keyboardType = .asciiCapable
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 8)
        view.alwaysBounceVertical = true
        view.text = text
        view.accessibilityIdentifier = "codeEditor"
        context.coordinator.placeholder.text = placeholder
        context.coordinator.placeholder.font = view.font
        context.coordinator.placeholder.textColor = .placeholderText
        context.coordinator.placeholder.numberOfLines = 0
        context.coordinator.placeholder.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(context.coordinator.placeholder)
        NSLayoutConstraint.activate([
            context.coordinator.placeholder.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            context.coordinator.placeholder.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 13),
            context.coordinator.placeholder.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -26),
        ])
        context.coordinator.placeholder.isHidden = !text.isEmpty
        if focusOnAppear {
            DispatchQueue.main.async { view.becomeFirstResponder() }
        }
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        if view.text != text {
            // Text put in from outside (a rehearsal, "Put in editor"): show the first changed
            // line rather than jumping to the end as the caret would.
            let before = (view.text ?? "").components(separatedBy: "\n")
            let after = text.components(separatedBy: "\n")
            let firstChanged = Array(zip(before, after)).firstIndex { $0 != $1 } ?? min(before.count, after.count)
            let offset = after.prefix(firstChanged).reduce(0) { $0 + $1.utf16.count + 1 }
            view.text = text
            context.coordinator.placeholder.isHidden = !text.isEmpty
            let at = min(offset, (text as NSString).length)
            view.selectedRange = NSRange(location: at, length: 0)
            if firstChanged == 0 {
                view.setContentOffset(.zero, animated: false)
            } else {
                view.scrollRangeToVisible(NSRange(location: at, length: 0))
            }
        }
        if view.font?.pointSize != fontSize {
            view.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
            context.coordinator.placeholder.font = view.font
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>
        let placeholder = UILabel()
        /// Set while the editor inserts text itself, so its own edits are not re-handled.
        private var applying = false

        init(text: Binding<String>) { self.text = text }

        func textViewDidChange(_ view: UITextView) {
            text.wrappedValue = view.text
            placeholder.isHidden = !view.text.isEmpty
        }

        func textView(_ view: UITextView, shouldChangeTextIn range: NSRange, replacementText typed: String) -> Bool {
            if applying { return true }
            let current = view.text as NSString
            let lineStart = current.lineRange(for: NSRange(location: range.location, length: 0)).location
            let before = current.substring(with: NSRange(location: lineStart, length: range.location - lineStart))
            let indent = String(before.prefix { $0 == " " })

            switch typed {
            case "\t":
                insert("    ", in: view, range: range)
                return false
            case "\n":
                let opens = before.trimmingCharacters(in: .whitespaces).hasSuffix("{")
                insert("\n" + indent + (opens ? "    " : ""), in: view, range: range)
                return false
            case "}" where before.allSatisfy({ $0 == " " }) && before.count >= 4:
                let dedent = NSRange(location: range.location - 4, length: 4 + range.length)
                insert("}", in: view, range: dedent)
                return false
            default:
                return true
            }
        }

        private func insert(_ string: String, in view: UITextView, range: NSRange) {
            guard let start = view.position(from: view.beginningOfDocument, offset: range.location),
                  let end = view.position(from: start, offset: range.length),
                  let textRange = view.textRange(from: start, to: end) else { return }
            // Going through replace keeps undo working.
            applying = true
            view.replace(textRange, withText: string)
            applying = false
        }
    }
}
