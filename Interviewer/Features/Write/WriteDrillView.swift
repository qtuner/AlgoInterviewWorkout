import SwiftUI

/// One sitting with a template or problem: sketch an approach (problems), study the
/// reference, type it from memory, compare line by line, and retype until clean.
struct WriteDrillView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    let item: WriteItem

    enum Stage { case plan, study, type, result }

    @State private var stage: Stage
    @State private var approach = ""
    @State private var approachReview: String?
    @State private var codeReview: String?
    @State private var waiting = false
    @State private var reviewError: String?
    @State private var typed = ""
    @State private var peeked = false
    @State private var peeking = false
    @State private var recorded = false
    @State private var diff: CodeDiff.Result?
    @State private var typings = 0
    @State private var showChat = false

    init(item: WriteItem) {
        self.item = item
        _stage = State(initialValue: item.kind == .problem ? .plan : .study)
    }

    private var topic: Topic? { app.content.topic(item.topicID) }
    private var wide: Bool { sizeClass == .regular }
    private var chatContext: TutorContext { TutorContext.write(item, topic: topic) }

    var body: some View {
        HStack(spacing: 0) {
            main.frame(maxWidth: .infinity)
            if wide && showChat {
                Divider()
                TutorChatPanel(context: chatContext, attach: attachment,
                               introText: "Claude has the problem, the reference and whatever is in your editor.")
                    .frame(width: 380)
            }
        }
        .background(Theme.page)
        .navigationTitle(item.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if app.hasClaudeKey {
                    Button {
                        showChat.toggle()
                    } label: {
                        Label("Claude", systemImage: showChat ? "sparkles.rectangle.stack.fill" : "sparkles")
                    }
                    .accessibilityIdentifier("writeChat")
                }
            }
        }
        .sheet(isPresented: Binding(get: { showChat && !wide }, set: { showChat = $0 })) {
            NavigationStack {
                TutorChatPanel(context: chatContext, attach: attachment)
                    .navigationTitle(item.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showChat = false } } }
            }
        }
        .sheet(isPresented: $peeking) {
            NavigationStack {
                ScrollView { CodeBlock(code: item.code).padding(16) }
                    .navigationTitle("Peek")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Back to typing") { peeking = false } } }
            }
        }
    }

    /// Sent with each chat message so Claude sees the current state of the sitting.
    private func attachment() -> String {
        var parts: [String] = []
        if !approach.isEmpty { parts.append("[Their approach]\n\(approach)") }
        if !typed.isEmpty { parts.append("[Their editor]\n```\n\(typed)\n```") }
        if stage == .type { parts.append("[They are typing from memory; the reference is hidden.]") }
        return parts.joined(separator: "\n\n")
    }

    @ViewBuilder private var main: some View {
        switch stage {
        case .plan: plan
        case .study: study
        case .type: typing
        case .result: result
        }
    }

    // MARK: - Stages

    private var plan: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    problemCard
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your approach").font(.headline)
                        Text("A few lines, not code: the pattern, what you keep track of, the steps, and the cost.")
                            .font(.caption).foregroundStyle(.secondary)
                        TextEditor(text: $approach)
                            .font(.body)
                            .frame(minHeight: 150)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .accessibilityIdentifier("approachEditor")
                    }
                    if let approachReview {
                        reviewCard(approachReview)
                    }
                    reviewStatus
                }
                .padding(16)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            bar {
                if app.hasClaudeKey {
                    Button("Review my approach") { reviewApproach() }
                        .disabled(waiting || approach.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("reviewApproach")
                }
                Button("Show the solution") { withAnimation { stage = .study } }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("showSolution")
            }
        }
    }

    private var study: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if item.kind == .problem { problemCard }
                    CodeBlock(code: item.code, size: 14)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(item.kind == .template ? "Key lines" : "The idea").font(.headline)
                        if item.notes.count > 1 {
                            BulletList(items: item.notes)
                        } else {
                            ProseText(item.notes.first ?? "").font(.callout)
                        }
                        if let trace = item.trace { FigureBlock(trace) }
                        Text(item.cost).font(.caption).foregroundStyle(.secondary)
                    }
                    .card()
                }
                .padding(16)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            bar {
                Text("Read it line by line and say why each line is there.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Hide it and type it") { startTyping() }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("startTyping")
            }
        }
    }

    private var typing: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                if item.kind == .problem {
                    DisclosureGroup("Problem") {
                        ScrollView { ProseText(item.prompt).font(.callout).frame(maxWidth: .infinity, alignment: .leading) }
                            .frame(maxHeight: 160)
                    }
                    .font(.subheadline.weight(.semibold))
                } else {
                    Text("From memory. It starts:").font(.caption).foregroundStyle(.secondary)
                    Text(item.firstLine).font(.system(size: 13, design: .monospaced))
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            CodeEditor(text: $typed, placeholder: "Type the code here. Tab indents; Return keeps the indent.")
                .background(Theme.codeBackground)
            bar {
                Button {
                    peeked = true
                    peeking = true
                } label: {
                    Label("Peek", systemImage: "eye")
                }
                .accessibilityIdentifier("peek")
                if peeked {
                    Text("Peeked: this typing won't count as clean.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Check") { check() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("checkCode")
            }
        }
    }

    private var result: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let diff { summary(diff); diffView(diff) }
                    if let codeReview { reviewCard(codeReview) }
                    reviewStatus
                }
                .padding(16)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            bar {
                if app.hasClaudeKey {
                    Button("Ask Claude to check it") { reviewCode() }
                        .disabled(waiting || codeReview != nil)
                        .accessibilityIdentifier("reviewCode")
                }
                Button("Study it again") { withAnimation { stage = .study } }
                Spacer()
                if diff?.clean == true {
                    Button("Done") { dismiss() }.accessibilityIdentifier("writeDone")
                }
                Button(diff?.clean == true ? "Type it once more" : "Type it again") { startTyping() }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("typeAgain")
            }
        }
    }

    // MARK: - Pieces

    private var problemCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.title).font(.title3.weight(.semibold))
            HStack(spacing: 10) {
                Text([item.difficulty, item.source].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            ProseText(item.prompt).font(.callout).textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func summary(_ d: CodeDiff.Result) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(d.clean ? "Clean" : "\(d.matched) of \(d.referenceCount) lines match",
                  systemImage: d.clean ? "checkmark.circle.fill" : "arrow.triangle.2.circlepath")
                .font(.headline)
                .foregroundStyle(d.clean ? Theme.good : Theme.warn)
                .accessibilityIdentifier("writeScore")
            Text(d.clean
                 ? (typings == 1 && !peeked ? "First try, from memory. It comes back in a few days." : "Typed clean. Next time, aim to get it on the first try.")
                 : "Red lines are in the reference but missing or different in yours; orange lines are yours. Spacing, comments and brace placement are ignored, but names count.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func diffView(_ d: CodeDiff.Result) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(d.lines.enumerated()), id: \.offset) { _, line in
                let (mark, text, color): (String, String, Color?) = switch line {
                case .same(let t): (" ", t, nil)
                case .missing(let t): ("−", t, Theme.bad)
                case .extra(let t): ("+", t, Theme.warn)
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(mark).foregroundStyle(color ?? .secondary).frame(width: 12)
                    Text(text).foregroundStyle(color ?? Theme.plain)
                    Spacer(minLength: 0)
                }
                .font(.system(size: 13, design: .monospaced))
                .padding(.vertical, 2).padding(.horizontal, 8)
                .background((color ?? .clear).opacity(0.12))
            }
        }
        .padding(.vertical, 8)
        .background(Theme.codeBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .textSelection(.enabled)
    }

    private func reviewCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Claude", systemImage: "sparkles").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            RichText(text: text).font(.callout).textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder private var reviewStatus: some View {
        if waiting {
            ProgressView("Claude is reading it…").font(.caption)
        }
        if let reviewError {
            Label(reviewError, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(Theme.bad)
        }
    }

    private func bar<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 12) { content() }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(.bar)
    }

    // MARK: - Actions

    private func startTyping() {
        typed = ""
        peeked = false
        codeReview = nil
        withAnimation { stage = .type }
    }

    private func check() {
        let d = CodeDiff.compare(typed: typed, reference: item.code)
        typings += 1
        diff = d
        let clean = d.clean && !peeked
        let firstOfSitting = !recorded
        recorded = true
        app.progress.mutate { data in
            var r = data.writes[item.id] ?? WriteRecord()
            r.typings += 1
            if firstOfSitting { r.recordSitting(clean: clean, score: d.score) }
            data.writes[item.id] = r
        }
        withAnimation { stage = .result }
    }

    private func reviewApproach() {
        ask(system: TutorContext.approachReview(item, topic: topic), text: "My approach:\n" + approach) { approachReview = $0 }
    }

    private func reviewCode() {
        ask(system: TutorContext.codeReview(item, topic: topic), text: "My code:\n```\n\(typed)\n```") { codeReview = $0 }
    }

    private func ask(system: String, text: String, done: @escaping (String) -> Void) {
        guard let client = app.claude else { return }
        waiting = true
        reviewError = nil
        Task {
            do {
                let reply = try await client.complete(system: system, messages: [.init(role: "user", content: text)], effort: "low")
                done(reply)
            } catch {
                reviewError = error.localizedDescription
            }
            waiting = false
        }
    }
}
