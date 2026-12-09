import Foundation
import Testing
@testable import AlgoReps

// MARK: - Fixtures

func choice(_ id: String, skill: Skill = .recognize, difficulty: Int = 1, answer: Int = 1) -> Question {
    Question(id: id, kind: .choice, skill: skill, difficulty: difficulty, prompt: "p", explanation: "e",
             options: ["a", "b", "c", "d"], answer: answer)
}

let lesson = Lesson(idea: "i", whenToUse: [], notWhen: [], template: "int x = 1;\nreturn x;", templateNotes: [],
                    walkthrough: "w", time: "O(n)", space: "O(1)", complexityWhy: "c", pitfalls: [], csharpTips: [])

/// A topic with `perLevel` questions at each difficulty, cycling through the skills.
func topic(_ id: String, perLevel: Int = 4) -> Topic {
    var qs: [Question] = []
    var n = 1
    for difficulty in 1...3 {
        for i in 0..<perLevel {
            let skill = Skill.allCases[i % Skill.allCases.count]
            qs.append(choice(String(format: "%@-q%02d", id, n), skill: skill, difficulty: difficulty))
            n += 1
        }
    }
    let problem = Problem(id: "\(id)-p1", title: "P", difficulty: "Easy", prompt: "p", insight: "i",
                          code: "return 1;", time: "O(1)", space: "O(1)", complexityWhy: "c")
    return Topic(id: id, title: id.capitalized, tagline: "t", lesson: lesson, problems: [problem], questions: qs)
}

func store(_ ids: [String] = ["alpha", "beta", "gamma"]) -> ContentStore {
    ContentStore(tracks: [Track(id: "t", title: "T", subtitle: "s", symbol: "star", topics: ids)],
                 topics: ids.map { topic($0) })
}

// MARK: - Grading

@Suite struct GraderTests {
    @Test func choiceAndMulti() {
        let q = choice("x-q01", answer: 2)
        #expect(Grader.isCorrect(q, .choice(2)))
        #expect(!Grader.isCorrect(q, .choice(0)))
        #expect(!Grader.isCorrect(q, .bugline(2)))

        var m = choice("x-q02")
        m = Question(id: m.id, kind: .multi, skill: .concept, difficulty: 2, prompt: "p", explanation: "e",
                     options: ["a", "b", "c", "d"], answers: [0, 3])
        #expect(Grader.isCorrect(m, .multi([3, 0])))
        #expect(!Grader.isCorrect(m, .multi([0])))
        #expect(!Grader.isCorrect(m, .multi([0, 1, 3])))
    }

    @Test func cloze() {
        let q = Question(id: "x-q03", kind: .cloze, skill: .implement, difficulty: 2, prompt: "p",
                         code: "while ([[1]]) {\n    [[2]];\n}", explanation: "e",
                         blanks: [Blank(options: ["l < r", "l <= r"], answer: 1),
                                  Blank(options: ["l++", "r--", "l = m"], answer: 0)])
        #expect(q.isWellFormed)
        #expect(Grader.isCorrect(q, .cloze([1, 0])))
        #expect(!Grader.isCorrect(q, .cloze([1, 1])))
        #expect(!Grader.isCorrect(q, .cloze([1])))
        #expect(ClozeCode.pieces(of: q.code!, blankCount: 2) == ["while (", ") {\n    ", ";\n}"])
        #expect(ClozeCode.filled(q.code!, with: ["l <= r", "l++"]) == "while (l <= r) {\n    l++;\n}")
        // Per-line rendering finds blanks by number and leaves real "[[" alone.
        let segs = ClozeCode.segments(of: "x = g[[[2]]][0] + m[[i]] + [[1]];")
        #expect(segs.map(\.code) == ["x = g[", "", "][0] + m[", "[i]] + ", ";"])
        #expect(segs.map(\.blank) == [nil, 2, nil, 1, nil])
        #expect(HangingLine.split("        l++;") == (8, "l++;"))
    }

    @Test func orderTreatsIdenticalLinesAsInterchangeable() {
        let q = Question(id: "x-q04", kind: .order, skill: .implement, difficulty: 1, prompt: "p", explanation: "e",
                         lines: ["a();", "}", "b();", "}"])
        #expect(Grader.isCorrect(q, .order(["a();", "}", "b();", "}"])))
        #expect(!Grader.isCorrect(q, .order(["b();", "}", "a();", "}"])))
        // Closing braces that differ only in indentation are the same program either way.
        let nested = Question(id: "x-q09", kind: .order, skill: .implement, difficulty: 1, prompt: "p",
                              explanation: "e", lines: ["for (;;) {", "    if (x) {", "        y();", "    }", "}"])
        #expect(Grader.isCorrect(nested, .order(["for (;;) {", "    if (x) {", "        y();", "}", "    }"])))
        #expect(!Grader.isCorrect(nested, .order(["    if (x) {", "for (;;) {", "        y();", "    }", "}"])))
        // A draft that picks the two "}" lines in the other order is still right.
        var draft = Draft(for: q)
        draft.order = [0, 3, 2, 1]
        #expect(Grader.isCorrect(q, draft.response(for: q)!))
    }

    @Test func buglineAndWellFormedness() {
        let q = Question(id: "x-q05", kind: .bugline, skill: .debug, difficulty: 2, prompt: "p",
                         code: "a\nb\nc", explanation: "e", bugLine: 3, fix: "d")
        #expect(q.isWellFormed)
        #expect(Grader.isCorrect(q, .bugline(3)))
        #expect(!Grader.isCorrect(q, .bugline(1)))
        let bad = Question(id: "x-q06", kind: .bugline, skill: .debug, difficulty: 2, prompt: "p",
                           code: "a\nb", explanation: "e", bugLine: 5, fix: "d")
        #expect(!bad.isWellFormed)
        #expect(!choice("x-q07", answer: 9).isWellFormed)
    }

    @Test func draftsAreIncompleteUntilFilled() {
        let q = Question(id: "x-q08", kind: .cloze, skill: .implement, difficulty: 2, prompt: "p",
                         code: "[[1]] [[2]]", explanation: "e",
                         blanks: [Blank(options: ["a", "b"], answer: 0), Blank(options: ["c", "d"], answer: 1)])
        var d = Draft(for: q)
        #expect(d.response(for: q) == nil)
        d.cloze[0] = 0
        #expect(d.response(for: q) == nil)
        d.cloze[1] = 1
        #expect(d.response(for: q) == .cloze([0, 1]))
        #expect(Grader.isCorrect(q, Draft.solved(q).response(for: q)!))
    }

    @Test func topicIDComesFromTheQuestionID() {
        #expect(choice("sliding-window-fixed-q07").topicID == "sliding-window-fixed")
        #expect(choice("dp-1d-q30").topicID == "dp-1d")
        var g = choice("gen-123")
        g.topic = "trie"
        #expect(g.topicID == "trie")
        #expect(g.isGenerated)
    }
}

// MARK: - Scheduling and levels

@Suite struct ProgressTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func leitnerSchedule() {
        // Right first time skips the one-day box.
        let first = Leitner.next(box: 0, correct: true, firstAttempt: true, now: now)
        #expect(first.box == 2)
        #expect(first.due == now.addingTimeInterval(3 * 86_400))
        // A miss comes back within minutes, and recovering from it starts at one day.
        let miss = Leitner.next(box: 4, correct: false, firstAttempt: false, now: now)
        #expect(miss.box == 0)
        #expect(miss.due == now.addingTimeInterval(600))
        #expect(Leitner.next(box: 0, correct: true, firstAttempt: false, now: now).box == 1)
        #expect(Leitner.next(box: 5, correct: true, firstAttempt: false, now: now).box == 5)
    }

    @Test func promotionRule() {
        #expect(ProgressStore.shouldPromote([true, true, true]))
        #expect(!ProgressStore.shouldPromote([true, true]))
        #expect(!ProgressStore.shouldPromote([true, false, true, true]))
        #expect(ProgressStore.shouldPromote([true, false, true, true, true]))
        #expect(ProgressStore.shouldPromote([false, true, true, false, true]) == false)
        #expect(ProgressStore.shouldPromote([true, true, false, true, true]))
    }

    @Test func recordingPromotesAndLogsTheDay() {
        let p = ProgressStore(url: nil)
        let t = topic("alpha")
        for q in t.questions.prefix(3) { p.record(q, correct: true, now: now) }
        #expect(p.data.topics["alpha"]?.level == 2)
        #expect(p.data.topics["alpha"]?.recent.isEmpty == true)
        p.record(t.questions[3], correct: false, now: now)
        #expect(p.data.topics["alpha"]?.level == 2)
        #expect(p.data.days[DayKey.key(for: now)]?.answered == 4)
        #expect(p.data.days[DayKey.key(for: now)]?.correct == 3)
        #expect(p.data.questions[t.questions[3].id]?.lastCorrect == false)
    }

    @Test func placementSetsLevelOncePerTopic() {
        let content = store()
        let p = ProgressStore(url: nil)
        let queue = SessionBuilder.placementQueue(for: content)
        #expect(queue.count == 6)
        p.startPlacement(queue: queue)
        // alpha: both right -> level 2; beta: one right -> 1; gamma: none -> 1
        let outcomes = [true, true, true, false, false, false]
        for (id, ok) in zip(queue, outcomes) {
            p.record(content.question(id)!, correct: ok, now: now)
        }
        #expect(p.data.placementQueue == [])
        #expect(p.data.topics["alpha"]?.level == 2)
        #expect(p.data.topics["beta"]?.level == 1)
        #expect(p.data.topics["gamma"]?.level == 1)
        #expect(Insights(content: content, data: p.data).placementDone)
    }

    @Test func progressSurvivesASaveAndReload() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        let p = ProgressStore(url: url)
        p.record(choice("alpha-q01"), correct: true, now: now)
        p.toggleDesk("alpha-p1")
        p.mutate { $0.settings.spurtSize = 10 }
        let reloaded = ProgressStore(url: url)
        #expect(reloaded.data == p.data)
        #expect(reloaded.data.settings.spurtSize == 10)
        // Older files without newer fields still load.
        try Data(#"{"questions":{}}"#.utf8).write(to: url)
        #expect(ProgressStore(url: url).data.settings.spurtSize == 5)
        // A settings object saved before code size existed keeps its values and gains defaults,
        // and the answers saved alongside it survive.
        let old = #"{"questions":{"alpha-q01":{"attempts":2,"correct":1,"box":1,"due":"2026-11-27T10:00:00Z","lastAnswered":"2026-11-26T10:00:00Z","lastCorrect":true}},"settings":{"spurtSize":10,"remindersOn":false,"reminderStartHour":9,"reminderEndHour":21,"reminderCount":4,"model":"claude-opus-5-5"}}"#
        try Data(old.utf8).write(to: url)
        let upgraded = ProgressStore(url: url).data
        #expect(upgraded.questions["alpha-q01"]?.attempts == 2)
        #expect(upgraded.settings.spurtSize == 10)
        #expect(upgraded.settings.codeScale == 1.0 && upgraded.settings.wrapCode)
        // Out-of-range values are clamped rather than trusted.
        try Data(#"{"settings":{"codeScale":9}}"#.utf8).write(to: url)
        #expect(ProgressStore(url: url).data.settings.codeScale == 2.0)
    }

    @Test func streakCountsBackFromTodayOrYesterday() {
        var data = ProgressData()
        let cal = Calendar.current
        for back in [1, 2, 3] {
            let day = cal.date(byAdding: .day, value: -back, to: now)!
            data.days[DayKey.key(for: day)] = DayLog(answered: 2, correct: 1, spurts: 1)
        }
        let insights = Insights(content: store(), data: data)
        #expect(insights.streak(now: now) == 3)
        data.days[DayKey.key(for: now)] = DayLog(answered: 1, correct: 1, spurts: 0)
        #expect(Insights(content: store(), data: data).streak(now: now) == 4)
        #expect(Insights(content: store(), data: ProgressData()).streak(now: now) == 0)
    }
}

// MARK: - Mastery

@Suite struct InsightsTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func masteryNeedsCoverageNotJustLuck() {
        let content = store(["alpha"])
        let t = content.topic("alpha")!
        let p = ProgressStore(url: nil)
        let insights = { Insights(content: content, data: p.data) }
        #expect(insights().mastery(t) == 0)
        // Two right answers out of twelve must not read as mastery.
        p.record(t.questions[0], correct: true, now: now)
        p.record(t.questions[1], correct: true, now: now)
        #expect(insights().mastery(t) < 0.3)
        for q in t.questions { p.record(q, correct: true, now: now) }
        #expect(insights().mastery(t) == 1)
        // Missing a hard question costs more than missing an easy one.
        p.record(t.questions[0], correct: false, now: now)
        let easyMiss = insights().mastery(t)
        p.record(t.questions[0], correct: true, now: now)
        p.record(t.questions[11], correct: false, now: now)
        #expect(insights().mastery(t) < easyMiss)
    }

    @Test func weakAreasNeedTwoAttemptsAndAMiss() {
        let content = store(["alpha"])
        let t = content.topic("alpha")!
        let p = ProgressStore(url: nil)
        let recognise = t.questions.filter { $0.skill == .recognize }
        p.record(recognise[0], correct: false, now: now)
        #expect(Insights(content: content, data: p.data).weakAreas().isEmpty)
        p.record(recognise[1], correct: true, now: now)
        let areas = Insights(content: content, data: p.data).weakAreas()
        #expect(areas.map(\.skill) == [.recognize])
        #expect(Insights(content: content, data: p.data).mistakes.map(\.id) == [recognise[0].id])
    }
}

// MARK: - Session composition

@Suite struct SessionBuilderTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func build(_ mode: SessionMode, _ content: ContentStore, _ p: ProgressStore, size: Int = 5,
                       at date: Date? = nil) -> [Question] {
        var b = SessionBuilder(content: content, data: p.data, now: date ?? now, rng: SeededRNG(seed: 7))
        return b.build(mode, size: size)
    }

    @Test func aFreshLearnerStartsWithEasyQuestionsFromTheFirstTopic() {
        let content = store()
        let picked = build(.smart, content, ProgressStore(url: nil))
        #expect(picked.count == 5)
        #expect(Set(picked.map(\.id)).count == 5)
        #expect(picked.allSatisfy { $0.topicID == "alpha" })
        // Level 1 unlocks only difficulty 1 (four of them); the fifth has to be harder.
        #expect(picked.filter { $0.difficulty == 1 }.count == 4)
        #expect(picked.filter { $0.difficulty == 2 }.count == 1)
    }

    @Test func dueReviewsAndMissesComeBack() {
        let content = store()
        let p = ProgressStore(url: nil)
        let alpha = content.topic("alpha")!
        p.record(alpha.questions[0], correct: false, now: now)
        p.record(alpha.questions[1], correct: true, now: now)
        // Five minutes later the miss is not due yet; an hour later it is.
        #expect(!build(.smart, content, p, at: now.addingTimeInterval(300)).contains { $0.id == alpha.questions[0].id })
        let later = build(.smart, content, p, at: now.addingTimeInterval(3600))
        #expect(later.contains { $0.id == alpha.questions[0].id })
        #expect(!later.contains { $0.id == alpha.questions[1].id })
        #expect(Set(later.map(\.id)).count == later.count)
        #expect(build(.mistakes, content, p).map(\.id) == [alpha.questions[0].id])
    }

    @Test func spurtsInterleaveAnotherStartedTopic() {
        let content = store()
        let p = ProgressStore(url: nil)
        // Master alpha, start beta: focus moves to beta, with one recognise from alpha mixed in.
        for q in content.topic("alpha")!.questions.dropLast(2) { p.record(q, correct: true, now: now) }
        p.record(content.topic("beta")!.questions[0], correct: true, now: now)
        var b = SessionBuilder(content: content, data: p.data, now: now, rng: SeededRNG(seed: 3))
        #expect(b.focusTopic()?.id == "beta")
        let picked = b.build(.smart, size: 5)
        #expect(picked.count == 5)
        #expect(picked.filter { $0.topicID == "beta" }.count >= 3)
    }

    @Test func focusMovesToTheNextTopicOnceTheCurrentOneIsSolid() {
        let content = store()
        let p = ProgressStore(url: nil)
        for q in content.topic("alpha")!.questions.prefix(9) { p.record(q, correct: true, now: now) }
        let b = SessionBuilder(content: content, data: p.data, now: now)
        #expect(Insights(content: content, data: p.data).mastery(content.topic("alpha")!) >= 0.6)
        #expect(b.focusTopic()?.id == "beta")
    }

    @Test func drillsFilterBySkillAndStayInterleaved() {
        let content = store()
        let p = ProgressStore(url: nil)
        let picked = build(.skill(.complexity), content, p, size: 5)
        #expect(!picked.isEmpty)
        #expect(picked.allSatisfy { $0.skill == .complexity })
        let perTopic = Dictionary(grouping: picked, by: \.topicID).mapValues(\.count)
        #expect(perTopic.values.allSatisfy { $0 <= 2 })
        #expect(build(.focus(topic: "beta", skill: .debug), content, p, size: 3).first?.skill == .debug)
        #expect(build(.topic("gamma"), content, p, size: 3).allSatisfy { $0.topicID == "gamma" })
    }

    @Test func placementServesTheQueueInOrder() {
        let content = store()
        let p = ProgressStore(url: nil)
        let queue = SessionBuilder.placementQueue(for: content)
        p.startPlacement(queue: queue)
        #expect(build(.placement, content, p, size: 4).map(\.id) == Array(queue.prefix(4)))
    }

    @Test func sessionModelGradesRecordsAndFinishes() {
        let content = store(["alpha"])
        let p = ProgressStore(url: nil)
        let qs = Array(content.topic("alpha")!.questions.prefix(2))
        let s = SessionModel(mode: .topic("alpha"), title: "t", questions: qs)
        #expect(!s.canCheck)
        s.draft.choice = 1
        #expect(s.canCheck)
        s.check(progress: p)
        #expect(s.revealed && s.lastCorrect)
        s.next(progress: p)
        #expect(s.index == 1 && !s.revealed)
        s.check(progress: p, giveUp: true)
        #expect(s.results == [true, false])
        s.next(progress: p)
        #expect(s.finished)
        #expect(p.data.days.values.first?.spurts == 1)
        #expect(p.data.questions[qs[1].id]?.lastCorrect == false)
        // Shuffled presentation still maps back to the question's own indices.
        #expect(s.items[0].optionOrder.sorted() == [0, 1, 2, 3])
    }
}

// MARK: - Claude client

@Suite struct ClaudeTests {
    @Test func requestShape() throws {
        let client = ClaudeClient(apiKey: "test-key", model: .opus)
        let schema: [String: Any] = ["type": "object"]
        let request = try client.makeRequest(system: "sys", messages: [.init(role: "user", content: "hi")],
                                             maxTokens: 100, effort: "low", schema: schema, stream: true)
        #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "test-key")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(request.value(forHTTPHeaderField: "anthropic-beta") == "server-side-fallback-2026-07-01")
        let body = try #require(JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        #expect(body["model"] as? String == "claude-opus-5-5")
        #expect(body["stream"] as? Bool == true)
        #expect(body["fallbacks"] as? String == "default")
        #expect(body["thinking"] == nil)
        #expect(body["temperature"] == nil)
        let config = try #require(body["output_config"] as? [String: Any])
        #expect(config["effort"] as? String == "low")
        #expect((config["format"] as? [String: Any])?["type"] as? String == "json_schema")

        // Haiku has no server-side refusal fallback, so neither the field nor the beta is sent.
        let haiku = try ClaudeClient(apiKey: "k", model: .haiku)
            .makeRequest(system: "s", messages: [], maxTokens: 1, effort: "low", stream: false)
        #expect(haiku.value(forHTTPHeaderField: "anthropic-beta") == nil)
        let haikuBody = try #require(JSONSerialization.jsonObject(with: haiku.httpBody!) as? [String: Any])
        #expect(haikuBody["fallbacks"] == nil)
    }

    @Test func streamLines() {
        typealias C = ClaudeClient
        #expect(C.parseStreamLine("event: content_block_delta") == nil)
        #expect(C.parseStreamLine(#"data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hi \"there\""}}"#)
                == .text("Hi \"there\""))
        #expect(C.parseStreamLine(#"data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":""}}"#)
                == .other)
        #expect(C.parseStreamLine(#"data: {"type":"message_delta","delta":{"stop_reason":"refusal"},"usage":{"output_tokens":1}}"#)
                == .stop(reason: "refusal"))
        #expect(C.parseStreamLine(#"data: {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#)
                == .error(type: "overloaded_error", message: "Overloaded"))
        #expect(C.parseStreamLine(#"data: {"type":"message_stop"}"#) == .other)
        #expect(C.parseStreamLine("data: not json") == nil)
    }

    @Test func completionsAndErrors() throws {
        typealias C = ClaudeClient
        let ok = #"{"content":[{"type":"thinking","thinking":""},{"type":"text","text":"{\"a\":1}"}],"stop_reason":"end_turn"}"#
        #expect(try C.parseCompletion(Data(ok.utf8)) == #"{"a":1}"#)
        let refusal = #"{"content":[],"stop_reason":"refusal"}"#
        #expect(throws: ClaudeError.refused) { try C.parseCompletion(Data(refusal.utf8)) }
        let cut = #"{"content":[{"type":"text","text":"{"}],"stop_reason":"max_tokens"}"#
        #expect(throws: ClaudeError.truncated) { try C.parseCompletion(Data(cut.utf8)) }
        #expect(throws: ClaudeError.badResponse) { try C.parseCompletion(Data("nope".utf8)) }

        let body = #"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#
        let error = C.parseError(status: 401, body: Data(body.utf8))
        #expect(error == .http(status: 401, type: "authentication_error", message: "invalid x-api-key"))
        #expect(error.errorDescription?.contains("Settings") == true)
        #expect(C.parseError(status: 529, body: Data()).errorDescription?.contains("busy") == true)
    }

    @Test func generatedQuestionsAreValidated() throws {
        let t = topic("alpha")
        let json = """
        {"questions":[
          {"skill":"complexity","difficulty":3,"prompt":"Cost?","code":"","options":["O(1)","O(n)","O(log n)","O(n^2)"],"answer":1,"explanation":"Because."},
          {"skill":"trace","difficulty":2,"prompt":"Dup options","code":"int x = 1;","options":["1","1","2","3"],"answer":0,"explanation":"e"},
          {"skill":"concept","difficulty":2,"prompt":"Three options","code":"","options":["a","b","c"],"answer":0,"explanation":"e"}
        ]}
        """
        let qs = try QuestionGenerator.parse(json, topic: t)
        #expect(qs.count == 1)
        #expect(qs[0].topicID == "alpha" && qs[0].isGenerated && qs[0].code == nil)
        #expect(qs[0].skill == .complexity && qs[0].answer == 1)

        let grade = try JSONDecoder().decode(ExplainBackGrade.self, from: Data(
            #"{"score":3,"verdict":"Good.","gotRight":["pattern"],"missed":[],"followUp":"What if k is huge?"}"#.utf8))
        #expect(grade.score == 3 && grade.missed.isEmpty)
    }

    @Test func tutorContextDescribesTheLearnersAnswer() {
        let q = choice("alpha-q01", answer: 2)
        var draft = Draft(for: q)
        draft.choice = 0
        let text = TutorContext.describe(q, draft: draft, correct: false)
        #expect(text.contains("Option 1 [LEARNER PICKED]"))
        #expect(text.contains("Option 3 [CORRECT]"))
        #expect(text.contains("the learner was wrong"))
    }
}

// MARK: - Misc

@Suite struct MiscTests {
    @Test func reminderTimesSpreadAcrossTheWindow() {
        let times = Reminders.times(start: 9, end: 21, count: 4)
        #expect(times.map(\.hour) == [10, 13, 16, 19])
        #expect(times.map(\.minute) == [30, 30, 30, 30])
        #expect(Reminders.times(start: 8, end: 9, count: 1).first! == (8, 30))
        #expect(Reminders.times(start: 9, end: 21, count: 0).isEmpty)
    }

    @Test func recallItemsCoverTemplateAndProblems() {
        let t = topic("alpha")
        let items = RecallItem.items(for: t)
        #expect(items.map(\.id) == ["template:alpha", "problem:alpha-p1"])
        let p = ProgressStore(url: nil)
        let content = store(["alpha"])
        #expect(Insights(content: content, data: p.data).recallQueue().isEmpty)
        p.setSkipReading("alpha", true)
        #expect(Insights(content: content, data: p.data).recallQueue().first?.isTemplate == true)
        p.recordRecall("template:alpha", grade: .gotIt)
        #expect(Insights(content: content, data: p.data).recallQueue().map(\.id) == ["problem:alpha-p1"])
    }

    @Test func highlighterKeepsEveryCharacter() {
        let code = "var d = new Dictionary<char, int>(); // count\nif (s[i] == 'a' && x >= 10) return \"a\\\"b\";"
        #expect(String(CSharp.highlight(code).characters) == code)
        #expect(String(Prose.attributed("Use `a[i]` and **bold** with List<int> * 2").characters)
                == "Use a[i] and bold with List<int> * 2")
    }
}

// MARK: - Bundled content

@Suite struct BundledContentTests {
    @Test func everyListedTopicLoadsCleanly() {
        let content = ContentStore()
        #expect(content.loadErrors.isEmpty, "\(content.loadErrors)")
        #expect(!content.orderedTopics.isEmpty)
        for topic in content.orderedTopics {
            let wellFormed = topic.questions.allSatisfy { $0.isWellFormed }
            #expect(wellFormed, "\(topic.id)")
            #expect(topic.questions.allSatisfy { $0.topicID == topic.id }, "\(topic.id)")
            #expect(!topic.lesson.template.isEmpty)
        }
        let ids = content.allQuestions.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    /// A question whose answer is another lesson's technique points at a real, different lesson.
    @Test func answerTopicsResolve() {
        let content = ContentStore()
        let tagged = content.allQuestions.filter { $0.uses != nil }
        #expect(tagged.count > 50)
        for q in tagged {
            #expect(content.topic(q.uses ?? "") != nil && q.uses != q.topicID, "\(q.id)")
        }
        let twoSum = content.allQuestions.first { $0.id == "two-pointers-opposite-q02" }
        #expect(twoSum?.uses == "hash-tables")
    }

    @Test func placementCoversEveryTopic() {
        let content = ContentStore()
        let queue = SessionBuilder.placementQueue(for: content)
        let topics = Set(queue.compactMap { content.question($0)?.topicID })
        #expect(topics.count == content.orderedTopics.count)
        #expect(Set(queue).count == queue.count)
    }
}

// MARK: - Deep dives and copying

@Suite struct DeepDiveTests {
    @Test func lessonDecodesWithAndWithoutDeepDive() throws {
        let base = #""idea":"i","whenToUse":[],"notWhen":[],"template":"t","templateNotes":[],"walkthrough":"w","time":"O(n)","space":"O(1)","complexityWhy":"c","pitfalls":[],"csharpTips":[]"#
        let plain = try JSONDecoder().decode(Lesson.self, from: Data("{\(base)}".utf8))
        #expect(plain.deepDive == nil)

        let deep = #","deepDive":[{"title":"What it is","blocks":[{"text":"A **heap**."},{"figure":"1 2 3"},{"code":"int x;"},{"bullets":["a","b"]}]}]"#
        let lesson = try JSONDecoder().decode(Lesson.self, from: Data("{\(base)\(deep)}".utf8))
        let section = try #require(lesson.deepDive?.first)
        #expect(section.title == "What it is")
        #expect(section.blocks.map(\.text) == ["A **heap**.", nil, nil, nil])
        #expect(section.blocks[1].figure == "1 2 3")
        #expect(section.blocks[2].code == "int x;")
        #expect(section.blocks[3].bullets == ["a", "b"])
    }

    @Test func deskPracticeLinksResolve() throws {
        let content = ContentStore()
        let basics = try #require(content.topic("csharp-basics"))
        #expect(basics.questions.allSatisfy { $0.deskPractice != nil })
        #expect(content.question("csharp-basics-q03")?.deskPractice?.problemID == "hash-tables-p1")
        for question in content.allQuestions {
            if let practice = question.deskPractice {
                #expect(content.problem(practice.problemID) != nil)
                #expect(!practice.prompt.isEmpty)
            }
        }
    }

    @Test func bundledDeepDivesAreWellFormed() throws {
        let content = ContentStore()
        for id in ["heap", "dp-1d", "dp-grid-sequences", "dp-knapsack"] {
            let topic = try #require(content.topic(id))
            #expect((topic.lesson.deepDive ?? []).count >= 6, "\(id)")
        }
        for topic in content.orderedTopics {
            for section in topic.lesson.deepDive ?? [] {
                #expect(!section.title.isEmpty && !section.blocks.isEmpty, "\(topic.id)")
                for block in section.blocks {
                    let set = [block.text != nil, block.code != nil, block.figure != nil, block.bullets != nil]
                    #expect(set.filter { $0 }.count == 1, "\(topic.id): \(section.title)")
                }
            }
        }
    }

    @Test func lessonExportHasEverySectionInOrder() {
        var l = lesson
        l.deepDive = [LessonSection(title: "From zero", blocks: [
            LessonBlock(text: "Para."), LessonBlock(code: "int x = 1;"),
            LessonBlock(figure: "a b"), LessonBlock(bullets: ["one", "two"]),
        ])]
        l.headings = ["template": "Checklist"]
        let t = Topic(id: "x", title: "X", tagline: "tag", lesson: l, problems: [], questions: [])
        let text = Export.lesson(t)
        #expect(text.hasPrefix("# X\n\ntag\n\n## The idea\n\ni\n\n## From zero\n\nPara.\n\n```csharp\nint x = 1;\n```\n\n```\na b\n```\n\n- one\n- two\n\n## Reach for it when"))
        #expect(text.contains("## Checklist\n\n```csharp\nint x = 1;\nreturn x;\n```"))
        #expect(text.contains("Time: O(n). Space: O(1)."))
        #expect(Export.template(t) == "X: Checklist\n\n```csharp\nint x = 1;\nreturn x;\n```")
    }

    @Test func questionExportHidesTheAnswerUntilAnswered() {
        var q = choice("x-q01", answer: 2)
        q.code = "int a = 1;"
        var rng = SeededRNG(seed: 7)
        let item = SessionItem(q, rng: &rng)
        let before = Export.question(item)
        #expect(before.hasPrefix("Multiple choice: p\n\n```csharp\nint a = 1;\n```"))
        // Options are listed in the order shown on screen.
        let shown = item.optionOrder.map { ["a", "b", "c", "d"][$0] }
        #expect(before.contains("Option 1: \(shown[0])") && before.contains("Option 4: \(shown[3])"))
        #expect(!before.contains("CORRECT") && !before.contains("explanation"))

        var draft = Draft(for: q)
        draft.choice = 0
        let after = Export.answered(item, draft: draft, correct: false, topic: topic("x"))
        #expect(after.hasPrefix("Topic: X"))
        #expect(after.contains("[CORRECT]") && after.contains("[LEARNER PICKED]"))
        #expect(after.contains("The app's explanation: e"))
    }

    @Test func problemExportWithAndWithoutSolution() {
        let t = topic("alpha")
        let p = t.problems[0]
        #expect(!Export.problem(p, topic: t, withSolution: false).contains("return 1;"))
        #expect(Export.problem(p, topic: t, withSolution: true).contains("## Solution\n\n```csharp\nreturn 1;\n```"))
    }
}

@Suite struct TraceTests {
    @Test func optionalTracesDecodeAndExport() throws {
        let json = #"{"id":"x-p1","title":"P","difficulty":"Easy","prompt":"p","insight":"i","code":"return 1;","time":"O(1)","space":"O(1)","complexityWhy":"c","trace":"a  b\n1  2"}"#
        let p = try JSONDecoder().decode(Problem.self, from: Data(json.utf8))
        #expect(p.trace == "a  b\n1  2")
        let t = topic("x")
        #expect(Export.problem(p, topic: t, withSolution: true).contains("## Insight\n\ni\n\n```\na  b\n1  2\n```"))
        #expect(t.problems[0].trace == nil)

        var l = lesson
        l.walkthroughTrace = "step  value"
        #expect(LessonText(l).walkthrough == "## Walkthrough\n\nw\n\n```\nstep  value\n```")
    }
}

@Suite struct LessonLinkTests {
    @Test func linksRenderAsTitlesAndExportAsPlainText() {
        let saved = Prose.topicTitles
        defer { Prose.topicTitles = saved }
        Prose.topicTitles = ["dp-knapsack": "Dynamic Programming (Knapsack Style)"]

        let text = "See the {{dp-knapsack}} lesson, or {{heap|a heap}}. `x = {{1}}` and {{ not a link }}."
        let segments = Prose.linkSegments("See the {{dp-knapsack}} lesson, or {{heap|a heap}}.")
        #expect(segments.map(\.text) == ["See the ", "Dynamic Programming (Knapsack Style)", " lesson, or ", "a heap", "."])
        #expect(segments.map(\.topic) == [nil, "dp-knapsack", nil, "heap", nil])
        #expect(Prose.plain("See the {{dp-knapsack}} lesson.") == "See the Dynamic Programming (Knapsack Style) lesson.")
        #expect(Prose.plain("no links here") == "no links here")

        let attributed = Prose.attributed(text)
        let shown = String(attributed.characters)
        #expect(shown == "See the Dynamic Programming (Knapsack Style) lesson, or a heap. x = {{1}} and {{ not a link }}.")
        let links = attributed.runs.compactMap { $0.link }
        #expect(links.map(\.absoluteString) == ["algoreps://topic/dp-knapsack", "algoreps://topic/heap"])
        #expect(Prose.topicID(from: links[0]) == "dp-knapsack")
        #expect(Prose.topicID(from: URL(string: "https://example.com/topic/x")!) == nil)
    }

    @Test func everyBundledLinkPointsAtARealLesson() {
        let content = ContentStore()
        let ids = Set(content.orderedTopics.map(\.id))
        for topic in content.orderedTopics {
            var texts = [topic.lesson.idea, topic.lesson.walkthrough, topic.lesson.complexityWhy]
            texts += topic.lesson.whenToUse + topic.lesson.notWhen + topic.lesson.templateNotes
            texts += topic.lesson.pitfalls + topic.lesson.csharpTips
            for section in topic.lesson.deepDive ?? [] {
                for block in section.blocks { texts += [block.text].compactMap { $0 } + (block.bullets ?? []) }
            }
            texts += topic.problems.flatMap { [$0.prompt, $0.insight, $0.complexityWhy] }
            texts += topic.questions.map(\.explanation)
            for text in texts {
                for segment in Prose.linkSegments(text) {
                    if let id = segment.topic { #expect(ids.contains(id) && id != topic.id, "\(topic.id): \(id)") }
                }
            }
        }
    }
}


// MARK: - Teach, then test

/// A topic whose questions are tagged with lesson cards: two deep-dive sections, so
/// the cards are 0 idea, 1 and 2 sections, 3 when, 4 template, 5 costs.
func taughtTopic(_ id: String) -> Topic {
    var l = lesson
    l.deepDive = [LessonSection(title: "First", blocks: [LessonBlock(text: "one")]),
                  LessonSection(title: "Second", blocks: [LessonBlock(text: "two")])]
    var qs: [Question] = []
    for n in 1...12 {
        var q = choice(String(format: "%@-q%02d", id, n), skill: Skill.allCases[n % 6], difficulty: 1 + n % 3)
        q.after = (n - 1) / 2            // two base questions per card
        qs.append(q)
    }
    for card in 0..<6 {
        var c = choice(String(format: "%@-c%02d", id, card + 1), skill: .concept, difficulty: 1)
        c.after = card
        qs.append(c)
    }
    return Topic(id: id, title: id.capitalized, tagline: "t", lesson: l, problems: [], questions: qs)
}

@Suite struct TeachThenTestTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let content = ContentStore(tracks: [Track(id: "t", title: "T", subtitle: "s", symbol: "star", topics: ["alpha", "beta"])],
                               topics: [taughtTopic("alpha"), taughtTopic("beta")])

    @Test func cardsFollowTheLessonOrder() {
        let cards = content.topic("alpha")!.cards
        #expect(cards.map(\.index) == [0, 1, 2, 3, 4, 5])
        #expect(cards.map(\.title) == ["The idea", "First", "Second", "Reach for it when", "Template",
                                       "Complexity and pitfalls"])
        #expect(cards[2].kind == .section(1))
    }

    @Test func checkIdsBelongToTheirTopic() {
        let q = content.question("alpha-c03")!
        #expect(q.isCheck && q.topicID == "alpha")
        #expect(!content.question("alpha-q03")!.isCheck)
        var generated = choice("gen-c12")
        generated.topic = "alpha"
        #expect(!generated.isCheck && generated.topicID == "alpha")
    }

    @Test func aFreshSpurtTeachesBeforeItTests() {
        var b = SessionBuilder(content: content, data: ProgressData(), now: now, rng: SeededRNG(seed: 1))
        let plan = b.plan(.smart, size: 5)
        // Card 0, its questions, card 1, its questions: nothing from an unread card.
        #expect(plan.first?.card?.index == 0)
        #expect(plan.compactMap(\.card).map(\.index) == [0])
        var read = -1
        for step in plan {
            if let card = step.card { read = card.index }
            if let q = step.question { #expect((q.after ?? 0) <= read, "\(q.id) asked before its card") }
        }
        // The check written for the card comes first after it.
        #expect(plan[1].question?.id == "alpha-c01")
        #expect(plan.compactMap(\.question).allSatisfy { $0.topicID == "alpha" })
    }

    @Test func readingACardUnlocksItsQuestionsAndTheNextCardFollows() {
        let p = ProgressStore(url: nil)
        let alpha = content.topic("alpha")!
        #expect(!Insights(content: content, data: p.data).isUnlocked(content.question("alpha-q01")!))
        p.markCardRead("alpha", 0)
        let insights = Insights(content: content, data: p.data)
        #expect(insights.isStarted(alpha))
        #expect(insights.readThrough(alpha) == 1)
        #expect(insights.nextCard(alpha)?.index == 1)
        #expect(insights.isUnlocked(content.question("alpha-q01")!))     // after 0
        #expect(!insights.isUnlocked(content.question("alpha-q03")!))    // after 1

        // Three unlocked questions wait (c01, q01, q02), one within level 1: the spurt asks
        // it, then teaches card 1.
        var b = SessionBuilder(content: content, data: p.data, now: now, rng: SeededRNG(seed: 2))
        let plan = b.plan(.topic("alpha"), size: 5)
        #expect(plan.compactMap(\.card).first?.index == 1)
        #expect(plan.compactMap(\.question).allSatisfy { ($0.after ?? 0) <= 2 })
    }

    @Test func aLessonInProgressIsFinishedBeforeAnotherStarts() {
        let p = ProgressStore(url: nil)
        // Beta was practised before, and is weaker, but alpha comes first and is unread.
        p.record(content.question("beta-q01")!, correct: false, now: now)
        var b = SessionBuilder(content: content, data: p.data, now: now, rng: SeededRNG(seed: 6))
        #expect(b.focusTopic()?.id == "alpha")
        // Once beta's lesson is under way it is the one to continue, whatever the order.
        p.markCardRead("beta", 0)
        b = SessionBuilder(content: content, data: p.data, now: now, rng: SeededRNG(seed: 6))
        #expect(b.focusTopic()?.id == "beta")
        #expect(b.plan(.smart, size: 5).compactMap(\.card).first == content.topic("beta")!.cards[1])
        // A skipped lesson is never "pending".
        p.setSkipReading("beta", true)
        b = SessionBuilder(content: content, data: p.data, now: now, rng: SeededRNG(seed: 6))
        #expect(!b.lessonPending(content.topic("beta")!))
        #expect(b.focusTopic()?.id == "alpha")
    }

    @Test func cardsMustBeReadInOrderToUnlock() {
        let p = ProgressStore(url: nil)
        p.markCardRead("alpha", 2)            // skipped ahead on the lesson page
        let insights = Insights(content: content, data: p.data)
        #expect(insights.readThrough(content.topic("alpha")!) == 0)
        #expect(!insights.isUnlocked(content.question("alpha-q05")!))    // after 2, but 0 and 1 unread
    }

    @Test func skippingTheLessonUnlocksEverything() {
        let p = ProgressStore(url: nil)
        p.setSkipReading("alpha", true)
        let insights = Insights(content: content, data: p.data)
        #expect(insights.isUnlocked(content.question("alpha-q12")!))
        #expect(insights.nextCard(content.topic("alpha")!) == nil)
        var b = SessionBuilder(content: content, data: p.data, now: now, rng: SeededRNG(seed: 3))
        #expect(b.plan(.topic("alpha"), size: 5).allSatisfy { $0.card == nil })
    }

    @Test func drillsOnlyUseTaughtMaterial() {
        let p = ProgressStore(url: nil)
        var b = SessionBuilder(content: content, data: p.data, now: now, rng: SeededRNG(seed: 4))
        #expect(b.plan(.skill(.concept), size: 5).isEmpty)
        p.markCardRead("alpha", 0)
        b = SessionBuilder(content: content, data: p.data, now: now, rng: SeededRNG(seed: 4))
        let drill = b.build(.skill(.concept), size: 5)
        #expect(!drill.isEmpty)
        #expect(drill.allSatisfy { $0.topicID == "alpha" && $0.after == 0 })
    }

    @Test func aSessionWalksCardsAndQuestions() {
        let p = ProgressStore(url: nil)
        var b = SessionBuilder(content: content, data: p.data, now: now, rng: SeededRNG(seed: 5))
        let s = SessionModel(mode: .smart, title: "Spurt", plan: b.plan(.smart, size: 3))
        #expect(s.currentCard?.index == 0 && s.current == nil)
        #expect(s.outcome(at: 0) == nil)
        s.next(progress: p)                                   // "Got it"
        #expect(p.data.topics["alpha"]?.cardsRead == [0])
        #expect(s.outcome(at: 0) == .read)
        #expect(s.current?.question.id == "alpha-c01")
        s.next(progress: p)                                   // not answered yet: stays
        #expect(s.index == 1)
        s.draft.choice = 1
        s.check(progress: p)
        #expect(s.outcome(at: 1) == .right)
        while !s.finished {
            if s.current != nil, !s.revealed { s.check(progress: p, giveUp: true) }
            s.next(progress: p)
        }
        #expect(s.cardsRead == 1 && s.items.count == 2 && s.results.count == 2)
        #expect(p.data.topics["alpha"]?.readThrough == 1)
    }

    @Test func levelsDropAfterARunOfMissesAndPlacementIsCautious() {
        #expect(ProgressStore.placementLevel([true, true]) == 2)
        #expect(ProgressStore.placementLevel([true, false]) == 1)
        #expect(ProgressStore.shouldDemote([false, false, true, false, false]))
        #expect(!ProgressStore.shouldDemote([false, true, true, false, false]))
        #expect(!ProgressStore.shouldDemote([false, false, false, false]))
        let p = ProgressStore(url: nil)
        p.mutate { $0.topics["alpha", default: TopicStat()].level = 3 }
        for n in 1...5 { p.record(content.question(String(format: "alpha-q%02d", n))!, correct: false, now: now) }
        #expect(p.data.topics["alpha"]?.level == 2)
        #expect(p.data.topics["alpha"]?.recent == [])
    }

    @Test func progressSavedByAnOlderBuildStillLoads() throws {
        // The shape written before lesson cards existed: no cardsRead, no skipReading.
        let legacy = #"{"questions":{"alpha-q01":{"attempts":2,"correct":1,"box":0,"due":"2026-11-28T10:00:00Z","lastAnswered":"2026-11-28T09:50:00Z","lastCorrect":false}},"topics":{"alpha":{"level":3,"recent":[true,false],"lessonRead":true,"placement":[true,true]}},"days":{"2026-11-28":{"answered":6,"correct":1,"spurts":1}},"recall":{},"deskList":[],"placementQueue":["beta-q01"],"placementTotal":4,"generated":[],"explainBack":[],"settings":{"spurtSize":5,"remindersOn":false,"reminderStartHour":9,"reminderEndHour":21,"reminderCount":4,"model":"claude-opus-5-5","codeScale":1,"wrapCode":true}}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let data = try decoder.decode(ProgressData.self, from: Data(legacy.utf8))
        #expect(data.questions["alpha-q01"]?.attempts == 2)
        #expect(data.topics["alpha"]?.level == 3)
        #expect(data.topics["alpha"]?.cardsRead == [])
        #expect(data.topics["alpha"]?.skipReading == false)
        #expect(data.placementQueue == ["beta-q01"])
        // A question answered before the change stays available for review.
        #expect(Insights(content: content, data: data).isUnlocked(content.question("alpha-q01")!))
    }
}


// MARK: - Interview plan

@Suite struct PlanTests {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return c
    }()

    static func day(_ d: Int, hour: Int = 15) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: d > 30 ? 12 : 11, day: d > 30 ? d - 30 : d, hour: hour))!
    }

    /// Three taught topics (6 cards each); the plan studies gamma first and keeps two
    /// review days before an interview on 10 December at 9:00.
    let content = ContentStore(
        tracks: [Track(id: "t", title: "T", subtitle: "s", symbol: "star", topics: ["alpha", "beta", "gamma"])],
        topics: [taughtTopic("alpha"), taughtTopic("beta"), taughtTopic("gamma")],
        plan: StudyPlan(date: "2026-12-10", time: "09:00", reviewDays: 2, order: [
            .init(id: "gamma", tier: 1, why: "w"), .init(id: "alpha", tier: 1, why: "w"),
            .init(id: "beta", tier: 2, why: "w"),
        ]))

    private func planner(_ data: ProgressData, on date: Date) -> Planner {
        var data = data
        data.settings.interviewDate = Self.calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 9))
        return Planner(content: content, data: data, now: date, calendar: Self.calendar)
    }

    @Test func countdownAndReviewDays() {
        let p = planner(ProgressData(), on: Self.day(28))            // 28 November
        #expect(p.daysLeft == 12)
        #expect(p.learningDaysLeft == 10 && !p.inReview)
        #expect(planner(ProgressData(), on: Self.day(37)).learningDaysLeft == 1)     // 7 December
        #expect(planner(ProgressData(), on: Self.day(38)).inReview)                  // 8 December
        #expect(planner(ProgressData(), on: Self.day(40, hour: 7)).daysLeft == 0)    // the morning itself
        #expect(planner(ProgressData(), on: Self.day(41)).interviewPassed)
        #expect(!planner(ProgressData(), on: Self.day(41)).inReview)
    }

    @Test func paceNeededAndForecast() {
        var data = ProgressData()
        data.days[DayKey.key(for: Self.day(35))] = DayLog(smartSpurts: 2, smartCards: 4)
        data.settings.dailySpurts = 2                // observed: 4 cards a day
        let p = planner(data, on: Self.day(36))      // 6 December: 2 learning days left
        #expect(p.cardsLeft(throughTier: 1) == 12)
        #expect(p.spurtsNeededPerDay == 3)           // 12 cards / 2 per spurt / 2 days
        let rows = p.rows
        #expect(rows.map(\.topic.id) == ["gamma", "alpha", "beta"])
        // 8 cards fit in two days: gamma (6) is finished on the second day, alpha is not reached.
        #expect(rows[0].finishBy == Self.calendar.startOfDay(for: Self.day(37)))
        #expect(rows[1].finishBy == nil && rows[2].finishBy == nil)
        #expect(p.mustKnowMissed.map(\.topic.id) == ["alpha"])

        data.settings.dailySpurts = 3
        #expect(planner(data, on: Self.day(36)).mustKnowMissed.isEmpty)
        // Cards already read, and lessons the learner skipped, come off the list.
        data.topics["gamma", default: TopicStat()].cardsRead = [0, 1]
        data.topics["alpha", default: TopicStat()].skipReading = true
        #expect(planner(data, on: Self.day(36)).cardsLeft(throughTier: 1) == 4)
    }

    @Test func lessonsFollowThePlanOrderUnlessSwitchedOff() {
        var data = ProgressData()
        data.settings.interviewDate = Self.day(40)
        var b = SessionBuilder(content: content, data: data, now: Self.day(28), rng: SeededRNG(seed: 1))
        #expect(b.focusTopic()?.id == "gamma")
        #expect(b.plan(.smart, size: 5).first?.card?.topicID == "gamma")
        data.settings.followPlan = false
        b = SessionBuilder(content: content, data: data, now: Self.day(28), rng: SeededRNG(seed: 1))
        #expect(b.focusTopic()?.id == "alpha")
    }

    @Test func reviewDaysStartNothingNew() {
        let p = ProgressStore(url: nil)
        p.mutate { $0.settings.interviewDate = Self.day(40) }
        // Gamma is half read, and one of its questions was missed long ago.
        p.markCardRead("gamma", 0)
        p.record(content.question("gamma-c01")!, correct: false, now: Self.day(30))
        let onReviewDay = Self.calendar.date(byAdding: .day, value: -1, to: Self.day(40))!
        var b = SessionBuilder(content: content, data: p.data, now: onReviewDay, rng: SeededRNG(seed: 2))
        let plan = b.plan(.smart, size: 5)
        // The lesson under way may continue, and the missed question comes back...
        #expect(plan.compactMap(\.question).contains { $0.id == "gamma-c01" })
        #expect(plan.allSatisfy { ($0.card?.topicID ?? $0.question!.topicID) == "gamma" })

        // ...but with no lesson under way, a review-day spurt opens no new one.
        let fresh = ProgressStore(url: nil)
        fresh.mutate { $0.settings.interviewDate = Self.day(40) }
        b = SessionBuilder(content: content, data: fresh.data, now: onReviewDay, rng: SeededRNG(seed: 2))
        #expect(b.plan(.smart, size: 5).allSatisfy { $0.card == nil })
    }

    @Test func theBundledPlanCoversEveryTopicOnce() throws {
        let bundled = ContentStore()
        let plan = try #require(bundled.plan)
        #expect(Set(plan.order.map(\.id)) == Set(bundled.orderedTopics.map(\.id)))
        #expect(plan.order.count == bundled.orderedTopics.count)
        // No date is bundled: the learner sets their own.
        #expect(plan.interviewDate == nil && plan.reviewDays == 2)
        #expect(plan.order.first?.tier == 1)
    }

    @Test func settingsFromBeforeThePlanStillLoad() throws {
        let old = #"{"spurtSize":5,"remindersOn":false,"reminderStartHour":9,"reminderEndHour":21,"reminderCount":4,"model":"claude-opus-5-5","codeScale":1,"wrapCode":true}"#
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(old.utf8))
        #expect(settings.interviewDate == nil && settings.followPlan && settings.dailySpurts == 10)
    }
}


@Suite struct RefresherTests {
    @Test func assistanceDoesNotPromoteOrCountAsIndependent() {
        let p = ProgressStore(url: nil)
        let q = choice("alpha-q01")
        for _ in 0..<3 { p.record(q, correct: true, assisted: true) }
        #expect(p.data.questions[q.id]?.independentAttempts == 0)
        #expect(p.data.questions[q.id]?.assistedAttempts == 3)
        #expect(p.data.topics["alpha"]?.level == 1)
        #expect(Insights(content: store(["alpha"]), data: p.data).mastery(of: [q]) == 0)
        p.record(q, correct: true)
        #expect(Insights(content: store(["alpha"]), data: p.data).mastery(of: [q]) == 1)
    }

    @Test func snapshotRestoresShuffledDraftAndDoesNotGradeTwice() throws {
        let p = ProgressStore(url: nil)
        let q = choice("alpha-q01")
        let s = SessionModel(mode: .smart, title: "Resume", questions: [q])
        s.attach(progress: p)
        s.draft.choice = 1
        s.assisted = true
        let saved = try #require(p.data.savedSession)
        #expect(saved.isValid)
        let roundTrip = try JSONDecoder().decode(SessionSnapshot.self, from: JSONEncoder().encode(saved))
        let restored = SessionModel(snapshot: roundTrip)
        #expect(restored.draft.choice == 1 && restored.assisted)
        #expect(restored.items[0].optionOrder == s.items[0].optionOrder)
        restored.attach(progress: p)
        restored.check(progress: p)
        let answered = try #require(p.data.savedSession)
        #expect(answered.isValid)
        let again = SessionModel(snapshot: answered)
        again.check(progress: p)
        #expect(p.data.questions[q.id]?.attempts == 1)
        again.attach(progress: p)
        again.next(progress: p)
        #expect(p.data.savedSession == nil)
        var corrupt = saved
        corrupt.draft.choice = 99
        #expect(!corrupt.isValid)
    }

    @Test func reviewOnlySpurtsReduceForecastAndCardsKeepTheirIDs() throws {
        let p = ProgressStore(url: nil)
        p.finishSpurt(newCards: 1, smart: true)
        p.finishSpurt(newCards: 0, smart: true)
        let planner = Planner(content: ContentStore(), data: p.data)
        #expect(planner.cardsPerSpurt == 0.5)
        let content = ContentStore()
        let basics = try #require(content.topic("csharp-basics"))
        #expect(basics.questions.count == 12)
        #expect(basics.questions.allSatisfy { $0.after != nil && $0.isWellFormed })
        let graph = try #require(content.topic("bfs-graph"))
        let card = graph.cards[10]
        #expect(card.studyPages(in: graph).count > 1)
        #expect(card.id == "bfs-graph#10")
    }
}

// MARK: - Writing from memory

@Suite struct WriteTests {
    @Test func diffIgnoresLayoutButNotNames() {
        let reference = "int F(int n) {\n    if (n == 0) return 1; // base\n    return n * F(n - 1);\n}"
        let typed = "int F(int n)\n{\n  if(n==0) return 1;\n\n  return n*F(n-1);\n}"
        #expect(CodeDiff.compare(typed: typed, reference: reference).clean)

        let renamed = "int F(int k) {\n    if (k == 0) return 1;\n    return k * F(k - 1);\n}"
        let d = CodeDiff.compare(typed: renamed, reference: reference)
        #expect(!d.clean)
        #expect(d.matched == 1)
        #expect(d.referenceCount == 4)
    }

    @Test func diffMarksMissingBeforeExtra() {
        let d = CodeDiff.compare(typed: "a();\nx();\nc();", reference: "a();\n    b();\nc();")
        // Lines keep their own indentation for display.
        #expect(d.lines == [.same("a();"), .missing("    b();"), .extra("x();"), .same("c();")])
        #expect(d.score == 2.0 / 3.0)
        let empty = CodeDiff.compare(typed: "", reference: "a();")
        #expect(empty.lines == [.missing("a();")] && empty.score == 0)
    }

    @Test func cleanSittingsSpaceOutAndAMissResets() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        var r = WriteRecord()
        r.recordSitting(clean: true, score: 1, now: now)
        #expect(r.due == now.addingTimeInterval(86_400))
        r.recordSitting(clean: true, score: 1, now: now)
        #expect(r.due == now.addingTimeInterval(3 * 86_400))
        #expect(r.streak == 2 && r.cleanSittings == 2)
        r.recordSitting(clean: false, score: 0.5, now: now)
        #expect(r.streak == 0 && r.isDue(now) && r.sittings == 3)
    }

    @Test func catalogCoversTheAlgorithmTemplates() {
        let content = ContentStore()
        let topics = WriteCatalog.topics(content)
        #expect(topics.count >= 25)
        #expect(topics.contains { $0.id == "backtracking-aggregation" })
        #expect(topics.contains { $0.id == "dfs-graph" })
        #expect(!topics.contains { $0.id == "csharp-basics" || $0.id == "oop-solid" })
        let items = WriteCatalog.items(content)
        #expect(Set(items.map(\.id)).count == items.count)
        #expect(items.allSatisfy { !$0.code.isEmpty && !$0.notes.isEmpty })
        #expect(items.filter { $0.kind == .problem }.count >= 100)
        // A reference always matches itself, so a perfect typing can be clean.
        #expect(items.allSatisfy { CodeDiff.compare(typed: $0.code, reference: $0.code).clean })
    }

    @Test func oldProgressWithoutWritesStillLoads() throws {
        let data = try JSONDecoder().decode(ProgressData.self, from: Data("{}".utf8))
        #expect(data.writes.isEmpty)
    }
}

// MARK: - Rehearsal mode

@Suite struct RehearsalTests {
    static let reply = """
    {"steps":[
      {"number":2,"say":"Can the array be empty? I'll assume it has at least two numbers.","why":"Shows you check inputs."},
      {"number":1,"say":"I'm given numbers and a target,\\nand return two indices.","why":"Confirms you understood."},
      {"number":1,"say":"Second answer for step one wins.","why":"Later entry replaces earlier."},
      {"number":11,"say":"Out of range.","why":""},
      {"number":3,"say":"","why":"Empty say is dropped."}
    ]}
    """

    @Test func parsesStepsInOrderDroppingBadOnes() {
        let steps = try! #require(GrindRehearsal.parse(Self.reply, count: 10))
        #expect(steps.map(\.number) == [1, 2])
        #expect(steps[0].say == "Second answer for step one wins.")
        #expect(steps[1].why == "Shows you check inputs.")
        #expect(GrindRehearsal.parse("not json", count: 10) == nil)
        #expect(GrindRehearsal.parse("{\"steps\":[]}", count: 10) == nil)
    }

    @Test func editorSpacesTheNotesAndPutsTheCodeUnderStep7() {
        let steps = [
            GrindRehearsal.Step(number: 1, say: "Restate it.\nSecond line.", why: ""),
            GrindRehearsal.Step(number: 7, say: "seen holds each value's index.", why: ""),
            GrindRehearsal.Step(number: 8, say: "Trace it.", why: ""),
        ]
        let text = GrindRehearsal.editor(steps, code: "int[] TwoSum(int[] a) {\n    return a;\n}\n")
        #expect(text == """
        // 1. Restate it. Second line.

        // 7. seen holds each value's index.

        int[] TwoSum(int[] a) {
            return a;
        }

        // 8. Trace it.
        """)
        // Every note is a line "Comment out notes" leaves alone, and the code compiles as C#.
        #expect(CSharpRunner.commentOutNotes(text) == text)
    }

    @Test func insertingOneStepKeepsOrderBlankLinesAndBringsTheCodeWithStep7() {
        let ref = "int F() {\n    return 1;\n}"
        func s(_ n: Int, _ say: String) -> GrindRehearsal.Step { .init(number: n, say: say, why: "") }
        var (text, replaced) = GrindRehearsal.insert(s(1, "One."), into: "", reference: ref)
        #expect(text == "// 1. One." && replaced == nil)
        (text, replaced) = GrindRehearsal.insert(s(3, "Three."), into: text, reference: ref)
        #expect(text == "// 1. One.\n\n// 3. Three.")
        (text, replaced) = GrindRehearsal.insert(s(2, "Two."), into: text, reference: ref)
        #expect(text == "// 1. One.\n\n// 2. Two.\n\n// 3. Three.")
        (text, _) = GrindRehearsal.insert(s(7, "Seven."), into: text, reference: ref)
        #expect(text == "// 1. One.\n\n// 2. Two.\n\n// 3. Three.\n\n// 7. Seven.\n\nint F() {\n    return 1;\n}")
        (text, _) = GrindRehearsal.insert(s(8, "Eight."), into: text, reference: ref)
        #expect(text.hasSuffix("}\n\n// 8. Eight."))
        (text, replaced) = GrindRehearsal.insert(s(7, "Seven again."), into: text, reference: ref)
        #expect(replaced == "// 7. Seven.")
        #expect(text.components(separatedBy: "int F()").count == 2)
        let own = GrindRehearsal.insert(s(7, "Mine."), into: "// 1. x\nint G() { return 2; }", reference: ref).text
        #expect(!own.contains("int F()"))
        #expect(own == "// 1. x\nint G() { return 2; }\n\n// 7. Mine.")
    }

    @Test func rehearsalFlagRoundTripsAndOldWorkLoads() throws {
        var w = GrindWork()
        w.code = "x"
        w.rehearsal = true
        let data = try JSONEncoder().encode(w)
        #expect(try JSONDecoder().decode(GrindWork.self, from: data).rehearsal)
        let old = try JSONDecoder().decode(GrindWork.self, from: Data("{\"code\":\"y\",\"steps\":{}}".utf8))
        #expect(old.rehearsal == false)
        #expect(old.code == "y")
    }

    @Test func askNamesEveryStepAndTheSchemaIsValidJSON() throws {
        let ask = TutorContext.grindRehearsalAsk(steps: GrindProblemView.talk)
        for (i, step) in GrindProblemView.talk.enumerated() {
            #expect(ask.contains("\(i + 1). \(step.title)"))
        }
        #expect(ask.contains("first person"))
        #expect(TutorContext.grindRehearsalStepAsk(number: 7, step: "Code", detail: "d").contains("reference code"))
        _ = try JSONSerialization.data(withJSONObject: TutorContext.grindRehearsalSchema)
    }

    @Test func textSizeSettingClampsAndMapsToDynamicType() throws {
        let raw = try JSONDecoder().decode(AppSettings.self, from: Data("{\"textSize\": 99}".utf8))
        #expect(raw.textSize == AppSettings.textSizeRange.upperBound)
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).textSize == 0)
        #expect(AlgoRepsApp.textSize(0) == .large)
        #expect(AlgoRepsApp.textSize(AppSettings.textSizeRange.upperBound) == .accessibility3)
        #expect(AlgoRepsApp.textSize(-5) == .large)
    }
}

// MARK: - C# runner (Mac app only)

@Suite(.serialized) struct CSharpRunnerTests {
    @Test func runsPrintsAndReportsErrors() async throws {
        try #require(CSharpRunner.isAvailable)
        let ok = await CSharpRunner.run("""
        // Step 1: notes as comments
        int LongestRun(int[] nums) {
            var set = new HashSet<int>(nums);
            int best = 0;
            foreach (int x in set) {
                if (set.Contains(x - 1)) continue;
                int y = x;
                while (set.Contains(y + 1)) y++;
                best = Math.Max(best, y - x + 1);
            }
            return best;
        }
        Console.WriteLine(LongestRun(new[] {6, 2, 100, 3, 5, 2, 4, 101}));
        """)
        #expect(ok.kind == .ran)
        #expect(ok.output == "5")

        let bad = await CSharpRunner.run("int x = 1\nConsole.WriteLine(x);")
        #expect(bad.kind == .compileError)
        #expect(bad.output.hasPrefix("Solution.cs(1,10): error CS1003"))

        let crash = await CSharpRunner.run("int[] a = new int[2];\nConsole.WriteLine(\"hi\");\nConsole.WriteLine(a[5]);")
        #expect(crash.kind == .crashed)
        #expect(crash.output.contains("hi"))
        #expect(crash.output.contains("IndexOutOfRangeException"))
        #expect(crash.output.contains("Solution.cs:line 3"))

        let start = Date.now
        let loop = await CSharpRunner.run("while (true) { }")
        #expect(loop.kind == .timedOut)
        #expect(Date.now.timeIntervalSince(start) < 30)

        let spam = await CSharpRunner.run("while (true) Console.WriteLine(\"spam spam spam\");")
        #expect(spam.kind == .timedOut)
        #expect(spam.output.count < CSharpRunner.outputCap + 200)
        print("RUNNER:", ok, bad, crash.output, loop.output, spam.output.suffix(60))
    }

    static let messy = """
    1. Restate: longest run of consecutive ints, unsorted, duplicates allowed
    2. Clarify: empty array returns 0? negatives allowed?
    3. Example: set = {6, 2, 100, 3, 5, 4, 101} gives 5
    try a HashSet, do it in one pass
    if it's empty return 0
    // 4. already a comment
    Time O(n); space O(n)

    int LongestRun(int[] nums)
    {
        var set = new HashSet<int>(nums);
        int best = 0;
        foreach (int x in set)
        {
            if (set.Contains(x - 1)) continue;
            int y = x;
            while (set.Contains(y + 1))
                y++;
            best = Math.Max(best, y - x + 1);
        }
        return best;
    }
    6. Trace: 2 starts a run, 100 starts a run
    Console.WriteLine(LongestRun(
        new[] {6, 2, 100, 3, 5, 2, 4, 101}));
    Console.WriteLine(nums.Where(n => n > 0)
        .Count());
    """

    @Test func commentsOutOnlyTheNotes() async throws {
        let out = CSharpRunner.commentOutNotes(Self.messy).components(separatedBy: "\n")
        let commented = out.filter { $0.hasPrefix("// ") }
        #expect(commented == [
            "// 1. Restate: longest run of consecutive ints, unsorted, duplicates allowed",
            "// 2. Clarify: empty array returns 0? negatives allowed?",
            "// 3. Example: set = {6, 2, 100, 3, 5, 4, 101} gives 5",
            "// try a HashSet, do it in one pass",
            "// if it's empty return 0",
            "// 4. already a comment",
            "// Time O(n); space O(n)",
            "// 6. Trace: 2 starts a run, 100 starts a run",
        ])
        // Running it twice changes nothing more.
        #expect(CSharpRunner.commentOutNotes(out.joined(separator: "\n")) == out.joined(separator: "\n"))

        try #require(CSharpRunner.isAvailable)
        // Drop the last statement (it uses an undefined `nums`) and check the rest compiles and runs.
        let runnable = out.dropLast(2).joined(separator: "\n")
        let r = await CSharpRunner.run(runnable)
        #expect(r.kind == .ran, "\(r.output)")
        #expect(r.output == "5")
    }
}


// MARK: - Claude picks the Grind problems

@Suite struct GrindPickerTests {
    static let calendar = Calendar(identifier: .gregorian)
    static func day(_ d: Int) -> Date { calendar.date(from: DateComponents(year: 2027, month: 3, day: d, hour: 10))! }
    static func known(_ id: String) -> Bool { id.hasPrefix("ok-") }

    @Test func keepsOnlyKnownIdsOnceAndFoldsExtraDays() throws {
        let json = """
        {"days":[{"title":"Hash maps","problems":["ok-1","nope","ok-2","ok-1"]},
                 {"title":"Empty","problems":["bad"]},
                 {"title":"Trees","problems":["ok-3"]},
                 {"title":"Extra","problems":["ok-4","ok-2"]}],
         "why":"Classics first."}
        """
        let (days, why) = try GrindPicker.parse(json, dayCount: 2, isKnown: Self.known)
        #expect(why == "Classics first.")
        #expect(days.count == 2)
        #expect(days[0].problems == ["ok-1", "ok-2"] && days[0].title == "Hash maps")
        #expect(days[1].problems == ["ok-3", "ok-4"])   // the extra day folded into the last
    }

    @Test func garbageOrNothingUsableIsAnError() {
        #expect(throws: GrindPicker.PlanError.self) { try GrindPicker.parse("not json", dayCount: 3, isKnown: Self.known) }
        #expect(throws: GrindPicker.PlanError.self) { try GrindPicker.parse(#"{"why":"x"}"#, dayCount: 3, isKnown: Self.known) }
        #expect(throws: GrindPicker.PlanError.self) {
            try GrindPicker.parse(#"{"days":[{"title":"t","problems":["zzz"]}],"why":""}"#, dayCount: 3, isKnown: Self.known)
        }
    }

    @Test func thePlanAppliesOnlyToTheDateItWasMadeFor() {
        let plan = AiPlan(interviewDate: Self.day(10), start: Self.day(1), model: "m", made: .now, why: "",
                          days: [AiDay(title: "A", problems: ["x"]), AiDay(title: "B", problems: ["y"])])
        #expect(plan.isFor(interview: Self.day(10), start: Self.day(1), calendar: Self.calendar))
        #expect(!plan.isFor(interview: Self.day(11), start: Self.day(1), calendar: Self.calendar))
        #expect(!plan.isFor(interview: Self.day(10), start: Self.day(2), calendar: Self.calendar))
        #expect(!plan.isFor(interview: nil, start: Self.day(1), calendar: Self.calendar))
        let days = plan.grindDays(calendar: Self.calendar)
        #expect(days.map(\.date) == ["2027-03-01", "2027-03-02"])
        #expect(days[0].problems == ["x"])
    }

    @Test func thePlanSurvivesEncodingInSettings() throws {
        var settings = AppSettings()
        settings.aiPlan = AiPlan(interviewDate: Self.day(10), start: Self.day(1), model: "m", made: Self.day(1), why: "w",
                                 days: [AiDay(title: "A", problems: ["x", "y"])])
        let data = try JSONEncoder().encode(settings)
        let again = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(again.aiPlan == settings.aiPlan)
        // Older progress files have no plan.
        let old = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(old.aiPlan == nil)
    }

    @Test func theAskListsEveryProblemAndTheLearnersRecord() throws {
        let content = ContentStore()
        let blocks = try #require(GrindBlocks.bundled)
        var done = GrindRecord()
        done.record(.alone, seconds: 900, work: GrindWork())
        var open = GrindRecord()
        var work = GrindWork(); work.code = "int x;"
        open.draft = work
        let ask = GrindPicker.ask(dayCount: 3, perDay: 6, blocks: blocks, topics: content.problemsByTopic,
                                  progress: ["hash-tables-p2": done, "heap-p1": open], interview: Self.day(10))
        #expect(ask.contains("exactly 3 days"))
        #expect(ask.contains("hash-tables-p2 | Longest consecutive run | "))
        #expect(ask.contains("hash-tables-p2: completed, 1 session, 15 min"))
        #expect(ask.contains("heap-p1: started, not finished"))
        let lines = ask.components(separatedBy: "\n").filter { $0.contains(" | ") && !$0.hasPrefix("Catalogue") }
        #expect(lines.count == content.problemsByTopic.reduce(0) { $0 + $1.problems.count })
        #expect(ask.count < 40_000)
    }
}

// MARK: - Grind plan from the interview date

@Suite struct GrindPlanTests {
    static let calendar = Calendar(identifier: .gregorian)
    static func day(_ d: Int) -> Date { calendar.date(from: DateComponents(year: 2027, month: 3, day: d, hour: 10))! }

    static let blocks = GrindBlocks(perDay: 3, daysWithoutDate: 4, blocks: [
        .init(title: "A", topics: ["a1", "a2"], picks: ["a1-p1", "a2-p1"]),
        .init(title: "B", topics: ["b"], picks: ["b-p1", "a1-p2"]),
    ])
    static func problems(_ topic: String) -> [String] {
        ["a1": ["a1-p1", "a1-p2", "a1-x1", "a1-x2"], "a2": ["a2-p1", "a2-x1"], "b": ["b-p1", "b-x1", "b-x2"]][topic] ?? []
    }
    static func days(start: Int, interview: Int?) -> [GrindDay] {
        GrindPlan.days(blocks: blocks, start: day(start), interview: interview.map(day),
                       problemsByTopic: problems, calendar: calendar)
    }

    @Test func poolsTakePicksFirstThenTopicsInTurnWithoutRepeats() {
        let pools = GrindPlan.pools(Self.blocks, problemsByTopic: Self.problems)
        #expect(pools[0] == ["a1-p1", "a2-p1", "a1-x1", "a2-x1", "a1-x2"])   // a1-p2 is B's pick
        #expect(pools[1] == ["b-p1", "a1-p2", "b-x1", "b-x2"])
    }

    @Test func daysRunFromTheStartToTheDayBeforeTheInterview() {
        let d = Self.days(start: 1, interview: 4)                       // 1, 2 and 3 March
        #expect(d.map(\.date) == ["2027-03-01", "2027-03-02", "2027-03-03"])
        #expect(d.map(\.problems.count) == [3, 3, 3])                   // perDay 3
        // Taken from both blocks in turn, kept in block order.
        #expect(d.flatMap(\.problems) == ["a1-p1", "a2-p1", "a1-x1", "a2-x1", "a1-x2", "b-p1", "a1-p2", "b-x1", "b-x2"])
        #expect(d[0].title == "A" && d[1].title == "A; B" && d[2].title == "B")
    }

    @Test func aShortRunStillCoversEveryBlock() {
        let d = Self.days(start: 1, interview: 2)                       // one day
        #expect(d.count == 1)
        #expect(d[0].problems == ["a1-p1", "a2-p1", "b-p1"])            // best of A, then of B
    }

    @Test func moreDaysThanProblemsSpreadsWhatThereIs() {
        let d = Self.days(start: 1, interview: 20)                      // 19 days, 9 problems
        #expect(d.count == 9 && d.allSatisfy { $0.problems.count == 1 })
    }

    @Test func noDateOrAPastDate() {
        #expect(Self.days(start: 1, interview: nil).map(\.problems.count) == [3, 2, 2, 2])  // 4 days, 9 problems
        #expect(GrindPlan.dayCount(start: Self.day(1), interview: nil, blocks: Self.blocks) == 4)
        let past = Self.days(start: 10, interview: 5)
        #expect(past.count == 1 && past[0].date == "2027-03-10")
    }

    @Test func theBundledBlocksMakeAPlanFromRealProblems() throws {
        let content = ContentStore()
        let blocks = try #require(GrindBlocks.bundled)
        for id in blocks.blocks.flatMap(\.picks) { #expect(content.problem(id) != nil, "unknown pick \(id)") }
        for id in blocks.blocks.flatMap(\.topics) { #expect(content.topic(id) != nil, "unknown topic \(id)") }
        let days = GrindPlan.days(blocks: blocks, start: Self.day(1), interview: Self.day(10), calendar: Self.calendar) { id in
            (content.topic(id)?.problems.map(\.id) ?? []) + (content.practice[id]?.map(\.id) ?? [])
        }
        #expect(days.count == 9)
        let all = days.flatMap(\.problems)
        #expect(all.count == 9 * blocks.perDay && Set(all).count == all.count)
        // A long run reaches past the picks into the rest of the bank.
        let long = GrindPlan.days(blocks: blocks, start: Self.day(1), interview: Self.calendar.date(byAdding: .day, value: 60, to: Self.day(1)), calendar: Self.calendar) { id in
            (content.topic(id)?.problems.map(\.id) ?? []) + (content.practice[id]?.map(\.id) ?? [])
        }
        #expect(long.flatMap(\.problems).count > 300)
    }
}
