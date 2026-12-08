import SwiftUI

struct DrillsView: View {
    @Environment(AppModel.self) private var app
    @State private var recall: RecallQueue?
    @State private var explainBack: ExplainBackTarget?
    @State private var noRecall = false
    @State private var review: ReviewStart?

    private struct ReviewStart: Identifiable {
        let id: String
    }

    private struct ExplainBackTarget: Identifiable {
        let problem: Problem
        let topic: Topic
        var id: String { problem.id }
    }

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        let insights = app.insights
        let mistakes = insights.mistakes.count
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Mixed across topics, so you practise choosing, not just doing. Drills only use material whose lesson cards you have read.")
                    .font(.subheadline).foregroundStyle(.secondary)
                LazyVGrid(columns: columns, spacing: 12) {
                    tile("Which algorithm?", "Read a problem, pick the pattern", "scope") {
                        app.start(.skill(.recognize))
                    }
                    tile("Complexity", "Time and space for real problems", "chart.line.uptrend.xyaxis") {
                        app.start(.skill(.complexity))
                    }
                    tile("Code completion", "Fill blanks and order lines", "curlybraces") {
                        app.start(.kinds([.cloze, .order], title: "Code completion"))
                    }
                    tile("Spot the bug", "Tap the broken line", "ladybug") {
                        app.start(.kinds([.bugline], title: "Spot the bug"))
                    }
                    tile("Trace it", "Run code in your head", "eye") {
                        app.start(.skill(.trace))
                    }
                    tile("Pick the solution", "Choose the correct code", "checklist") {
                        app.start(.skill(.implement))
                    }
                    tile("Recall", "Rebuild templates line by line", "brain") {
                        let queue = Array(insights.recallQueue().prefix(3))
                        if queue.isEmpty { noRecall = true } else { recall = RecallQueue(items: queue) }
                    }
                    tile("Review sheets", "Every topic on one screen each", "rectangle.stack") {
                        if let first = ReviewDeckView.startingTopic(app) { review = ReviewStart(id: first.id) }
                    }
                    .accessibilityIdentifier("reviewSheets")
                    tile("Mistakes", mistakes == 0 ? "Nothing to redo" : "\(mistakes) to redo", "arrow.uturn.backward") {
                        app.start(.mistakes)
                    }
                    .disabled(mistakes == 0)
                    .opacity(mistakes == 0 ? 0.5 : 1)
                    if app.hasClaudeKey {
                        tile("Explain it back", "Talk through a problem, Claude grades", "mic") {
                            pickExplainBack(insights)
                        }
                    }
                }
                if !app.hasClaudeKey {
                    Label("Add a Claude API key in Settings (Today tab) to unlock Ask Claude and the Explain it back mock-interviewer drill.",
                          systemImage: "sparkles")
                        .font(.footnote).foregroundStyle(.secondary)
                        .card(padding: 14)
                }
            }
            .padding(16)
        }
        .background(Theme.page)
        .navigationTitle("Drills")
        .fullScreenCover(item: $recall) { RecallView(items: $0.items) }
        .sheet(item: $review) { ReviewDeckView(startAt: $0.id) }
        .sheet(item: $explainBack) { ExplainBackView(problem: $0.problem, topic: $0.topic) }
        .alert("Nothing to recall yet", isPresented: $noRecall) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Read a lesson card or answer a few questions first. Recall draws on topics you have started.")
        }
    }

    private func tile(_ title: String, _ subtitle: String, _ symbol: String,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol)
                    .font(.title2).foregroundStyle(Theme.accent)
                    .frame(height: 28)
                Text(title).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .topLeading)
            }
            .card(padding: 14)
        }
        .buttonStyle(.plain)
    }

    /// Prefers a problem from a started topic that hasn't been explained back yet.
    private func pickExplainBack(_ insights: Insights) {
        let done = Set(app.progress.data.explainBack.map(\.problemID))
        let all = app.content.allProblems
        let started = all.filter { insights.isStarted($0.topic) }
        let pool = started.filter { !done.contains($0.problem.id) }
        if let pick = (pool.isEmpty ? (started.isEmpty ? all : started) : pool).randomElement() {
            explainBack = ExplainBackTarget(problem: pick.problem, topic: pick.topic)
        }
    }
}
