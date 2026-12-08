import XCTest

/// End-to-end walks through the app. Each step attaches a screenshot so the flows can
/// be reviewed visually from the result bundle.
final class FlowTests: XCTestCase {
    private var app: XCUIApplication!
    private var step = 0

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        step = 0
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    func testAssistanceAndResume() {
        app.launchArguments = ["-resetProgress", "-demoQuestion", "csharp-basics-q03"]
        app.launch()
        XCTAssertTrue(app.buttons["csharpHelp"].waitForExistence(timeout: 15))
        XCTAssertEqual(primary.label, "Reveal choices")
        XCTAssertFalse(app.buttons["option-0"].exists)
        app.buttons["csharpHelp"].tap()
        XCTAssertTrue(app.buttons["Back to question"].waitForExistence(timeout: 5))
        shot("csharp-help")
        app.buttons["Back to question"].tap()
        revealChoicesIfNeeded()
        app.buttons["option-0"].tap()
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["resumeSpurt"].waitForExistence(timeout: 15))
        shot("resume-home")
        app.buttons["resumeSpurt"].tap()
        XCTAssertTrue(app.staticTexts["Assisted practice · revisit without help later"].waitForExistence(timeout: 5))
        XCTAssertEqual(primary.label, "Check")
        XCTAssertTrue(primary.isEnabled)
        shot("resumed-assisted-question")
        primary.tap()
        XCTAssertTrue(app.staticTexts["Answered with C# help. This will return for unassisted practice."].waitForExistence(timeout: 5))
        let save = app.buttons["saveDeskProblem"]
        for _ in 0..<4 where !save.isHittable { app.swipeUp() }
        save.tap()
        XCTAssertEqual(save.label, "Saved to desk list")
        app.buttons["openDeskProblem"].tap()
        XCTAssertTrue(app.staticTexts["Two Sum"].waitForExistence(timeout: 5))
    }

    /// Write tab: study a template, type it from memory, see the line diff, retype.
    func testWriteTemplate() {
        app.launchArguments = ["-resetProgress"]
        app.launch()
        // iPhone has a bottom tab bar; iPad and Mac put the tabs at the top.
        let tab = app.tabBars.buttons["Write"].exists ? app.tabBars.buttons["Write"] : app.buttons["Write"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()
        let row = app.buttons["write-tpl:hash-tables"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        shot("write-home")
        row.tap()
        XCTAssertTrue(app.staticTexts["Key lines"].waitForExistence(timeout: 5))
        shot("write-study")
        app.buttons["startTyping"].tap()
        let editor = app.textViews["codeEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Key lines"].exists)
        editor.tap()
        editor.typeText("var seen = new HashSet<int>();\n")
        shot("write-typing")
        app.buttons["checkCode"].tap()
        let score = app.staticTexts["writeScore"]
        XCTAssertTrue(score.waitForExistence(timeout: 5))
        XCTAssertTrue(score.label.contains("lines match"))
        shot("write-diff")
        app.buttons["typeAgain"].tap()
        XCTAssertTrue(app.textViews["codeEditor"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textViews["codeEditor"].value as? String ?? "", "")
        // The sitting was recorded: the list shows it as due again.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["write-tpl:hash-tables"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Due'")).firstMatch.exists)
    }

    /// The previous question can be looked at again mid-spurt, read-only.
    func testLookBack() {
        app.launchArguments = ["-resetProgress", "-demoSession", "sliding-window-fixed"]
        app.launch()
        XCTAssertTrue(app.buttons["showAnswer"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["reviewPrevious"].exists)
        app.buttons["showAnswer"].tap()
        XCTAssertTrue(app.staticTexts["Not quite"].waitForExistence(timeout: 3))
        // The answered question is still on screen, so there is nothing to look back at yet.
        XCTAssertFalse(app.buttons["reviewPrevious"].exists)
        primary.tap()
        XCTAssertTrue(app.buttons["reviewPrevious"].waitForExistence(timeout: 3))
        app.buttons["reviewPrevious"].tap()
        XCTAssertTrue(app.staticTexts["Not quite"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["showAnswer"].isHittable)
        shot("look-back")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["showAnswer"].waitForExistence(timeout: 5))
    }

    /// Landscape gives code more room: every format must still be answerable there.
    func testLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments = ["-resetProgress", "-demoSession", "sliding-window-fixed"]
        app.launch()
        XCTAssertTrue(primary.waitForExistence(timeout: 15))
        revealChoicesIfNeeded()
        app.buttons["option-0"].tap()
        shot("land-choice")
        primary.tap()
        assertGraded()
        shot("land-choice-explained")
        primary.tap()
        revealChoicesIfNeeded()
        app.buttons["option-0"].tap()
        primary.tap()
        primary.tap()
        revealChoicesIfNeeded()
        XCTAssertTrue(app.buttons["blankOption-0"].waitForExistence(timeout: 3))
        shot("land-cloze")
        for _ in 0..<3 where !primary.isEnabled { app.buttons["blankOption-0"].tap() }
        primary.tap()
        assertGraded()
        shot("land-cloze-explained")
        primary.tap()
        XCTAssertTrue(app.buttons["poolLine-0"].waitForExistence(timeout: 3))
        shot("land-order")
        for _ in 0..<8 where app.buttons["poolLine-0"].exists { app.buttons["poolLine-0"].tap() }
        XCTAssertTrue(primary.isEnabled)
        primary.tap()
        primary.tap()
        XCTAssertTrue(app.buttons["codeLine-2"].waitForExistence(timeout: 3))
        shot("land-bugline")
        app.buttons["codeLine-2"].tap()
        primary.tap()
        assertGraded()
        // The explanation opens beside the code, and the lesson is still one tap away.
        XCTAssertTrue(app.buttons["Lesson"].isHittable)
        shot("land-bugline-explained")
        primary.tap()
        revealChoicesIfNeeded()
        XCTAssertTrue(app.buttons["option-1"].waitForExistence(timeout: 3))
        shot("land-code-options")
        app.buttons["option-1"].tap()
        primary.tap()
        primary.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        shot("land-summary")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["startSpurt"].waitForExistence(timeout: 5))
        shot("land-today")
        app.tabBars.buttons["Learn"].tap()
        // Below the C# Fluency track the topic starts off screen in landscape: search for it.
        let field = app.searchFields.firstMatch
        if !field.exists { app.swipeDown() }
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("fixed size")
        let topicRow = app.staticTexts["Sliding Window (Fixed Size)"].firstMatch
        XCTAssertTrue(topicRow.waitForExistence(timeout: 5))
        topicRow.tap()
        XCTAssertTrue(app.buttons["Practise"].waitForExistence(timeout: 5))
        app.swipeUp()
        app.swipeUp()
        shot("land-lesson")
        app.swipeDown()
        app.swipeDown()
        app.buttons["Recall"].tap()
        XCTAssertTrue(app.buttons["Reveal line"].waitForExistence(timeout: 5))
        for _ in 0..<5 { app.buttons["Reveal line"].tap() }
        shot("land-recall")
    }

    /// The from-scratch lesson sections, the quick template sheet and the copy buttons.
    func testDeepDiveTemplateAndCopy() {
        app.launchArguments = ["-resetProgress"]
        app.launch()
        XCTAssertTrue(app.buttons["startSpurt"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Learn"].tap()
        let heap = app.staticTexts["Heap / Priority Queue"].firstMatch
        for _ in 0..<6 where !heap.isHittable { app.swipeUp() }
        heap.tap()
        XCTAssertTrue(app.buttons["Practise"].waitForExistence(timeout: 5))
        shot("heap-top")

        // Template, one tap from the top of the lesson.
        app.buttons["showTemplate"].tap()
        XCTAssertTrue(app.staticTexts["Key lines"].waitForExistence(timeout: 5))
        shot("template-sheet")
        app.buttons["Copy code"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Copied"].waitForExistence(timeout: 2))
        app.buttons["Done"].tap()

        // The step-by-step explanation follows the idea.
        let heading = app.staticTexts["Step by step"]
        for _ in 0..<4 where !heading.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(heading.exists)
        shot("deep-1")
        for i in 2...6 {
            app.swipeUp()
            shot("deep-\(i)")
        }

        // Contents menu jumps around the lesson; the toolbar opens the template too.
        app.buttons["Contents"].tap()
        XCTAssertTrue(app.buttons["Pitfalls"].waitForExistence(timeout: 3))
        shot("contents-menu")
        app.buttons["Pitfalls"].tap()
        XCTAssertTrue(app.staticTexts["Pitfalls"].waitForExistence(timeout: 3))
        shot("jumped-to-pitfalls")
        app.buttons["templateToolbar"].tap()
        XCTAssertTrue(app.staticTexts["Key lines"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
    }

    /// Teach, then test: a spurt shows a lesson card and then asks about it, and the
    /// lesson page, review sheets and search reflect it.
    func testTeachThenTest() {
        app.launchArguments = ["-resetProgress"]
        app.launch()
        XCTAssertTrue(app.buttons["startSpurt"].waitForExistence(timeout: 15))
        shot("today-fresh")
        app.buttons["startSpurt"].tap()
        XCTAssertTrue(app.buttons["cardNext"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["The idea"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Card 1 of'")).firstMatch.exists)
        shot("spurt-card")
        app.buttons["cardNext"].tap()
        // The next step is a question about that card.
        XCTAssertTrue(app.buttons["showAnswer"].waitForExistence(timeout: 5))
        shot("spurt-question-after-card")
        // Walk the rest of the spurt, whatever mix of cards and questions it holds.
        var cards = 1
        for _ in 0..<14 {
            if app.buttons["Keep going"].exists { break }
            if app.buttons["cardNext"].exists {
                cards += 1
                app.buttons["cardNext"].tap()
            } else if app.buttons["showAnswer"].exists {
                app.buttons["showAnswer"].tap()
                primary.tap()
            } else if primary.exists {
                primary.tap()
            }
        }
        XCTAssertTrue(app.buttons["Keep going"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'lesson card'")).firstMatch.exists)
        shot("spurt-summary-with-cards")
        app.buttons["Done"].tap()

        // The plan card counts down to the interview and opens the priority list.
        XCTAssertTrue(app.staticTexts["12 days to your interview"].waitForExistence(timeout: 5))
        shot("today-with-plan")
        app.buttons["planCard"].tap()
        XCTAssertTrue(app.staticTexts["Must know"].waitForExistence(timeout: 5))
        shot("plan")
        // The lesson page shows what has been read and lets the learner skip the cards.
        // The plan's first lesson is the one the spurt just taught.
        app.staticTexts["C# Essentials: Small Steps"].firstMatch.tap()
        let progress = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '\(cards) of'")).firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        shot("lesson-progress")
        app.buttons["toggleSkipReading"].tap()
        XCTAssertTrue(app.staticTexts["Lesson cards skipped"].waitForExistence(timeout: 3))
        app.buttons["toggleSkipReading"].tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()

        // Search finds a term inside a lesson.
        app.tabBars.buttons["Learn"].tap()
        let field = app.searchFields.firstMatch
        if !field.exists { app.swipeDown() }
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("knapsack")
        XCTAssertTrue(app.staticTexts["Dynamic Programming (Knapsack Style)"].waitForExistence(timeout: 5))
        shot("search-results")
        // A hit opens the lesson; then leave search (its dismiss button is named
        // differently across iOS versions).
        app.staticTexts["Dynamic Programming (Knapsack Style)"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Practise"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        for name in ["Close", "Cancel"] where app.buttons[name].exists {
            app.buttons[name].firstMatch.tap()
            break
        }

        // Review sheets: one screen per topic.
        app.tabBars.buttons["Drills"].tap()
        app.buttons["reviewSheets"].tap()
        XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Review 1 of'")).firstMatch
            .waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Key lines"].exists)
        shot("review-sheet")
        app.buttons["Done"].tap()

        // The same sheets open from Today, where the plan card points at them.
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.buttons["reviewSheetsRow"].waitForExistence(timeout: 5))
        shot("today-review-row")
        app.buttons["reviewSheetsRow"].tap()
        XCTAssertTrue(app.staticTexts["Key lines"].waitForExistence(timeout: 5))
        shot("review-sheet-from-today")
        app.buttons["Done"].tap()
    }

    /// A reference to another lesson in the text is a link that opens that lesson.
    func testLessonLinkOpensTheOtherLesson() {
        app.launchArguments = ["-resetProgress"]
        app.launch()
        XCTAssertTrue(app.buttons["startSpurt"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Learn"].tap()
        let greedy = app.staticTexts["Greedy (Sort, then One Pass)"].firstMatch
        for _ in 0..<10 where !greedy.isHittable { app.swipeUp() }
        greedy.tap()
        XCTAssertTrue(app.buttons["Practise"].waitForExistence(timeout: 5))
        let link = app.links["Dynamic Programming (Knapsack Style)"].firstMatch
        for _ in 0..<6 where !link.isHittable { app.swipeUp(velocity: .slow) }
        shot("greedy-idea-with-link")
        XCTAssertTrue(link.isHittable)
        link.tap()
        // The knapsack lesson opens as a sheet over the greedy lesson.
        XCTAssertTrue(app.navigationBars["Dynamic Programming (Knapsack Style)"].waitForExistence(timeout: 5))
        shot("linked-lesson-sheet")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Greedy (Sort, then One Pass)"].waitForExistence(timeout: 5))
    }

    /// Trace tables under a lesson walkthrough and under a worked problem's insight.
    func testTraceTables() {
        app.launchArguments = ["-resetProgress"]
        app.launch()
        XCTAssertTrue(app.buttons["startSpurt"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Learn"].tap()
        let heap = app.staticTexts["Heap / Priority Queue"].firstMatch
        for _ in 0..<6 where !heap.isHittable { app.swipeUp() }
        heap.tap()
        XCTAssertTrue(app.buttons["Practise"].waitForExistence(timeout: 5))
        app.buttons["Contents"].tap()
        XCTAssertTrue(app.buttons["Walkthrough"].waitForExistence(timeout: 3))
        app.buttons["Walkthrough"].tap()
        XCTAssertTrue(app.staticTexts["Walkthrough"].waitForExistence(timeout: 3))
        shot("walkthrough-trace")

        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        app.buttons["Problems"].tap()
        let problem = app.staticTexts["Median of a data stream"]
        for _ in 0..<3 where !problem.isHittable { app.swipeUp() }
        problem.tap()
        // The reveal button's label also carries its hint text.
        let insight = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Insight'")).firstMatch
        XCTAssertTrue(insight.waitForExistence(timeout: 5))
        insight.tap()
        app.swipeUp()
        shot("problem-trace")
    }

    /// A question whose answer is another lesson's technique sends the Lesson and
    /// Template buttons to that lesson and says so.
    func testAnswerFromAnotherLesson() {
        app.launchArguments = ["-resetProgress", "-demoQuestion", "two-pointers-opposite-q02"]
        app.launch()
        XCTAssertTrue(primary.waitForExistence(timeout: 15))
        revealChoicesIfNeeded()
        app.buttons["option-0"].tap()
        primary.tap()
        assertGraded()
        let template = app.buttons["explanationTemplate"]
        for _ in 0..<3 where !template.isHittable { app.swipeUp() }
        let note = app.staticTexts["answerTopicNote"]
        XCTAssertTrue(note.exists)
        XCTAssertTrue(note.label.contains("Hash Tables"))
        shot("answer-from-another-lesson")
        template.tap()
        XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Hash Tables'")).firstMatch
            .waitForExistence(timeout: 5))
        shot("answer-lesson-template")
        app.buttons["Done"].tap()
    }

    /// Copy a question, then open the template from its explanation.
    func testCopyQuestionAndTemplateFromExplanation() {
        app.launchArguments = ["-resetProgress", "-demoSession", "sliding-window-fixed"]
        app.launch()
        XCTAssertTrue(primary.waitForExistence(timeout: 15))
        app.buttons["copyQuestion"].tap()
        XCTAssertTrue(app.buttons["Copied"].waitForExistence(timeout: 2))
        shot("question-copied")
        revealChoicesIfNeeded()
        app.buttons["option-0"].tap()
        primary.tap()
        assertGraded()
        let template = app.buttons["explanationTemplate"]
        for _ in 0..<3 where !template.isHittable { app.swipeUp() }
        shot("explanation-buttons")
        template.tap()
        XCTAssertTrue(app.staticTexts["Key lines"].waitForExistence(timeout: 5))
        shot("template-from-explanation")
        app.buttons["Done"].tap()
        XCTAssertTrue(primary.isHittable)
    }

    private func shot(_ name: String) {
        step += 1
        // Whole-screen capture: the per-app capture is cropped in landscape.
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = String(format: "%02d-%@", step, name)
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private var primary: XCUIElement { app.buttons["primaryAction"] }

    private func revealChoicesIfNeeded() {
        if primary.label == "Reveal choices" { primary.tap() }
    }

    private func assertGraded(file: StaticString = #filePath, line: UInt = #line) {
        let graded = app.staticTexts["Correct"].waitForExistence(timeout: 3) || app.staticTexts["Not quite"].exists
        XCTAssertTrue(graded, "no verdict shown", file: file, line: line)
    }

    /// One question of every format: answer it, check it, read the explanation.
    func testEveryQuestionFormat() {
        app.launchArguments = ["-resetProgress", "-demoSession", "sliding-window-fixed"]
        app.launch()
        XCTAssertTrue(primary.waitForExistence(timeout: 15))

        // Multiple choice: Check stays disabled until something is picked.
        revealChoicesIfNeeded()
        XCTAssertFalse(primary.isEnabled)
        app.buttons["option-0"].tap()
        XCTAssertTrue(primary.isEnabled)
        shot("choice")
        primary.tap()
        assertGraded()
        shot("choice-explained")
        primary.tap()

        // Select all that apply
        revealChoicesIfNeeded()
        app.buttons["option-0"].tap()
        app.buttons["option-2"].tap()
        shot("multi")
        primary.tap()
        assertGraded()
        shot("multi-explained")
        primary.tap()

        // Code completion: pick the first chip for each blank until complete.
        revealChoicesIfNeeded()
        XCTAssertTrue(app.buttons["blankOption-0"].waitForExistence(timeout: 3))
        shot("cloze-empty")
        for _ in 0..<3 where !primary.isEnabled { app.buttons["blankOption-0"].tap() }
        XCTAssertTrue(primary.isEnabled)
        shot("cloze-filled")
        primary.tap()
        assertGraded()
        shot("cloze-explained")
        primary.tap()

        // Arrange the lines: tap pool lines until every slot is filled.
        XCTAssertTrue(app.buttons["poolLine-0"].waitForExistence(timeout: 3))
        shot("order-empty")
        for _ in 0..<8 where app.buttons["poolLine-0"].exists { app.buttons["poolLine-0"].tap() }
        XCTAssertTrue(primary.isEnabled)
        shot("order-filled")
        primary.tap()
        assertGraded()
        shot("order-explained")
        primary.tap()

        // Spot the bug
        XCTAssertTrue(app.buttons["codeLine-2"].waitForExistence(timeout: 3))
        app.buttons["codeLine-2"].tap()
        shot("bugline")
        primary.tap()
        assertGraded()
        shot("bugline-explained")
        primary.tap()

        // Select the correct solution (code options)
        revealChoicesIfNeeded()
        if app.buttons["option-1"].waitForExistence(timeout: 3) {
            app.buttons["option-1"].tap()
            shot("code-options")
            primary.tap()
            assertGraded()
            shot("code-options-explained")
            primary.tap()
        }

        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        shot("summary")
        // Review a question from the summary.
        app.staticTexts["Multiple choice · Recognise"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Question'")).firstMatch.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["reviewEarlier"].exists)
        shot("summary-review")
    }

    /// The tabs, a lesson, a worked problem, the recall drill and settings.
    func testBrowseLearnAndRecall() {
        app.launchArguments = ["-resetProgress"]
        app.launch()
        XCTAssertTrue(app.buttons["startSpurt"].waitForExistence(timeout: 15))
        shot("today")

        app.tabBars.buttons["Learn"].tap()
        shot("learn")
        app.staticTexts["Sliding Window (Fixed Size)"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Practise"].waitForExistence(timeout: 5))
        shot("lesson-top")
        app.swipeUp()
        shot("lesson-template")
        app.swipeUp()
        shot("lesson-more")
        app.swipeDown()
        app.swipeDown()

        app.buttons["Problems"].tap()
        shot("problems")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'time ·'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Solution"].waitForExistence(timeout: 5))
        app.staticTexts["Solution"].tap()
        app.swipeUp()
        shot("problem-solution")
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["Lesson"].tap()
        app.buttons["Recall"].tap()
        XCTAssertTrue(app.buttons["Reveal line"].waitForExistence(timeout: 5))
        shot("recall-start")
        for _ in 0..<4 { app.buttons["Reveal line"].tap() }
        shot("recall-partway")
        app.buttons["Reveal all"].tap()
        XCTAssertTrue(app.buttons["Got it"].waitForExistence(timeout: 3))
        shot("recall-grade")
        app.buttons["Shaky"].tap()

        app.tabBars.buttons["Drills"].tap()
        shot("drills")
        app.tabBars.buttons["Progress"].tap()
        shot("progress")
        app.tabBars.buttons["Today"].tap()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        shot("settings")
    }

    /// A miss leads straight to the explanation and the lesson, and progress survives a relaunch.
    func testMissLeadsToLessonAndProgressPersists() {
        app.launchArguments = ["-resetProgress"]
        app.launch()
        XCTAssertTrue(app.buttons["startSpurt"].waitForExistence(timeout: 15))
        app.buttons["startSpurt"].tap()
        // A fresh learner is taught first: the spurt opens on a lesson card.
        XCTAssertTrue(app.buttons["cardNext"].waitForExistence(timeout: 5))
        app.buttons["cardNext"].tap()
        XCTAssertTrue(app.buttons["showAnswer"].waitForExistence(timeout: 5))
        shot("spurt-first-question")
        app.buttons["showAnswer"].tap()
        XCTAssertTrue(app.staticTexts["Not quite"].waitForExistence(timeout: 3))
        shot("missed-explanation")
        app.buttons["Lesson"].tap()
        XCTAssertTrue(app.staticTexts["The idea"].waitForExistence(timeout: 5))
        shot("lesson-sheet-from-explanation")
        app.buttons["Done"].tap()
        // Still on the same question afterwards.
        XCTAssertTrue(app.staticTexts["Not quite"].waitForExistence(timeout: 3))
        // Abandon the spurt part-way.
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["startSpurt"].waitForExistence(timeout: 5))
        shot("today-after-one-answer")

        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["startSpurt"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Drills"].tap()
        XCTAssertTrue(app.staticTexts["1 to redo"].waitForExistence(timeout: 5))
        shot("drills-after-relaunch")
        // The missed question is waiting in Mistakes.
        app.staticTexts["Mistakes"].tap()
        XCTAssertTrue(app.buttons["showAnswer"].waitForExistence(timeout: 5))
        shot("mistakes-session")
    }

    /// Placement check serves two questions per topic and tracks how far along it is.
    func testPlacementCheck() {
        app.launchArguments = ["-resetProgress"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Already know some of this?"].waitForExistence(timeout: 15))
        app.staticTexts["Already know some of this?"].tap()
        XCTAssertTrue(app.buttons["showAnswer"].waitForExistence(timeout: 5))
        shot("placement-question")
        for _ in 0..<5 {
            app.buttons["showAnswer"].tap()
            primary.tap()
        }
        XCTAssertTrue(app.buttons["Keep going"].waitForExistence(timeout: 5))
        shot("placement-summary")
        // Keep going chains straight into the next placement spurt.
        app.buttons["Keep going"].tap()
        XCTAssertTrue(app.buttons["showAnswer"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1/5"].exists)
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["Continue placement check"].waitForExistence(timeout: 5))
        shot("today-placement-progress")
    }
}
