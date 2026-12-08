import SwiftUI

/// Streamed chat with Claude, pre-loaded with the question, lesson or problem.
struct TutorChatView: View {
    @Environment(\.dismiss) private var dismiss
    let context: TutorContext

    var body: some View {
        NavigationStack {
            TutorChatPanel(context: context)
                .navigationTitle(context.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
    }
}

/// The chat itself, embeddable beside other content. `attach` is read at each send and
/// its text goes to Claude with the message (not shown in the bubble), so Claude sees
/// what is on screen now, such as code being typed.
struct TutorChatPanel: View {
    @Environment(AppModel.self) private var app
    let context: TutorContext
    var attach: (() -> String)? = nil
    var introText = "Claude has the question, your answer and the lesson."

    @State private var messages: [ClaudeClient.Message] = []
    @State private var shown: [String] = []
    @State private var streaming: String?
    @State private var input = ""
    @State private var error: String?
    @State private var task: Task<Void, Never>?
    @FocusState private var focused: Bool

    var body: some View {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            if messages.isEmpty, streaming == nil {
                                intro
                            }
                            ForEach(Array(messages.enumerated()), id: \.offset) { i, message in
                                bubble(shown.indices.contains(i) ? shown[i] : message.content, isUser: message.role == "user")
                            }
                            if let streaming {
                                if streaming.isEmpty {
                                    ProgressView().padding(.vertical, 6)
                                } else {
                                    bubble(streaming, isUser: false)
                                }
                            }
                            if let error {
                                Label(error, systemImage: "exclamationmark.triangle")
                                    .font(.subheadline).foregroundStyle(Theme.bad)
                            }
                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(16)
                    }
                    .onChange(of: streaming) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
                    .onChange(of: messages.count) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
                }
                inputBar
            }
            .background(Theme.page)
            .onDisappear { task?.cancel() }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(introText, systemImage: "sparkles")
                .font(.subheadline).foregroundStyle(.secondary)
            ForEach(context.suggestions, id: \.self) { suggestion in
                Button {
                    send(suggestion)
                } label: {
                    Text(suggestion)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Theme.accent.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func bubble(_ text: String, isUser: Bool) -> some View {
        Group {
            if isUser {
                Text(text)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    RichText(text: text).textSelection(.enabled)
                    HStack {
                        Spacer()
                        CopyButton(text, label: "Copy reply", name: "Copy reply").padding(.vertical, -4)
                    }
                }
                .card(padding: 14)
            }
        }
        .font(.callout)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Ask anything about this", text: $input, axis: .vertical)
                .lineLimit(1...5)
                .focused($focused)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Button {
                send(input)
            } label: {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 34))
            }
            .disabled(streaming != nil || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
    }

    private func send(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, streaming == nil, let client = app.claude else { return }
        input = ""
        error = nil
        let attached = attach?().trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        messages.append(.init(role: "user", content: attached.isEmpty ? text : text + "\n\n" + attached))
        shown.append(text)
        streaming = ""
        let history = messages
        task = Task {
            var reply = ""
            do {
                for try await delta in client.stream(system: context.system, messages: history) {
                    reply += delta
                    streaming = reply
                }
            } catch {
                self.error = error.localizedDescription
            }
            if reply.isEmpty {
                // Keep roles alternating: drop the question that got no answer.
                if messages.last?.role == "user" {
                    messages.removeLast()
                    input = shown.removeLast()
                }
            } else {
                messages.append(.init(role: "assistant", content: reply))
                shown.append(reply)
            }
            streaming = nil
        }
    }
}

/// Mock-interviewer drill: explain an approach in words, Claude grades it.
struct ExplainBackView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let problem: Problem
    let topic: Topic

    @State private var answer = ""
    @State private var grade: ExplainBackGrade?
    @State private var working = false
    @State private var error: String?
    @State private var showSolution = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            DifficultyTag(difficulty: problem.difficulty)
                            Text(topic.title).font(.caption).foregroundStyle(.secondary)
                        }
                        Text(problem.title).font(.title3.weight(.bold))
                        ProseText(problem.prompt)
                    }
                    .card()

                    if let grade {
                        result(grade)
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(title: "Explain your approach", symbol: "mic")
                            Text("As you would to an interviewer before coding: which pattern and why, the key steps, edge cases, then time and space. Use the keyboard's dictation mic to talk it through.")
                                .font(.footnote).foregroundStyle(.secondary)
                            TextEditor(text: $answer)
                                .focused($focused)
                                .frame(minHeight: 150)
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .background(Theme.page, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            if let error {
                                Label(error, systemImage: "exclamationmark.triangle")
                                    .font(.subheadline).foregroundStyle(Theme.bad)
                            }
                            Button {
                                submit()
                            } label: {
                                HStack {
                                    if working { ProgressView().tint(.white) }
                                    Text(working ? "Grading" : "Get graded").font(.headline)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 6)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(working || answer.trimmingCharacters(in: .whitespacesAndNewlines).count < 20)
                        }
                        .card()
                    }
                }
                .font(.callout)
                .padding(16)
            }
            .background(Theme.page)
            .navigationTitle("Explain it back")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func result(_ grade: ExplainBackGrade) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(1...4, id: \.self) { i in
                        Circle().fill(i <= grade.score ? Theme.masteryColor(Double(grade.score) / 4) : Color.primary.opacity(0.12))
                            .frame(width: 14, height: 14)
                    }
                    Text("\(grade.score)/4").font(.headline).monospacedDigit().padding(.leading, 4)
                }
                ProseText(grade.verdict)
            }
            .card()
            if !grade.gotRight.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "You had", symbol: "checkmark.circle")
                    BulletList(items: grade.gotRight, symbol: "checkmark", color: Theme.good)
                }
                .card()
            }
            if !grade.missed.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Missing", symbol: "exclamationmark.circle")
                    BulletList(items: grade.missed, symbol: "minus", color: Theme.bad)
                }
                .card()
            }
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Interviewer follow-up", symbol: "bubble.left")
                ProseText(grade.followUp)
            }
            .card()
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    withAnimation { showSolution.toggle() }
                } label: {
                    HStack {
                        SectionHeader(title: "Reference solution", symbol: "curlybraces")
                        Spacer()
                        Image(systemName: showSolution ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if showSolution {
                    ProseText(problem.insight)
                    if let trace = problem.trace { FigureBlock(trace) }
                    CodeBlock(code: problem.code, copyable: true)
                    ComplexityRow(time: problem.time, space: problem.space)
                }
            }
            .card()
            Button("Try again") {
                self.grade = nil
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func submit() {
        guard let client = app.claude else { return }
        focused = false
        working = true
        error = nil
        Task {
            defer { working = false }
            do {
                let json = try await client.complete(
                    system: ExplainBackGrade.system(problem: problem, topic: topic),
                    messages: [.init(role: "user", content: answer)],
                    schema: ExplainBackGrade.schema)
                let graded = try JSONDecoder().decode(ExplainBackGrade.self, from: Data(json.utf8))
                grade = graded
                app.progress.mutate {
                    $0.explainBack.append(ExplainBackResult(problemID: problem.id, score: graded.score, date: .now))
                }
                // A strong explanation counts as recalling this problem; a weak one brings it back.
                let recall: RecallGrade = graded.score >= 3 ? .gotIt : (graded.score == 2 ? .shaky : .missed)
                app.progress.recordRecall(RecallItem.solution(problem, in: topic).id, grade: recall)
            } catch let error as ClaudeError {
                self.error = error.localizedDescription
            } catch {
                self.error = "Couldn't read the grade. Try again."
            }
        }
    }
}

/// Generates a fresh set of questions for a topic, then starts a spurt on them.
struct FreshQuestionsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let topic: Topic

    @State private var error: String?
    @State private var task: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 18) {
            if let error {
                Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(Theme.bad)
                Text(error).multilineTextAlignment(.center)
                Button("Try again") { generate() }.buttonStyle(.borderedProminent)
            } else {
                ProgressView().controlSize(.large)
                Text("Writing fresh questions on \(topic.title)").font(.headline).multilineTextAlignment(.center)
                Text("This takes up to a minute. AI-written questions are labelled and don't count toward your readiness score.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            Button("Cancel") { dismiss() }
        }
        .padding(28)
        .presentationDetents([.medium])
        .onAppear { generate() }
        .onDisappear { task?.cancel() }
    }

    private func generate() {
        guard let client = app.claude else { return }
        error = nil
        let insights = app.insights
        let weak = Skill.allCases
            .filter { [.recognize, .complexity, .trace, .concept].contains($0) }
            .filter { insights.mastery(topic, $0) < 0.6 }
        task = Task {
            do {
                let json = try await client.complete(
                    system: QuestionGenerator.system(topic: topic, count: 5, weakSkills: weak),
                    messages: [.init(role: "user", content: "Write the questions now.")],
                    schema: QuestionGenerator.schema)
                let questions = try QuestionGenerator.parse(json, topic: topic)
                guard !questions.isEmpty else { throw ClaudeError.badResponse }
                guard !Task.isCancelled else { return }
                app.progress.mutate { $0.generated = Array(($0.generated + questions).suffix(100)) }
                dismiss()
                app.start(.custom(questions, title: "Fresh: \(topic.title)"), size: questions.count)
            } catch let error as ClaudeError {
                self.error = error.localizedDescription
            } catch is CancellationError {
            } catch {
                self.error = "Couldn't read the generated questions. Try again."
            }
        }
    }
}
