import Foundation
import Observation

/// A question prepared for display: option, blank and line orders are shuffled once.
struct SessionItem: Identifiable, Codable, Equatable {
    let question: Question
    /// Display position -> index into `question.options`.
    let optionOrder: [Int]
    /// Per blank: display position -> index into that blank's options.
    let blankOrders: [[Int]]
    /// Display position in the pool -> index into `question.lines`.
    let linePool: [Int]

    var id: String { question.id }

    init(_ question: Question, rng: inout SeededRNG) {
        self.question = question
        optionOrder = Array((question.options ?? []).indices).shuffled(using: &rng)
        blankOrders = (question.blanks ?? []).map { Array($0.options.indices).shuffled(using: &rng) }
        let lines = question.lines ?? []
        var pool = Array(lines.indices).shuffled(using: &rng)
        // Never present the lines already in the right order.
        if lines.count > 1, pool.map({ lines[$0] }) == lines { pool.swapAt(0, lines.count - 1) }
        linePool = pool
    }
}

/// The learner's in-progress answer, in the question's own indices.
struct Draft: Equatable, Codable {
    var choice: Int?
    var multi: Set<Int> = []
    var cloze: [Int?] = []
    var choicesShown: Bool?
    var activeBlank = 0
    var order: [Int] = []
    var bugLine: Int?

    init(for q: Question) {
        cloze = Array(repeating: nil, count: q.blanks?.count ?? 0)
    }

    func response(for q: Question) -> Response? {
        switch q.kind {
        case .choice:
            return choice.map(Response.choice)
        case .multi:
            return multi.isEmpty ? nil : .multi(multi)
        case .cloze:
            let picks = cloze.compactMap { $0 }
            return picks.count == cloze.count && !picks.isEmpty ? .cloze(picks) : nil
        case .order:
            guard let lines = q.lines, order.count == lines.count else { return nil }
            return .order(order.map { lines[$0] })
        case .bugline:
            return bugLine.map(Response.bugline)
        }
    }

    /// The draft that answers `q` correctly (used to show the solution).
    static func solved(_ q: Question) -> Draft {
        var d = Draft(for: q)
        d.choice = q.answer
        d.multi = Set(q.answers ?? [])
        d.cloze = (q.blanks ?? []).map { Optional($0.answer) }
        d.order = Array((q.lines ?? []).indices)
        d.bugLine = q.bugLine
        return d
    }
}

/// One step of a running spurt.
enum SessionStep: Identifiable, Codable, Equatable {
    case card(LessonCard)
    case question(SessionItem)

    var id: String {
        switch self {
        case .card(let card): "card:" + card.id
        case .question(let item): item.id
        }
    }
}

/// How a finished step turned out, for the progress strip.
enum StepOutcome {
    case read, right, wrong
}

@Observable
final class SessionModel: Identifiable {
    let id = UUID()
    let mode: SessionMode
    let title: String
    let steps: [SessionStep]
    /// The questions of the spurt, in order (lesson cards left out).
    let items: [SessionItem]
    private(set) var index = 0
    var draft: Draft { didSet { checkpoint() } }
    var assisted = false { didSet { checkpoint() } }
    var cardPage = 0 { didSet { checkpoint() } }
    @ObservationIgnored private var saveSnapshot: ((SessionSnapshot?) -> Void)?
    /// Outcome per question answered so far, plus what was submitted.
    private(set) var results: [Bool] = []
    private(set) var drafts: [Draft] = []
    private(set) var cardsRead = 0
    private(set) var newCardsRead = 0
    private(set) var assistedResults: [Bool] = []
    private var elapsed: TimeInterval = 0
    private var activeSince: Date?
    private(set) var revealed = false
    private(set) var finished = false

    init(mode: SessionMode, title: String, plan: [PlannedStep]) {
        self.mode = mode
        self.title = title
        var rng = SeededRNG(seed: UInt64.random(in: 0...UInt64.max))
        var steps: [SessionStep] = []
        var items: [SessionItem] = []
        for step in plan {
            switch step {
            case .card(let card):
                steps.append(.card(card))
            case .question(let q):
                let item = SessionItem(q, rng: &rng)
                items.append(item)
                steps.append(.question(item))
            }
        }
        self.steps = steps
        self.items = items
        draft = Draft(for: Question.placeholder)
        finished = steps.isEmpty
        if case .question(let item)? = steps.first { draft = Draft(for: item.question) }
    }

    init(snapshot: SessionSnapshot) {
        mode = snapshot.mode
        title = snapshot.title
        steps = snapshot.steps
        items = steps.compactMap { if case .question(let q) = $0 { q } else { nil } }
        index = snapshot.index
        draft = snapshot.draft
        results = snapshot.results
        drafts = snapshot.drafts
        cardsRead = snapshot.cardsRead
        newCardsRead = snapshot.newCardsRead
        revealed = snapshot.revealed
        assisted = snapshot.assisted
        cardPage = snapshot.cardPage
        assistedResults = snapshot.assistedResults
        elapsed = snapshot.elapsed
    }

    func attach(progress: ProgressStore) {
        saveSnapshot = { snapshot in progress.mutate { $0.savedSession = snapshot } }
        checkpoint()
    }

    func setActive(_ active: Bool) {
        if let start = activeSince { elapsed += max(0, Date().timeIntervalSince(start)) }
        activeSince = active ? Date() : nil
        checkpoint()
    }

    func checkpoint() {
        let seconds = elapsed + (activeSince.map { max(0, Date().timeIntervalSince($0)) } ?? 0)
        saveSnapshot?(finished ? nil : SessionSnapshot(
            mode: mode, title: title, steps: steps, index: index, draft: draft,
            results: results, drafts: drafts, cardsRead: cardsRead, newCardsRead: newCardsRead,
            revealed: revealed, assisted: assisted, cardPage: cardPage, assistedResults: assistedResults, elapsed: seconds))
    }

    convenience init(mode: SessionMode, title: String, questions: [Question]) {
        self.init(mode: mode, title: title, plan: questions.map(PlannedStep.question))
    }

    var currentStep: SessionStep? { steps.indices.contains(index) ? steps[index] : nil }

    /// The question on screen, if the current step is one.
    var current: SessionItem? {
        if case .question(let item)? = currentStep { return item }
        return nil
    }

    /// The lesson card on screen, if the current step is one.
    var currentCard: LessonCard? {
        if case .card(let card)? = currentStep { return card }
        return nil
    }

    var isLast: Bool { index == steps.count - 1 }
    var canCheck: Bool { current.map { draft.response(for: $0.question) != nil } ?? false }
    var lastCorrect: Bool { results.last ?? false }
    var score: Int { results.filter { $0 }.count }

    /// Outcome of step `i`, or nil if it has not been completed yet.
    func outcome(at i: Int) -> StepOutcome? {
        guard steps.indices.contains(i) else { return nil }
        let questionsBefore = steps[..<i].filter { if case .question = $0 { true } else { false } }.count
        switch steps[i] {
        case .card:
            return i < index || finished ? .read : nil
        case .question:
            return questionsBefore < results.count ? (results[questionsBefore] ? .right : .wrong) : nil
        }
    }

    /// Grades the current draft. With `giveUp` the question counts as missed.
    func check(progress: ProgressStore, giveUp: Bool = false) {
        guard let item = current, !revealed else { return }
        let response = giveUp ? nil : draft.response(for: item.question)
        guard giveUp || response != nil else { return }
        let correct = response.map { Grader.isCorrect(item.question, $0) } ?? false
        results.append(correct)
        drafts.append(draft)
        assistedResults.append(assisted)
        revealed = true
        progress.record(item.question, correct: correct, assisted: assisted)
        checkpoint()
        Haptics.result(correct)
    }

    /// Moves on: from a lesson card (marking it read), or from an answered question.
    func next(progress: ProgressStore, skipped: Bool = false) {
        if let card = currentCard {
            if !skipped {
            if progress.data.topics[card.topicID]?.cardsRead.contains(card.index) != true { newCardsRead += 1 }
            progress.markCardRead(card.topicID, card.index)
            cardsRead += 1
            }
        } else {
            guard revealed else { return }
        }
        if isLast {
            finished = true
            setActive(false)
            progress.finishSpurt(newCards: newCardsRead, smart: mode == .smart, seconds: elapsed)
        } else {
            index += 1
            cardPage = 0
            revealed = false
            assisted = false
            if let item = current { draft = Draft(for: item.question) }
        }
        checkpoint()
    }
}

extension Question {
    static let placeholder = Question(id: "placeholder-q00", kind: .choice, skill: .concept, difficulty: 1,
                                      prompt: "", explanation: "")
}

@Observable
final class AppModel {
    let content: ContentStore
    let progress: ProgressStore
    var session: SessionModel?
    private(set) var hasAPIKey: Bool
    /// Claude can be asked: through the API key, or through Claude Code on this Mac when chosen.
    var hasClaudeKey: Bool { hasAPIKey || usingClaudeCode }
    /// Checks run through the Claude Code CLI (billed to the Claude plan, not API credits).
    var usingClaudeCode: Bool { settings.useClaudeCode && ClaudeCLI.path != nil }

    init(content: ContentStore = ContentStore(), progress: ProgressStore = ProgressStore()) {
        self.content = content
        Prose.topicTitles = Dictionary(content.orderedTopics.map { ($0.id, $0.title) },
                                       uniquingKeysWith: { first, _ in first })
        self.progress = progress
        hasAPIKey = KeychainStore.apiKey != nil
        if progress.data.settings.grindStart == nil {
            progress.mutate { $0.settings.grindStart = Calendar.current.startOfDay(for: .now) }
        }
    }

    /// The Grind list's days, from the plan's start to the day before the interview: Claude's
    /// picks when it made them for this date, otherwise the standard plan.
    var grindDays: [GrindDay] {
        if let ai = aiPlanInUse { return ai.grindDays() }
        guard let blocks = GrindBlocks.bundled else { return [] }
        return GrindPlan.days(blocks: blocks, start: settings.grindStart ?? .now, interview: settings.interviewDate) { id in
            (self.content.topic(id)?.problems.map(\.id) ?? []) + (self.content.practice[id]?.map(\.id) ?? [])
        }
    }

    /// Claude's plan, if there is one for the current interview date and start.
    var aiPlanInUse: AiPlan? {
        guard let ai = settings.aiPlan, settings.interviewDate != nil,
              ai.isFor(interview: settings.interviewDate, start: settings.grindStart) else { return nil }
        return ai
    }

    /// Sets (or clears) the interview date and starts the Grind plan again from today, so it
    /// spreads the problems over the days that are left. Progress on each problem is kept. A
    /// plan Claude made for another date no longer applies.
    func setInterviewDate(_ date: Date?) {
        progress.mutate {
            $0.settings.interviewDate = date
            $0.settings.grindStart = Calendar.current.startOfDay(for: .now)
            if date == nil { $0.settings.aiPlan = nil }
        }
        planningError = nil
    }

    /// Back to the standard plan.
    func clearAiPlan() {
        progress.mutate { $0.settings.aiPlan = nil }
        planningError = nil
    }

    private(set) var planning = false
    var planningError: String?

    /// Asks Claude to pick the problems for the days up to the interview. The answer is kept
    /// only if the date is still the one it was asked for.
    @MainActor
    func planWithClaude() async {
        guard !planning, let interview = settings.interviewDate, let blocks = GrindBlocks.bundled else { return }
        guard let client = claude else { planningError = "Connect Claude in Settings first."; return }
        let start = settings.grindStart ?? Calendar.current.startOfDay(for: .now)
        planning = true
        planningError = nil
        defer { planning = false }
        do {
            let plan = try await GrindPicker.plan(client: client, content: content, blocks: blocks,
                                                  progress: progress.data.grind, start: start, interview: interview)
            if plan.isFor(interview: settings.interviewDate, start: settings.grindStart) {
                progress.mutate { $0.settings.aiPlan = plan }
            }
        } catch {
            planningError = error.localizedDescription
        }
    }

    var insights: Insights { Insights(content: content, data: progress.data) }
    var settings: AppSettings { progress.data.settings }

    var canResume: Bool { progress.data.savedSession?.isValid == true }

    func resume() {
        guard let saved = progress.data.savedSession, saved.isValid else { return }
        let restored = SessionModel(snapshot: saved)
        restored.attach(progress: progress)
        session = restored
    }

    func saveSession() {
        session?.checkpoint()
    }

    func start(_ mode: SessionMode, size: Int? = nil) {
        var builder = SessionBuilder(content: content, data: progress.data)
        let count = size ?? (mode == .smart ? (progress.data.sessionMinutes == 1 ? 1 : (progress.data.sessionMinutes == 3 ? 2 : 4)) : settings.spurtSize)
        let plan = builder.plan(mode, size: count)
        let next = SessionModel(mode: mode, title: mode.title(in: content), plan: plan)
        next.attach(progress: progress)
        session = next
    }

    func startPlacement() {
        if progress.data.placementQueue == nil {
            progress.startPlacement(queue: SessionBuilder.placementQueue(for: content))
        }
        start(.placement)
    }

    #if DEBUG
    /// One question of each kind from a topic, in a fixed order, for UI tests.
    func startDemo(topicID: String) {
        guard let topic = content.topic(topicID) else { return }
        var picks: [Question] = QuestionKind.allCases.compactMap { kind in
            topic.questions.first { $0.kind == kind }
        }
        if let code = topic.questions.first(where: { $0.optionsAreCode == true }) { picks.append(code) }
        session = SessionModel(mode: .custom(picks, title: "Demo"), title: "Demo", questions: picks)
    }

    /// A one-question session, for UI tests that need a particular question.
    func startDemo(questionID: String) {
        guard let q = content.allQuestions.first(where: { $0.id == questionID }) else { return }
        session = SessionModel(mode: .custom([q], title: "Demo"), title: "Demo", questions: [q])
    }
    #endif

    // MARK: - Claude

    /// Saves the key; false (with the Keychain status) when it could not be stored.
    @discardableResult
    func setClaudeKey(_ key: String?) -> Bool {
        let ok = KeychainStore.write(key)
        hasAPIKey = KeychainStore.apiKey != nil
        return ok
    }

    var claude: ClaudeClient? {
        let model = ClaudeModel(rawValue: settings.model) ?? .haiku
        if usingClaudeCode { return ClaudeClient(apiKey: "", model: model, viaCLI: true) }
        guard let key = KeychainStore.apiKey else { return nil }
        return ClaudeClient(apiKey: key, model: model)
    }
}
