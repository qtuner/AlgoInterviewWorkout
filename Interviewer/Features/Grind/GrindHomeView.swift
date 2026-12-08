import SwiftUI

/// Grind tab: a few problems a day up to the interview, solved from scratch like the real
/// thing. The days come from the interview date (`GrindPlan`); every other problem is one tap
/// away under "All problems". The main decision on screen is "start the next one".
struct GrindHomeView: View {
    @Environment(AppModel.self) private var app
    @State private var path: [String] = []
    @State private var showSettings = false
    @AppStorage("showAllTabs") private var showAllTabs = false
    #if DEBUG
    @State private var showAllDemo = ProcessInfo.processInfo.arguments.contains("-grindAllProblems")
    #endif

    private var days: [GrindDay] { app.grindDays }
    private func record(_ id: String) -> GrindRecord? { app.progress.data.grind[id] }

    /// Problems missed two or more days ago come first, then today's, then anything left.
    private var again: [String] {
        days.flatMap(\.problems).filter { record($0)?.isDue() == true }
    }

    private var next: String? {
        if let id = again.first { return id }
        let today = GrindDay.today(in: days)
        if let id = today?.problems.first(where: { record($0)?.done != true }) { return id }
        return days.flatMap(\.problems).first { record($0)?.done != true }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    interviewRow
                    nextCard
                    NavigationLink {
                        GrindAllProblemsView()
                    } label: {
                        Label("All problems (\(app.content.problemCount)), by topic", systemImage: "square.grid.2x2")
                    }
                    .accessibilityIdentifier("grindAllProblems")
                    NavigationLink {
                        GrindNotebookView()
                    } label: {
                        Label("Notebook: your code and Claude's feedback, for review", systemImage: "book.closed")
                    }
                    .accessibilityIdentifier("grindNotebook")
                    NavigationLink {
                        CheatSheetView()
                    } label: {
                        Label("C# cheat sheet: arrays and collections, read before you start", systemImage: "list.bullet.rectangle")
                    }
                    .accessibilityIdentifier("grindCheatSheet")
                } footer: {
                    // API spend only: checks through Claude Code count against the Claude plan instead.
                    if app.hasAPIKey && !app.usingClaudeCode {
                        let today = SpendLog.today(), total = SpendLog.total
                        Text("Claude today: \(today.dollars, format: .currency(code: "USD").precision(.fractionLength(2))) for \(today.calls) checks · all time \(total.dollars, format: .currency(code: "USD").precision(.fractionLength(2))) (estimated)")
                    }
                }
                ForEach(days) { day in
                    Section {
                        ForEach(day.problems, id: \.self) { row($0) }
                    } header: {
                        HStack {
                            Text("\(day.label) · \(day.title)")
                            Spacer()
                            if day.id == GrindDay.today(in: days)?.id { Text("Today").foregroundStyle(Theme.accent) }
                        }
                    }
                }
            }
            .navigationTitle("Grind")
            .navigationDestination(for: String.self) { id in
                GrindProblemView(problemID: id) {
                    path = next.map { [$0] } ?? []
                }
                .id(id)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Toggle("Show the other tabs", isOn: $showAllTabs)
                        Button("Settings") { showSettings = true }
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            #if DEBUG
            .navigationDestination(isPresented: $showAllDemo) { GrindAllProblemsView() }
            .sheet(isPresented: .constant(ProcessInfo.processInfo.arguments.contains("-cheatSheetDemo"))) {
                NavigationStack { CheatSheetView() }
            }
            #endif
        }
        #if DEBUG
        .onAppear {
            // Screenshots: open a problem straight away.
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-grindOpen"), args.indices.contains(i + 1), path.isEmpty {
                path = [args[i + 1]]
            }
        }
        #endif
    }

    /// The interview date, which sets how the problems are spread over the days.
    @ViewBuilder private var interviewRow: some View {
        if let date = app.settings.interviewDate {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    DatePicker("Interview", selection: Binding(get: { date }, set: { app.setInterviewDate($0) }),
                               displayedComponents: .date)
                        .accessibilityIdentifier("grindInterviewDate")
                    Button("Clear") { app.setInterviewDate(nil) }
                        .buttonStyle(.bordered).controlSize(.small)
                        .accessibilityIdentifier("grindClearInterview")
                }
                Text(planSummary(until: date)).font(.caption).foregroundStyle(.secondary)
                claudePlanRow
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("Interview date (optional)").font(.headline)
                Text("Without a date this is a \(GrindBlocks.bundled?.daysWithoutDate ?? 14)-day plan, about \(GrindBlocks.bundled?.perDay ?? 6) problems a day, covering every topic. With a date, the problems are spread over the days until then, and Claude can pick the best ones for the time you have.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Set interview date") {
                    app.setInterviewDate(Calendar.current.date(byAdding: .day, value: 14, to: .now))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .accessibilityIdentifier("grindSetInterview")
            }
            .padding(.vertical, 4)
        }
    }

    /// Under the date: Claude's plan, the button to ask for one, or why it can't be asked.
    @ViewBuilder private var claudePlanRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            if app.planning {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Claude is picking the problems for your days…").font(.caption).foregroundStyle(.secondary)
                }
            } else if let ai = app.aiPlanInUse {
                Text("Picked by Claude (\((ClaudeModel(rawValue: ai.model) ?? .haiku).short), \(ai.made.formatted(.dateTime.day().month(.abbreviated))))")
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                if !ai.why.isEmpty { Text(ai.why).font(.caption).foregroundStyle(.secondary) }
                HStack {
                    Button("Pick again") { Task { await app.planWithClaude() } }
                    Button("Standard plan") { app.clearAiPlan() }
                }
                .buttonStyle(.bordered).controlSize(.small)
            } else if !app.hasClaudeKey {
                Text("Connect Claude in Settings and it can pick the best problems for the days you have.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Button("Let Claude pick the problems") { Task { await app.planWithClaude() } }
                    .buttonStyle(.borderedProminent).controlSize(.small)
                    .accessibilityIdentifier("grindPlanWithClaude")
            }
            if let error = app.planningError {
                Text(error).font(.caption).foregroundStyle(Theme.bad)
            }
        }
        .padding(.top, 4)
    }

    private func planSummary(until date: Date) -> String {
        let cal = Calendar.current
        let left = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: date)).day ?? 0
        let count = days.reduce(0) { $0 + $1.problems.count }
        let when = left > 1 ? "in \(left) days" : left == 1 ? "tomorrow" : left == 0 ? "today" : "passed"
        return "\(when.prefix(1).uppercased() + when.dropFirst()) · \(count) problems over \(days.count) days. Changing the date re-plans from today; your work is kept."
    }

    @ViewBuilder private var nextCard: some View {
        if let id = next, let p = app.content.problem(id) {
            NavigationLink(value: id) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(record(id)?.draft?.isEmpty == false ? "Next: carry on where you left off" : "Next problem")
                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                    Text(p.problem.title).font(.title3.weight(.semibold))
                    Text("\(p.problem.difficulty) · \(p.topic.title)")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("Write it in the editor like the interview: no autocomplete. Try 20 minutes before the hint.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            }
            .accessibilityIdentifier("grindNext")
        } else {
            Text("Every problem on the list is done. Redo any that needed help.")
                .foregroundStyle(.secondary)
        }
    }

    private func row(_ id: String) -> some View {
        let p = app.content.problem(id)
        let r = record(id)
        return NavigationLink(value: id) {
            HStack(spacing: 12) {
                mark(r).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p?.problem.title ?? id)
                    Text([p?.problem.difficulty, p?.topic.title, r.flatMap(status)].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func status(_ r: GrindRecord) -> String? {
        var parts: [String] = []
        if let result = r.result { parts.append("\(result.title) in \(max(1, r.seconds / 60)) min") }
        if r.draft?.isEmpty == false { parts.append("in progress") }
        if r.history.count > 1 { parts.append("\(r.history.count) sessions") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    @ViewBuilder private func mark(_ r: GrindRecord?) -> some View {
        if r?.draft?.isEmpty == false {
            Image(systemName: "pencil.circle.fill").foregroundStyle(Theme.accent)
        } else if r?.done == true {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good)
        } else {
            Image(systemName: "circle").foregroundStyle(.tertiary)
        }
    }
}
