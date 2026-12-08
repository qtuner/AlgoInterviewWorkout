import SwiftUI

/// One search hit: a lesson, one of its sections, or a worked problem.
struct LessonHit: Identifiable {
    let topic: Topic
    let title: String
    let detail: String
    let symbol: String
    /// Lesson section to open at, if the hit is inside the lesson.
    let jump: String?
    let problem: Problem?
    let id: String
}

enum LessonSearch {
    /// Case-insensitive search over lesson titles, section titles and text, and worked
    /// problems. Title matches come first.
    static func hits(for query: String, in content: ContentStore, limit: Int = 40) -> [LessonHit] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard needle.count >= 2 else { return [] }
        var titles: [LessonHit] = [], bodies: [LessonHit] = []
        func has(_ text: String) -> Bool { Prose.plain(text).lowercased().contains(needle) }
        for topic in content.orderedTopics {
            if has(topic.title) || has(topic.tagline) {
                titles.append(LessonHit(topic: topic, title: topic.title, detail: "Lesson", symbol: "book",
                                        jump: nil, problem: nil, id: topic.id))
            }
            for (i, section) in (topic.lesson.deepDive ?? []).enumerated() {
                let inTitle = has(section.title)
                let inBody = section.blocks.contains { block in
                    [block.text, block.code, block.figure].compactMap { $0 }.contains(where: has)
                        || (block.bullets ?? []).contains(where: has)
                }
                guard inTitle || inBody else { continue }
                let hit = LessonHit(topic: topic, title: section.title, detail: topic.title, symbol: "list.number",
                                    jump: "deep-\(i)", problem: nil, id: "\(topic.id)#\(i)")
                if inTitle { titles.append(hit) } else { bodies.append(hit) }
            }
            if has(topic.lesson.idea) {
                bodies.append(LessonHit(topic: topic, title: "The idea", detail: topic.title, symbol: "lightbulb",
                                        jump: "idea", problem: nil, id: topic.id + "#idea"))
            }
            if (topic.lesson.pitfalls + topic.lesson.csharpTips).contains(where: has) {
                bodies.append(LessonHit(topic: topic, title: "Pitfalls and C# notes", detail: topic.title,
                                        symbol: "exclamationmark.triangle", jump: "pitfalls", problem: nil,
                                        id: topic.id + "#pitfalls"))
            }
            for problem in topic.problems where has(problem.title) || has(problem.prompt) {
                let hit = LessonHit(topic: topic, title: problem.title, detail: "Worked problem · \(topic.title)",
                                    symbol: "puzzlepiece", jump: nil, problem: problem, id: problem.id)
                if has(problem.title) { titles.append(hit) } else { bodies.append(hit) }
            }
        }
        return Array((titles + bodies).prefix(limit))
    }
}

struct LearnView: View {
    @Environment(AppModel.self) private var app
    @State private var query = ""

    var body: some View {
        ScrollView {
            if query.trimmingCharacters(in: .whitespaces).count >= 2 {
                results
            } else {
                curriculum
            }
        }
        .background(Theme.page)
        .navigationTitle("Learn")
        .searchable(text: $query, prompt: "Search lessons and problems")
    }

    private var results: some View {
        let hits = LessonSearch.hits(for: query, in: app.content)
        return LazyVStack(alignment: .leading, spacing: 8) {
            if hits.isEmpty {
                ContentUnavailableView.search(text: query).padding(.top, 40)
            }
            ForEach(hits) { hit in
                NavigationLink {
                    if let problem = hit.problem {
                        ProblemView(problem: problem, topic: hit.topic)
                    } else {
                        TopicDetailView(topic: hit.topic, initialJump: hit.jump)
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: hit.symbol).foregroundStyle(Theme.accent).frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(hit.title).font(.subheadline.weight(.semibold))
                                .multilineTextAlignment(.leading)
                            Text(hit.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .card(padding: 12)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
    }

    private var curriculum: some View {
        LazyVStack(alignment: .leading, spacing: 22) {
            ForEach(app.content.tracks) { track in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: track.symbol)
                            .font(.headline).foregroundStyle(Theme.accent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(track.title).font(.title3.weight(.bold))
                            Text(track.subtitle).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    VStack(spacing: 0) {
                        let topics = track.topics.compactMap(app.content.topic)
                        ForEach(Array(topics.enumerated()), id: \.element.id) { i, topic in
                            NavigationLink {
                                TopicDetailView(topic: topic)
                            } label: {
                                TopicRow(topic: topic)
                                    .padding(.horizontal, 14).padding(.vertical, 12)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if i < topics.count - 1 { Divider().padding(.leading, 60) }
                        }
                    }
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
        .padding(16)
    }
}
