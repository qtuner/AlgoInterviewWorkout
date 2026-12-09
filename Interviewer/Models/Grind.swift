import Foundation

/// The Grind list's raw material (`Content/grind.json`): blocks of related topics, each with
/// hand-picked problems first. The dated days are made from it by `GrindPlan.days`.
struct GrindBlocks: Codable {
    struct Block: Codable {
        let title: String
        /// Topic ids whose other problems fill the block when there is time for more.
        let topics: [String]
        /// The best problems for the block, in order; always chosen first.
        let picks: [String]
    }

    /// Problems a day the plan aims for.
    let perDay: Int
    /// Length of the plan before an interview date is set.
    let daysWithoutDate: Int
    let blocks: [Block]

    static let bundled: GrindBlocks? = {
        guard let url = Bundle.main.url(forResource: "grind", withExtension: "json", subdirectory: "Content"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(GrindBlocks.self, from: data)
    }()
}

/// One day of the Grind list.
struct GrindDay: Codable, Identifiable, Hashable {
    let date: String
    let title: String
    let problems: [String]
    var id: String { date }

    static let parser: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    var day: Date? { Self.parser.date(from: date) }

    /// "Mon 1 Dec"
    var label: String {
        guard let d = day else { return date }
        return d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    /// Today's entry; before the first day it is the first, after the last it is the last.
    static func today(_ now: Date = .now, in days: [GrindDay]) -> GrindDay? {
        let start = Calendar.current.startOfDay(for: now)
        return days.last { ($0.day ?? .distantFuture) <= start } ?? days.first
    }
}

/// One day of a plan Claude made: a short title and the problem ids, in order.
struct AiDay: Codable, Equatable {
    var title: String
    var problems: [String]
}

/// A Grind plan picked by Claude for one interview date. It is used while the interview date
/// and the plan's start are still the ones it was made for; otherwise the standard plan shows.
struct AiPlan: Codable, Equatable {
    var interviewDate: Date
    var start: Date
    var model: String
    var made: Date
    /// Claude's one or two sentences on how it chose.
    var why: String
    var days: [AiDay]

    func isFor(interview: Date?, start: Date?, calendar: Calendar = .current) -> Bool {
        guard let interview, let start else { return false }
        return calendar.isDate(interview, inSameDayAs: interviewDate) && calendar.isDate(start, inSameDayAs: self.start)
    }

    /// The dated days, from the start.
    func grindDays(calendar: Calendar = .current) -> [GrindDay] {
        let first = calendar.startOfDay(for: start)
        return days.enumerated().map { i, d in
            let date = calendar.date(byAdding: .day, value: i, to: first) ?? first
            return GrindDay(date: GrindDay.parser.string(from: date), title: d.title, problems: d.problems)
        }
    }
}

/// Spreads the problems over the days from the plan's start to the day before the interview.
enum GrindPlan {
    /// Number of practice days: from `start` up to, not including, the interview day. At least
    /// one, so a plan made on the day (or after) still has something on it.
    static func dayCount(start: Date, interview: Date?, blocks: GrindBlocks, calendar: Calendar = .current) -> Int {
        guard let interview else { return blocks.daysWithoutDate }
        let from = calendar.startOfDay(for: start), to = calendar.startOfDay(for: interview)
        return max(1, calendar.dateComponents([.day], from: from, to: to).day ?? 1)
    }

    /// Each block's problems in the order they are chosen: its picks, then the rest of its
    /// topics' problems, one topic at a time in turn. A problem appears in one block only.
    static func pools(_ blocks: GrindBlocks, problemsByTopic: (String) -> [String]) -> [[String]] {
        var used = Set(blocks.blocks.flatMap(\.picks))
        return blocks.blocks.map { block in
            var pool = block.picks.filter { !$0.isEmpty }
            var lists = block.topics.map { problemsByTopic($0).filter { !used.contains($0) } }
            var i = 0
            while lists.contains(where: { !$0.isEmpty }) {
                if !lists[i].isEmpty {
                    let id = lists[i].removeFirst()
                    if used.insert(id).inserted { pool.append(id) }
                }
                i = (i + 1) % lists.count
            }
            return pool
        }
    }

    /// The dated days. About `perDay` problems a day, taken from every block in turn so each
    /// gets covered however short the time; then kept in block order and cut into days.
    static func days(blocks: GrindBlocks, start: Date, interview: Date?,
                     problemsByTopic: (String) -> [String], calendar: Calendar = .current) -> [GrindDay] {
        let count = dayCount(start: start, interview: interview, blocks: blocks, calendar: calendar)
        let pools = pools(blocks, problemsByTopic: problemsByTopic)
        let total = min(count * blocks.perDay, pools.reduce(0) { $0 + $1.count })
        guard total > 0 else { return [] }

        // How many from each block: one from each in turn until the total is reached.
        var take = Array(repeating: 0, count: pools.count)
        var chosen = 0
        while chosen < total {
            for b in pools.indices where chosen < total && take[b] < pools[b].count {
                take[b] += 1
                chosen += 1
            }
        }
        let ordered: [(id: String, block: Int)] = pools.indices.flatMap { b in
            pools[b].prefix(take[b]).map { (id: $0, block: b) }
        }

        // Cut into `count` days whose sizes differ by at most one; with more days than
        // problems, the extra days are left out.
        let dayTotal = min(count, ordered.count)
        let first = calendar.startOfDay(for: start)
        var out: [GrindDay] = []
        var at = 0
        for d in 0..<dayTotal {
            let size = ordered.count / dayTotal + (d < ordered.count % dayTotal ? 1 : 0)
            let slice = ordered[at..<(at + size)]
            at += size
            var titles: [String] = []
            for item in slice where !titles.contains(blocks.blocks[item.block].title) {
                titles.append(blocks.blocks[item.block].title)
            }
            let date = calendar.date(byAdding: .day, value: d, to: first) ?? first
            out.append(GrindDay(date: GrindDay.parser.string(from: date),
                                title: titles.count > 2 ? titles[0] + " and more" : titles.joined(separator: "; "),
                                problems: slice.map(\.id)))
        }
        return out
    }
}

/// One model's verdict on a step, kept so different models can be compared side by side.
struct StepResult: Codable, Equatable {
    var model: String?
    var verdict: StepState.Verdict?
    var feedback: String?
    var suggestion: String?

    /// Haiku, Sonnet, Opus: cheapest first.
    var order: Int {
        switch model.flatMap(ClaudeModel.init(rawValue:)) {
        case .haiku: 0
        case .sonnet: 1
        case .opus: 2
        case nil: 3
        }
    }
}

/// One step of "What to say": whether it was ticked, Claude's verdict and feedback, and the
/// follow-up questions about it. `waiting` and `error` are only for the screen.
struct StepState: Codable, Equatable {
    enum Verdict: String, Codable {
        case good, almost, missing

        /// Reads the leading GOOD / ALMOST / MISSING line and returns the rest.
        static func parse(_ reply: String) -> (Verdict?, String) {
            let trimmed = reply.trimmingCharacters(in: .whitespacesAndNewlines)
            let first = trimmed.prefix { !$0.isNewline }
            let word = first.uppercased().filter(\.isLetter)
            let verdict: Verdict? = word.hasPrefix("GOOD") ? .good
                : word.hasPrefix("ALMOST") ? .almost
                : word.hasPrefix("MISSING") ? .missing : nil
            guard verdict != nil else { return (nil, trimmed) }
            return (verdict, trimmed.dropFirst(first.count).trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    var ticked = false
    var verdict: Verdict?
    var feedback: String?
    /// A version of the step that would earn GOOD, from the reply's "SAY:" line.
    var suggestion: String?
    /// Which model wrote the feedback (a ClaudeModel raw value), for comparing models.
    var model: String?
    /// The latest verdict from each other model that has judged this step.
    var compare: [StepResult] = []
    /// The exchange that produced the feedback, then any follow-up questions and answers.
    var thread: [ClaudeClient.Message] = []
    var waiting = false
    var error: String?

    enum CodingKeys: String, CodingKey { case ticked, verdict, feedback, suggestion, model, compare, thread }

    init(ticked: Bool = false, verdict: Verdict? = nil, feedback: String? = nil) {
        self.ticked = ticked
        self.verdict = verdict
        self.feedback = feedback
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ticked = try c.decodeIfPresent(Bool.self, forKey: .ticked) ?? false
        verdict = try? c.decodeIfPresent(Verdict.self, forKey: .verdict)
        feedback = try c.decodeIfPresent(String.self, forKey: .feedback)
        suggestion = try c.decodeIfPresent(String.self, forKey: .suggestion)
        model = try c.decodeIfPresent(String.self, forKey: .model)
        compare = (try? c.decodeIfPresent([StepResult].self, forKey: .compare)) ?? []
        thread = (try? c.decodeIfPresent([ClaudeClient.Message].self, forKey: .thread)) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ticked, forKey: .ticked)
        try c.encodeIfPresent(verdict, forKey: .verdict)
        try c.encodeIfPresent(feedback, forKey: .feedback)
        try c.encodeIfPresent(suggestion, forKey: .suggestion)
        try c.encodeIfPresent(model, forKey: .model)
        try c.encode(compare, forKey: .compare)
        try c.encode(thread, forKey: .thread)
    }

    var current: StepResult { StepResult(model: model, verdict: verdict, feedback: feedback, suggestion: suggestion) }

    /// Every model's latest verdict, cheapest model first.
    var results: [StepResult] {
        (feedback == nil ? compare : [current] + compare).sorted { $0.order < $1.order }
    }

    /// Before a new verdict from `newModel` replaces the current one: keep the current one
    /// for comparison if another model wrote it, and drop `newModel`'s older verdict.
    mutating func archive(before newModel: String) {
        if feedback != nil, model != newModel {
            compare.removeAll { $0.model == model }
            compare.append(current)
        }
        compare.removeAll { $0.model == newModel }
    }

    /// Splits off a trailing "SAY: ..." line: (feedback without it, the suggestion).
    static func splitSuggestion(_ text: String) -> (String, String?) {
        var lines = text.components(separatedBy: "\n")
        guard let i = lines.lastIndex(where: {
            $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "*", with: "").uppercased().hasPrefix("SAY:")
        }) else { return (text, nil) }
        var say = lines[i].trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "*", with: "")
        say = String(say.dropFirst(4)).trimmingCharacters(in: CharacterSet(charactersIn: " \"“”"))
        lines.remove(at: i)
        let rest = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return (rest, say.isEmpty ? nil : say)
    }

    /// Follow-ups after the original exchange (question, answer, question, ...).
    var followUps: [ClaudeClient.Message] { Array(thread.dropFirst(2)) }
}

/// Everything on screen for one sitting with a problem: the editor, the step verdicts and the
/// code review with its follow-ups. Saved while unfinished, and kept with each marked attempt.
struct GrindWork: Codable, Equatable {
    var code = ""
    var steps: [Int: StepState] = [:]
    var hinted = false
    var gaveUp = false
    var review: String?
    var reviewModel: String?
    /// Earlier code reviews from other models, for comparison.
    var reviewCompare: [StepResult] = []
    var reviewThread: [ClaudeClient.Message] = []
    /// Rehearsal mode wrote this sitting: the notes and code are Claude's model answers to
    /// read out loud, not the learner's own work.
    var rehearsal = false
    var saved = Date.now

    var isEmpty: Bool {
        code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && steps.isEmpty && review == nil
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rehearsal = try c.decodeIfPresent(Bool.self, forKey: .rehearsal) ?? false
        code = try c.decodeIfPresent(String.self, forKey: .code) ?? ""
        steps = (try? c.decodeIfPresent([Int: StepState].self, forKey: .steps)) ?? [:]
        hinted = try c.decodeIfPresent(Bool.self, forKey: .hinted) ?? false
        gaveUp = try c.decodeIfPresent(Bool.self, forKey: .gaveUp) ?? false
        review = try c.decodeIfPresent(String.self, forKey: .review)
        reviewModel = try c.decodeIfPresent(String.self, forKey: .reviewModel)
        reviewCompare = (try? c.decodeIfPresent([StepResult].self, forKey: .reviewCompare)) ?? []
        reviewThread = (try? c.decodeIfPresent([ClaudeClient.Message].self, forKey: .reviewThread)) ?? []
        saved = try c.decodeIfPresent(Date.self, forKey: .saved) ?? .distantPast
    }
}

/// Rehearsal mode: Claude writes what to say out loud for every step of a problem the learner
/// hasn't worked, so they can read it aloud instead of working it out. The code is always the
/// reference solution, never the model's own.
enum GrindRehearsal {
    struct Step: Equatable {
        /// 1-based step number.
        let number: Int
        /// What to say out loud, in the first person.
        let say: String
        /// Why an interviewer wants to hear this.
        let why: String
    }

    /// Reads the JSON reply (see `TutorContext.grindRehearsalSchema`); steps out of range are
    /// dropped and the rest come back in step order.
    static func parse(_ json: String, count: Int) -> [Step]? {
        guard let obj = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              let items = obj["steps"] as? [[String: Any]] else { return nil }
        var out: [Step] = []
        for item in items {
            guard let n = item["number"] as? Int, (1...count).contains(n) else { continue }
            let say = (item["say"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let why = (item["why"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !say.isEmpty else { continue }
            out.removeAll { $0.number == n }
            out.append(Step(number: n, say: say, why: why))
        }
        return out.isEmpty ? nil : out.sorted { $0.number < $1.number }
    }

    /// The step a `// n. …` note line belongs to, if the line is one.
    static func stepNumber(_ line: String) -> Int? {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix("//") else { return nil }
        let digits = t.dropFirst(2).trimmingCharacters(in: .whitespaces).prefix { $0.isNumber }
        return Int(digits)
    }

    /// A step's script as one `// n. …` note line (the format "Put in editor" uses, so the
    /// step's line can still be found).
    static func note(_ step: Step) -> String {
        "// \(step.number). " + step.say.replacingOccurrences(of: "\n", with: " ")
    }

    /// The step whose note the reference code follows: "Code while you explain".
    static let codeStep = 7

    /// The editor text: one note per step with a blank line between them, and the reference
    /// solution right under step 7, so the trace and edge cases that follow read after the code.
    static func editor(_ steps: [Step], code: String) -> String {
        var blocks: [String] = []
        for step in steps {
            blocks.append(note(step))
            if step.number == codeStep { blocks.append(code.trimmingCharacters(in: .newlines)) }
        }
        return blocks.joined(separator: "\n\n")
    }

    /// True when nothing in the editor is code: only blank lines and `//` comments.
    static func hasNoCode(_ text: String) -> Bool {
        text.components(separatedBy: "\n").allSatisfy {
            let t = $0.trimmingCharacters(in: .whitespaces)
            return t.isEmpty || t.hasPrefix("//")
        }
    }

    /// Puts one step's note into existing editor text, set off by blank lines: it replaces
    /// the step's own note line if there is one, otherwise it goes before the first note of a
    /// later step, or at the end. For step 7 the reference code follows the note when the
    /// editor has no code yet. Returns the new text and the line the note replaced, if any.
    static func insert(_ step: Step, into text: String, reference: String) -> (text: String, replaced: String?) {
        let line = note(step)
        var lines = text.isEmpty ? [] : text.components(separatedBy: "\n")
        if let at = lines.firstIndex(where: { stepNumber($0) == step.number }) {
            let old = lines[at]
            lines[at] = line
            return (lines.joined(separator: "\n"), old)
        }
        var block = [line]
        if step.number == codeStep, hasNoCode(text) {
            block += [""] + reference.trimmingCharacters(in: .newlines).components(separatedBy: "\n")
        }
        let at = lines.firstIndex(where: { (stepNumber($0) ?? .min) > step.number }) ?? lines.count
        // A blank line on each side, unless already at an edge or next to a blank.
        var insert = block
        if at > 0, !lines[at - 1].trimmingCharacters(in: .whitespaces).isEmpty { insert.insert("", at: 0) }
        if at < lines.count, !lines[at].trimmingCharacters(in: .whitespaces).isEmpty { insert.append("") }
        lines.insert(contentsOf: insert, at: at)
        return (lines.joined(separator: "\n"), nil)
    }
}

/// A marked attempt, kept for review before the interview.
struct GrindAttempt: Codable, Equatable {
    var date: Date
    var result: GrindRecord.Result
    var seconds: Int
    var work: GrindWork
}

/// How one problem went when solved from scratch.
struct GrindRecord: Codable, Equatable {
    enum Result: Int, Codable, CaseIterable {
        case alone = 0, hint = 1, solution = 2

        /// Sessions are simply completed now; the old alone/hint/solution split is kept only so
        /// records saved before still load.
        var title: String { "Completed" }

        /// Button label.
        var short: String {
            switch self {
            case .alone: "Alone"
            case .hint: "With the hint"
            case .solution: "Needed the solution"
            }
        }
    }

    var attempts = 0
    var result: Result?
    var seconds = 0
    var last: Date?
    /// Set when it should come back: two days after a miss.
    var due: Date?
    /// Their last attempt's code.
    var code = ""
    /// Unfinished work, restored when the problem is opened again.
    var draft: GrindWork?
    /// Every marked attempt, oldest first.
    var history: [GrindAttempt] = []

    init() {}

    // Tolerant decoding so records saved before these fields existed still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        attempts = try c.decodeIfPresent(Int.self, forKey: .attempts) ?? 0
        result = try? c.decodeIfPresent(Result.self, forKey: .result)
        seconds = try c.decodeIfPresent(Int.self, forKey: .seconds) ?? 0
        last = try c.decodeIfPresent(Date.self, forKey: .last)
        due = try c.decodeIfPresent(Date.self, forKey: .due)
        code = try c.decodeIfPresent(String.self, forKey: .code) ?? ""
        draft = try? c.decodeIfPresent(GrindWork.self, forKey: .draft)
        history = (try? c.decodeIfPresent([GrindAttempt].self, forKey: .history)) ?? []
    }

    mutating func record(_ r: Result, seconds: Int, work: GrindWork, now: Date = .now) {
        attempts += 1
        result = r
        self.seconds = seconds
        code = work.code
        last = now
        due = nil
        var kept = work
        kept.saved = now
        history.append(GrindAttempt(date: now, result: r, seconds: seconds, work: kept))
        draft = nil
    }

    var done: Bool { result != nil }
    /// Nothing is scheduled to come back any more.
    func isDue(_ now: Date = .now) -> Bool { false }
    /// Anything worth showing in the notebook.
    var hasNotes: Bool { !history.isEmpty || !(draft?.isEmpty ?? true) }
}
