import Foundation

struct QuestionStat: Codable, Equatable {
    var attempts = 0
    var correct = 0
    var box = 0
    var due = Date.distantPast
    var lastAnswered = Date.distantPast
    var lastCorrect = false
    var lastAssisted: Bool?
    var independentAttempts: Int?
    var assistedAttempts: Int?
    var difficultyReason: String?
}

struct TopicStat: Codable, Equatable {
    /// Highest question difficulty currently unlocked for this topic (1...3).
    var level = 1
    /// Results since the last level change, newest last.
    var recent: [Bool] = []
    /// Legacy: set when the lesson screen was merely opened. No longer used.
    var lessonRead = false
    /// Placement-check results for this topic.
    var placement: [Bool] = []
    /// Indices of the lesson cards read so far.
    var cardsRead: Set<Int> = []
    /// The learner said they know this topic: ask its questions without the cards.
    var skipReading = false

    init() {}

    // Tolerant decoding: fields added in later builds must not make saved progress unreadable.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        level = try c.decodeIfPresent(Int.self, forKey: .level) ?? 1
        recent = try c.decodeIfPresent([Bool].self, forKey: .recent) ?? []
        lessonRead = try c.decodeIfPresent(Bool.self, forKey: .lessonRead) ?? false
        placement = try c.decodeIfPresent([Bool].self, forKey: .placement) ?? []
        cardsRead = try c.decodeIfPresent(Set<Int>.self, forKey: .cardsRead) ?? []
        skipReading = try c.decodeIfPresent(Bool.self, forKey: .skipReading) ?? false
    }

    /// Number of cards read in order from the first: cards 0..<readThrough are all read.
    var readThrough: Int {
        var n = 0
        while cardsRead.contains(n) { n += 1 }
        return n
    }
}

enum RecallGrade: String, Codable, CaseIterable {
    case gotIt, shaky, missed

    var title: String {
        switch self {
        case .gotIt: "Got it"
        case .shaky: "Shaky"
        case .missed: "Missed"
        }
    }
}

struct RecallStat: Codable, Equatable {
    var grade: RecallGrade
    var box = 0
    var due = Date.distantPast
    var last = Date.distantPast
    var count = 0
}

struct DayLog: Codable, Equatable {
    var answered = 0
    var correct = 0
    var spurts = 0
    var smartSpurts: Int?
    var smartCards: Int?
    var studySeconds: Double?
}

struct AppSettings: Codable, Equatable {
    var thinkFirst = true
    var spurtSize = 5
    var remindersOn = false
    var reminderStartHour = 9
    var reminderEndHour = 21
    var reminderCount = 4
    var model = ClaudeModel.haiku.rawValue
    /// Multiplier on code text, on top of the system Text Size.
    var codeScale = 1.0
    /// Wrap long code lines to the screen (with hanging indents) instead of scrolling sideways.
    var wrapCode = true
    /// The learner's interview date; nil until they set one.
    var interviewDate: Date?
    /// First day of the Grind plan: set when the plan is first made and whenever the interview
    /// date changes, so the days don't shift as time passes.
    var grindStart: Date?
    /// The plan Claude picked for the current interview date, if asked; nil means the standard plan.
    var aiPlan: AiPlan?
    /// Study lessons in the plan's priority order instead of curriculum order.
    var followPlan = true
    /// How many spurts a day the learner is aiming for.
    var dailySpurts = 10
    /// Run Claude checks through the Claude Code CLI on this Mac instead of the API key.
    var useClaudeCode = false
    /// How big all the app's text is: an index into `textSizes` (0 is the system size).
    var textSize = 0

    static let dailySpurtsRange = 2...30

    static let codeScaleRange = 0.8...2.0

    /// The Dynamic Type sizes the text-size slider steps through, smallest first. The first is
    /// the default; the rest grow every font in the app, code included.
    static let textSizeNames = ["Default", "Larger", "Large +", "Big", "Bigger", "Huge", "Largest"]
    static var textSizeRange: ClosedRange<Int> { 0...(textSizeNames.count - 1) }

    init() {}

    // Tolerant decoding: a settings field added in a later build must never make
    // previously saved progress unreadable.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        thinkFirst = try c.decodeIfPresent(Bool.self, forKey: .thinkFirst) ?? d.thinkFirst
        spurtSize = try c.decodeIfPresent(Int.self, forKey: .spurtSize) ?? d.spurtSize
        remindersOn = try c.decodeIfPresent(Bool.self, forKey: .remindersOn) ?? d.remindersOn
        reminderStartHour = try c.decodeIfPresent(Int.self, forKey: .reminderStartHour) ?? d.reminderStartHour
        reminderEndHour = try c.decodeIfPresent(Int.self, forKey: .reminderEndHour) ?? d.reminderEndHour
        reminderCount = try c.decodeIfPresent(Int.self, forKey: .reminderCount) ?? d.reminderCount
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? d.model
        let scale = try c.decodeIfPresent(Double.self, forKey: .codeScale) ?? d.codeScale
        codeScale = min(max(scale, Self.codeScaleRange.lowerBound), Self.codeScaleRange.upperBound)
        wrapCode = try c.decodeIfPresent(Bool.self, forKey: .wrapCode) ?? d.wrapCode
        interviewDate = try c.decodeIfPresent(Date.self, forKey: .interviewDate)
        grindStart = try c.decodeIfPresent(Date.self, forKey: .grindStart)
        aiPlan = try? c.decodeIfPresent(AiPlan.self, forKey: .aiPlan)
        followPlan = try c.decodeIfPresent(Bool.self, forKey: .followPlan) ?? d.followPlan
        let spurts = try c.decodeIfPresent(Int.self, forKey: .dailySpurts) ?? d.dailySpurts
        dailySpurts = min(max(spurts, Self.dailySpurtsRange.lowerBound), Self.dailySpurtsRange.upperBound)
        useClaudeCode = try c.decodeIfPresent(Bool.self, forKey: .useClaudeCode) ?? d.useClaudeCode
        let size = try c.decodeIfPresent(Int.self, forKey: .textSize) ?? d.textSize
        textSize = min(max(size, Self.textSizeRange.lowerBound), Self.textSizeRange.upperBound)
    }
}

enum ClaudeModel: String, CaseIterable, Identifiable {
    case opus = "claude-opus-5-5"
    case sonnet = "claude-sonnet-5-5"
    case haiku = "claude-haiku-5-5"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .opus: "Opus 5.5 (best)"
        case .sonnet: "Sonnet 5.5 (cheaper)"
        case .haiku: "Haiku 5.5 (cheapest)"
        }
    }

    /// Short name for labels: "Sonnet 5.5".
    var short: String {
        switch self {
        case .opus: "Opus 5.5"
        case .sonnet: "Sonnet 5.5"
        case .haiku: "Haiku 5.5"
        }
    }

    /// Haiku has no server-side refusal fallback.
    var supportsFallbacks: Bool { self != .haiku }
}

struct ExplainBackResult: Codable, Equatable {
    var problemID: String
    var score: Int
    var date: Date
}

struct ProgressData: Codable, Equatable {
    var questions: [String: QuestionStat] = [:]
    var topics: [String: TopicStat] = [:]
    var days: [String: DayLog] = [:]
    var recall: [String: RecallStat] = [:]
    var deskList: Set<String> = []
    /// Remaining placement-check question ids; nil until the check is started.
    var placementQueue: [String]?
    var placementTotal = 0
    var generated: [Question] = []
    var explainBack: [ExplainBackResult] = []
    var settings = AppSettings()
    var savedSession: SessionSnapshot?
    var solvedProblems: Set<String> = []
    var sessionMinutes = 3
    /// Write-from-memory reps, by template (`tpl:<topic>`) or problem id.
    var writes: [String: WriteRecord] = [:]
    /// Interview-style attempts from the Grind list, by problem id.
    var grind: [String: GrindRecord] = [:]

    init() {}

    // Tolerant decoding so new fields never invalidate saved progress.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        questions = try c.decodeIfPresent([String: QuestionStat].self, forKey: .questions) ?? [:]
        topics = try c.decodeIfPresent([String: TopicStat].self, forKey: .topics) ?? [:]
        days = try c.decodeIfPresent([String: DayLog].self, forKey: .days) ?? [:]
        recall = try c.decodeIfPresent([String: RecallStat].self, forKey: .recall) ?? [:]
        deskList = try c.decodeIfPresent(Set<String>.self, forKey: .deskList) ?? []
        placementQueue = try c.decodeIfPresent([String].self, forKey: .placementQueue)
        placementTotal = try c.decodeIfPresent(Int.self, forKey: .placementTotal) ?? 0
        generated = try c.decodeIfPresent([Question].self, forKey: .generated) ?? []
        explainBack = try c.decodeIfPresent([ExplainBackResult].self, forKey: .explainBack) ?? []
        settings = try c.decodeIfPresent(AppSettings.self, forKey: .settings) ?? AppSettings()
        savedSession = try? c.decodeIfPresent(SessionSnapshot.self, forKey: .savedSession)
        solvedProblems = try c.decodeIfPresent(Set<String>.self, forKey: .solvedProblems) ?? []
        let minutes = try c.decodeIfPresent(Int.self, forKey: .sessionMinutes) ?? 3
        sessionMinutes = [1, 3, 5].contains(minutes) ? minutes : 3
        writes = (try? c.decodeIfPresent([String: WriteRecord].self, forKey: .writes)) ?? [:]
        grind = (try? c.decodeIfPresent([String: GrindRecord].self, forKey: .grind)) ?? [:]
    }
}

enum Leitner {
    /// Days until the next review for each box. Box 0 = missed, comes back within minutes.
    static let intervalDays: [Double] = [0, 1, 3, 7, 16, 35]
    static let missedDelay: TimeInterval = 10 * 60
    static let maxBox = intervalDays.count - 1

    static func next(box: Int, correct: Bool, firstAttempt: Bool, now: Date) -> (box: Int, due: Date) {
        guard correct else { return (0, now.addingTimeInterval(missedDelay)) }
        // Right first time skips the one-day box.
        let newBox = min(maxBox, firstAttempt ? 2 : max(1, box + 1))
        return (newBox, now.addingTimeInterval(intervalDays[newBox] * 86_400))
    }
}

enum DayKey {
    static func key(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

/// Stored with progress so answering and checkpointing use one local document.
struct SessionSnapshot: Codable, Equatable {
    var mode: SessionMode
    var title: String
    var steps: [SessionStep]
    var index: Int
    var draft: Draft
    var results: [Bool]
    var drafts: [Draft]
    var cardsRead: Int
    var newCardsRead: Int
    var revealed: Bool
    var assisted: Bool
    var cardPage: Int
    var assistedResults: [Bool]
    var elapsed: Double

    var isValid: Bool {
        guard steps.indices.contains(index), cardPage >= 0, cardsRead >= 0, newCardsRead >= 0,
              elapsed.isFinite, elapsed >= 0 else { return false }
        let questions = steps.compactMap { if case .question(let q) = $0 { q } else { nil } }
        let before = steps.prefix(index).filter { if case .question = $0 { true } else { false } }.count
        let expected = before + (revealed ? 1 : 0)
        guard results.count == expected, drafts.count == expected,
              assistedResults.count == expected, expected <= questions.count else { return false }
        for step in steps {
            if case .question(let item) = step {
                guard item.question.isWellFormed,
                      item.optionOrder.sorted() == Array((item.question.options ?? []).indices),
                      item.linePool.sorted() == Array((item.question.lines ?? []).indices),
                      item.blankOrders.count == (item.question.blanks ?? []).count else { return false }
                for (b, order) in zip(item.question.blanks ?? [], item.blankOrders) {
                    guard order.sorted() == Array(b.options.indices) else { return false }
                }
            }
        }
        func valid(_ d: Draft, _ q: Question) -> Bool {
            let options = q.options ?? []
            let blanks = q.blanks ?? []
            return (d.choice.map { options.indices.contains($0) } ?? true)
                && d.multi.allSatisfy(options.indices.contains)
                && d.order.allSatisfy { (q.lines ?? []).indices.contains($0) }
                && Set(d.order).count == d.order.count
                && d.cloze.count == blanks.count
                && zip(d.cloze, blanks).allSatisfy { pick, b in pick.map { b.options.indices.contains($0) } ?? true }
                && (blanks.isEmpty || blanks.indices.contains(d.activeBlank))
                && (d.bugLine.map { (1...max(1, q.codeLines.count)).contains($0) } ?? true)
        }
        guard zip(drafts, questions).allSatisfy({ valid($0, $1.question) }) else { return false }
        if case .question(let q) = steps[index] { return valid(draft, q.question) }
        return !revealed
    }
}
