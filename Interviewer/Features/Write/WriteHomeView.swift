import SwiftUI

/// Write tab: templates to type until they come out clean, then the worked problems
/// grouped by the pattern they use.
struct WriteHomeView: View {
    @Environment(AppModel.self) private var app
    @State private var expanded: Set<String> = []
    /// "All", "Easy", "Medium" or "Hard"; filters the problems, never the templates.
    @AppStorage("writeDifficulty") private var level = "All"
    private static let levels = ["All", "Easy", "Medium", "Hard"]

    var body: some View {
        let topics = WriteCatalog.topics(app.content)
        let all = WriteCatalog.items(app.content)
        let due = all.filter { record($0)?.isDue() == true && shown($0) }
        List {
            Section {
                Text("Sketch your approach, study the real solution, then type it from memory until it comes out clean. Start with the templates: once a template comes out without thinking, the problems that use it are mostly the template plus one idea.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
            }
            if !due.isEmpty {
                Section("Due again") {
                    ForEach(due) { row($0) }
                }
            }
            Section {
                ForEach(topics) { topic in row(WriteCatalog.template(topic)) }
            } header: {
                Text("Templates")
            } footer: {
                Text("\(cleanTemplates(topics)) of \(topics.count) typed clean at least once.")
            }
            Section {
                Picker("Difficulty", selection: $level) {
                    ForEach(Self.levels, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("writeDifficulty")
                ForEach(topics.filter { !problems($0).isEmpty }) { topic in
                    DisclosureGroup(isExpanded: Binding(
                        get: { expanded.contains(topic.id) },
                        set: { open in if open { expanded.insert(topic.id) } else { expanded.remove(topic.id) } })) {
                        ForEach(problems(topic)) { problem in
                            row(WriteCatalog.problem(problem, in: topic))
                        }
                    } label: {
                        HStack {
                            Text(topic.title)
                            Spacer()
                            Text(problemsLine(topic)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Problems by pattern")
            } footer: {
                Text("Templates are always shown; the difficulty filter applies to problems.")
            }
        }
        .navigationTitle("Write")
        .navigationDestination(for: WriteItem.self) { item in
            WriteDrillView(item: item)
        }
    }

    private func record(_ item: WriteItem) -> WriteRecord? { app.progress.data.writes[item.id] }

    private func cleanTemplates(_ topics: [Topic]) -> Int {
        topics.filter { (app.progress.data.writes[WriteItem.templateID($0.id)]?.cleanSittings ?? 0) > 0 }.count
    }

    private func shown(_ item: WriteItem) -> Bool {
        item.kind == .template || level == "All" || item.difficulty == level
    }

    /// The topic's problems at the chosen difficulty.
    private func problems(_ topic: Topic) -> [Problem] {
        WriteCatalog.problems(topic, in: app.content).filter { level == "All" || $0.difficulty == level }
    }

    private func problemsLine(_ topic: Topic) -> String {
        let all = problems(topic)
        let clean = all.filter { (app.progress.data.writes[$0.id]?.cleanSittings ?? 0) > 0 }.count
        return "\(clean)/\(all.count)"
    }

    private func row(_ item: WriteItem) -> some View {
        NavigationLink(value: item) {
            HStack(spacing: 12) {
                Image(systemName: item.kind == .template ? "curlybraces" : "doc.text")
                    .foregroundStyle(Theme.accent).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.body)
                    Text([item.difficulty, item.source, status(item)].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityIdentifier("write-\(item.id)")
    }

    private func status(_ item: WriteItem) -> String {
        guard let r = record(item), r.sittings > 0 else { return "New" }
        let pct = "last \(Int((r.lastScore * 100).rounded()))%"
        if r.isDue() { return "Due · \(pct)" }
        let days = r.due.map { max(1, Int(ceil($0.timeIntervalSinceNow / 86_400))) } ?? 0
        return "Clean \(r.cleanSittings)× · \(pct) · again in \(days) d"
    }
}
