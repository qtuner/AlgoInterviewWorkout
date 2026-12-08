import Foundation

/// Asks Claude to pick the best problems for the days left before the interview, instead of
/// the standard round-robin plan. Kept word for word in step with the Windows app
/// (windows/src/AlgoReps.Core/GrindPicker.cs) so both versions plan the same way.
enum GrindPicker {
    static let system = """
    You plan the practice schedule inside a study app for an experienced software engineer preparing for the coding rounds of a software engineering interview loop. They write C# in interviews and solve each problem from scratch in a plain editor, talking through it like the real thing, with an AI interviewer judging each step. You are given the days left, how many problems fit in a day, the whole catalogue of problems with their topics, the app's hand-picked classics for each group of topics, and what the learner has done so far. Pick the problems that will raise their interview performance the most and spread them over the days.

    How to choose: every pattern group must appear, however few days there are; cover the classics first, then add problems that teach a different twist of the same pattern rather than near-duplicates. Prefer problems that come up often in big-company interviews. Order each day from the easier to the harder problem, and keep related patterns on the same or adjacent days so one day's work reinforces the next. Leave the last day lighter, for review. Problems already completed are not repeated unless it took the learner a long time or several sessions, in which case one repeat late in the plan is worth it; unfinished work goes early. Use only problem ids from the catalogue, each at most once. Day titles are at most six words naming the patterns.
    """

    /// The user message: the time left, the catalogue, the classics and the learner's record.
    static func ask(dayCount: Int, perDay: Int, blocks: GrindBlocks,
                    topics: [(topic: Topic, problems: [Problem])],
                    progress: [String: GrindRecord], interview: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d MMMM yyyy"
        let plural = dayCount == 1 ? "" : "s"
        var s = "The interview is on \(f.string(from: interview)). "
        s += "There are \(dayCount) practice day\(plural) left before it, and about \(perDay) problems fit in a day. "
        s += "Give me exactly \(dayCount) day\(plural), each with its problem ids in the order to do them, and one or two sentences on how you chose.\n\n"

        s += "Pattern groups and the app's hand-picked classics for each:\n"
        for b in blocks.blocks {
            s += "- \(b.title) (topics: \(b.topics.joined(separator: ", "))): \(b.picks.joined(separator: ", "))\n"
        }

        s += "\nCatalogue, one problem a line as id | title | difficulty | topic:\n"
        for (topic, problems) in topics {
            for p in problems { s += "\(p.id) | \(p.title) | \(p.difficulty) | \(topic.id)\n" }
        }

        let done = progress.filter { $0.value.done }.sorted { $0.key < $1.key }
        let open = progress.filter { $0.value.draft?.isEmpty == false }.map(\.key).sorted()
        s += "\nThe learner so far: "
        if done.isEmpty && open.isEmpty {
            s += "nothing attempted yet.\n"
        } else {
            s += "\(done.count) completed, \(open.count) in progress.\n"
            for (id, r) in done {
                let sessions = max(1, r.history.count)
                let minutes = max(1, r.history.reduce(0) { $0 + $1.seconds } / 60)
                s += "- \(id): completed, \(sessions) session\(sessions == 1 ? "" : "s"), \(minutes) min in all\n"
            }
            for id in open { s += "- \(id): started, not finished\n" }
        }
        return s
    }

    static let schema: [String: Any] = [
        "type": "object",
        "properties": [
            "days": [
                "type": "array",
                "items": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "problems": ["type": "array", "items": ["type": "string"]],
                    ],
                    "required": ["title", "problems"],
                    "additionalProperties": false,
                ],
            ],
            "why": ["type": "string"],
        ],
        "required": ["days", "why"],
        "additionalProperties": false,
    ]

    enum PlanError: LocalizedError {
        case unreadable, empty

        var errorDescription: String? {
            switch self {
            case .unreadable: "Couldn't read Claude's plan. Try again."
            case .empty: "Claude's plan named no problems from the catalogue. Try again."
            }
        }
    }

    /// Reads Claude's answer into days the app can show: unknown and repeated ids are dropped,
    /// extra days are folded into the last one, and a day with nothing left is skipped.
    static func parse(_ json: String, dayCount: Int, isKnown: (String) -> Bool) throws -> (days: [AiDay], why: String) {
        guard let root = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any],
              let items = root["days"] as? [[String: Any]] else { throw PlanError.unreadable }
        var used = Set<String>()
        var days: [AiDay] = []
        for item in items {
            let ids = ((item["problems"] as? [Any]) ?? []).compactMap { $0 as? String }
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && isKnown($0) && used.insert($0).inserted }
            guard !ids.isEmpty else { continue }
            let title = ((item["title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if days.count < max(1, dayCount) {
                days.append(AiDay(title: title, problems: ids))
            } else {
                days[days.count - 1].problems += ids
            }
        }
        guard !days.isEmpty else { throw PlanError.empty }
        let why = ((root["why"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return (days, why)
    }

    /// One call: builds the request, asks, and checks the answer.
    static func plan(client: ClaudeClient, content: ContentStore, blocks: GrindBlocks,
                     progress: [String: GrindRecord], start: Date, interview: Date,
                     calendar: Calendar = .current) async throws -> AiPlan {
        let dayCount = GrindPlan.dayCount(start: start, interview: interview, blocks: blocks, calendar: calendar)
        let ask = ask(dayCount: dayCount, perDay: blocks.perDay, blocks: blocks,
                      topics: content.problemsByTopic, progress: progress, interview: interview)
        let reply = try await client.complete(system: system, messages: [.init(role: "user", content: ask)],
                                              effort: "medium", schema: schema, maxTokens: 8000)
        let (days, why) = try parse(reply, dayCount: dayCount) { content.problem($0) != nil }
        return AiPlan(interviewDate: calendar.startOfDay(for: interview), start: calendar.startOfDay(for: start),
                      model: client.model.rawValue, made: .now, why: why, days: days)
    }
}
