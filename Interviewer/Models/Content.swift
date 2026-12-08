import Foundation

struct TrackList: Codable {
    let tracks: [Track]
}

/// The order to study topics in before a dated interview, most valuable first.
struct StudyPlan: Codable {
    struct Entry: Codable, Identifiable, Hashable {
        let id: String
        /// 1 must know, 2 next if time allows, 3 only if everything else is done.
        let tier: Int
        let why: String
    }

    /// A fixed interview day as `yyyy-MM-dd` (normally absent: the learner sets their own date
    /// in Settings) and the usual start time as `HH:mm`, in local time.
    var date: String?
    let time: String
    /// Days kept free before the interview for review, with no new lessons.
    let reviewDays: Int
    let order: [Entry]

    /// The bundled interview date, in the device's time zone, if the plan has one.
    var interviewDate: Date? {
        guard let date else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: "\(date) \(time)")
    }
}

struct Track: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let topics: [String]
}

struct Topic: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let tagline: String
    let lesson: Lesson
    let problems: [Problem]
    let questions: [Question]

    static func == (a: Topic, b: Topic) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct Lesson: Codable {
    let idea: String
    let whenToUse: [String]
    let notWhen: [String]
    let template: String
    let templateNotes: [String]
    let walkthrough: String
    let time: String
    let space: String
    let complexityWhy: String
    let pitfalls: [String]
    let csharpTips: [String]
    /// Optional section-title overrides for topics that aren't an algorithm.
    var headings: [String: String]?
    /// Optional from-scratch explanation shown after the idea ("Step by step").
    var deepDive: [LessonSection]?
    /// Optional plain monospace state table shown under the walkthrough.
    var walkthroughTrace: String?
}

/// One piece of a deep-dive section. Exactly one field is set.
struct LessonBlock: Codable, Hashable {
    var text: String?
    var code: String?
    /// Plain monospace text: traces, tables, array and tree pictures.
    var figure: String?
    var bullets: [String]?
}

struct LessonSection: Codable, Hashable {
    let title: String
    let blocks: [LessonBlock]
}

/// One unit of a lesson, short enough to read in a spurt. Card 0 is the idea, then one
/// card per deep-dive section, then three reference cards, then one card per worked
/// problem. `Tools/cards.py` prints the same list; a question's `after` is an index
/// into it.
struct LessonCard: Identifiable, Hashable, Codable {
    enum Kind: Hashable, Codable {
        case idea
        case section(Int)
        case when
        case template
        case costs
        /// A worked problem, by index into `Topic.problems`.
        case problem(Int)
    }

    let topicID: String
    let index: Int
    let kind: Kind
    let title: String

    var id: String { "\(topicID)#\(index)" }
}

extension Topic {
    var cards: [LessonCard] {
        let headings = lesson.headings ?? [:]
        var out = [LessonCard(topicID: id, index: 0, kind: .idea, title: "The idea")]
        for (i, section) in (lesson.deepDive ?? []).enumerated() {
            out.append(LessonCard(topicID: id, index: out.count, kind: .section(i), title: section.title))
        }
        out.append(LessonCard(topicID: id, index: out.count, kind: .when,
                              title: headings["when"] ?? "Reach for it when"))
        out.append(LessonCard(topicID: id, index: out.count, kind: .template,
                              title: headings["template"] ?? "Template"))
        out.append(LessonCard(topicID: id, index: out.count, kind: .costs,
                              title: "\(headings["complexity"] ?? "Complexity") and pitfalls"))
        for (i, problem) in problems.enumerated() {
            out.append(LessonCard(topicID: id, index: out.count, kind: .problem(i),
                                  title: "Worked problem: \(problem.title)"))
        }
        return out
    }
}

struct Problem: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let difficulty: String
    let prompt: String
    let insight: String
    let code: String
    let time: String
    let space: String
    let complexityWhy: String
    /// Optional plain monospace trace or state table shown with the insight.
    var trace: String?
    /// Where the classic comes from, such as "LeetCode 560" (practice problems).
    var source: String?
}

enum QuestionKind: String, Codable, CaseIterable {
    case choice, multi, cloze, order, bugline

    var label: String {
        switch self {
        case .choice: "Multiple choice"
        case .multi: "Select all"
        case .cloze: "Complete the code"
        case .order: "Arrange the lines"
        case .bugline: "Spot the bug"
        }
    }

    var symbol: String {
        switch self {
        case .choice: "list.bullet.circle"
        case .multi: "checklist"
        case .cloze: "rectangle.and.pencil.and.ellipsis"
        case .order: "arrow.up.arrow.down"
        case .bugline: "ladybug"
        }
    }
}

enum Skill: String, Codable, CaseIterable, Identifiable {
    case recognize, implement, complexity, debug, trace, concept

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recognize: "Recognise"
        case .implement: "Implement"
        case .complexity: "Complexity"
        case .debug: "Debug"
        case .trace: "Trace"
        case .concept: "Concepts"
        }
    }

    var blurb: String {
        switch self {
        case .recognize: "Pick the right pattern for a problem"
        case .implement: "Get the code right"
        case .complexity: "Time and space, for the problem at hand"
        case .debug: "Find the bug"
        case .trace: "Run code in your head"
        case .concept: "Invariants and trade-offs"
        }
    }

    var symbol: String {
        switch self {
        case .recognize: "scope"
        case .implement: "curlybraces"
        case .complexity: "chart.line.uptrend.xyaxis"
        case .debug: "ladybug"
        case .trace: "eye"
        case .concept: "lightbulb"
        }
    }
}

struct Blank: Codable, Hashable {
    let options: [String]
    let answer: Int
}

struct DeskPractice: Codable, Hashable {
    let problemID: String
    let prompt: String
}

/// One question of any kind. Kind-specific fields are optional; `isWellFormed`
/// checks that the ones the kind needs are present and consistent.
struct Question: Codable, Identifiable, Hashable {
    let id: String
    let kind: QuestionKind
    let skill: Skill
    let difficulty: Int
    let prompt: String
    var code: String?
    let explanation: String

    var options: [String]?
    var deskPractice: DeskPractice?
    var optionsAreCode: Bool?
    var answer: Int?
    var answers: [Int]?
    var blanks: [Blank]?
    var lines: [String]?
    var bugLine: Int?
    var fix: String?

    /// Set only on AI-generated questions, whose ids don't follow `<topic>-qNN`.
    var topic: String?
    /// The topic that teaches the correct answer, when that is not this question's own
    /// topic: a "which approach fits?" question whose answer is another lesson's pattern.
    var uses: String?
    /// Index of the lesson card that teaches this: it is only asked once cards
    /// 0...after have been read. Nil means it needs no reading.
    var after: Int?

    /// Bundled ids are `<topic>-qNN` (the base set) or `<topic>-cNN` (card checks).
    var topicID: String {
        if let topic { return topic }
        if let r = id.range(of: "-", options: .backwards) {
            let tail = id[r.upperBound...]
            if let kind = tail.first, kind == "q" || kind == "c", tail.dropFirst().allSatisfy(\.isNumber) {
                return String(id[..<r.lowerBound])
            }
        }
        return id
    }

    /// A short comprehension question written for one lesson card.
    var isCheck: Bool {
        guard topic == nil, let r = id.range(of: "-", options: .backwards) else { return false }
        let tail = id[r.upperBound...]
        return tail.first == "c" && tail.count > 1 && tail.dropFirst().allSatisfy(\.isNumber)
    }

    var isGenerated: Bool { topic != nil }

    var codeLines: [String] { (code ?? "").components(separatedBy: "\n") }

    var isWellFormed: Bool {
        guard (1...3).contains(difficulty), !prompt.isEmpty, !explanation.isEmpty else { return false }
        switch kind {
        case .choice:
            guard let options, let answer else { return false }
            return options.count >= 2 && options.indices.contains(answer)
        case .multi:
            guard let options, let answers, !answers.isEmpty else { return false }
            return options.count >= 2 && Set(answers).count == answers.count
                && answers.allSatisfy(options.indices.contains)
        case .cloze:
            guard let code, let blanks, !blanks.isEmpty else { return false }
            for (i, b) in blanks.enumerated() {
                guard b.options.indices.contains(b.answer),
                      code.components(separatedBy: "[[\(i + 1)]]").count == 2 else { return false }
            }
            return true
        case .order:
            guard let lines else { return false }
            return lines.count >= 3
        case .bugline:
            guard let bugLine, code != nil, fix != nil else { return false }
            return (1...codeLines.count).contains(bugLine)
        }
    }
}

/// What the learner submitted, expressed in the question's own (unshuffled) indices.
enum Response: Equatable {
    case choice(Int)
    case multi(Set<Int>)
    case cloze([Int])
    case order([String])
    case bugline(Int)
}

enum Grader {
    static func normalized(_ line: String) -> String {
        line.trimmingCharacters(in: .whitespaces)
    }

    static func isCorrect(_ q: Question, _ r: Response) -> Bool {
        switch (q.kind, r) {
        case (.choice, .choice(let i)):
            return i == q.answer
        case (.multi, .multi(let set)):
            return set == Set(q.answers ?? [])
        case (.cloze, .cloze(let picks)):
            guard let blanks = q.blanks, picks.count == blanks.count else { return false }
            return zip(blanks, picks).allSatisfy { $0.answer == $1 }
        case (.order, .order(let lines)):
            // Compared by text, ignoring indentation, so identical lines (and closing
            // braces that differ only in depth) are interchangeable.
            return lines.map(Grader.normalized) == (q.lines ?? []).map(Grader.normalized)
        case (.bugline, .bugline(let line)):
            return line == q.bugLine
        default:
            return false
        }
    }
}

extension LessonCard {
    func estimatedMinutes(in topic: Topic) -> Double {
        let l = topic.lesson
        let prose: String
        let code: String
        switch kind {
        case .idea: prose = l.idea; code = ""
        case .section(let i):
            let blocks = l.deepDive?[i].blocks ?? []
            prose = blocks.map { ($0.text ?? "") + ($0.bullets ?? []).joined(separator: " ") }.joined(separator: " ")
            code = blocks.map { ($0.code ?? "") + ($0.figure ?? "") }.joined(separator: "\n")
        case .when: prose = (l.whenToUse + l.notWhen).joined(separator: " "); code = ""
        case .template: prose = (l.templateNotes + [l.walkthrough]).joined(separator: " "); code = l.template
        case .costs: prose = ([l.complexityWhy] + l.pitfalls + l.csharpTips).joined(separator: " "); code = ""
        case .problem(let i):
            let p = topic.problems[i]
            prose = p.prompt + " " + p.insight + " " + p.complexityWhy
            code = p.code
        }
        return max(0.3, Double(prose.split(whereSeparator: { $0.isWhitespace }).count) / 180
                   + Double(code.split(separator: "\n").count) * 0.04)
    }
}

extension LessonCard.Kind {
    var isPaged: Bool {
        if case .problem = self { return false }
        return true
    }
}

extension LessonCard {
    /// Page boundaries leave canonical card indices unchanged for existing progress.
    func studyPages(in topic: Topic) -> [[LessonBlock]] {
        let l = topic.lesson
        let blocks: [LessonBlock]
        switch kind {
        case .idea: blocks = [LessonBlock(text: l.idea)]
        case .section(let i): blocks = l.deepDive?[i].blocks ?? []
        case .when: blocks = [LessonBlock(bullets: l.whenToUse), LessonBlock(bullets: l.notWhen)]
        case .template:
            blocks = [LessonBlock(code: l.template), LessonBlock(bullets: l.templateNotes), LessonBlock(text: l.walkthrough)]
                + (l.walkthroughTrace.map { [LessonBlock(figure: $0)] } ?? [])
        case .costs:
            blocks = [LessonBlock(text: "Time: " + l.time + ". Space: " + l.space + ". " + l.complexityWhy),
                      LessonBlock(bullets: l.pitfalls), LessonBlock(bullets: l.csharpTips)]
        case .problem: return [[]] // Uses the existing staged insight/solution controls.
        }
        var chunks: [LessonBlock] = []
        for block in blocks {
            if let text = block.text {
                for paragraph in text.components(separatedBy: "\n\n") where !paragraph.isEmpty {
                    // Keep sentences intact; dense sections can otherwise be several screens.
                    var part = ""
                    for sentence in paragraph.components(separatedBy: ". ") {
                        if part.count + sentence.count > 900 && !part.isEmpty {
                            chunks.append(LessonBlock(text: part + ".")); part = ""
                        }
                        part += (part.isEmpty ? "" : ". ") + sentence
                    }
                    if !part.isEmpty { chunks.append(LessonBlock(text: part)) }
                }
            } else if let bullets = block.bullets {
                for bullet in bullets { chunks.append(LessonBlock(bullets: [bullet])) }
            } else { chunks.append(block) }
        }
        var pages: [[LessonBlock]] = [], current: [LessonBlock] = []
        var size = 0
        for block in chunks {
            let cost = (block.text?.count ?? 0) + (block.bullets?.joined().count ?? 0)
                + (block.code?.split(separator: "\n").count ?? 0) * 65 + (block.figure?.count ?? 0)
            if size + cost > 1100 && !current.isEmpty { pages.append(current); current = []; size = 0 }
            current.append(block); size += cost
        }
        if !current.isEmpty { pages.append(current) }
        return pages.isEmpty ? [[]] : pages
    }
}
