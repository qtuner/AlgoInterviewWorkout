import Foundation

/// Something to write from memory at a keyboard: a pattern's template or a worked problem.
struct WriteItem: Identifiable, Hashable {
    enum Kind: Hashable { case template, problem }

    let id: String
    let kind: Kind
    let topicID: String
    let title: String
    /// What the learner is asked to write.
    let prompt: String
    /// The reference code they study, then type from memory.
    let code: String
    /// Why the code works: the problem's insight, or the template's key-line notes.
    let notes: [String]
    let trace: String?
    let cost: String
    /// Where the classic comes from, such as "LeetCode 560".
    var source: String? = nil
    /// "Easy", "Medium" or "Hard" for problems; nil for templates.
    var difficulty: String? = nil

    static func templateID(_ topicID: String) -> String { "tpl:" + topicID }

    /// The first line of the reference code, given so the learner knows the signature.
    var firstLine: String { code.components(separatedBy: "\n").first ?? "" }
}

/// The patterns whose templates are worth typing until they come out without thinking:
/// the algorithm lessons, in study-plan order. Language and design lessons are left out.
enum WriteCatalog {
    static let excluded: Set<String> = [
        "csharp-basics", "csharp-collections", "csharp-strings-sorting", "interview-craft",
        "big-o", "memory-model", "oop-solid", "ood-round", "concurrency", "design-patterns",
    ]

    static func topics(_ content: ContentStore) -> [Topic] {
        content.orderedTopics.filter { !excluded.contains($0.id) && !$0.lesson.template.isEmpty }
    }

    static func template(_ topic: Topic) -> WriteItem {
        let l = topic.lesson
        return WriteItem(
            id: WriteItem.templateID(topic.id), kind: .template, topicID: topic.id,
            title: topic.title,
            prompt: "Write the \(topic.title) template from memory.",
            code: l.template, notes: l.templateNotes, trace: nil,
            cost: "Time \(l.time), space \(l.space). \(l.complexityWhy)")
    }

    static func problem(_ p: Problem, in topic: Topic) -> WriteItem {
        WriteItem(
            id: p.id, kind: .problem, topicID: topic.id, title: p.title,
            prompt: p.prompt, code: p.code, notes: [p.insight], trace: p.trace,
            cost: "Time \(p.time), space \(p.space). \(p.complexityWhy)", source: p.source,
            difficulty: p.difficulty)
    }

    /// The lesson's worked problems first, then the extra practice problems.
    static func problems(_ topic: Topic, in content: ContentStore) -> [Problem] {
        topic.problems + (content.practice[topic.id] ?? [])
    }

    static func items(_ content: ContentStore) -> [WriteItem] {
        topics(content).flatMap { topic in
            [template(topic)] + problems(topic, in: content).map { problem($0, in: topic) }
        }
    }

    static func item(_ id: String, in content: ContentStore) -> WriteItem? {
        items(content).first { $0.id == id }
    }
}

/// How one item has gone so far. The first check of each sitting is the one that counts
/// for spacing; retyping until clean in the same sitting is practice.
struct WriteRecord: Codable, Equatable {
    var sittings = 0
    var typings = 0
    var cleanSittings = 0
    /// Consecutive sittings whose first typing was clean.
    var streak = 0
    var lastScore = 0.0
    var last: Date?
    var due: Date?

    static let intervalDays: [Double] = [1, 3, 7, 16, 35]

    mutating func recordSitting(clean: Bool, score: Double, now: Date = .now) {
        sittings += 1
        lastScore = score
        last = now
        if clean {
            cleanSittings += 1
            streak += 1
            let days = Self.intervalDays[min(streak - 1, Self.intervalDays.count - 1)]
            due = now.addingTimeInterval(days * 86_400)
        } else {
            streak = 0
            due = now
        }
    }

    func isDue(_ now: Date = .now) -> Bool { due.map { $0 <= now } ?? false }
}

/// Line-by-line comparison of typed code with the reference. Lines are compared after
/// normalising what an interviewer would not care about: indentation, spacing around
/// punctuation, comments, blank lines, and whether `{` sits on its own line.
enum CodeDiff {
    enum Line: Equatable {
        case same(String)
        case missing(String)
        case extra(String)
    }

    struct Result: Equatable {
        let lines: [Line]
        let referenceCount: Int
        var matched: Int { lines.filter { if case .same = $0 { true } else { false } }.count }
        var extras: Int { lines.filter { if case .extra = $0 { true } else { false } }.count }
        var score: Double { referenceCount == 0 ? 1 : Double(matched) / Double(referenceCount) }
        var clean: Bool { matched == referenceCount && extras == 0 }
    }

    static func normalise(_ line: String) -> String {
        var s = line
        if let r = s.range(of: "//") { s = String(s[..<r.lowerBound]) }
        s = s.replacingOccurrences(of: #"\s*([^\w\s])\s*"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespaces)
    }

    /// Display lines paired with their normalised form; a lone `{` joins the line above.
    static func lines(_ code: String) -> [(shown: String, key: String)] {
        var out: [(shown: String, key: String)] = []
        for raw in code.components(separatedBy: .newlines) {
            let key = normalise(raw)
            if key.isEmpty { continue }
            if key == "{", let last = out.popLast() {
                out.append((last.shown + " {", last.key + "{"))
                continue
            }
            let shown = raw.replacingOccurrences(of: "\t", with: "    ")
            out.append((String(shown.reversed().drop { $0 == " " }.reversed()), key))
        }
        return out
    }

    static func compare(typed: String, reference: String) -> Result {
        let a = lines(reference), b = lines(typed)
        let n = a.count, m = b.count
        var lcs = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                lcs[i][j] = a[i].key == b[j].key ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
            }
        }
        var out: [Line] = []
        var i = 0, j = 0
        while i < n || j < m {
            if i < n, j < m, a[i].key == b[j].key {
                out.append(.same(b[j].shown)); i += 1; j += 1
            } else if i < n, j == m || lcs[i + 1][j] >= lcs[i][j + 1] {
                out.append(.missing(a[i].shown)); i += 1
            } else {
                out.append(.extra(b[j].shown)); j += 1
            }
        }
        return Result(lines: out, referenceCount: n)
    }
}
