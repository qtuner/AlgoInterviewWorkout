import Foundation

enum SessionMode: Hashable, Codable {
    case smart
    case placement
    case topic(String)
    case focus(topic: String, skill: Skill)
    case skill(Skill)
    case kinds([QuestionKind], title: String)
    case mistakes
    case custom([Question], title: String)

    func title(in content: ContentStore) -> String {
        switch self {
        case .smart: "Spurt"
        case .placement: "Placement check"
        case .topic(let id): content.topic(id)?.title ?? "Topic"
        case .focus(let id, let skill): "\(skill.title): \(content.topic(id)?.title ?? "")"
        case .skill(let skill): skill == .recognize ? "Which algorithm?" : skill.title
        case .kinds(_, let title): title
        case .mistakes: "Mistakes"
        case .custom(_, let title): title
        }
    }
}

/// Deterministic generator so session composition can be tested.
struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// One step of a spurt as planned: read a lesson card, or answer a question.
enum PlannedStep: Hashable {
    case card(LessonCard)
    case question(Question)

    var question: Question? {
        if case .question(let q) = self { return q }
        return nil
    }

    var card: LessonCard? {
        if case .card(let c) = self { return c }
        return nil
    }
}

/// Chooses the steps for one spurt. New material is taught before it is tested: a
/// question is only asked once the lesson card that teaches it has been read, so a
/// spurt on unread material opens with the next card and then asks about it.
struct SessionBuilder {
    let content: ContentStore
    let data: ProgressData
    var now = Date()
    var rng = SeededRNG(seed: UInt64.random(in: 0...UInt64.max))

    private var insights: Insights { Insights(content: content, data: data) }
    private var planner: Planner { Planner(content: content, data: data, now: now) }

    // MARK: - Question state

    private func stat(_ q: Question) -> QuestionStat? {
        guard let s = data.questions[q.id], s.attempts > 0 else { return nil }
        return s
    }

    private func isSeen(_ q: Question) -> Bool { stat(q) != nil }
    private func isDue(_ q: Question) -> Bool { stat(q).map { $0.due <= now } ?? false }
    private func isMissed(_ q: Question) -> Bool { stat(q).map { !$0.lastCorrect } ?? false }
    private func isEligible(_ q: Question) -> Bool { q.difficulty <= insights.level(q.topicID) }
    private func isUnlocked(_ q: Question) -> Bool { insights.isUnlocked(q) }

    /// Due questions, missed ones first, then longest overdue.
    private func dueSorted(_ qs: [Question]) -> [Question] {
        qs.filter(isDue).sorted { a, b in
            let (sa, sb) = (stat(a)!, stat(b)!)
            if sa.lastCorrect != sb.lastCorrect { return !sa.lastCorrect }
            return sa.due < sb.due
        }
    }

    /// Unseen questions of a topic in teaching order: within the unlocked level first,
    /// rotating across skills (weakest skill first) so a spurt isn't five of one kind.
    func newQuestions(in topic: Topic) -> [Question] {
        let unseen = topic.questions.filter { !isSeen($0) }
        let eligible = unseen.filter(isEligible)
        let locked = unseen.filter { !isEligible($0) }.sorted { ($0.difficulty, $0.id) < ($1.difficulty, $1.id) }
        let bySkill = Dictionary(grouping: eligible, by: \.skill)
        let skills = bySkill.keys.sorted { a, b in
            let (ma, mb) = (insights.mastery(topic, a), insights.mastery(topic, b))
            return ma != mb ? ma < mb : a.rawValue < b.rawValue
        }
        var queues = skills.map { skill in
            bySkill[skill]!.sorted { ($0.difficulty, $0.id) < ($1.difficulty, $1.id) }
        }
        var out: [Question] = []
        while queues.contains(where: { !$0.isEmpty }) {
            for i in queues.indices where !queues[i].isEmpty {
                out.append(queues[i].removeFirst())
            }
        }
        return out + locked
    }

    /// Whether a topic still has lesson cards to teach: some unseen question waits on a
    /// card that has not been read.
    func lessonPending(_ topic: Topic) -> Bool {
        guard !insights.skipsReading(topic.id) else { return false }
        let read = insights.readThrough(topic)
        return topic.questions.contains { !isSeen($0) && ($0.after ?? -1) >= read }
    }

    /// The topic new material is drawn from. A lesson that is part-read is finished
    /// before another is started; otherwise the first unread lesson in curriculum order;
    /// and once every lesson is read, the weakest topic that still has unseen questions.
    func focusTopic() -> Topic? {
        // The interview plan's priority order when there is one, else curriculum order.
        let ordered = planner.topicOrder
        let pending = ordered.filter(lessonPending)
        let inProgress = pending.filter { insights.readThrough($0) > 0 }
        if !inProgress.isEmpty {
            func lastActive(_ t: Topic) -> Date {
                t.questions.compactMap { stat($0)?.lastAnswered }.max() ?? .distantPast
            }
            // Most recently practised first; curriculum order breaks ties.
            return inProgress.enumerated().max { a, b in
                let (da, db) = (lastActive(a.element), lastActive(b.element))
                return da != db ? da < db : a.offset > b.offset
            }?.element
        }
        if let next = pending.first { return next }
        let hasNew: (Topic) -> Bool = { t in t.questions.contains { !self.isSeen($0) } }
        let started = ordered.filter { insights.isStarted($0) && hasNew($0) }
        let weakest = started.min { insights.mastery($0) < insights.mastery($1) }
        let nextNew = ordered.first { !insights.isStarted($0) }
        if let weakest, insights.mastery(weakest) < 0.6 { return weakest }
        return nextNew ?? weakest
    }

    // MARK: - Teaching

    /// At most this many lesson cards in one spurt.
    static let maxCardsPerSpurt = 1

    /// New material from one topic, up to `want` questions. Questions already unlocked
    /// by cards read earlier come as they are. When those run short the next lesson
    /// card is added, followed by one or two questions written for that card.
    func guided(_ topic: Topic, want: Int, used: Set<String> = []) -> [PlannedStep] {
        guard want > 0 else { return [] }
        let cards = topic.cards
        var read = insights.readThrough(topic)
        let fresh = newQuestions(in: topic).filter { !used.contains($0.id) && isUnlocked($0) }
        let ready = Array(fresh.filter(isEligible).prefix(want))
        var need = want - ready.count
        var taught: [PlannedStep] = []
        var taken = Set(ready.map(\.id))
        var cardsAdded = 0
        let unseen = topic.questions.filter { !isSeen($0) && !used.contains($0.id) }
        while need > 0, cardsAdded < Self.maxCardsPerSpurt, read < cards.count {
            let card = cards[read]
            taught.append(.card(card))
            // The card's own questions, easiest first. They are the check that the card
            // landed, so the topic's level does not hold back the easy and medium ones;
            // the hardest wait for the level to rise.
            let level = insights.level(topic.id)
            let own = unseen.filter { $0.after == card.index && !taken.contains($0.id) && $0.difficulty <= max(2, level) }
                .sorted { ($0.difficulty, $0.isCheck ? 0 : 1, $0.id) < ($1.difficulty, $1.isCheck ? 0 : 1, $1.id) }
                .prefix(min(2, need))
            taught += own.map(PlannedStep.question)
            taken.formUnion(own.map(\.id))
            need -= own.count
            cardsAdded += 1
            read += 1
        }
        var rest = ready
        if need > 0, read >= cards.count {
            // Lesson finished and little left at this level: reach for harder ones.
            rest += fresh.filter { !taken.contains($0.id) }.prefix(need)
        }
        return taught + rest.map(PlannedStep.question)
    }

    // MARK: - Building

    /// The questions of a planned spurt, without its lesson cards.
    mutating func build(_ mode: SessionMode, size: Int) -> [Question] {
        plan(mode, size: size).compactMap(\.question)
    }

    mutating func plan(_ mode: SessionMode, size: Int) -> [PlannedStep] {
        let size = max(1, size)
        var picked: [Question] = []
        var used = Set<String>()
        // Card-led steps that open the spurt; their questions count towards `size`.
        var lead: [PlannedStep] = []
        var leadCount = 0

        func add(_ qs: [Question], upTo limit: Int, perTopic: Int? = nil) {
            var counts: [String: Int] = [:]
            for q in picked { counts[q.topicID, default: 0] += 1 }
            var added = 0
            for q in qs where added < limit && picked.count + leadCount < size && !used.contains(q.id) {
                if let perTopic, counts[q.topicID, default: 0] >= perTopic { continue }
                picked.append(q)
                used.insert(q.id)
                counts[q.topicID, default: 0] += 1
                added += 1
            }
        }

        func teach(_ topic: Topic) {
            lead = guided(topic, want: size - picked.count, used: used)
            let questions = lead.compactMap(\.question)
            leadCount = questions.count
            used.formUnion(questions.map(\.id))
        }

        /// Unseen questions of a topic that its cards read so far have unlocked.
        func unlockedNew(_ topic: Topic) -> [Question] { newQuestions(in: topic).filter(isUnlocked) }

        let all = content.allQuestions
        let ordered = content.orderedTopics
        let started = ordered.filter { insights.isStarted($0) }

        switch mode {
        case .custom(let qs, _):
            return qs.prefix(size).map(PlannedStep.question)

        case .placement:
            return (data.placementQueue ?? []).prefix(size).compactMap(content.question).map(PlannedStep.question)

        case .mistakes:
            return insights.mistakes.prefix(size).map(PlannedStep.question)

        case .smart:
            // In the last days before the interview nothing new is started: spurts go
            // over what was learned, and only a lesson already under way is continued.
            let reviewing = planner.inReview
            let reviewCap = reviewing ? size : max(1, size * 2 / 5)
            add(dueSorted(all), upTo: reviewCap)
            var focus = focusTopic()
            if reviewing, let topic = focus, insights.readThrough(topic) == 0, lessonPending(topic) {
                focus = nil
            }
            if size >= 4 {
                // One interleaved question from a different started topic, so earlier
                // lessons keep being practised while a new one is taught: a "which
                // algorithm?" if there is one, otherwise anything already taught, taken
                // from the weakest such topic.
                let others = started.filter { $0.id != focus?.id }
                    .sorted { insights.mastery($0) < insights.mastery($1) }
                let taught = others.flatMap { topic in
                    topic.questions.filter { !used.contains($0.id) && !isSeen($0) && isEligible($0) && isUnlocked($0) }
                }
                let recognise = others.flatMap(\.questions).filter { $0.skill == .recognize && !used.contains($0.id) }
                let pool = recognise.filter(isDue) + recognise.filter { !isSeen($0) && isEligible($0) && isUnlocked($0) }
                if let q = pool.randomElement(using: &rng) ?? taught.first { add([q], upTo: 1) }
            }
            if let focus { teach(focus) }
            add(dueSorted(all), upTo: size)
            for topic in started.shuffled(using: &rng) { add(unlockedNew(topic), upTo: 2) }
            for topic in ordered { add(unlockedNew(topic), upTo: size) }
            add(leastRecent(all), upTo: size)
            picked.shuffle(using: &rng)

        case .topic(let id):
            guard let topic = content.topic(id) else { return [] }
            add(dueSorted(topic.questions), upTo: max(1, size * 2 / 5))
            teach(topic)
            add(leastRecent(topic.questions), upTo: size)
            picked.shuffle(using: &rng)

        case .focus(let id, let skill):
            guard let topic = content.topic(id) else { return [] }
            let qs = topic.questions.filter { $0.skill == skill }
            add(qs.filter(isMissed), upTo: size)
            add(unlockedNew(topic).filter { $0.skill == skill }, upTo: size)
            add(leastRecent(qs), upTo: size)
            add(unlockedNew(topic), upTo: size)
            add(leastRecent(topic.questions), upTo: size)

        case .skill(let skill):
            drill(all.filter { $0.skill == skill }, size: size, add: add)
            picked.shuffle(using: &rng)

        case .kinds(let kinds, _):
            drill(all.filter { kinds.contains($0.kind) }, size: size, add: add)
            picked.shuffle(using: &rng)
        }
        return lead + picked.map(PlannedStep.question)
    }

    /// Cross-topic drill: due first, then questions the learner has been taught but not
    /// yet seen, at most two per topic so the drill stays interleaved.
    private mutating func drill(_ pool: [Question], size: Int,
                                add: ([Question], Int, Int?) -> Void) {
        add(dueSorted(pool), max(1, size / 2), 2)
        let unseen = pool.filter { !isSeen($0) && isUnlocked($0) }
        add(unseen.filter(isEligible).shuffled(using: &rng), size, 2)
        add(unseen.filter { $0.difficulty <= 2 }.shuffled(using: &rng), size, 2)
        add(unseen.shuffled(using: &rng), size, nil)
        add(leastRecent(pool), size, 2)
        add(leastRecent(pool), size, nil)
    }

    private func leastRecent(_ qs: [Question]) -> [Question] {
        qs.filter(isSeen).sorted { stat($0)!.lastAnswered < stat($1)!.lastAnswered }
    }

    // MARK: - Placement

    /// Two medium questions per topic: one "which pattern" and one "write it".
    static func placementQueue(for content: ContentStore) -> [String] {
        content.orderedTopics.flatMap { topic -> [String] in
            func pick(_ match: (Question) -> Bool) -> Question? {
                let qs = topic.questions.filter(match)
                return qs.first { $0.difficulty == 2 } ?? qs.first
            }
            let first = pick { $0.skill == .recognize } ?? pick { $0.kind == .choice }
            let second = pick { $0.kind == .cloze && $0.id != first?.id }
                ?? pick { $0.skill != .recognize && $0.id != first?.id }
            return [first, second].compactMap { $0?.id }
        }
    }
}
