import SwiftUI

struct StatsView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let insights = app.insights
        let answered = insights.totalAnswered
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 18) {
                    MasteryRing(value: insights.readiness, size: 96, lineWidth: 10)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Independent quiz coverage").font(.title3.weight(.bold))
                        Text("Unanswered questions and answers with C# help do not count. This is quiz evidence, not interview readiness.")
                            .font(.caption).foregroundStyle(.secondary)
                        Text(answered == 0 ? "No answers yet"
                             : "\(answered) practice answers recorded")
                            .font(.subheadline.weight(.medium))
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 10) {
                    Text("Your practice evidence").font(.headline)
                    let allCards = app.content.orderedTopics.flatMap(\.cards)
                    Text("Lessons: \(allCards.filter(insights.isCardRead).count)/\(allCards.count) cards covered")
                    let independent = app.progress.data.questions.values.reduce(0) { $0 + ($1.independentAttempts ?? $1.attempts) }
                    let assisted = app.progress.data.questions.values.reduce(0) { $0 + ($1.assistedAttempts ?? 0) }
                    let correct = app.progress.data.questions.values.reduce(0) { $0 + $1.correct }
                    Text("Unassisted quiz answers: \(correct)/\(independent) correct")
                    Text("Assisted practice: \(assisted) answers")
                    let recall = app.progress.data.recall.values
                    Text("Recall: \(recall.filter { $0.grade == .gotIt }.count)/\(recall.count) items last rated Got it (self-rated)")
                    Text("Independent coding: \(app.progress.data.solvedProblems.count) problems marked solved and tested (self-reported)")
                }
                .font(.subheadline).frame(maxWidth: .infinity, alignment: .leading).card()

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "By skill", symbol: "square.stack.3d.up")
                    ForEach(Skill.allCases) { skill in
                        bar(skill.title, skill.blurb, insights.mastery(skill)) {
                            app.start(.skill(skill))
                        }
                    }
                }
                .card()

                ForEach(app.content.tracks) { track in
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: track.title, symbol: track.symbol)
                        ForEach(track.topics.compactMap(app.content.topic)) { topic in
                            bar(topic.title,
                                "Level \(insights.level(topic.id)) · \(insights.attempted(topic))/\(topic.questions.count) answered",
                                insights.mastery(topic)) {
                                app.start(.topic(topic.id))
                            }
                        }
                    }
                    .card()
                }

                deskList
            }
            .padding(16)
        }
        .background(Theme.page)
        .navigationTitle("Progress")
    }

    private func bar(_ title: String, _ subtitle: String, _ value: Double, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(title).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(Int((value * 100).rounded()))%")
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(Theme.masteryColor(value))
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule().fill(Theme.masteryColor(value))
                            .frame(width: max(value > 0 ? 6 : 0, geo.size.width * value))
                    }
                }
                .frame(height: 6)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Starts practice")
    }

    @ViewBuilder private var deskList: some View {
        let starred = app.content.allProblems.filter { app.progress.data.deskList.contains($0.problem.id) }
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Desk list", symbol: "star")
            if starred.isEmpty {
                Text("Star a worked problem to keep a list of things to write out at a real keyboard.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(starred, id: \.problem.id) { entry in
                    NavigationLink {
                        ProblemView(problem: entry.problem, topic: entry.topic)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.problem.title).font(.subheadline.weight(.semibold))
                                Text(entry.topic.title).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card()
    }
}
