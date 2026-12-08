import SwiftUI

/// The home screen: one button to start a short spurt, plus what to fix next.
struct TodayView: View {
    @Environment(AppModel.self) private var app
    @State private var showSettings = false

    var body: some View {
        let insights = app.insights
        let today = insights.today()
        var builder = SessionBuilder(content: app.content, data: app.progress.data)
        let focus = builder.focusTopic()
        let due = insights.dueCount()
        let count = app.progress.data.sessionMinutes == 1 ? 1 : (app.progress.data.sessionMinutes == 3 ? 2 : 4)
        let plan = builder.plan(.smart, size: count)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if app.canResume {
                    Button { app.resume() } label: {
                        Label("Resume unfinished spurt", systemImage: "playpause.fill")
                            .font(.headline).frame(maxWidth: .infinity).padding(8)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("resumeSpurt")
                }
                Picker("Time available", selection: Binding(
                    get: { app.progress.data.sessionMinutes },
                    set: { minutes in app.progress.mutate { $0.sessionMinutes = minutes } })) {
                    Text("1 min").tag(1)
                    Text("3 min").tag(3)
                    Text("5 min").tag(5)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("sessionBudget")
                startCard(focus: focus, due: due, plan: plan)
                if let basics = app.content.topic("csharp-basics") {
                    Button { app.start(.topic(basics.id), size: 2) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Label("Rebuild C# fluency", systemImage: "curlybraces")
                                .font(.headline)
                            Text("Small steps: dictionaries, out, lambdas, CompareTo and sorting.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity, alignment: .leading).card()
                    }.buttonStyle(.plain).accessibilityIdentifier("csharpRefresher")
                }
                statsRow(insights: insights, today: today)
                planCard(Planner(content: app.content, data: app.progress.data))
                ReviewSheetsRow()
                if !insights.placementDone { placementCard(insights) }
                if let focus { upNext(focus, insights) }
                weakAreas(insights)
                if !app.content.loadErrors.isEmpty {
                    Text("Content problems: " + app.content.loadErrors.joined(separator: "; "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(16)
        }
        .background(Theme.page)
        .navigationTitle("Today")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showSettings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
    }

    private func statsRow(insights: Insights, today: DayLog) -> some View {
        HStack(spacing: 10) {
            stat("\(insights.streak())", "day streak", "flame.fill", .orange)
            stat("\(today.spurts)", "spurts today", "bolt.fill", Theme.accent)
            stat("\(today.answered)", "answered", "checkmark.circle.fill", Theme.good)
        }
    }

    private func stat(_ value: String, _ label: String, _ symbol: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol).foregroundStyle(color).font(.subheadline)
            Text(value).font(.system(.title2, design: .rounded).weight(.bold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .card(padding: 12)
    }

    private func startCard(focus: Topic?, due: Int, plan: [PlannedStep]) -> some View {
        let cards = plan.compactMap(\.card)
        let questions = plan.count - cards.count
        // About 25 seconds a question and a minute and a half a card.
        let reading = cards.reduce(0.0) { total, card in
            guard let topic = app.content.topic(card.topicID) else { return total }
            return total + card.estimatedMinutes(in: topic)
        }
        let minutes = max(1, Int((Double(questions) * 0.6 + reading).rounded(.up)))
        let contents = cards.isEmpty
            ? "\(questions) questions"
            : "\(cards.count) lesson card\(cards.count == 1 ? "" : "s") + \(questions) question\(questions == 1 ? "" : "s")"
        let nextCard = cards.first
        let cardTopic = nextCard.flatMap { app.content.topic($0.topicID) }
        return Button {
            app.start(.smart)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Start a spurt").font(.title2.weight(.bold))
                        Text("\(contents) · about \(minutes) min")
                            .font(.subheadline).opacity(0.85)
                    }
                    Spacer()
                    Image(systemName: "play.circle.fill").font(.system(size: 46))
                }
                FlowLayout(spacing: 6) {
                    if due > 0 { chip("\(due) due for review") }
                    if let nextCard, let cardTopic {
                        chip("Learn: \(cardTopic.title), card \(nextCard.index + 1) of \(cardTopic.cards.count)")
                    } else if let focus {
                        chip("Focus: \(focus.title)")
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [Theme.accent, Theme.accent.opacity(0.75)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("startSpurt")
    }

    /// Countdown to the interview, today's spurts against the target, and whether the
    /// chosen pace finishes the must-know list in time.
    @ViewBuilder private func planCard(_ planner: Planner) -> some View {
        if planner.isActive, let days = planner.daysLeft, let date = planner.interviewDate, days >= 0 {
            NavigationLink {
                PlanView()
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(Self.countdown(days)).font(.headline)
                        Spacer()
                        Text(date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    let done = planner.spurtsToday, target = planner.spurtsTarget
                    ProgressView(value: Double(min(done, target)), total: Double(max(1, target)))
                        .tint(done >= target ? Theme.good : Theme.accent)
                    Text("Today: \(done) of \(target) spurts")
                        .font(.subheadline.weight(.semibold))
                    Text(Self.paceLine(planner))
                        .font(.footnote).foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Text("See the plan").font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent)
                        Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Theme.accent)
                    }
                }
                .card()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("planCard")
        }
    }

    static func countdown(_ days: Int) -> String {
        switch days {
        case 0: "Your interview is today"
        case 1: "Your interview is tomorrow"
        default: "\(days) days to your interview"
        }
    }

    static func paceLine(_ planner: Planner) -> String {
        if planner.daysLeft == 0 {
            return "Nothing new today. Skim the review sheets for the topics you know best, then stop."
        }
        if planner.inReview {
            return "Review days: no new lessons. Spurts now go over what you have learned; use the review sheets, your mistakes and the recall drill."
        }
        let left = planner.cardsLeft(throughTier: 1)
        if left > 0 && planner.cardsPerSpurt == 0 {
            return "Recent spurts have been review-only. Read a new card to establish a completion forecast."
        }
        guard let needed = planner.spurtsNeededPerDay, left > 0 else {
            return "The must-know list is finished. Spurts now move on to the next tier and keep reviewing."
        }
        let missed = planner.mustKnowMissed.count
        if missed == 0 {
            return "On pace: the must-know list needs \(needed) spurts a day and you are aiming for \(planner.spurtsTarget)."
        }
        return "Behind: the must-know list needs \(needed) spurts a day. At \(planner.spurtsTarget) a day, \(missed) of its lessons will not be reached."
    }

    private func chip(_ text: String) -> some View {
        Text(text).font(.caption.weight(.semibold)).lineLimit(1)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(.white.opacity(0.2), in: Capsule())
    }

    private func placementCard(_ insights: Insights) -> some View {
        Button {
            app.startPlacement()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "scope").font(.title2).foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(insights.placementStarted ? "Continue placement check" : "Already know some of this?")
                        .font(.headline)
                    Text(insights.placementStarted
                         ? "\(insights.placementAnswered) of \(app.progress.data.placementTotal) done"
                         : "Optional. Two questions per topic. Topics you get right start at a harder level.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                    if insights.placementStarted {
                        ProgressView(value: Double(insights.placementAnswered),
                                     total: Double(max(1, app.progress.data.placementTotal)))
                            .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    private func upNext(_ topic: Topic, _ insights: Insights) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: insights.isStarted(topic) ? "Keep building" : "Up next", symbol: "book")
            NavigationLink {
                TopicDetailView(topic: topic)
            } label: {
                TopicRow(topic: topic).card(padding: 14)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private func weakAreas(_ insights: Insights) -> some View {
        let areas = insights.weakAreas()
        if !areas.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Weakest spots", symbol: "wrench.adjustable")
                ForEach(areas) { area in
                    HStack(spacing: 12) {
                        MasteryRing(value: area.mastery)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(area.topic.title).font(.subheadline.weight(.semibold))
                            Label(area.skill.title, systemImage: area.skill.symbol)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Fix this") {
                            app.start(.focus(topic: area.topic.id, skill: area.skill))
                        }
                        .buttonStyle(.bordered)
                        .font(.subheadline.weight(.semibold))
                    }
                    .card(padding: 14)
                }
            }
        }
    }
}

struct TopicRow: View {
    @Environment(AppModel.self) private var app
    let topic: Topic

    var body: some View {
        let insights = app.insights
        HStack(spacing: 12) {
            MasteryRing(value: insights.mastery(topic))
            VStack(alignment: .leading, spacing: 3) {
                Text(topic.title).font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                Text(topic.tagline.replacingOccurrences(of: "`", with: "").replacingOccurrences(of: "**", with: ""))
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(2).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            LevelBadge(level: insights.level(topic.id))
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
    }
}
