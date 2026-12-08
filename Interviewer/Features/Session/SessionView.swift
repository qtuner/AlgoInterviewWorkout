import SwiftUI

/// One spurt: a handful of questions, each followed by its explanation.
struct SessionView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Bindable var session: SessionModel

    @State private var confirmSkip = false
    @State private var showCSharpHelp = false
    @State private var lookBack: LookBack?
    @Environment(\.scenePhase) private var scenePhase

    private struct LookBack: Identifiable {
        let index: Int
        var id: Int { index }
    }

    /// The latest answered question that is not the one on screen, if any. Looking back
    /// is read-only: the first answer stays the graded one.
    private var lookBackIndex: Int? {
        guard !session.finished else { return nil }
        let onScreen = session.current != nil && session.revealed ? 1 : 0
        let i = session.results.count - 1 - onScreen
        return i >= 0 ? i : nil
    }

    /// Phone held sideways: little height, lots of width.
    private var landscape: Bool { verticalSizeClass == .compact }

    var body: some View {
        VStack(spacing: 0) {
            header
            if session.finished {
                SummaryView(session: session)
            } else if let card = session.currentCard {
                cardStep(card)
                cardBar(card)
            } else if let item = session.current {
                if landscape {
                    sideBySide(item)
                } else {
                    question(item)
                }
                bottomBar
            }
        }
        .background(Theme.page)
        .topicLinks()
        .onAppear { session.attach(progress: app.progress); session.setActive(true) }
        .onDisappear { session.setActive(false) }
        .onChange(of: scenePhase) { _, phase in session.setActive(phase == .active) }
        .sheet(isPresented: $showCSharpHelp) { CSharpHelpSheet(question: session.current?.question) }
        .sheet(item: $lookBack) { target in
            AnsweredReviewSheet(session: session, start: target.index)
        }
        .confirmationDialog(skipTitle, isPresented: $confirmSkip, titleVisibility: .visible) {
            Button("Skip its lesson cards") {
                if let card = session.currentCard {
                    app.progress.setSkipReading(card.topicID, true)
                    withAnimation { session.next(progress: app.progress, skipped: true) }
                }
            }
        } message: {
            Text("You will get this topic's questions without reading first. You can turn the cards back on from its lesson page.")
        }
    }

    private var skipTitle: String {
        let title = session.currentCard.flatMap { app.content.topic($0.topicID)?.title } ?? "this topic"
        return "Already know \(title)?"
    }

    /// A lesson card: read it, then the questions that follow ask about it.
    private func cardStep(_ card: LessonCard) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let topic = app.content.topic(card.topicID) {
                    HStack(spacing: 8) {
                        Label("Lesson", systemImage: "book")
                            .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                        Text("·").foregroundStyle(.tertiary)
                        Text(topic.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        Text("Card \(card.index + 1) of \(topic.cards.count)")
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                    Text(card.title).font(.title3.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                    let pages = card.studyPages(in: topic)
                    if pages.count > 1 {
                        Text("Part \(min(session.cardPage + 1, pages.count)) of \(pages.count) · pause any time")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    LessonCardView(topic: topic, card: card, page: session.cardPage)
                }
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .id("\(card.id):\(session.cardPage)")
    }

    private func cardBar(_ card: LessonCard) -> some View {
        let count = app.content.topic(card.topicID).map { card.studyPages(in: $0).count } ?? 1
        let hasMore = session.cardPage + 1 < count
        return HStack(spacing: 12) {
            Button("I know this") { confirmSkip = true }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .accessibilityIdentifier("skipLesson")
            Button {
                withAnimation {
                    if hasMore { session.cardPage += 1 }
                    else { session.next(progress: app.progress) }
                }
            } label: {
                Text(hasMore ? "Next part" : (session.isLast ? "Finish" : "Got it"))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, landscape ? 0 : 6)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("cardNext")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, landscape ? 6 : 10)
        .background(.bar)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .background(Theme.card, in: Circle())
            }
            .accessibilityLabel("Close")
            if let last = lookBackIndex {
                Button {
                    lookBack = LookBack(index: last)
                } label: {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .background(Theme.card, in: Circle())
                }
                .accessibilityLabel("Previous question")
                .accessibilityIdentifier("reviewPrevious")
            }
            HStack(spacing: 4) {
                ForEach(session.steps.indices, id: \.self) { i in
                    Capsule()
                        .fill(segmentColor(i))
                        .frame(height: 5)
                }
            }
            Text(session.finished ? "Done" : "\(session.index + 1)/\(session.steps.count)")
                .font(.footnote.weight(.semibold)).monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, landscape ? 4 : 10)
    }

    private func segmentColor(_ i: Int) -> Color {
        switch session.outcome(at: i) {
        case .right: return Theme.good
        case .wrong: return Theme.bad
        case .read: return Theme.accent.opacity(0.45)
        case nil: return i == session.index ? Theme.accent : Color.primary.opacity(0.12)
        }
    }

    private func question(_ item: SessionItem) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    QuestionMeta(question: item.question, topic: app.content.topic(for: item.question),
                                 copyText: { copyText(item) })
                    if !session.revealed { helpButton }
                    if session.assisted {
                        Label("Assisted practice · revisit without help later", systemImage: "lifepreserver")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    QuestionView(item: item, draft: $session.draft, revealed: session.revealed, thinkingFirst: thinkingFirst)
                    if session.revealed {
                        ExplanationCard(item: item, draft: session.draft, correct: session.lastCorrect)
                            .id("explanation")
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .padding(16)
                .padding(.bottom, 24)
            }
            .id(item.id)
            .onChange(of: session.revealed) { _, revealed in
                guard revealed else { return }
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("explanation", anchor: .top) }
            }
        }
    }

    /// Landscape: the question keeps the full width until it is answered, then the
    /// explanation opens beside it so the code stays in view while you read why.
    private func sideBySide(_ item: SessionItem) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    QuestionMeta(question: item.question, topic: app.content.topic(for: item.question),
                                 copyText: { copyText(item) })
                    if !session.revealed { helpButton }
                    if session.assisted {
                        Label("Assisted practice · revisit without help later", systemImage: "lifepreserver")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    QuestionView(item: item, draft: $session.draft, revealed: session.revealed, thinkingFirst: thinkingFirst)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .id(item.id)
            .frame(maxWidth: .infinity)
            if session.revealed {
                ScrollView {
                    ExplanationCard(item: item, draft: session.draft, correct: session.lastCorrect)
                        .padding(.trailing, 16)
                        .padding(.vertical, 10)
                }
                .frame(maxWidth: .infinity)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }

    /// Before answering: just the question. After: the key, the learner's answer and why.
    private func copyText(_ item: SessionItem) -> String {
        guard session.revealed else { return Export.question(item) }
        return Export.answered(item, draft: session.draft, correct: session.lastCorrect,
                               topic: app.content.topic(for: item.question))
    }

    private var helpButton: some View {
        Button {
            session.assisted = true
            showCSharpHelp = true
        } label: {
            Label("Explain this C#", systemImage: "lifepreserver")
                .frame(minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("csharpHelp")
    }

    private var thinkingFirst: Bool {
        guard app.settings.thinkFirst, !session.revealed, let q = session.current?.question,
              [.choice, .multi, .cloze].contains(q.kind) else { return false }
        let draft = session.draft
        return draft.choicesShown != true && draft.choice == nil && draft.multi.isEmpty
            && draft.cloze.allSatisfy { $0 == nil }
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            if !session.revealed {
                Button("Show answer") {
                    withAnimation { session.check(progress: app.progress, giveUp: true) }
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .accessibilityIdentifier("showAnswer")
            }
            Button {
                withAnimation {
                    if session.revealed {
                        session.next(progress: app.progress)
                    } else if thinkingFirst {
                        session.draft.choicesShown = true
                    } else {
                        session.check(progress: app.progress)
                    }
                }
            } label: {
                Text(session.revealed ? (session.isLast ? "Finish" : "Next") : (thinkingFirst ? "Reveal choices" : "Check"))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, landscape ? 0 : 6)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!session.revealed && !thinkingFirst && !session.canCheck)
            .accessibilityIdentifier("primaryAction")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, landscape ? 6 : 10)
        .background(.bar)
    }
}

struct QuestionMeta: View {
    let question: Question
    let topic: Topic?
    /// Text for the copy button; nil hides it.
    var copyText: (() -> String)?

    var body: some View {
        HStack(spacing: 8) {
            Label(question.kind.label, systemImage: question.kind.symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.accent)
            Text("·").foregroundStyle(.tertiary)
            Text(question.skill.title)
                .font(.caption).foregroundStyle(.secondary)
            if question.isGenerated {
                Label("AI-written", systemImage: "sparkles")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Theme.warn.opacity(0.15), in: Capsule())
                    .foregroundStyle(Theme.warn)
            }
            Spacer()
            if let copyText {
                CopyButton(copyText(), name: "Copy question").padding(.vertical, -6)
                    .accessibilityIdentifier("copyQuestion")
            }
            LevelBadge(level: question.difficulty)
        }
    }
}

/// Shown the moment an answer is checked: verdict, the right answer where it isn't
/// already visible in the question, why, and one-tap routes to more help.
struct ExplanationCard: View {
    @Environment(AppModel.self) private var app
    let item: SessionItem
    let draft: Draft
    let correct: Bool

    @State private var lessonTopic: Topic?
    @State private var templateTopic: Topic?
    @State private var tutor: TutorContext?
    @State private var showCSharpHelp = false

    @State private var showDeskProblem = false
    private var practice: DeskPractice? { q.deskPractice ?? app.content.question(q.id)?.deskPractice }
    private var q: Question { item.question }
    private var topic: Topic? { app.content.topic(for: q) }
    /// The lesson that teaches the correct answer: another topic's when the question
    /// was a contrast ("this pattern does not fit here"), else the question's own.
    private var answerTopic: Topic? { q.uses.flatMap(app.content.topic) ?? topic }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(correct ? "Correct" : "Not quite", systemImage: correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.headline)
                .foregroundStyle(correct ? Theme.good : Theme.bad)
            if app.progress.data.questions[q.id]?.lastAssisted == true {
                Text("Answered with C# help. This will return for unassisted practice.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            solution
            ProseText(q.explanation)
                .font(.callout)
                .textSelection(.enabled)
            FlowLayout(spacing: 10) {
                if let topic = answerTopic {
                    Button {
                        lessonTopic = topic
                    } label: {
                        Label("Lesson", systemImage: "book")
                    }
                    Button {
                        templateTopic = topic
                    } label: {
                        Label(LessonText(topic.lesson).title("template", "Template"), systemImage: "curlybraces")
                    }
                    .accessibilityIdentifier("explanationTemplate")
                }
                if app.hasClaudeKey {
                    Button {
                        tutor = TutorContext.question(q, draft: draft, correct: correct, topic: topic)
                    } label: {
                        Label("Ask Claude", systemImage: "sparkles")
                    }
                }
            }
            .buttonStyle(.bordered)
            .font(.subheadline.weight(.medium))
            if let topic {
                if let answerTopic, answerTopic.id != topic.id {
                    Text("The answer is taught in \(answerTopic.title); the buttons open that lesson. Asked in \(topic.title), where it marks the limit of that pattern.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("answerTopicNote")
                } else {
                    Text(topic.title).font(.caption).foregroundStyle(.secondary)
                }
            }
            if let practice, let entry = app.content.problem(practice.problemID) {
                let saved = app.progress.data.deskList.contains(entry.problem.id)
                VStack(alignment: .leading, spacing: 8) {
                    Text("At your keyboard").font(.subheadline.weight(.semibold))
                    Text(practice.prompt).font(.callout)
                    FlowLayout(spacing: 8) {
                        Button(entry.problem.title) { showDeskProblem = true }
                            .accessibilityIdentifier("openDeskProblem")
                        Button {
                            app.progress.toggleDesk(entry.problem.id)
                        } label: {
                            Label(saved ? "Saved to desk list" : "Add to desk list",
                                  systemImage: saved ? "checkmark" : "plus")
                        }
                        .accessibilityIdentifier("saveDeskProblem")
                    }.buttonStyle(.bordered)
                }
                .sheet(isPresented: $showDeskProblem) {
                    NavigationStack {
                        ProblemView(problem: entry.problem, topic: entry.topic)
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("Done") { showDeskProblem = false }
                                }
                            }
                    }
                }
            }
            if !correct {
                VStack(alignment: .leading, spacing: 8) {
                    Text("What got in the way?").font(.subheadline.weight(.semibold))
                    FlowLayout(spacing: 8) {
                        Button("C# mechanics") {
                            app.progress.recordDifficulty(q.id, reason: "csharp")
                            showCSharpHelp = true
                        }.accessibilityIdentifier("difficultyCSharp")
                        Button("Algorithm reasoning") {
                            app.progress.recordDifficulty(q.id, reason: "algorithm")
                            lessonTopic = answerTopic
                        }
                    }.buttonStyle(.bordered)
                    if let reason = app.progress.data.questions[q.id]?.difficultyReason {
                        Text(reason == "csharp" ? "Review the small C# examples, then try this again without help." : "Review the pattern lesson and trace its invariant on a tiny input.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((correct ? Theme.good : Theme.bad).opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder((correct ? Theme.good : Theme.bad).opacity(0.35), lineWidth: 1)
        )
        .sheet(isPresented: $showCSharpHelp) { CSharpHelpSheet(question: q) }
        .sheet(item: $lessonTopic) { topic in
            NavigationStack {
                TopicDetailView(topic: topic, embedded: true)
            }
        }
        .sheet(item: $templateTopic) { topic in
            TemplateSheet(topic: topic)
        }
        .sheet(item: $tutor) { context in
            TutorChatView(context: context)
        }
    }

    @ViewBuilder private var solution: some View {
        switch q.kind {
        case .cloze where !correct:
            caption("Completed code")
            CodeBlock(code: ClozeCode.filled(q.code ?? "", with: (q.blanks ?? []).map { $0.options[$0.answer] }))
        case .order where !correct:
            caption("Correct order")
            CodeBlock(code: (q.lines ?? []).joined(separator: "\n"))
        case .bugline:
            caption("Line \(q.bugLine ?? 0) should be")
            CodeBlock(code: (q.fix ?? "").trimmingCharacters(in: .whitespaces))
        default:
            EmptyView()
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
    }
}

struct SummaryView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let session: SessionModel

    @State private var review: ReviewTarget?

    private struct ReviewTarget: Identifiable {
        let index: Int
        var id: Int { index }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 20) {
                    if session.items.isEmpty, session.cardsRead > 0 {
                        VStack(spacing: 6) {
                            Image(systemName: "book.fill").font(.largeTitle).foregroundStyle(Theme.accent)
                            Text(cardsLine).font(.headline)
                        }
                        .padding(.top, 60)
                    } else if session.items.isEmpty {
                        ContentUnavailableView("Nothing to practise here yet", systemImage: "tray",
                                               description: Text("Drills only use material you have been taught. Start a spurt to read the next lesson card, then come back."))
                            .padding(.top, 60)
                    } else {
                        VStack(spacing: 6) {
                            Text("\(session.score)/\(session.items.count)")
                                .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                                .monospacedDigit()
                            Text(verdict).font(.headline).foregroundStyle(.secondary)
                            if session.assistedResults.contains(true) {
                                Text("Includes \(session.assistedResults.filter { $0 }.count) assisted answers; these do not count toward independent quiz coverage.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            if session.cardsRead > 0 {
                                Label(cardsLine, systemImage: "book")
                                    .font(.subheadline).foregroundStyle(.secondary).padding(.top, 2)
                            }
                        }
                        .padding(.top, 28)
                        VStack(spacing: 8) {
                            ForEach(Array(session.items.enumerated()), id: \.offset) { i, item in
                                Button {
                                    review = ReviewTarget(index: i)
                                } label: {
                                    row(i, item)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Text("Tap a question to see it again with its explanation.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(16)
            }
            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Text("Done").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                if canContinue {
                    Button {
                        app.start(session.mode)
                    } label: {
                        Text("Keep going").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .sheet(item: $review) { target in
            AnsweredReviewSheet(session: session, start: target.index)
        }
    }

    private var cardsLine: String {
        session.cardsRead == 1 ? "1 lesson card read" : "\(session.cardsRead) lesson cards read"
    }

    private var canContinue: Bool {
        switch session.mode {
        case .custom: false
        case .placement: !app.insights.placementDone
        case .mistakes: !app.insights.mistakes.isEmpty
        default: true
        }
    }

    private var verdict: String {
        let n = session.items.count
        switch session.score {
        case n: return "Clean sweep"
        case let s where Double(s) >= Double(n) * 0.6: return "Solid. The misses will come back."
        default: return "Good reps. The misses come back soon."
        }
    }

    private func row(_ i: Int, _ item: SessionItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: session.results[i] ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(session.results[i] ? Theme.good : Theme.bad)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.content.topic(for: item.question)?.title ?? "")
                    .font(.subheadline.weight(.semibold))
                Text("\(item.question.kind.label) · \(item.question.skill.title)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .card(padding: 14)
    }
}

/// Offline language help uses different inputs from the question being attempted.
struct CSharpHelpSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let question: Question?
    @State private var expanded: Set<Int>

    init(question: Question?) {
        self.question = question
        let source = [question?.prompt ?? "", question?.code ?? "", (question?.options ?? []).joined(separator: " ")].joined(separator: " ")
        var indices = Set<Int>()
        if source.contains("TryGetValue") || source.contains("out ") { indices.insert(1) }
        if source.contains("TryAdd") { indices.insert(2) }
        if source.contains("Dictionary") || source.contains("GetValueOrDefault") { indices.insert(0) }
        if source.contains("=>") { indices.insert(4) }
        if source.contains("CompareTo") { indices.insert(5) }
        if source.contains("Sort") { indices.insert(6) }
        _expanded = State(initialValue: indices)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Read one operation, predict its result, then return to your question.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let topic = app.content.topic("csharp-basics"), let sections = topic.lesson.deepDive {
                        ForEach(Array(sections.enumerated()), id: \.offset) { i, section in
                            DisclosureGroup(section.title, isExpanded: Binding(
                                get: { expanded.contains(i) },
                                set: { open in if open { expanded.insert(i) } else { expanded.remove(i) } })) {
                                VStack(alignment: .leading, spacing: 10) {
                                    ForEach(Array(section.blocks.enumerated()), id: \.offset) { _, block in
                                        LessonBlockView(block: block)
                                    }
                                }.padding(.top, 10)
                            }.card()
                        }
                    }
                }.padding(16)
            }
            .background(Theme.page)
            .navigationTitle("C# mechanics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Back to question") { dismiss() } } }
        }
    }
}

/// An answered question with what was submitted and its explanation, read-only, with
/// arrows to step through the other questions answered so far.
struct AnsweredReviewSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let session: SessionModel
    @State private var index: Int

    init(session: SessionModel, start: Int) {
        self.session = session
        _index = State(initialValue: start)
    }

    var body: some View {
        let count = min(session.results.count, session.drafts.count)
        let i = min(max(0, index), max(0, count - 1))
        NavigationStack {
            ScrollView {
                if count > 0 {
                    let item = session.items[i]
                    VStack(alignment: .leading, spacing: 18) {
                        QuestionMeta(question: item.question, topic: app.content.topic(for: item.question),
                                     copyText: {
                                         Export.answered(item, draft: session.drafts[i],
                                                         correct: session.results[i],
                                                         topic: app.content.topic(for: item.question))
                                     })
                        QuestionView(item: item, draft: .constant(session.drafts[i]), revealed: true)
                        ExplanationCard(item: item, draft: session.drafts[i], correct: session.results[i])
                    }
                    .padding(16)
                    .id(i)
                }
            }
            .background(Theme.page)
            .topicLinks()
            .navigationTitle(count > 1 ? "Question \(i + 1) of \(count)" : "Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                if count > 1 {
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button { index = i - 1 } label: { Label("Earlier", systemImage: "chevron.backward") }
                            .disabled(i == 0)
                            .accessibilityIdentifier("reviewEarlier")
                        Spacer()
                        Button { index = i + 1 } label: { Label("Later", systemImage: "chevron.forward") }
                            .disabled(i >= count - 1)
                            .accessibilityIdentifier("reviewLater")
                    }
                }
            }
        }
    }
}
