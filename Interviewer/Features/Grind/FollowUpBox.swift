import SwiftUI

/// Follow-up questions about a piece of Claude feedback, as a short thread under it.
/// The thread starts with the exchange that produced the feedback, so Claude knows what
/// it said; only the follow-ups after it are shown here.
struct FollowUpBox: View {
    @Environment(AppModel.self) private var app
    let system: String
    @Binding var thread: [ClaudeClient.Message]
    /// Messages at the start of `thread` that are already on screen (the original exchange).
    let shownElsewhere: Int

    @State private var draft = ""
    @State private var waiting = false
    @State private var error: String?

    private var followUps: [ClaudeClient.Message] { Array(thread.dropFirst(shownElsewhere)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(followUps.enumerated()), id: \.offset) { _, m in
                if m.role == "user" {
                    Text(m.content.replacingOccurrences(of: Self.marker, with: ""))
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .multilineTextAlignment(.trailing)
                } else {
                    RichText(text: m.content).font(.caption).textSelection(.enabled)
                }
            }
            if waiting { ProgressView().controlSize(.small) }
            if let error {
                Label(error, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(Theme.bad)
            }
            HStack(spacing: 6) {
                TextField("Ask about this…", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .font(.caption)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(send)
                Button(action: send) {
                    Image(systemName: "arrow.up.circle.fill").font(.title3)
                }
                .buttonStyle(.borderless)
                .disabled(waiting || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send question")
            }
        }
    }

    /// Tells Claude this turn is a question, not a new thing to judge.
    static let marker = "[Follow-up question about your feedback. Answer it directly in at most 120 words, as a helpful interviewer. No GOOD/ALMOST/MISSING line.]\n"

    private func send() {
        let question = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !waiting, let client = app.claude else { return }
        draft = ""
        error = nil
        thread.append(.init(role: "user", content: Self.marker + question))
        waiting = true
        Task {
            do {
                let reply = try await client.complete(system: system, messages: thread, effort: "low",
                                                      thinkingOff: true, maxTokens: 1000)
                thread.append(.init(role: "assistant", content: StepState.Verdict.parse(reply).1))
            } catch {
                // Drop the unanswered question so the thread stays question/answer pairs.
                if thread.last?.role == "user" { thread.removeLast() }
                draft = question
                self.error = error.localizedDescription
            }
            waiting = false
        }
    }
}
