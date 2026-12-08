import Foundation

/// Turns the interview date, the plan's priority order and what has been read so far
/// into a daily pace and a forecast of how far that pace gets.
struct Planner {
    let content: ContentStore
    let data: ProgressData
    var now = Date()
    var calendar = Calendar.current

    /// Lesson cards a spurt gets through on average while a lesson is being taught.
    static let cardsPerSpurt = 1.0

    var observedSpurts: Int { data.days.values.reduce(0) { $0 + ($1.smartSpurts ?? 0) } }
    var cardsPerSpurt: Double {
        guard observedSpurts > 0 else { return Self.cardsPerSpurt }
        let cards = data.days.values.reduce(0) { $0 + ($1.smartCards ?? 0) }
        return Double(cards) / Double(observedSpurts)
    }
    var paceDescription: String {
        observedSpurts == 0 ? "Initial estimate: one new card per spurt. Your completed spurts will refine it."
            : String(format: "Observed pace: %.1f new cards per spurt across %d spurts, including review-only sessions.", cardsPerSpurt, observedSpurts)
    }

    struct Row: Identifiable {
        let topic: Topic
        let tier: Int
        let why: String
        let cardsTotal: Int
        let cardsLeft: Int
        /// The day this lesson is finished at the chosen pace, or nil if it will not be
        /// reached before the review days.
        let finishBy: Date?
        var id: String { topic.id }
        var done: Bool { cardsLeft == 0 }
    }

    private var insights: Insights { Insights(content: content, data: data) }
    var plan: StudyPlan? { content.plan }
    var isActive: Bool { plan != nil && interviewDate != nil }

    var interviewDate: Date? { data.settings.interviewDate ?? plan?.interviewDate }

    /// Whole days from today to the interview day: 0 on the day itself.
    var daysLeft: Int? {
        guard let interviewDate else { return nil }
        let from = calendar.startOfDay(for: now)
        let to = calendar.startOfDay(for: interviewDate)
        return calendar.dateComponents([.day], from: from, to: to).day
    }

    var reviewDays: Int { plan?.reviewDays ?? 0 }

    /// Days left for new lessons, counting today: the last `reviewDays` before the
    /// interview are kept for review.
    var learningDaysLeft: Int { max(0, (daysLeft ?? 0) - reviewDays) }

    /// True in the last days before the interview: review what was learned, start nothing new.
    var inReview: Bool {
        guard let daysLeft else { return false }
        return daysLeft >= 0 && daysLeft <= reviewDays
    }

    var interviewPassed: Bool { (daysLeft ?? 0) < 0 }

    /// Topics in study order: the plan's order when it is followed, else curriculum order.
    var topicOrder: [Topic] {
        guard data.settings.followPlan, let plan else { return content.orderedTopics }
        let planned = plan.order.compactMap { content.topic($0.id) }
        let listed = Set(planned.map(\.id))
        return planned + content.orderedTopics.filter { !listed.contains($0.id) }
    }

    func cardsLeft(_ topic: Topic) -> Int { max(0, topic.cards.count - insights.readThrough(topic)) }

    /// Cards still unread in the plan's tiers up to `tier`.
    func cardsLeft(throughTier tier: Int) -> Int {
        guard let plan else { return 0 }
        return plan.order.filter { $0.tier <= tier }.compactMap { content.topic($0.id) }.map(cardsLeft).reduce(0, +)
    }

    /// Spurts a day needed to finish the must-know tier before the review days.
    var spurtsNeededPerDay: Int? {
        guard isActive, learningDaysLeft > 0, cardsPerSpurt > 0 else { return nil }
        let cards = Double(cardsLeft(throughTier: 1))
        return Int((cards / cardsPerSpurt / Double(learningDaysLeft)).rounded(.up))
    }

    var spurtsToday: Int { data.days[DayKey.key(for: now, calendar: calendar)]?.spurts ?? 0 }
    var spurtsTarget: Int { data.settings.dailySpurts }

    /// The plan with a finish day for each lesson at the chosen pace. Today counts in
    /// full only for the spurts still to do.
    var rows: [Row] {
        guard let plan else { return [] }
        let perDay = Double(spurtsTarget) * cardsPerSpurt
        let today = calendar.startOfDay(for: now)
        // Card capacity of each learning day, today first.
        var capacity: [Double] = (0..<learningDaysLeft).map { _ in perDay }
        if !capacity.isEmpty {
            capacity[0] = Double(max(0, spurtsTarget - spurtsToday)) * cardsPerSpurt
        }
        var day = 0
        var out: [Row] = []
        for entry in plan.order {
            guard let topic = content.topic(entry.id) else { continue }
            let left = cardsLeft(topic)
            var need = Double(left)
            var lastUsedDay = day
            while need > 0, day < capacity.count {
                let used = min(need, capacity[day])
                if used > 0 { lastUsedDay = day }
                need -= used
                capacity[day] -= used
                if capacity[day] <= 0 { day += 1 }
            }
            let reached = need <= 0
            let finishDay = min(lastUsedDay, max(0, capacity.count - 1))
            let finish = reached && left > 0 ? calendar.date(byAdding: .day, value: finishDay, to: today) : nil
            out.append(Row(topic: topic, tier: entry.tier, why: entry.why, cardsTotal: topic.cards.count,
                           cardsLeft: left, finishBy: left == 0 ? today : finish))
        }
        return out
    }

    /// Must-know lessons the chosen pace does not reach before the review days.
    var mustKnowMissed: [Row] { rows.filter { $0.tier == 1 && !$0.done && $0.finishBy == nil } }
}
