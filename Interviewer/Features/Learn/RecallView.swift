import SwiftUI

/// Line-by-line recall: think of the next line, tap to check it, grade yourself at the
/// end. The closest thing to writing code that works one-handed on a phone.
struct RecallView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let items: [RecallItem]

    @State private var index = 0
    @State private var revealed = 0

    private var item: RecallItem { items[index] }
    private var lines: [String] { item.code.components(separatedBy: "\n") }
    private var done: Bool { revealed >= lines.count }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .background(Theme.card, in: Circle())
                }
                .accessibilityLabel("Close")
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(item.subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if items.count > 1 {
                    Text("\(index + 1)/\(items.count)").font(.footnote.weight(.semibold))
                        .monospacedDigit().foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ProseText(item.prompt).font(.callout)
                        if revealed > 0 {
                            CodeBlock(code: lines.prefix(revealed).joined(separator: "\n"))
                        }
                        if !done {
                            nextLinePrompt
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding(16)
                }
                .onChange(of: revealed) { _, _ in
                    withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }

            bottomBar
        }
        .background(Theme.page)
    }

    private var nextLinePrompt: some View {
        let indent = lines[revealed].prefix { $0 == " " }.count / 4
        return VStack(alignment: .leading, spacing: 6) {
            Text("Line \(revealed + 1) of \(lines.count)")
                .font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
            Text(revealed == 0 ? "Say the first line to yourself, then reveal it."
                 : "What comes next? Say it, then reveal.")
                .font(.subheadline)
            if indent > 0 {
                Text("Indented \(indent) level\(indent == 1 ? "" : "s")")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.accent.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        )
    }

    @ViewBuilder private var bottomBar: some View {
        Group {
            if done {
                VStack(spacing: 8) {
                    Text("How much of it did you have?").font(.footnote).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        gradeButton(.missed, Theme.bad)
                        gradeButton(.shaky, Theme.warn)
                        gradeButton(.gotIt, Theme.good)
                    }
                }
            } else {
                HStack(spacing: 12) {
                    Button("Reveal all") { revealed = lines.count }
                        .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                    Button {
                        Haptics.tap()
                        revealNext()
                    } label: {
                        Text("Reveal line").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
    }

    private func gradeButton(_ grade: RecallGrade, _ color: Color) -> some View {
        Button {
            app.progress.recordRecall(item.id, grade: grade)
            if index + 1 < items.count {
                index += 1
                revealed = 0
            } else {
                dismiss()
            }
        } label: {
            Text(grade.title).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .tint(color)
    }

    /// Reveals the next line plus any closing-brace lines that follow it; those carry
    /// no information worth a tap.
    private func revealNext() {
        revealed += 1
        while revealed < lines.count, ["}", "};", ""].contains(lines[revealed].trimmingCharacters(in: .whitespaces)) {
            revealed += 1
        }
    }
}
