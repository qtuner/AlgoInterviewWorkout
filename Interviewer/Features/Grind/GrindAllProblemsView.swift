import SwiftUI

/// Every problem in the app, by topic, for picking any of them outside the daily plan.
/// Opens in the Grind tab's navigation stack, so a problem opens just like one on the list.
struct GrindAllProblemsView: View {
    @Environment(AppModel.self) private var app
    @State private var search = ""
    @State private var difficulty = "All"
    @State private var hideDone = false

    private static let difficulties = ["All", "Easy", "Medium", "Hard"]

    private var groups: [(topic: Topic, problems: [Problem])] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        return app.content.problemsByTopic.compactMap { group in
            let topicMatches = !query.isEmpty && group.topic.title.lowercased().contains(query)
            let ps = group.problems.filter { p in
                (difficulty == "All" || p.difficulty == difficulty)
                    && (!hideDone || app.progress.data.grind[p.id]?.done != true)
                    && (query.isEmpty || topicMatches || p.title.lowercased().contains(query)
                        || (p.source?.lowercased().contains(query) ?? false))
            }
            return ps.isEmpty ? nil : (group.topic, ps)
        }
    }

    var body: some View {
        List {
            Section {
                Picker("Difficulty", selection: $difficulty) {
                    ForEach(Self.difficulties, id: \.self) { Text($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Hide completed", isOn: $hideDone)
            }
            let shown = groups
            if shown.isEmpty {
                Text("No problems match.").foregroundStyle(.secondary)
            }
            ForEach(shown, id: \.topic.id) { group in
                Section {
                    ForEach(group.problems) { row($0, group.topic) }
                } header: {
                    Text("\(group.topic.title) · \(group.problems.count)")
                }
            }
        }
        .searchable(text: $search, prompt: "Problem, topic or LeetCode number")
        .navigationTitle("All problems")
    }

    private func row(_ p: Problem, _ topic: Topic) -> some View {
        let r = app.progress.data.grind[p.id]
        return NavigationLink(value: p.id) {
            HStack(spacing: 12) {
                Group {
                    if r?.draft?.isEmpty == false {
                        Image(systemName: "pencil.circle.fill").foregroundStyle(Theme.accent)
                    } else if r?.done == true {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good)
                    } else {
                        Image(systemName: "circle").foregroundStyle(.tertiary)
                    }
                }
                .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.title)
                    Text([p.difficulty, p.source].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
