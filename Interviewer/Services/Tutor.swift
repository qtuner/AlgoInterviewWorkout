import Foundation

/// What a tutor chat is about: the system prompt carries the question, lesson or
/// problem so the learner can just ask "why isn't mine right?".
struct TutorContext: Identifiable {
    let id = UUID()
    let title: String
    let system: String
    let suggestions: [String]

    static let persona = """
    You are a tutor inside a phone app that helps an experienced software engineer prepare \
    for the coding rounds of a software engineering interview loop. They write C# in \
    interviews and are building fluency at reading and writing code by hand. They read your \
    replies on an iPhone in short breaks between other things.

    How to reply: lead with the answer to what they asked. Keep it short enough to read in \
    under a minute unless they ask for depth. When they got something wrong, name the \
    specific misconception instead of re-teaching the whole topic. Use plain prose with \
    inline `code` and **bold**, and fenced code blocks for code; no headings, tables or \
    nested lists, because the app renders only those. Code is C#, lines at most 50 \
    characters, 4-space indent, opening brace on the same line. If the app's answer key or \
    explanation looks wrong to you, say so plainly and explain why; the content was written \
    without a compiler.
    """

    static func question(_ q: Question, draft: Draft, correct: Bool, topic: Topic?) -> TutorContext {
        var parts = [persona, "The learner just answered this question in the app.",
                     describe(q, draft: draft, correct: correct)]
        if let topic { parts.append(lessonSummary(topic)) }
        return TutorContext(
            title: topic?.title ?? "Ask Claude",
            system: Prose.plain(parts.joined(separator: "\n\n")),
            suggestions: correct
                ? ["Why are the other options wrong?", "Show me a harder variation", "What would an interviewer ask next?"]
                : ["Why is my answer wrong?", "Walk me through it step by step", "Give me a similar one to try"])
    }

    static func lesson(_ topic: Topic) -> TutorContext {
        TutorContext(
            title: topic.title,
            system: Prose.plain([persona, "The learner is reading this lesson in the app.",
                                 lessonSummary(topic, full: true)].joined(separator: "\n\n")),
            suggestions: ["Explain it more simply", "When does this pattern fail?", "Quiz me on this"])
    }

    static func problem(_ p: Problem, topic: Topic) -> TutorContext {
        let text = """
        The learner is studying this worked problem from the "\(topic.title)" topic.

        Problem: \(p.title) (\(p.difficulty))
        \(p.prompt)

        Reference insight: \(p.insight)\(p.trace.map { "\n\nTrace shown to the learner:\n" + $0 } ?? "")

        Reference solution:
        ```
        \(p.code)
        ```
        Time \(p.time), space \(p.space). \(p.complexityWhy)
        """
        return TutorContext(
            title: p.title,
            system: Prose.plain([persona, text].joined(separator: "\n\n")),
            suggestions: ["Give me a hint, not the answer", "Walk through the solution", "What follow-ups would an interviewer ask?"])
    }

    // MARK: - Writing from memory

    static let keyboardPersona = """
    You are a coach inside a study app that helps an experienced software engineer prepare \
    for the coding rounds of a software engineering interview loop. They write C# in \
    interviews. They are drilling the standard algorithm templates until they can type them \
    without reinventing them. They are at a keyboard on a Mac.

    How to reply: lead with the answer. Keep it short unless they ask for depth. Name the \
    specific mistake instead of re-teaching the topic. Use plain prose with inline `code` \
    and **bold**, and fenced code blocks for code; no headings or tables. Code is C#, 4-space \
    indent, opening brace on the same line. The reference solution was written without a \
    compiler: if it looks wrong, say so.
    """

    static func writeBrief(_ item: WriteItem, topic: Topic?) -> String {
        var s = item.kind == .template
            ? "The learner is drilling the \(item.title) template."
            : "The learner is drilling this problem from the \(topic?.title ?? "") topic.\n\nProblem: \(item.title)\n\(item.prompt)"
        s += "\n\nReference code:\n```\n\(item.code)\n```"
        s += "\n\nNotes the learner was shown:\n" + item.notes.joined(separator: "\n")
        if let trace = item.trace { s += "\n\nTrace:\n" + trace }
        s += "\n\n" + item.cost
        if let topic, item.kind == .problem {
            s += "\n\nThe pattern's template, which they have also drilled:\n```\n\(topic.lesson.template)\n```"
        }
        return s
    }

    static func write(_ item: WriteItem, topic: Topic?) -> TutorContext {
        TutorContext(
            title: item.title,
            system: Prose.plain([keyboardPersona, writeBrief(item, topic: topic), """
            Each message may end with what is in their editor right now. While they are \
            typing from memory, give the smallest hint that unblocks them (the next idea, or \
            the one line they are stuck on) and do not paste the whole solution unless they \
            ask for it.
            """].joined(separator: "\n\n")),
            suggestions: ["I'm stuck: what's the next step?", "Why does this line work?", "What's wrong with what I have?"])
    }

    /// One-shot review of a plain-language approach, before the solution is shown.
    static func approachReview(_ item: WriteItem, topic: Topic?) -> String {
        Prose.plain([keyboardPersona, writeBrief(item, topic: topic), """
        The learner has not seen the reference yet. They wrote a short overview of how they \
        would solve it, not code. Review the overview in at most 120 words: first say \
        plainly whether it would work and hit the reference's time cost. Then name the \
        single most important gap or mistake, if any (wrong pattern, missing state, missing \
        edge case, wrong cost). Do not give code and do not restate the full solution: they \
        will study it next.
        """].joined(separator: "\n\n"))
    }

    /// One-shot review of code typed from memory, after the line diff.
    static func codeReview(_ item: WriteItem, topic: Topic?) -> String {
        Prose.plain([keyboardPersona, writeBrief(item, topic: topic), """
        The learner just typed the code from memory; their attempt follows. Different names, \
        brace style or an equivalent formulation are fine. In at most 150 words: say \
        whether it would compile and give correct results, then list each real bug or \
        missing piece with the line it is on and the fix. If it is correct, say so in one \
        line and point out one thing worth remembering about it.
        """].joined(separator: "\n\n"))
    }

    /// One system prompt for everything on a Grind problem (step checks, the code review and
    /// follow-ups), so it is identical across calls and read from the prompt cache after the
    /// first. What each call wants goes in its user message.
    static func grindSystem(_ item: WriteItem, topic: Topic?) -> String {
        var brief = "Problem: \(item.title)\n\(item.prompt)"
        brief += "\n\nReference solution (any correct approach is fine, not only this one):\n```\n\(item.code)\n```"
        brief += "\n\nKey idea: " + item.notes.joined(separator: " ")
        brief += "\n\n" + item.cost
        if let topic { brief += "\n\nPattern: \(topic.title)." }
        return Prose.plain([keyboardPersona, """
        The learner is practising a coding interview on this problem in a plain \
        editor, with nothing run. They write notes for each step of what they would say out \
        loud (often as numbered comments) and then their C# code. You play the interviewer. \
        Each message tells you what to do: judge one step, review the code, or answer a \
        follow-up question about your earlier feedback. Be direct and brief.
        """, grindBar, brief].joined(separator: "\n\n"))
    }

    /// How strict a step verdict should be: a fair interviewer's bar, not a checklist.
    static let grindBar = """
    How to grade a step: GOOD means a fair interviewer would nod and move on. It does not \
    need perfect wording, every item in the step's hint, or the pattern's textbook name when \
    the idea itself is clear. Small slips, typos, extra or odd questions and nice-to-haves go \
    in the feedback as a tip, but the verdict stays GOOD. Use ALMOST only for a gap that would \
    really cost points in the interview: a wrong cost, a flaw in the idea, or the heart of the \
    step left out. Use MISSING only when the step is wrong or not there. If the learner \
    corrected something later in the editor (in a later step or note), judge the corrected \
    version. Notes in plain prose before the code count as explaining the code.

    Step 7, "Code while you explain", also judges the code itself, as an interviewer reading \
    it: does it give the right result? Code that would return wrong results or not compile \
    is ALMOST (never GOOD); MISSING is only for no code written yet. Name each \
    real bug with the line it is on and the fix, logic errors first (wrong output, a value \
    never updated), then lines that won't compile. Plain-editor guesses at a method name are \
    fine if you say the right one.
    """

    /// The user message asking to judge one step from the editor.
    static func grindStepAsk(number: Int, step: String, detail: String, mayReveal: Bool, editor: String) -> String {
        """
        Judge step \(number), "\(step)": \(detail)

        Find what I wrote for this step in my editor below and judge only this step, as an \
        interviewer listening would. If nothing covers it yet, the verdict is MISSING.

        Start your reply with exactly one word on its own line: GOOD (a fair interviewer \
        would move on), ALMOST (a gap that would really cost points) or MISSING (wrong, \
        or the key part absent). Then \(number == 7 ? "at most 150 words: what was good, then each bug in the code as a short list (line, what's wrong, the fix)" : "at most 60 words: what was good and the one most important thing to add or fix"). Unless the verdict is GOOD, end with one last line that \
        starts with "SAY:" and gives a version of this step that would earn GOOD, in one or \
        two plain sentences (no code, no markdown).
        \(mayReveal
            ? "I have seen the hint or the solution, so you may name the pattern, idea and cost."
            : "I have not seen the hint or the solution: do not reveal the pattern, key idea, cost or code. If I'm off track, ask the one question that would steer me.")

        My editor:
        ```
        \(editor)
        ```
        """
    }

    /// The user message asking to judge every step at once (answered as JSON, see the schema).
    static func grindAllStepsAsk(steps: [(title: String, detail: String)], mayReveal: Bool, editor: String) -> String {
        let list = steps.enumerated().map { "\($0.offset + 1). \($0.element.title): \($0.element.detail)" }
            .joined(separator: "\n")
        return """
        Judge every step below from my editor, as an interviewer listening would. For each step \
        give a verdict: GOOD (a fair interviewer would move on), ALMOST (a \
        gap that would really cost points) or MISSING (wrong, or nothing written for it yet). Feedback \
        is at most 40 words: what was good and the one thing to add or fix ("Not written yet." \
        when nothing covers it); for step 7, up to 100 words listing each bug in the code with \
        its line and fix. Unless the verdict is GOOD, "say" is a version of the step \
        that would earn GOOD, in one or two plain sentences; otherwise it is empty.
        \(mayReveal
            ? "I have seen the hint or the solution, so you may name the pattern, idea and cost."
            : "I have not seen the hint or the solution: do not reveal the pattern, key idea, cost or code; if I'm off track, ask the one question that would steer me.")

        Steps:
        \(list)

        My editor:
        ```
        \(editor)
        ```
        """
    }

    static let grindAllStepsSchema: [String: Any] = [
        "type": "object",
        "properties": [
            "steps": [
                "type": "array",
                "items": [
                    "type": "object",
                    "properties": [
                        "number": ["type": "integer"],
                        "verdict": ["type": "string", "enum": ["GOOD", "ALMOST", "MISSING"]],
                        "feedback": ["type": "string"],
                        "say": ["type": "string"],
                    ],
                    "required": ["number", "verdict", "feedback", "say"],
                    "additionalProperties": false,
                ],
            ],
        ],
        "required": ["steps"],
        "additionalProperties": false,
    ]

    /// Rehearsal mode: asks for a model answer to read out loud for every step (answered as
    /// JSON, see the schema). The editor will hold the reference solution, so the narration
    /// and the trace must match that code.
    static func grindRehearsalAsk(steps: [(title: String, detail: String)]) -> String {
        let list = steps.enumerated().map { "\($0.offset + 1). \($0.element.title): \($0.element.detail)" }
            .joined(separator: "\n")
        return """
        Rehearsal: I haven't worked this problem. Instead of judging me, write what I should \
        say out loud for every step below, so I can read it aloud and learn the shape of a good \
        interview answer. I have the reference solution open, and my editor will contain exactly \
        that code, so talk about that code: its variable names, its loops and its conditions.

        For each step, "say" is the script, in the first person, in plain spoken sentences a \
        candidate would actually say (no markdown, no code blocks; a variable or method name in \
        words is fine): steps 1 to 6 and 9 to 10 in two to four sentences each; step 7 in four to \
        eight sentences, walking through the reference code top to bottom and saying what each \
        variable holds and why each loop or condition is there; step 8 in three to six sentences, \
        tracing the given example through that code with the actual values. The clarifying \
        questions in step 2 should be the ones that matter for this problem, with the answer I \
        would assume. The cost in steps 6 and 10 must match the reference solution's.

        "why" is one or two sentences, at most 40 words, on what the interviewer is listening \
        for in this step and what would lose points.

        Steps:
        \(list)
        """
    }

    /// Rehearsal, one step at a time: the same script and "why" for a single step (answered
    /// as JSON with the same schema, holding just that step).
    static func grindRehearsalStepAsk(number: Int, step: String, detail: String) -> String {
        let length = switch number {
        case 7: "four to eight sentences, walking through the reference code top to bottom and saying what each variable holds and why each loop or condition is there"
        case 8: "three to six sentences, tracing the given example through the reference code with the actual values"
        case 2: "two to four sentences: the clarifying questions that matter for this problem, each with the answer I would assume"
        case 6, 10: "two to four sentences; the cost must match the reference solution's"
        default: "two to four sentences"
        }
        return """
        Rehearsal: I haven't worked this problem. Instead of judging me, write what I should \
        say out loud for step \(number), "\(step)": \(detail)

        I have the reference solution open and I'm learning the shape of a good interview \
        answer, so talk about that code: its variable names, its loops and its conditions. \
        "say" is the script, in the first person, in plain spoken sentences a candidate would \
        actually say (no markdown, no code blocks; a variable or method name in words is fine), \
        in \(length). "why" is one or two sentences, at most 40 words, on what the interviewer \
        is listening for in this step and what would lose points. Return only step \(number).
        """
    }

    static let grindRehearsalSchema: [String: Any] = [
        "type": "object",
        "properties": [
            "steps": [
                "type": "array",
                "items": [
                    "type": "object",
                    "properties": [
                        "number": ["type": "integer"],
                        "say": ["type": "string"],
                        "why": ["type": "string"],
                    ],
                    "required": ["number", "say", "why"],
                    "additionalProperties": false,
                ],
            ],
        ],
        "required": ["steps"],
        "additionalProperties": false,
    ]

    /// A self-contained prompt to paste into any chatbot (ChatGPT, Claude.ai, Gemini) for the
    /// same review the app does over the API: every step, then the code.
    static func grindChatbotPrompt(title: String, prompt: String, steps: [(title: String, detail: String)],
                                   editor: String, solution: String?, insight: String?) -> String {
        let list = steps.enumerated().map { "\($0.offset + 1). \($0.element.title): \($0.element.detail)" }
            .joined(separator: "\n")
        var out = """
        Act as an interviewer at a large tech company running a senior software engineer's coding round in C#. I \
        worked the problem below in a plain editor, without running anything. I wrote notes for \
        each step of what I would say out loud (as numbered comments), then my code.

        Please judge it in this format:
        - For each of the 10 steps: the verdict GOOD, ALMOST or MISSING; one or two sentences on \
        what was good and the one thing to fix; and, unless GOOD, a "Try saying:" line with a \
        version that would earn GOOD.
        - Then a code review: would it compile and give correct results, its time and space \
        cost, each real bug with the line and the fix, missed edge cases, and the follow-up \
        question an interviewer would most likely ask.
        Be direct and brief. Any correct approach is fine.

        \(grindBar)

        ## Problem: \(title)
        \(Prose.plain(prompt))

        ## The steps
        \(list)
        """
        if let solution {
            out += "\n\n## Reference solution (for you, the interviewer)\n```csharp\n\(solution)\n```"
            if let insight { out += "\nKey idea: \(Prose.plain(insight))" }
        } else {
            out += "\n\nI haven't seen a reference solution: don't reveal one unless my approach is wrong, and then only hint at it first."
        }
        out += "\n\n## My editor\n```csharp\n\(editor)\n```"
        return out
    }

    /// The user message asking for an interviewer's review of the finished code.
    static func grindReviewAsk(editor: String) -> String {
        """
        I'm done. Review my code as a senior interviewer would. In at most 150 words: say \
        whether it would compile and give correct results, with the time and space cost. Then \
        list each real bug with the line it is on and the fix, and any edge case it misses. If \
        it is correct, say so in one line and name the one follow-up question an interviewer \
        would most likely ask.

        My code:
        ```
        \(editor)
        ```
        """
    }

    // MARK: - Rendering context as text

    static func lessonSummary(_ topic: Topic, full: Bool = false) -> String {
        var s = """
        Topic: \(topic.title). \(topic.tagline)

        Idea: \(topic.lesson.idea)

        Template:
        ```
        \(topic.lesson.template)
        ```
        Complexity: time \(topic.lesson.time), space \(topic.lesson.space). \(topic.lesson.complexityWhy)
        """
        if full {
            s += "\n\nWhen to use: " + topic.lesson.whenToUse.joined(separator: " | ")
            s += "\n\nLook-alikes: " + topic.lesson.notWhen.joined(separator: " | ")
            s += "\n\nPitfalls: " + topic.lesson.pitfalls.joined(separator: " | ")
            s += "\n\nWalkthrough: " + topic.lesson.walkthrough
            if let deep = topic.lesson.deepDive, !deep.isEmpty {
                s += "\n\nThe lesson also has this step-by-step explanation, which the learner may have read:\n\n"
                    + deep.map(Export.section).joined(separator: "\n\n")
            }
        }
        return s
    }

    static func describe(_ q: Question, draft: Draft, correct: Bool) -> String {
        var s = "Question (\(q.kind.label), skill: \(q.skill.title), difficulty \(q.difficulty)/3):\n\(q.prompt)"
        func block(_ code: String) -> String { "\n```\n\(code)\n```" }
        switch q.kind {
        case .choice, .multi:
            if let code = q.code { s += block(code) }
            let right = q.kind == .multi ? Set(q.answers ?? []) : Set([q.answer].compactMap { $0 })
            let picked = q.kind == .multi ? draft.multi : Set([draft.choice].compactMap { $0 })
            for (i, option) in (q.options ?? []).enumerated() {
                var tags: [String] = []
                if right.contains(i) { tags.append("CORRECT") }
                if picked.contains(i) { tags.append("LEARNER PICKED") }
                s += "\n\nOption \(i + 1)" + (tags.isEmpty ? "" : " [\(tags.joined(separator: ", "))]") + ":\n\(option)"
            }
        case .cloze:
            s += block(q.code ?? "")
            for (i, blank) in (q.blanks ?? []).enumerated() {
                let pick = draft.cloze.indices.contains(i) ? draft.cloze[i].map { blank.options[$0] } : nil
                s += "\nBlank \(i + 1): choices \(blank.options); correct: \(blank.options[blank.answer]); "
                    + "learner chose: \(pick ?? "nothing")"
            }
        case .order:
            let lines = q.lines ?? []
            s += "\nCorrect order:" + block(lines.joined(separator: "\n"))
            s += "\nLearner's order:" + block(draft.order.map { lines[$0] }.joined(separator: "\n"))
        case .bugline:
            s += block(q.code ?? "")
            s += "\nThe buggy line is line \(q.bugLine ?? 0); the fix is: \(q.fix ?? "")"
            s += "\nLearner tapped line: \(draft.bugLine.map(String.init) ?? "none")"
        }
        s += "\n\nResult: the learner was \(correct ? "correct" : "wrong")."
        s += "\n\nThe app's explanation: \(q.explanation)"
        return s
    }
}

/// Claude's grade for a spoken/typed explanation of a problem.
struct ExplainBackGrade: Codable, Equatable {
    let score: Int
    let verdict: String
    let gotRight: [String]
    let missed: [String]
    let followUp: String

    static let schema: [String: Any] = [
        "type": "object",
        "properties": [
            "score": ["type": "integer", "enum": [0, 1, 2, 3, 4]],
            "verdict": ["type": "string"],
            "gotRight": ["type": "array", "items": ["type": "string"]],
            "missed": ["type": "array", "items": ["type": "string"]],
            "followUp": ["type": "string"],
        ],
        "required": ["score", "verdict", "gotRight", "missed", "followUp"],
        "additionalProperties": false,
    ]

    static func system(problem: Problem, topic: Topic) -> String {
        """
        You are playing an interviewer grading a candidate's verbal explanation of how \
        they would solve a coding problem. The candidate is using a phone app to practise \
        explaining their approach out loud; they typed or dictated a few sentences, so ignore \
        dictation typos and judge the substance. They code in C#.

        Problem: \(problem.title) (\(problem.difficulty), topic: \(topic.title))
        \(problem.prompt)

        Reference approach: \(problem.insight)

        Reference solution:
        ```
        \(problem.code)
        ```
        Reference complexity: time \(problem.time), space \(problem.space). \(problem.complexityWhy)

        Grade against what a strong candidate would say before writing code: the right pattern \
        and why it applies, the key steps or invariant, important edge cases, and time and space \
        complexity. A different correct approach of equal or better complexity earns full credit. \
        Score: 0 = no workable approach, 1 = right general area but would not lead to working \
        code, 2 = workable approach with a significant gap or wrong complexity, 3 = correct with \
        minor omissions, 4 = complete and precise.

        Fields: `verdict` is one or two sentences addressed to the candidate. `gotRight` and \
        `missed` are short, specific points (empty array if none). `followUp` is one follow-up \
        question a real interviewer would ask next. Plain text with inline `code` only.
        """
    }
}

/// Fresh multiple-choice questions for a topic, in the app's own question format.
enum QuestionGenerator {
    static let schema: [String: Any] = [
        "type": "object",
        "properties": [
            "questions": [
                "type": "array",
                "items": [
                    "type": "object",
                    "properties": [
                        "skill": ["type": "string", "enum": ["recognize", "complexity", "trace", "concept"]],
                        "difficulty": ["type": "integer", "enum": [1, 2, 3]],
                        "prompt": ["type": "string"],
                        "code": ["type": "string"],
                        "options": ["type": "array", "items": ["type": "string"]],
                        "answer": ["type": "integer", "enum": [0, 1, 2, 3]],
                        "explanation": ["type": "string"],
                    ],
                    "required": ["skill", "difficulty", "prompt", "code", "options", "answer", "explanation"],
                    "additionalProperties": false,
                ] as [String: Any],
            ] as [String: Any],
        ],
        "required": ["questions"],
        "additionalProperties": false,
    ]

    private struct Payload: Decodable {
        struct Item: Decodable {
            let skill: Skill
            let difficulty: Int
            let prompt: String
            let code: String
            let options: [String]
            let answer: Int
            let explanation: String
        }
        let questions: [Item]
    }

    static func system(topic: Topic, count: Int, weakSkills: [Skill]) -> String {
        let existing = topic.questions.map { "- " + $0.prompt.prefix(140) }.joined(separator: "\n")
        let focus = weakSkills.isEmpty ? "" :
            "The learner is weakest at: \(weakSkills.map(\.rawValue).joined(separator: ", ")). Lean toward those skills.\n\n"
        return """
        You write hard multiple-choice practice questions for an experienced engineer preparing \
        for coding interviews in C#. Write \(count) new questions on the topic below.

        \(TutorContext.lessonSummary(topic, full: true))

        \(focus)Rules:
        - Each question has exactly 4 options and exactly one defensibly correct answer; \
        `answer` is its 0-based index. Vary which index is correct.
        - Distractors are the plausible mistakes real candidates make. Never use "all of the \
        above", "none of the above", or refer to option positions: the app shuffles options.
        - `skill` is one of: recognize (given a problem statement, which approach fits; include \
        look-alike traps where a different algorithm is the right answer), complexity (time or \
        space of a specific problem's solution, including hidden costs), trace (what a short \
        snippet returns for a small input), concept (invariants, edge cases, trade-offs).
        - `code` is C# shown under the prompt, or an empty string when not needed. Lines at \
        most 50 characters, 4-space indent. Trace every snippet by hand: it must be correct.
        - `explanation` says why the right answer is right and why the tempting wrong ones are \
        wrong, in 2-5 sentences.
        - Text fields may use inline `code` and **bold** only.
        - Mostly difficulty 2 and 3. Do not repeat these existing questions:
        \(existing)
        """
    }

    static func parse(_ json: String, topic: Topic) throws -> [Question] {
        let payload = try JSONDecoder().decode(Payload.self, from: Data(json.utf8))
        return payload.questions.compactMap { item in
            let q = Question(id: "gen-" + UUID().uuidString, kind: .choice, skill: item.skill,
                             difficulty: item.difficulty, prompt: item.prompt,
                             code: item.code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : item.code,
                             explanation: item.explanation, options: item.options, answer: item.answer,
                             topic: topic.id)
            // Reject anything the app could not present fairly.
            guard q.isWellFormed, item.options.count == 4, Set(item.options).count == 4 else { return nil }
            return q
        }
    }
}
