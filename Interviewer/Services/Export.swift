import Foundation

/// Plain-text (Markdown) versions of what is on screen, for copying into another app.
enum Export {
    static func fenced(_ code: String, language: String = "csharp") -> String {
        "```\(language)\n\(code)\n```"
    }

    static func bullets(_ items: [String]) -> String {
        items.map { "- \($0)" }.joined(separator: "\n")
    }

    static func part(_ title: String, _ body: [String]) -> String {
        Prose.plain((["## \(title)"] + body).joined(separator: "\n\n"))
    }

    static func section(_ section: LessonSection) -> String {
        part(section.title, section.blocks.compactMap(block))
    }

    static func block(_ block: LessonBlock) -> String? {
        if let text = block.text { return text }
        if let code = block.code { return fenced(code) }
        if let figure = block.figure { return fenced(figure, language: "") }
        if let items = block.bullets { return bullets(items) }
        return nil
    }

    static func template(_ topic: Topic) -> String {
        "\(topic.title): \(LessonText(topic.lesson).title("template", "Template"))\n\n"
            + fenced(topic.lesson.template)
    }

    static func lesson(_ topic: Topic) -> String {
        Prose.plain((["# \(topic.title)", topic.tagline] + LessonText(topic.lesson).all).joined(separator: "\n\n"))
    }

    static func problem(_ p: Problem, topic: Topic, withSolution: Bool) -> String {
        var parts = ["# \(p.title) (\(p.difficulty), \(topic.title))", p.prompt]
        if withSolution {
            parts.append(part("Insight", [p.insight] + (p.trace.map { [fenced($0, language: "")] } ?? [])))
            parts.append(part("Solution", [fenced(p.code)]))
            parts.append(part("Complexity", ["Time \(p.time), space \(p.space). \(p.complexityWhy)"]))
        }
        return Prose.plain(parts.joined(separator: "\n\n"))
    }

    /// The question as the learner sees it before answering: no answer, no explanation.
    static func question(_ item: SessionItem) -> String {
        let q = item.question
        var parts = ["\(q.kind.label): \(q.prompt)"]
        switch q.kind {
        case .choice, .multi:
            if let code = q.code { parts.append(fenced(code)) }
            let options = q.options ?? []
            for (n, i) in item.optionOrder.enumerated() where options.indices.contains(i) {
                let option = options[i]
                parts.append(q.optionsAreCode == true
                             ? "Option \(n + 1):\n" + fenced(option)
                             : "Option \(n + 1): \(option)")
            }
        case .cloze:
            parts.append(fenced(q.code ?? ""))
            for (n, blank) in (q.blanks ?? []).enumerated() {
                let order = item.blankOrders.indices.contains(n) ? item.blankOrders[n] : Array(blank.options.indices)
                parts.append("Blank [[\(n + 1)]] choices: " + order.map { blank.options[$0] }.joined(separator: " | "))
            }
        case .order:
            if let code = q.code { parts.append(fenced(code)) }
            let lines = q.lines ?? []
            parts.append("Lines to put in order:\n"
                         + fenced(item.linePool.map { Grader.normalized(lines[$0]) }.joined(separator: "\n")))
        case .bugline:
            parts.append(fenced(q.code ?? ""))
        }
        return Prose.plain(parts.joined(separator: "\n\n"))
    }

    /// After answering: the question, the key, what the learner chose and the explanation.
    static func answered(_ item: SessionItem, draft: Draft, correct: Bool, topic: Topic?) -> String {
        let head = topic.map { "Topic: \($0.title)\n\n" } ?? ""
        return Prose.plain(head + TutorContext.describe(item.question, draft: draft, correct: correct))
    }
}

/// A lesson's sections as text, with the same headings the lesson screen shows.
struct LessonText {
    let lesson: Lesson

    init(_ lesson: Lesson) { self.lesson = lesson }

    func title(_ key: String, _ fallback: String) -> String {
        lesson.headings?[key] ?? fallback
    }

    var idea: String { Export.part("The idea", [lesson.idea]) }
    var when: String { Export.part(title("when", "Reach for it when"), [Export.bullets(lesson.whenToUse)]) }
    var notWhen: String { Export.part(title("notWhen", "Look-alikes"), [Export.bullets(lesson.notWhen)]) }
    var template: String {
        Export.part(title("template", "Template"),
                    [Export.fenced(lesson.template), Export.bullets(lesson.templateNotes)])
    }
    var walkthrough: String {
        Export.part(title("walkthrough", "Walkthrough"),
                    [lesson.walkthrough] + (lesson.walkthroughTrace.map { [Export.fenced($0, language: "")] } ?? []))
    }
    var complexity: String {
        Export.part(title("complexity", "Complexity"),
                    ["\(title("timeLabel", "Time")): \(lesson.time). \(title("spaceLabel", "Space")): \(lesson.space).",
                     lesson.complexityWhy])
    }
    var pitfalls: String { Export.part(title("pitfalls", "Pitfalls"), [Export.bullets(lesson.pitfalls)]) }
    var csharp: String { Export.part(title("csharp", "C# notes"), [Export.bullets(lesson.csharpTips)]) }

    /// Every section, in the order the lesson screen shows them.
    var all: [String] {
        [idea] + (lesson.deepDive ?? []).map(Export.section)
            + [when, notWhen, template, walkthrough, complexity, pitfalls, csharp]
    }
}
