import Foundation
import Observation

/// The learner's progress, saved to disk after every change so a spurt can be
/// abandoned at any moment without losing anything.
@Observable
final class ProgressStore {
    private(set) var data: ProgressData
    @ObservationIgnored private let url: URL?

    static var defaultURL: URL {
        let url = AppPaths.dataFolder.appendingPathComponent("progress.json")
        // Earlier builds saved straight into Application Support. On iOS that folder belongs to
        // this app alone, so bring the old file along; on the (unsandboxed) Mac it could be
        // another build's, so it is left alone there.
        let fm = FileManager.default
        let legacy = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("progress.json")
        if !ProcessInfo.processInfo.isMacCatalystApp, !fm.fileExists(atPath: url.path),
           fm.fileExists(atPath: legacy.path) {
            try? fm.copyItem(at: legacy, to: url)
        }
        return url
    }

    /// Pass `nil` for an in-memory store (tests, previews).
    init(url: URL? = ProgressStore.defaultURL) {
        self.url = url
        if let url, let raw = try? Data(contentsOf: url),
           let saved = try? Self.decoder.decode(ProgressData.self, from: raw) {
            data = saved
        } else {
            data = ProgressData()
        }
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    func mutate(_ body: (inout ProgressData) -> Void) {
        body(&data)
        save()
    }

    private func save() {
        guard let url, let raw = try? Self.encoder.encode(data) else { return }
        try? raw.write(to: url, options: .atomic)
    }

    // MARK: - Recording

    func record(_ q: Question, correct: Bool, assisted: Bool = false, now: Date = .now) {
        mutate { d in
            var s = d.questions[q.id] ?? QuestionStat()
            let priorAttempts = s.attempts
            let next = Leitner.next(box: s.box, correct: correct && !assisted, firstAttempt: s.attempts == 0, now: now)
            s.attempts += 1
            s.independentAttempts = (s.independentAttempts ?? priorAttempts) + (assisted ? 0 : 1)
            s.assistedAttempts = (s.assistedAttempts ?? 0) + (assisted ? 1 : 0)
            if correct && !assisted { s.correct += 1 }
            s.box = next.box
            s.due = next.due
            s.lastAnswered = now
            s.lastCorrect = correct
            s.lastAssisted = assisted
            d.questions[q.id] = s

            var day = d.days[DayKey.key(for: now)] ?? DayLog()
            day.answered += 1
            if correct && !assisted { day.correct += 1 }
            d.days[DayKey.key(for: now)] = day

            guard !q.isGenerated else { return }
            var t = d.topics[q.topicID] ?? TopicStat()
            if let queue = d.placementQueue, let i = queue.firstIndex(of: q.id) {
                d.placementQueue?.remove(at: i)
                t.placement.append(correct && !assisted)
                let prefix = q.topicID + "-q"
                let topicDone = !(d.placementQueue ?? []).contains { $0.hasPrefix(prefix) }
                if topicDone {
                    t.level = max(t.level, Self.placementLevel(t.placement))
                    t.recent = []
                }
            } else if !assisted && !q.isCheck {
                t.recent = Array((t.recent + [correct]).suffix(5))
                if t.level < 3, Self.shouldPromote(t.recent) {
                    t.level += 1
                    t.recent = []
                } else if t.level > 1, Self.shouldDemote(t.recent) {
                    t.level -= 1
                    t.recent = []
                }
            }
            d.topics[q.topicID] = t
        }
    }

    /// Two placement answers are thin evidence: getting both right starts the topic at
    /// level 2, anything less at level 1. Level 3 has to be earned in practice.
    static func placementLevel(_ results: [Bool]) -> Int {
        let right = results.filter { $0 }.count
        return right == results.count && right >= 2 ? 2 : 1
    }

    /// At most one right out of the last five: the level is too high.
    static func shouldDemote(_ recent: [Bool]) -> Bool {
        recent.count >= 5 && recent.suffix(5).filter { $0 }.count <= 1
    }

    /// Three in a row, or four of the last five.
    static func shouldPromote(_ recent: [Bool]) -> Bool {
        if recent.count >= 3, recent.suffix(3).allSatisfy({ $0 }) { return true }
        return recent.count >= 5 && recent.suffix(5).filter { $0 }.count >= 4
    }

    func finishSpurt(newCards: Int = 0, smart: Bool = false, seconds: Double = 0, now: Date = .now) {
        mutate { d in
            let key = DayKey.key(for: now)
            var day = d.days[key] ?? DayLog()
            day.spurts += 1
            if smart {
                day.smartSpurts = (day.smartSpurts ?? 0) + 1
                day.smartCards = (day.smartCards ?? 0) + newCards
            }
            day.studySeconds = (day.studySeconds ?? 0) + max(0, seconds)
            d.days[key] = day
            d.savedSession = nil
        }
    }

    func recordDifficulty(_ id: String, reason: String) {
        mutate { $0.questions[id]?.difficultyReason = reason }
    }

    func markCardRead(_ topicID: String, _ index: Int) {
        guard data.topics[topicID]?.cardsRead.contains(index) != true else { return }
        mutate { $0.topics[topicID, default: TopicStat()].cardsRead.insert(index) }
    }

    func setCardRead(_ topicID: String, _ index: Int, _ read: Bool) {
        mutate { d in
            if read {
                d.topics[topicID, default: TopicStat()].cardsRead.insert(index)
            } else {
                d.topics[topicID, default: TopicStat()].cardsRead.remove(index)
            }
        }
    }

    /// "I know this topic": its questions are asked without reading the cards first.
    func setSkipReading(_ topicID: String, _ skip: Bool) {
        mutate { $0.topics[topicID, default: TopicStat()].skipReading = skip }
    }

    func recordRecall(_ id: String, grade: RecallGrade, now: Date = .now) {
        mutate { d in
            var s = d.recall[id] ?? RecallStat(grade: grade)
            s.grade = grade
            s.count += 1
            s.last = now
            switch grade {
            case .gotIt: s.box = min(Leitner.maxBox, max(1, s.box + 1))
            case .shaky: s.box = 1
            case .missed: s.box = 0
            }
            let days = grade == .missed ? 0.25 : Leitner.intervalDays[s.box]
            s.due = now.addingTimeInterval(days * 86_400)
            d.recall[id] = s
        }
    }

    func toggleDesk(_ problemID: String) {
        mutate { d in
            if d.deskList.contains(problemID) { d.deskList.remove(problemID) } else { d.deskList.insert(problemID) }
        }
    }

    func startPlacement(queue: [String]) {
        mutate { d in
            d.placementQueue = queue
            d.placementTotal = queue.count
        }
    }

    func reset() {
        let settings = data.settings
        mutate { d in
            d = ProgressData()
            d.settings = settings
        }
    }
}
