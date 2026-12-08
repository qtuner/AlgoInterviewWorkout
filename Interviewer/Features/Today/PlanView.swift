import SwiftUI

/// The interview plan: every lesson in priority order, with the day the chosen pace
/// reaches it, and a control for that pace.
struct PlanView: View {
    @Environment(AppModel.self) private var app

    private static let tiers: [(tier: Int, title: String, note: String)] = [
        (1, "Must know", "Foundations and core practice priorities; your recruiter can confirm the round format."),
        (2, "Next, if time allows", "Useful and fairly common; start these once the list above is done."),
        (3, "Only if everything else is done", "Narrower patterns."),
    ]

    var body: some View {
        let planner = Planner(content: app.content, data: app.progress.data)
        let rows = planner.rows
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                summary(planner)
                ReviewSheetsRow()
                ForEach(Self.tiers, id: \.tier) { tier in
                    let mine = rows.filter { $0.tier == tier.tier }
                    if !mine.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tier.title).font(.title3.weight(.bold))
                                Text(tier.note).font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 4)
                            ForEach(mine) { row in
                                NavigationLink {
                                    TopicDetailView(topic: row.topic)
                                } label: {
                                    rowView(row, planner: planner)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Theme.page)
        .navigationTitle("Interview plan")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func summary(_ planner: Planner) -> some View {
        let settings = app.settings
        return VStack(alignment: .leading, spacing: 12) {
            if let days = planner.daysLeft, let date = planner.interviewDate {
                Text(days >= 0 ? TodayView.countdown(days) : "The interview date has passed").font(.headline)
                Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Stepper(value: Binding(
                get: { settings.dailySpurts },
                set: { value in app.progress.mutate { $0.settings.dailySpurts = value } }),
                    in: AppSettings.dailySpurtsRange) {
                Text("Aim for \(settings.dailySpurts) spurts a day").font(.subheadline.weight(.semibold))
            }
            .accessibilityIdentifier("dailySpurts")
            Text(TodayView.paceLine(planner))
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(planner.paceDescription + " Lesson completion is reading coverage, not a measure of coding ability. Skipped lessons are excluded from the forecast.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private func rowView(_ row: Planner.Row, planner: Planner) -> some View {
        let read = row.cardsTotal - row.cardsLeft
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(row.topic.title).font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                Text(row.why).font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                ProgressView(value: Double(read), total: Double(max(1, row.cardsTotal)))
                    .tint(row.done ? Theme.good : Theme.accent)
                    .padding(.top, 2)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                status(row, planner: planner)
                Text("\(read)/\(row.cardsTotal) cards").font(.caption2).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .card(padding: 14)
    }

    @ViewBuilder private func status(_ row: Planner.Row, planner: Planner) -> some View {
        if row.done {
            Label("Done", systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.semibold)).foregroundStyle(Theme.good)
        } else if let day = row.finishBy {
            Text("by \(day.formatted(.dateTime.weekday(.abbreviated).day()))")
                .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
        } else {
            Text(planner.inReview ? "not started" : "not reached")
                .font(.caption.weight(.semibold)).foregroundStyle(row.tier == 1 ? Theme.bad : Color.secondary)
        }
    }
}
