import SwiftUI
import UIKit

/// A topic's lesson and worked problems. `embedded` is the read-only form shown as a
/// sheet from an explanation, so the learner never loses their place in a spurt.
struct TopicDetailView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let topic: Topic
    var embedded = false
    /// Lesson section to scroll to when the screen opens (from search).
    var initialJump: String?

    @State private var didJump = false
    @State private var tab = Tab.lesson
    @State private var recall: RecallQueue?
    @State private var tutor: TutorContext?
    @State private var fresh = false
    @State private var showTemplate = false
    /// Id of the lesson section the Contents menu asked to scroll to.
    @State private var jump: String?
    /// Step-by-step parts the learner has opened; the rest show only their titles.
    @State private var openParts: Set<Int> = []

    private enum Tab: String, CaseIterable {
        case lesson = "Lesson"
        case problems = "Problems"
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if !embedded { actions }
                    if !topic.problems.isEmpty {
                        Picker("Section", selection: $tab) {
                            ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    switch tab {
                    case .lesson: LessonContent(topic: topic, openParts: $openParts)
                    case .problems: problems
                    }
                }
                .padding(16)
                // Long lines are hard to read on a wide Mac window.
                .frame(maxWidth: 760, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: jump) { _, target in
                guard let target else { return }
                withAnimation(.easeInOut(duration: 0.3)) { proxy.scrollTo(target, anchor: .top) }
                jump = nil
            }
        }
        .background(Theme.page)
        .navigationTitle(topic.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if embedded {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showTemplate = true
                } label: {
                    Label(templateTitle, systemImage: "curlybraces")
                }
                .accessibilityIdentifier("templateToolbar")
                contentsMenu
                if app.hasClaudeKey {
                    Button {
                        tutor = .lesson(topic)
                    } label: {
                        Label("Ask Claude", systemImage: "sparkles")
                    }
                }
            }
        }
        .onAppear {
            guard let initialJump, !didJump else { return }
            didJump = true
            go(initialJump)
        }
        .fullScreenCover(item: $recall) { queue in
            RecallView(items: queue.items)
        }
        .sheet(item: $tutor) { TutorChatView(context: $0) }
        .sheet(isPresented: $showTemplate) { TemplateSheet(topic: topic) }
        .topicLinks()
    }

    private var templateTitle: String { LessonText(topic.lesson).title("template", "Template") }

    /// Jump to any lesson section, or take the whole lesson to another app.
    private var contentsMenu: some View {
        let text = LessonText(topic.lesson)
        return Menu {
            Section("Jump to") {
                Button("The idea") { go("idea") }
                Button(text.title("when", "Reach for it when")) { go("when") }
                Button(text.title("notWhen", "Look-alikes")) { go("notWhen") }
                Button(text.title("template", "Template")) { go("template") }
                Button(text.title("walkthrough", "Walkthrough")) { go("walkthrough") }
                Button(text.title("complexity", "Complexity")) { go("complexity") }
                Button(text.title("pitfalls", "Pitfalls")) { go("pitfalls") }
                Button(text.title("csharp", "C# notes")) { go("csharp") }
                if let deep = topic.lesson.deepDive, !deep.isEmpty {
                    Menu("Step by step") {
                        ForEach(Array(deep.enumerated()), id: \.offset) { i, section in
                            Button("\(i + 1). \(section.title)") { go("deep-\(i)") }
                        }
                    }
                }
            }
            Section {
                Button {
                    UIPasteboard.general.string = Export.lesson(topic)
                    Haptics.tap()
                } label: {
                    Label("Copy whole lesson", systemImage: "doc.on.doc")
                }
                ShareLink(item: Export.lesson(topic)) {
                    Label("Share lesson", systemImage: "square.and.arrow.up")
                }
            }
        } label: {
            Label("Contents", systemImage: "list.bullet")
        }
    }

    private func go(_ id: String) {
        tab = .lesson
        if id.hasPrefix("deep-"), let i = Int(id.dropFirst(5)) { openParts.insert(i) }
        Task { @MainActor in
            // Let the lesson appear first when coming from the Problems tab.
            try? await Task.sleep(for: .milliseconds(80))
            jump = id
        }
    }

    private var header: some View {
        let insights = app.insights
        return HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(topic.title).font(.title2.weight(.bold))
                ProseText(topic.tagline).font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    LevelBadge(level: insights.level(topic.id))
                    Text("Level \(insights.level(topic.id)) · \(insights.attempted(topic))/\(topic.questions.count) answered")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
            MasteryRing(value: insights.mastery(topic), size: 52, lineWidth: 6)
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    app.start(.topic(topic.id))
                } label: {
                    Label("Practise", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                Button {
                    recall = RecallQueue(items: [.template(topic)])
                } label: {
                    Label("Recall", systemImage: "brain")
                }
                .buttonStyle(.bordered)
                Button {
                    showTemplate = true
                } label: {
                    Label(templateTitle, systemImage: "curlybraces")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("showTemplate")
            }
            .labelStyle(TileLabelStyle())
            readingProgress
            if app.hasClaudeKey, !topic.problems.isEmpty {
                Button {
                    fresh = true
                } label: {
                    Label("Fresh AI questions", systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 2)
                }
                .buttonStyle(.bordered)
            }
        }
        .sheet(isPresented: $fresh) { FreshQuestionsView(topic: topic) }
    }

    /// How much of the lesson has been read, and the switch for skipping its cards.
    private var readingProgress: some View {
        let insights = app.insights
        let total = topic.cards.count
        let skip = insights.skipsReading(topic.id)
        let read = topic.cards.filter(insights.isCardRead).count
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(skip ? "Lesson cards skipped" : "\(read) of \(total) lesson cards read")
                    .font(.footnote.weight(.semibold))
                Spacer()
                Button(skip ? "Teach me instead" : "I know this") {
                    app.progress.setSkipReading(topic.id, !skip)
                }
                .font(.footnote.weight(.semibold))
                .accessibilityIdentifier("toggleSkipReading")
            }
            if !skip {
                ProgressView(value: Double(read), total: Double(max(1, total)))
                Text("Practise teaches the next card, then asks about it. Questions on later cards stay locked until you have read them.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Practise asks this topic's questions without the cards.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .card(padding: 14)
    }

    private var problems: some View {
        VStack(spacing: 10) {
            ForEach(topic.problems) { problem in
                NavigationLink {
                    ProblemView(problem: problem, topic: topic)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(problem.title).font(.subheadline.weight(.semibold))
                                .multilineTextAlignment(.leading)
                            HStack(spacing: 8) {
                                DifficultyTag(difficulty: problem.difficulty)
                                Text("\(problem.time) time · \(problem.space) space")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if app.progress.data.deskList.contains(problem.id) {
                            Image(systemName: "star.fill").foregroundStyle(.yellow).font(.caption)
                        }
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .card(padding: 14)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct RecallQueue: Identifiable {
    let id = UUID()
    let items: [RecallItem]
}

struct DifficultyTag: View {
    let difficulty: String

    private var color: Color {
        switch difficulty {
        case "Easy": Theme.good
        case "Medium": Theme.warn
        default: Theme.bad
        }
    }

    var body: some View {
        Text(difficulty)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }
}

/// Icon above title, for a row of equal-width action buttons that still fits at
/// large text sizes.
struct TileLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 4) {
            configuration.icon.font(.body.weight(.semibold))
            configuration.title.font(.subheadline.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 2)
    }
}

/// One topic on one screen: the template, its cost, the key lines, when to reach for
/// it and what goes wrong. What you re-read the night before.
struct CheatSheet: View {
    let topic: Topic

    var body: some View {
        let lesson = topic.lesson
        let text = LessonText(lesson)
        VStack(alignment: .leading, spacing: 14) {
            CodeBlock(code: lesson.template, copyable: true)
            ComplexityRow(time: lesson.time, space: lesson.space,
                          timeLabel: text.title("timeLabel", "Time"),
                          spaceLabel: text.title("spaceLabel", "Space"))
            block("Key lines", "text.alignleft") {
                BulletList(items: lesson.templateNotes)
            }
            block(text.title("when", "Reach for it when"), "scope") {
                BulletList(items: lesson.whenToUse, symbol: "checkmark", color: Theme.good)
            }
            block(text.title("pitfalls", "Pitfalls"), "exclamationmark.triangle") {
                BulletList(items: lesson.pitfalls, symbol: "exclamationmark", color: Theme.bad)
            }
        }
        .font(.callout)
        .textSelection(.enabled)
    }

    private func block<Content: View>(_ title: String, _ symbol: String,
                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: title, symbol: symbol)
            content()
        }
        .card()
    }
}

/// The topic's template and cheat sheet, one tap away from the lesson or an explanation.
struct TemplateSheet: View {
    @Environment(\.dismiss) private var dismiss
    let topic: Topic

    var body: some View {
        NavigationStack {
            ScrollView {
                CheatSheet(topic: topic).padding(16)
            }
            .background(Theme.page)
            .navigationTitle("\(topic.title): \(LessonText(topic.lesson).title("template", "Template"))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .topicLinks()
        }
    }
}

/// A one-tap way into the review sheets from wherever the plan mentions them. Opens at
/// the first lesson already started, in study order.
struct ReviewSheetsRow: View {
    @Environment(AppModel.self) private var app
    @State private var start: Start?

    private struct Start: Identifiable {
        let id: String
    }

    var body: some View {
        Button {
            if let id = ReviewDeckView.startingTopic(app)?.id { start = Start(id: id) }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "rectangle.stack").font(.title2).foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Review sheets").font(.headline)
                    Text("One screen per topic: template, cost, key lines, when to use it, pitfalls.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .card()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reviewSheetsRow")
        .sheet(item: $start) { ReviewDeckView(startAt: $0.id) }
    }
}

/// Every topic's cheat sheet in study order: swipe sideways to go through them.
struct ReviewDeckView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var selection: String

    init(startAt topicID: String) {
        _selection = State(initialValue: topicID)
    }

    /// Where the deck opens: the first started lesson in study order, else the first lesson.
    @MainActor static func startingTopic(_ app: AppModel) -> Topic? {
        let topics = Planner(content: app.content, data: app.progress.data).topicOrder
        return topics.first(where: app.insights.isStarted) ?? topics.first
    }

    var body: some View {
        // Same order the lessons are studied in: the interview plan's when it is followed.
        let topics = Planner(content: app.content, data: app.progress.data).topicOrder
        let position = (topics.firstIndex { $0.id == selection } ?? 0) + 1
        NavigationStack {
            TabView(selection: $selection) {
                ForEach(topics) { topic in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(topic.title).font(.title2.weight(.bold))
                            ProseText(topic.tagline).font(.subheadline).foregroundStyle(.secondary)
                            CheatSheet(topic: topic)
                        }
                        .padding(16)
                    }
                    .tag(topic.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .background(Theme.page)
            .navigationTitle("Review \(position) of \(topics.count)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        ForEach(app.content.tracks) { track in
                            Section(track.title) {
                                ForEach(track.topics.compactMap(app.content.topic)) { topic in
                                    Button(topic.title) { selection = topic.id }
                                }
                            }
                        }
                    } label: {
                        Label("Choose a topic", systemImage: "list.bullet")
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .topicLinks()
        }
    }
}

/// One block of a deep-dive section.
struct LessonBlockView: View {
    let block: LessonBlock

    var body: some View {
        if let text = block.text {
            ProseText(text)
        } else if let code = block.code {
            CodeBlock(code: code, copyable: true)
        } else if let figure = block.figure {
            FigureBlock(figure)
        } else if let items = block.bullets {
            BulletList(items: items)
        }
    }
}

/// The content of one lesson card, as a spurt shows it.
struct LessonCardView: View {
    let topic: Topic
    let card: LessonCard
    var page: Int? = nil

    var body: some View {
        let lesson = topic.lesson
        let text = LessonText(lesson)
        VStack(alignment: .leading, spacing: 14) {
            if let page, card.kind.isPaged {
                let pages = card.studyPages(in: topic)
                ForEach(Array(pages[min(page, pages.count - 1)].enumerated()), id: \.offset) { _, block in
                    LessonBlockView(block: block)
                }
            } else {
            switch card.kind {
            case .idea:
                ProseText(lesson.idea)
            case .section(let i):
                if let sections = lesson.deepDive, sections.indices.contains(i) {
                    ForEach(Array(sections[i].blocks.enumerated()), id: \.offset) { _, block in
                        LessonBlockView(block: block)
                    }
                }
            case .when:
                BulletList(items: lesson.whenToUse, symbol: "checkmark", color: Theme.good)
                SectionHeader(title: text.title("notWhen", "Look-alikes"), symbol: "arrow.triangle.branch")
                    .padding(.top, 6)
                BulletList(items: lesson.notWhen, symbol: "arrow.turn.down.right", color: Theme.warn)
            case .template:
                CodeBlock(code: lesson.template, copyable: true)
                BulletList(items: lesson.templateNotes)
                SectionHeader(title: text.title("walkthrough", "Walkthrough"), symbol: "figure.walk")
                    .padding(.top, 6)
                ProseText(lesson.walkthrough)
                if let trace = lesson.walkthroughTrace { FigureBlock(trace) }
            case .problem(let i):
                if topic.problems.indices.contains(i) {
                    let problem = topic.problems[i]
                    HStack {
                        DifficultyTag(difficulty: problem.difficulty)
                        Text("Read the problem, decide how you would solve it, then open each part.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ProseText(problem.prompt)
                    ProblemReveals(problem: problem)
                }
            case .costs:
                ComplexityRow(time: lesson.time, space: lesson.space,
                              timeLabel: text.title("timeLabel", "Time"),
                              spaceLabel: text.title("spaceLabel", "Space"))
                ProseText(lesson.complexityWhy)
                SectionHeader(title: text.title("pitfalls", "Pitfalls"), symbol: "exclamationmark.triangle")
                    .padding(.top, 6)
                BulletList(items: lesson.pitfalls, symbol: "exclamationmark", color: Theme.bad)
                SectionHeader(title: text.title("csharp", "C# notes"), symbol: "number")
                    .padding(.top, 6)
                BulletList(items: lesson.csharpTips)
            }
            }
        }
        .font(.callout)
        .textSelection(.enabled)
    }
}

struct LessonContent: View {
    @Environment(AppModel.self) private var app
    let topic: Topic
    @Binding var openParts: Set<Int>

    init(topic: Topic, openParts: Binding<Set<Int>> = .constant([])) {
        self.topic = topic
        _openParts = openParts
    }

    private var lesson: Lesson { topic.lesson }
    private var text: LessonText { LessonText(lesson) }
    /// Index of the first reference card ("when to use it"); the deep dive sits before it.
    private var whenCard: Int { (lesson.deepDive?.count ?? 0) + 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            section("The idea", "lightbulb", id: "idea", card: 0, copy: text.idea) {
                ProseText(lesson.idea)
            }
            if let deep = lesson.deepDive, !deep.isEmpty {
                divider("Quick reference", "The short version: when, template, cost, traps", "bookmark")
            }
            section(title("when", "Reach for it when"), "scope", id: "when", card: whenCard, copy: text.when) {
                BulletList(items: lesson.whenToUse, symbol: "checkmark", color: Theme.good)
            }
            section(title("notWhen", "Look-alikes"), "arrow.triangle.branch", id: "notWhen", card: whenCard,
                    copy: text.notWhen) {
                BulletList(items: lesson.notWhen, symbol: "arrow.turn.down.right", color: Theme.warn)
            }
            section(title("template", "Template"), "curlybraces", id: "template", card: whenCard + 1,
                    copy: text.template) {
                CodeBlock(code: lesson.template, copyable: true)
                BulletList(items: lesson.templateNotes)
            }
            section(title("walkthrough", "Walkthrough"), "figure.walk", id: "walkthrough", card: whenCard + 1,
                    copy: text.walkthrough) {
                ProseText(lesson.walkthrough)
                if let trace = lesson.walkthroughTrace { FigureBlock(trace) }
            }
            section(title("complexity", "Complexity"), "chart.line.uptrend.xyaxis", id: "complexity",
                    card: whenCard + 2, copy: text.complexity) {
                ComplexityRow(time: lesson.time, space: lesson.space,
                              timeLabel: title("timeLabel", "Time"), spaceLabel: title("spaceLabel", "Space"))
                ProseText(lesson.complexityWhy)
            }
            section(title("pitfalls", "Pitfalls"), "exclamationmark.triangle", id: "pitfalls", card: whenCard + 2,
                    copy: text.pitfalls) {
                BulletList(items: lesson.pitfalls, symbol: "exclamationmark", color: Theme.bad)
            }
            section(title("csharp", "C# notes"), "number", id: "csharp", card: whenCard + 2, copy: text.csharp) {
                BulletList(items: lesson.csharpTips)
            }
            if let deep = lesson.deepDive, !deep.isEmpty {
                deepDive(deep)
            }
        }
        .font(.callout)
        .textSelection(.enabled)
    }

    private func title(_ key: String, _ fallback: String) -> String {
        text.title(key, fallback)
    }

    private func isRead(_ card: Int) -> Bool {
        app.insights.skipsReading(topic.id) || app.progress.data.topics[topic.id]?.cardsRead.contains(card) == true
    }

    /// A small tick on sections whose lesson card has been read in a spurt.
    @ViewBuilder private func readMark(_ card: Int) -> some View {
        if isRead(card) {
            Image(systemName: "checkmark.circle.fill")
                .font(.footnote).foregroundStyle(Theme.good)
                .accessibilityLabel("Read")
        }
    }

    private func section<Content: View>(_ title: String, _ symbol: String, id: String, card: Int, copy: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(title: title, symbol: symbol)
                readMark(card)
                Spacer(minLength: 8)
                CopyButton(copy, name: "Copy \(title)").padding(.vertical, -6)
            }
            content()
        }
        .card()
        .id(id)
    }

    /// The from-scratch explanation: numbered parts, each a mix of prose, code and figures.
    @ViewBuilder private func deepDive(_ sections: [LessonSection]) -> some View {
        HStack(alignment: .bottom) {
            divider("Step by step", "From zero, in \(sections.count) parts. Open only the ones you need.", "list.number")
            Spacer()
            Button(openParts.count == sections.count ? "Close all" : "Open all") {
                withAnimation {
                    openParts = openParts.count == sections.count ? [] : Set(sections.indices)
                }
            }
            .font(.caption)
        }
        ForEach(Array(sections.enumerated()), id: \.offset) { i, part in
            let open = openParts.contains(i)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(i + 1)")
                        .font(.caption.weight(.bold)).monospacedDigit()
                        .foregroundStyle(Theme.accent)
                        .frame(minWidth: 24, minHeight: 24)
                        .background(Theme.accent.opacity(0.14), in: Circle())
                    Text(part.title).font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    readMark(i + 1)
                    Spacer(minLength: 8)
                    if open {
                        CopyButton(Export.section(part), name: "Copy \(part.title)").padding(.vertical, -6)
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(open ? 90 : 0))
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if open { openParts.remove(i) } else { openParts.insert(i) }
                    }
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("deepPart-\(i)")
                if open {
                    ForEach(Array(part.blocks.enumerated()), id: \.offset) { _, block in
                        LessonBlockView(block: block)
                    }
                }
            }
            .card()
            .id("deep-\(i)")
        }
    }

    private func divider(_ title: String, _ subtitle: String, _ symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.headline).foregroundStyle(Theme.accent).frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.title3.weight(.bold))
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.top, 8).padding(.horizontal, 4)
    }
}

struct ComplexityRow: View {
    let time: String
    let space: String
    var timeLabel = "Time"
    var spaceLabel = "Space"

    var body: some View {
        HStack(spacing: 10) {
            pill(timeLabel, time)
            pill(spaceLabel, space)
        }
    }

    private func pill(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            Text(value).font(.system(.subheadline, design: .monospaced).weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// A worked problem. Insight, solution and complexity start hidden so the learner
/// commits to an approach before looking.
struct ProblemView: View {
    @Environment(AppModel.self) private var app
    let problem: Problem
    let topic: Topic

    @State private var recall: RecallQueue?
    @State private var tutor: TutorContext?
    @State private var explainBack = false

    private var starred: Bool { app.progress.data.deskList.contains(problem.id) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        DifficultyTag(difficulty: problem.difficulty)
                        Text(topic.title).font(.caption).foregroundStyle(.secondary)
                    }
                    Text(problem.title).font(.title3.weight(.bold))
                    ProseText(problem.prompt).textSelection(.enabled)
                }
                .card()

                ProblemReveals(problem: problem)

                Toggle("I wrote and tested this independently", isOn: Binding(
                    get: { app.progress.data.solvedProblems.contains(problem.id) },
                    set: { solved in app.progress.mutate {
                        if solved { $0.solvedProblems.insert(problem.id) }
                        else { $0.solvedProblems.remove(problem.id) }
                    } }))
                    .font(.subheadline).card()
                Text("Mark this after solving at a keyboard without opening the reference solution. This is your own record.")
                    .font(.caption).foregroundStyle(.secondary)

                VStack(spacing: 10) {
                    Button {
                        recall = RecallQueue(items: [.solution(problem, in: topic)])
                    } label: {
                        Label("Recall this solution line by line", systemImage: "brain")
                            .frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    .buttonStyle(.bordered)
                    if app.hasClaudeKey {
                        Button {
                            explainBack = true
                        } label: {
                            Label("Explain it back to Claude", systemImage: "mic")
                                .frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .font(.subheadline.weight(.semibold))
            }
            .font(.callout)
            .padding(16)
        }
        .background(Theme.page)
        .navigationTitle("Problem")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if app.hasClaudeKey {
                    Button {
                        tutor = .problem(problem, topic: topic)
                    } label: {
                        Label("Ask Claude", systemImage: "sparkles")
                    }
                }
                Button {
                    app.progress.toggleDesk(problem.id)
                } label: {
                    Label(starred ? "Remove from desk list" : "Add to desk list",
                          systemImage: starred ? "star.fill" : "star")
                }
                Menu {
                    Button {
                        UIPasteboard.general.string = Export.problem(problem, topic: topic, withSolution: false)
                        Haptics.tap()
                    } label: {
                        Label("Copy problem", systemImage: "doc.on.doc")
                    }
                    Button {
                        UIPasteboard.general.string = Export.problem(problem, topic: topic, withSolution: true)
                        Haptics.tap()
                    } label: {
                        Label("Copy with solution", systemImage: "doc.on.doc.fill")
                    }
                    ShareLink(item: Export.problem(problem, topic: topic, withSolution: true)) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                } label: {
                    Label("Copy or share", systemImage: "square.and.arrow.up")
                }
            }
        }
        .fullScreenCover(item: $recall) { RecallView(items: $0.items) }
        .sheet(item: $tutor) { TutorChatView(context: $0) }
        .sheet(isPresented: $explainBack) { ExplainBackView(problem: problem, topic: topic) }
        .topicLinks()
    }
}

/// A worked problem's insight, complexity and solution. Each starts hidden so the
/// learner commits to an approach before looking.
struct ProblemReveals: View {
    let problem: Problem

    @State private var showInsight = false
    @State private var showSolution = false
    @State private var showComplexity = false

    var body: some View {
        reveal("Insight", "lightbulb", $showInsight, hint: "Decide on an approach first") {
            ProseText(problem.insight).textSelection(.enabled)
            if let trace = problem.trace { FigureBlock(trace) }
        }
        reveal("Complexity", "chart.line.uptrend.xyaxis", $showComplexity, hint: "Guess time and space first") {
            ComplexityRow(time: problem.time, space: problem.space)
            ProseText(problem.complexityWhy).textSelection(.enabled)
        }
        reveal("Solution", "curlybraces", $showSolution, hint: "Sketch it in your head first") {
            CodeBlock(code: problem.code, copyable: true)
        }
    }

    private func reveal<Content: View>(_ title: String, _ symbol: String, _ shown: Binding<Bool>, hint: String,
                                       @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.snappy) { shown.wrappedValue.toggle() }
            } label: {
                HStack {
                    SectionHeader(title: title, symbol: symbol)
                    Spacer()
                    if !shown.wrappedValue {
                        Text(hint).font(.caption).foregroundStyle(.secondary)
                    }
                    Image(systemName: shown.wrappedValue ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("reveal\(title)")
            if shown.wrappedValue { content() }
        }
        .card()
    }
}
