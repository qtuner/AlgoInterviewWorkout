import Foundation

struct WeakArea: Identifiable, Hashable {
    let topic: Topic
    let skill: Skill
    let mastery: Double
    var id: String { topic.id + "|" + skill.rawValue }
}

/// Read-only analysis of progress against the curriculum.
struct Insights {
    let content: ContentStore
    let data: ProgressData

    static func weight(_ difficulty: Int) -> Double {
        switch difficulty {
        case 1: 1
        case 2: 1.5
        default: 2
        }
    }

    /// Difficulty-weighted share of questions whose latest answer was right.
    /// Unanswered and assisted questions do not count as independently demonstrated.
    func mastery(of questions: [Question]) -> Double {
        var total = 0.0, right = 0.0
        for q in questions {
            let w = Self.weight(q.difficulty)
            total += w
            if let s = data.questions[q.id], s.attempts > 0 {
                if s.lastCorrect && s.lastAssisted != true { right += w }
            }
        }
        let denominator = total
        return denominator > 0 ? min(1, right / denominator) : 0
    }

    func mastery(_ topic: Topic) -> Double { mastery(of: topic.questions) }

    func mastery(_ topic: Topic, _ skill: Skill) -> Double {
        mastery(of: topic.questions.filter { $0.skill == skill })
    }

    func mastery(_ skill: Skill) -> Double {
        mastery(of: content.allQuestions.filter { $0.skill == skill })
    }

    var readiness: Double {
        let topics = content.orderedTopics
        guard !topics.isEmpty else { return 0 }
        return topics.map(mastery).reduce(0, +) / Double(topics.count)
    }

    func attempted(_ topic: Topic) -> Int {
        topic.questions.filter { (data.questions[$0.id]?.attempts ?? 0) > 0 }.count
    }

    /// A topic is started once a question has been answered or a lesson card read.
    func isStarted(_ topic: Topic) -> Bool {
        if attempted(topic) > 0 { return true }
        guard let stat = data.topics[topic.id] else { return false }
        return !stat.cardsRead.isEmpty || stat.skipReading
    }

    // MARK: - Lesson cards

    func skipsReading(_ topicID: String) -> Bool { data.topics[topicID]?.skipReading == true }

    /// Cards read in order from the first (every card counts when reading is skipped).
    func readThrough(_ topic: Topic) -> Int {
        skipsReading(topic.id) ? topic.cards.count : (data.topics[topic.id]?.readThrough ?? 0)
    }

    func isCardRead(_ card: LessonCard) -> Bool {
        skipsReading(card.topicID) || data.topics[card.topicID]?.cardsRead.contains(card.index) == true
    }

    /// The next card to teach, or nil when the lesson is finished or skipped.
    func nextCard(_ topic: Topic) -> LessonCard? {
        let read = readThrough(topic)
        let cards = topic.cards
        return read < cards.count ? cards[read] : nil
    }

    /// Whether a question may be asked: it has been asked before, it needs no reading,
    /// or every card up to the one that teaches it has been read.
    func isUnlocked(_ q: Question) -> Bool {
        if (data.questions[q.id]?.attempts ?? 0) > 0 { return true }
        guard let after = q.after, !q.isGenerated else { return true }
        guard let topic = content.topic(q.topicID) else { return true }
        return after < readThrough(topic)
    }

    func level(_ topicID: String) -> Int { data.topics[topicID]?.level ?? 1 }

    /// The weakest (topic, skill) pairs among topics the learner has started,
    /// requiring at least two attempts so one slip doesn't flag an area.
    func weakAreas(limit: Int = 3) -> [WeakArea] {
        var areas: [WeakArea] = []
        for topic in content.orderedTopics where attempted(topic) > 0 {
            for skill in Skill.allCases {
                let qs = topic.questions.filter { $0.skill == skill }
                let tried = qs.filter { (data.questions[$0.id]?.attempts ?? 0) > 0 }
                guard tried.count >= 2 else { continue }
                let wrong = tried.filter { data.questions[$0.id]?.lastCorrect == false }.count
                guard wrong > 0 else { continue }
                areas.append(WeakArea(topic: topic, skill: skill, mastery: mastery(of: qs)))
            }
        }
        return Array(areas.sorted { $0.mastery < $1.mastery }.prefix(limit))
    }

    var mistakes: [Question] {
        content.allQuestions
            .filter { q in
                guard let s = data.questions[q.id] else { return false }
                return s.attempts > 0 && !s.lastCorrect
            }
            .sorted { (data.questions[$0.id]?.lastAnswered ?? .distantPast) > (data.questions[$1.id]?.lastAnswered ?? .distantPast) }
    }

    func dueCount(now: Date = .now) -> Int {
        content.allQuestions.filter { q in
            guard let s = data.questions[q.id] else { return false }
            return s.attempts > 0 && s.due <= now
        }.count
    }

    var totalAnswered: Int { data.days.values.reduce(0) { $0 + $1.answered } }
    var totalCorrect: Int { data.days.values.reduce(0) { $0 + $1.correct } }

    func today(now: Date = .now) -> DayLog { data.days[DayKey.key(for: now)] ?? DayLog() }

    /// Consecutive days with at least one answer, ending today or yesterday.
    func streak(now: Date = .now, calendar: Calendar = .current) -> Int {
        var day = calendar.startOfDay(for: now)
        func active(_ d: Date) -> Bool { (data.days[DayKey.key(for: d, calendar: calendar)]?.answered ?? 0) > 0 }
        if !active(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day), active(yesterday) else { return 0 }
            day = yesterday
        }
        var count = 0
        while active(day) {
            count += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return count
    }

    // MARK: - Placement

    var placementStarted: Bool { data.placementQueue != nil }
    var placementDone: Bool { data.placementQueue?.isEmpty == true }
    var placementAnswered: Int { data.placementTotal - (data.placementQueue?.count ?? 0) }

    // MARK: - Recall

    /// Recall items (topic templates and worked solutions) for started topics that are
    /// due or never attempted, due ones first.
    func recallQueue(now: Date = .now) -> [RecallItem] {
        var due: [RecallItem] = [], fresh: [RecallItem] = []
        for topic in content.orderedTopics where isStarted(topic) {
            for item in RecallItem.items(for: topic) {
                // Only recall a template or solution once its own card has been read.
                let card = topic.cards.first { card in
                    if item.isTemplate { return card.kind == .template }
                    if case .problem(let i) = card.kind { return topic.problems[i].id == String(item.id.dropFirst(8)) }
                    return false
                }
                guard let card, isCardRead(card) else { continue }
                if let s = data.recall[item.id] {
                    if s.due <= now { due.append(item) }
                } else {
                    fresh.append(item)
                }
            }
        }
        due.sort { (data.recall[$0.id]?.due ?? .distantPast) < (data.recall[$1.id]?.due ?? .distantPast) }
        // Templates before worked solutions for material never recalled.
        fresh.sort { ($0.isTemplate ? 0 : 1) < ($1.isTemplate ? 0 : 1) }
        return due + fresh
    }
}

/// Something the learner reproduces from memory line by line.
struct RecallItem: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let prompt: String
    let code: String
    let topicID: String
    let isTemplate: Bool

    static func template(_ topic: Topic) -> RecallItem {
        RecallItem(id: "template:" + topic.id, title: topic.title, subtitle: "Template",
                   prompt: "Reproduce the \(topic.title) template from memory.",
                   code: topic.lesson.template, topicID: topic.id, isTemplate: true)
    }

    static func solution(_ problem: Problem, in topic: Topic) -> RecallItem {
        RecallItem(id: "problem:" + problem.id, title: problem.title, subtitle: topic.title,
                   prompt: problem.prompt, code: problem.code, topicID: topic.id, isTemplate: false)
    }

    static func items(for topic: Topic) -> [RecallItem] {
        [template(topic)] + topic.problems.map { solution($0, in: topic) }
    }
}
