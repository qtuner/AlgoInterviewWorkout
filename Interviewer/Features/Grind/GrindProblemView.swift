import SwiftUI

/// One problem, interview style: what to say on the left, the statement and a plain editor
/// in the middle, and the solution on the right when asked for. A hint (the key idea) is one
/// tap away.
struct GrindProblemView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    let problemID: String
    /// Called after marking, to move on to the next problem.
    let onFinish: () -> Void

    enum Stage { case solve, review }

    @State private var stage = Stage.solve
    @State private var code = ""
    @State private var started = Date.now
    /// When the clock was paused, while it is; and the total time spent paused before that.
    @State private var pausedAt: Date?
    @State private var pausedTotal: TimeInterval = 0
    /// When the clock last paused or resumed, so the click that did it isn't also read as
    /// "any click resumes".
    @State private var lastToggle = Date.distantPast
    @State private var finishedSeconds = 0
    @State private var hinted = false
    /// The hint card is on screen. `hinted` records that it was ever seen; this one toggles.
    @State private var showHint = false
    @State private var gaveUp = false
    @State private var showSolution = false
    /// What they wrote for each step of "What to say", and Claude's verdict on it.
    @State private var steps: [Int: StepState] = [:]
    /// Steps folded or unfolded by hand; otherwise green steps are folded.
    @State private var folded: [Int: Bool] = [:]
    /// After "Put in editor": the line it replaced (nil if it added a new line) and the line it wrote.
    @State private var putUndo: [Int: (old: String?, new: String)] = [:]
    @State private var review: String?
    @State private var reviewModel: String?
    @State private var reviewCompare: [StepResult] = []
    @State private var reviewThread: [ClaudeClient.Message] = []
    /// Restored from disk yet; nothing is saved before that.
    @State private var loaded = false
    /// Marked done: the work went into the history, so no draft is saved on leaving.
    @State private var marked = false
    @State private var saveTask: Task<Void, Never>?
    /// The last marked attempt, offered when the problem opens with no unfinished work.
    @State private var offerLast: GrindAttempt?
    @State private var showSessions = false
    @State private var showCheatSheet = false
    @State private var copiedPrompt = false
    /// Set once "I'm done" saved this sitting as a session: later changes (the code review,
    /// follow-ups, more writing) go to that session instead of a new draft.
    @State private var sessionIndex: Int?
    @State private var checkingAll = false
    /// Mac only: compiling and running the editor, and what the last run printed.
    @State private var running = false
    @State private var runResult: CSharpRunner.Result?
    /// After "Comment out notes": the editor before and after, for Undo while nothing else changed.
    @State private var notesUndo: (before: String, after: String)?
    @State private var noNotesFound = false
    @State private var checkAllError: String?
    @State private var waiting = false
    @State private var reviewError: String?
    /// Rehearsal mode: this sitting's notes and code were written by Claude to read out loud.
    @State private var rehearsal = false
    @State private var rehearsing = false
    @State private var rehearsalError: String?
    /// Asking before a rehearsal replaces work already in the editor.
    @State private var confirmRehearsal = false

    var codeFont = CodeFont()

    private var entry: (problem: Problem, topic: Topic)? { app.content.problem(problemID) }
    private var wide: Bool { sizeClass == .regular }

    var body: some View {
        Group {
            if let entry {
                switch stage {
                case .solve: solve(entry.problem, entry.topic)
                case .review: reviewStage(entry.problem, entry.topic)
                }
            } else {
                ContentUnavailableView("Problem not found", systemImage: "questionmark")
            }
        }
        .background(Theme.page)
        .navigationTitle(entry?.problem.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    saveTask?.cancel()
                    saveDraft()
                    showSessions = true
                } label: {
                    Label("Sessions", systemImage: "text.bubble")
                }
                .help("This session and earlier ones: your code and the whole back-and-forth with Claude")
                .accessibilityIdentifier("grindSessions")
            }
            ToolbarItem(placement: .primaryAction) {
                Button { showCheatSheet = true } label: {
                    Label("Cheat sheet", systemImage: "list.bullet.rectangle")
                }
                .help("C# arrays and collections, with comments")
                .accessibilityIdentifier("grindCheatSheetButton")
            }
        }
        .sheet(isPresented: $showCheatSheet) {
            NavigationStack {
                CheatSheetView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { showCheatSheet = false } }
                    }
            }
            .frame(minWidth: 700, minHeight: 600)
        }
        .sheet(isPresented: $showSessions) {
            NavigationStack {
                GrindNoteView(problemID: problemID, readOnly: true)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { showSessions = false } }
                    }
            }
            .frame(minWidth: 700, minHeight: 600)
        }
        .onAppear {
            restore()
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-grindSolutionDemo") {
                code = "// 1. Return the two positions whose values add up to target.\n// 2. Can it be empty? Are there always exactly one answer?\n\npublic int[] TwoSum(int[] nums, int target) {\n    var seen = new Dictionary<int, int>();\n    "
                var demo = StepState(ticked: true, verdict: .almost,
                                     feedback: "Right goal, but it asks for indices, not the numbers.")
                demo.model = ClaudeModel.sonnet.rawValue
                demo.suggestion = "Return the indices of two different elements that add up to target."
                demo.compare = [StepResult(model: ClaudeModel.haiku.rawValue, verdict: .good,
                                           feedback: "Clear restatement of the goal.")]
                steps[0] = demo
                gaveUp = true
                showSolution = true
            }
            if ProcessInfo.processInfo.arguments.contains("-grindSessionsDemo") {
                showSessions = true
            }
            // README screenshots: check every step and run the code as soon as it opens.
            if ProcessInfo.processInfo.arguments.contains("-grindAutoCheck"), let entry {
                Task {
                    try? await Task.sleep(for: .seconds(1))
                    checkAll(entry.problem, entry.topic)
                    if CSharpRunner.isAvailable { runCode() }
                }
            }
            // README screenshots: fill every step with the rehearsal as soon as it opens.
            if ProcessInfo.processInfo.arguments.contains("-grindRehearse"), let entry {
                Task {
                    try? await Task.sleep(for: .seconds(1))
                    rehearse(entry.problem, entry.topic)
                }
            }
            if ProcessInfo.processInfo.arguments.contains("-grindReviewDemo") {
                code = "public int[] TwoSum(int[] a, int t) {\n    var seen = new Dictionary<int, int>();\n    return new int[0];\n}"
                stage = .review
            }
            #endif
            loaded = true
        }
        .onChange(of: code) {
            resumeIfPaused()
            scheduleSave()
        }
        .background(AnyClickWatcher { resumeIfPaused() })
        .onChange(of: steps) { scheduleSave() }
        .onChange(of: reviewThread) { scheduleSave() }
        .onChange(of: hinted) { scheduleSave() }
        .onChange(of: gaveUp) { scheduleSave() }
        .onChange(of: rehearsal) { scheduleSave() }
        .onDisappear {
            saveTask?.cancel()
            saveDraft()
        }
    }

    // MARK: - Saving

    private var work: GrindWork {
        var w = GrindWork()
        w.code = code
        w.steps = steps.filter { $0.value.ticked || $0.value.feedback != nil }
        w.hinted = hinted
        w.gaveUp = gaveUp
        w.review = review
        w.reviewModel = reviewModel
        w.reviewCompare = reviewCompare
        w.reviewThread = reviewThread
        w.rehearsal = rehearsal
        return w
    }

    /// Brings back unfinished work from an earlier sitting, even after a restart.
    private func restore() {
        guard !loaded else { return }
        let rec = app.progress.data.grind[problemID]
        guard let d = rec?.draft, !d.isEmpty else {
            offerLast = rec?.history.last
            return
        }
        load(d)
    }

    private func load(_ d: GrindWork) {
        code = d.code
        steps = d.steps
        hinted = d.hinted
        gaveUp = d.gaveUp
        review = d.review
        reviewModel = d.reviewModel
        reviewCompare = d.reviewCompare
        reviewThread = d.reviewThread
        rehearsal = d.rehearsal
    }

    /// Saves a second after the last change, so typing doesn't rewrite the file every key.
    private func scheduleSave() {
        guard loaded, !marked else { return }
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            saveDraft()
        }
    }

    private func saveDraft() {
        guard loaded, !marked else { return }
        let w = work
        if let idx = sessionIndex {
            app.progress.mutate { data in
                guard var rec = data.grind[problemID], rec.history.indices.contains(idx) else { return }
                var kept = w
                kept.saved = rec.history[idx].work.saved
                rec.history[idx].work = kept
                rec.code = w.code
                data.grind[problemID] = rec
            }
            return
        }
        let existing = app.progress.data.grind[problemID]?.draft
        if w.isEmpty && existing == nil { return }
        app.progress.mutate { data in
            var rec = data.grind[problemID] ?? GrindRecord()
            rec.draft = w.isEmpty ? nil : w
            data.grind[problemID] = rec
        }
    }

    // MARK: - Solve

    private func solve(_ p: Problem, _ topic: Topic) -> some View {
        VStack(spacing: 0) {
            if wide {
                HStack(spacing: 0) {
                    ScrollView { talkList(p, topic).padding(16) }
                        .frame(width: steps.values.contains { !$0.compare.isEmpty } ? 420 : 330)
                        .background(Theme.card)
                    Divider()
                    workArea(p)
                        .frame(minWidth: 280, maxWidth: .infinity)
                    if showSolution {
                        Divider()
                        solutionPanel(p)
                            .frame(minWidth: 280, idealWidth: 400, maxWidth: 520)
                    }
                }
            } else {
                workArea(p)
            }
            bar {
                clock
                Text("Session \(sessionNumber)").font(.caption).foregroundStyle(.secondary)
                modelMenu
                chatbotMenu(p, topic)
                Spacer()
                if app.hasClaudeKey {
                    Button {
                        if code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && steps.isEmpty {
                            rehearse(p, topic)
                        } else {
                            confirmRehearsal = true
                        }
                    } label: {
                        if rehearsing {
                            HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Writing the rehearsal…") }
                        } else {
                            Label("Rehearsal mode", systemImage: "text.quote")
                        }
                    }
                    .disabled(rehearsing)
                    .help("Claude fills every step with what to say out loud and puts the reference solution in the editor. Read it aloud, then ask about any step.")
                    .accessibilityIdentifier("grindRehearse")
                }
                Button {
                    withAnimation {
                        showHint.toggle()
                        if showHint { hinted = true }
                    }
                } label: {
                    Label(showHint ? "Hide the hint" : "Hint", systemImage: showHint ? "lightbulb.slash" : "lightbulb")
                }
                .help(showHint ? "Hide the key idea again" : "The key idea, without code")
                .accessibilityIdentifier("grindHint")
                Button {
                    gaveUp = true
                    withAnimation { showSolution.toggle() }
                } label: {
                    Label(showSolution ? "Hide the solution" : "Show the solution",
                          systemImage: "sidebar.right")
                }
                .accessibilityIdentifier("grindShowSolution")
                Button("I'm done") { finish() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !gaveUp)
                    .accessibilityIdentifier("grindDone")
            }
        }
        .confirmationDialog("Replace what's in the editor?", isPresented: $confirmRehearsal, titleVisibility: .visible) {
            Button("Replace it with the rehearsal", role: .destructive) { rehearse(p, topic) }
        } message: {
            Text("Rehearsal mode rewrites the editor and every step with Claude's model answers. Your notes and verdicts here are replaced. Earlier completed sessions are kept.")
        }
        .overlay(alignment: .bottom) {
            if let rehearsalError {
                Label(rehearsalError, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(Theme.bad)
                    .padding(8)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .padding(.bottom, 56)
            }
        }
        .sheet(isPresented: Binding(get: { showSolution && !wide }, set: { showSolution = $0 })) {
            NavigationStack {
                solutionPanel(p)
                    .navigationTitle("Solution")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Back to writing") { showSolution = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }

    /// The problem on top, the editor below; on a phone the talk list folds in between.
    private func workArea(_ p: Problem) -> some View {
        VStack(spacing: 0) {
            if let last = offerLast {
                HStack(spacing: 10) {
                    Image(systemName: "clock.arrow.circlepath").foregroundStyle(Theme.accent)
                    Text("Session \(app.progress.data.grind[problemID]?.history.count ?? 1) completed \(last.date.formatted(date: .abbreviated, time: .shortened)). Continue it, or start session \((app.progress.data.grind[problemID]?.history.count ?? 0) + 1).")
                        .font(.callout)
                    Spacer(minLength: 6)
                    Button("Continue it") {
                        load(last.work)
                        sessionIndex = (app.progress.data.grind[problemID]?.history.count ?? 1) - 1
                        withAnimation { offerLast = nil }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .accessibilityIdentifier("grindContinueLast")
                    Button("Start fresh") { withAnimation { offerLast = nil } }
                        .controlSize(.small)
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(Theme.accent.opacity(0.08))
                Divider()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(p.difficulty)\(p.source.map { " · \($0)" } ?? "")")
                        .font(.caption).foregroundStyle(.secondary)
                    SelectableProse(text: p.prompt)
                        .accessibilityIdentifier("grindPrompt")
                    if showHint {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("Hint", systemImage: "lightbulb").font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.warn)
                            ProseText(p.insight).font(.callout)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.warn.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    if !wide, let entry {
                        DisclosureGroup("What to say (\(steps.values.filter(\.ticked).count)/\(Self.talk.count))") {
                            talkList(p, entry.topic).padding(.top, 6)
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: showHint ? 300 : 220)
            Divider()
            CodeEditor(text: $code, placeholder: CSharpRunner.isAvailable
                       ? "Write here as in the interview: notes for each step as // comments, then your C# solution and a line that calls it, such as Console.WriteLine(Solve(new[] {1, 2, 3}));"
                       : "Write here as in the interview: notes for each step on the left (as // comments or plain lines), then your C# solution.",
                       fontSize: codeFont.size(15))
                .background(Theme.codeBackground)
            if CSharpRunner.isAvailable {
                runPanel
            }
        }
    }

    // MARK: - Run (Mac only)

    /// The Run button and, after a run, what it printed or the compiler errors.
    private var runPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
            HStack(spacing: 10) {
                Button(action: runCode) {
                    if running {
                        HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Running…") }
                    } else {
                        Label("Run", systemImage: "play.fill")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .keyboardShortcut("r", modifiers: .command)
                .disabled(running || code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("Compile and run the editor (⌘R). Trace it by hand first.")
                .accessibilityIdentifier("grindRun")
                Button(action: commentOutNotes) {
                    Label("Comment out notes", systemImage: "number")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .keyboardShortcut("/", modifiers: [.command, .shift])
                .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("Put // before every line that isn't C#, so the editor compiles (⇧⌘/).")
                .accessibilityIdentifier("grindCommentNotes")
                if let u = notesUndo, u.after == code {
                    Button("Undo") {
                        code = u.before
                        notesUndo = nil
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                } else if noNotesFound {
                    Text("No notes to comment out").font(.caption).foregroundStyle(.secondary)
                }
                if let r = runResult, !running {
                    runStatus(r)
                }
                Spacer()
                if runResult != nil, !running {
                    Button {
                        withAnimation { runResult = nil }
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.borderless)
                    .help("Hide the output")
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            if let r = runResult, !running {
                ScrollView {
                    Text(r.output.isEmpty ? "(nothing printed: add a Console.WriteLine that calls your method)" : r.output)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(r.output.isEmpty ? .secondary : r.kind == .ran ? .primary : Theme.bad)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12).padding(.bottom, 10)
                }
                .frame(maxHeight: 180)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("grindRunOutput")
            }
        }
        .background(Theme.page)
    }

    @ViewBuilder private func runStatus(_ r: CSharpRunner.Result) -> some View {
        switch r.kind {
        case .ran:
            Label(String(format: "Ran in %.1f s", r.seconds), systemImage: "checkmark.circle.fill")
                .font(.caption).foregroundStyle(Theme.good)
        case .compileError:
            Label("Doesn't compile", systemImage: "xmark.octagon.fill").font(.caption).foregroundStyle(Theme.bad)
        case .crashed:
            Label("Crashed (exit \(r.exitCode))", systemImage: "exclamationmark.triangle.fill")
                .font(.caption).foregroundStyle(Theme.bad)
        case .timedOut:
            Label("Stopped", systemImage: "stop.circle.fill").font(.caption).foregroundStyle(Theme.warn)
        case .failed:
            Label("Couldn't run", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(Theme.bad)
        }
    }

    private func commentOutNotes() {
        let before = code
        let after = CSharpRunner.commentOutNotes(before)
        guard after != before else {
            noNotesFound = true
            Task {
                try? await Task.sleep(for: .seconds(3))
                noNotesFound = false
            }
            return
        }
        code = after
        notesUndo = (before, after)
    }

    private func runCode() {
        guard !running else { return }
        running = true
        let source = code
        Task {
            let result = await CSharpRunner.run(source)
            runResult = result
            running = false
        }
    }

    // MARK: - What to say

    /// What to say out loud, in order, in a coding round.
    static let talk: [(title: String, detail: String)] = [
        ("Restate the problem", "In your own words: the input, the output, and what counts as an answer."),
        ("Ask clarifying questions", "How big is the input? Can it be empty? Duplicates or negatives? What do I return if there's no answer?"),
        ("Work the example by hand", "Walk through the given example out loud, then make up a small tricky one."),
        ("Say the brute force", "The obvious way and its cost, before improving it. One or two sentences."),
        ("Name the pattern and the idea", "Which pattern it is, and the one idea that makes it faster."),
        ("State the cost before coding", "Time and space of the plan, and why."),
        ("Code while you explain", "Say what each variable holds and why each loop or condition is there."),
        ("Test by tracing", "Run the example through your code line by line, out loud."),
        ("Check edge cases", "Empty input, one element, all equal, very large values, no answer."),
        ("Wrap up", "The final cost, and what you'd change if the input were huge or streaming."),
    ]

    private func talkList(_ p: Problem, _ topic: Topic) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(rehearsal ? "What to say: rehearsal" : "What to say").font(.headline)
            Text(rehearsal
                 ? "Each step's script is in the editor as a numbered note. Read it out loud. Under each step is what the interviewer is listening for; ask about any detail below it."
                 : app.hasClaudeKey
                 ? "Write each step in the editor, as notes or comments, then click its check mark: Claude reads the editor and judges that step like an interviewer."
                 : "Write each step in the editor, then tick it. Add a Claude key in Settings to have each step judged.")
                .font(.caption).foregroundStyle(.secondary)
            if app.hasClaudeKey {
                HStack(spacing: 8) {
                    Button {
                        checkAll(p, topic)
                    } label: {
                        Label("Check all steps", systemImage: "checklist")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(checkingAll || code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .help("One call that judges every step from your editor: a final pass before I'm done")
                    .accessibilityIdentifier("grindCheckAll")
                    if checkingAll { ProgressView().controlSize(.small) }
                }
                if let checkAllError {
                    Label(checkAllError, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(Theme.bad)
                }
            }
            ForEach(Array(Self.talk.enumerated()), id: \.offset) { i, step in
                stepRow(i, step, p, topic)
            }
        }
    }

    private func stepRow(_ i: Int, _ step: (title: String, detail: String), _ p: Problem, _ topic: Topic) -> some View {
        let st = steps[i] ?? StepState()
        let collapsed = isCollapsed(i, st)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Button { check(i, p, topic) } label: {
                    stepIcon(st)
                }
                .buttonStyle(.plain)
                .disabled(st.waiting)
                .help(app.hasClaudeKey ? "Ask Claude to judge this step" : "Tick this step")
                .accessibilityIdentifier("grindStep-\(i)")
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(i + 1). \(step.title)").font(.subheadline.weight(.semibold))
                            .foregroundStyle(collapsed && st.verdict == .good ? .secondary : Theme.plain)
                        Spacer(minLength: 4)
                        if st.feedback != nil || st.ticked {
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                                .rotationEffect(.degrees(collapsed ? 0 : 90))
                        }
                    }
                    if !collapsed {
                        Text(step.detail).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if st.feedback == nil, !st.waiting, app.hasClaudeKey {
                            showMeButton(i, p, topic)
                                .font(.caption)
                                .buttonStyle(.borderless)
                                .padding(.top, 2)
                        }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { toggleCollapsed(i, st) }
                .accessibilityIdentifier("grindStepTitle-\(i)")
            }
            if !collapsed {
            if st.waiting {
                ProgressView().controlSize(.small)
            }
            if let feedback = st.feedback {
                VStack(alignment: .leading, spacing: 6) {
                    let results = st.results
                    if results.count > 1 {
                        HStack(alignment: .top, spacing: 6) {
                            ForEach(Array(results.enumerated()), id: \.offset) { _, r in
                                resultCard(i, r, compact: true)
                            }
                        }
                    } else if let r = results.first {
                        resultCard(i, r, compact: false)
                    }
                    HStack(spacing: 14) {
                        Button {
                            check(i, p, topic)
                        } label: {
                            Label("Check again", systemImage: "arrow.clockwise")
                        }
                        .disabled(st.waiting)
                        .accessibilityIdentifier("grindStepAgain-\(i)")
                        showMeButton(i, p, topic)
                            .disabled(st.waiting)
                        Button {
                            UIPasteboard.general.string = feedback
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                        }
                        Button("Clear") { steps[i] = nil }
                            .foregroundStyle(.secondary)
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                    Text(rehearsal
                         ? "Read step \(i + 1)'s note in the editor out loud. Ask about any detail below."
                         : "Fix it in the editor, then check again, or ask about it below.")
                        .font(.caption2).foregroundStyle(.secondary)
                    if !st.thread.isEmpty {
                        FollowUpBox(system: grindSystem(p, topic), thread: Binding(
                            get: { steps[i]?.thread ?? [] },
                            set: { steps[i]?.thread = $0 }), shownElsewhere: 2)
                    }
                }
                .padding(st.results.count > 1 ? 4 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let error = st.error {
                Label(error, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(Theme.bad)
            }
            }
        }
    }

    /// One model's verdict on a step: its mark, the model, the feedback and "Try saying".
    private func resultCard(_ i: Int, _ r: StepResult, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                if let v = r.verdict {
                    Image(systemName: v.symbol).foregroundStyle(v.color)
                    Text(v.word).font(.caption2.weight(.semibold)).foregroundStyle(v.color)
                }
                Spacer(minLength: 2)
                modelLabel(r.model)
            }
            .font(.caption)
            if let f = r.feedback {
                RichText(text: f).font(.caption).textSelection(.enabled)
            }
            if let say = r.suggestion {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Try saying").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    Text(say).font(.caption).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 12) {
                        Button {
                            putInEditor(i, say)
                        } label: {
                            if compact { Image(systemName: "text.insert") } else { Label("Put in editor", systemImage: "text.insert") }
                        }
                        .help("Put in editor")
                        .accessibilityIdentifier("grindStepUse-\(i)")
                        Button {
                            UIPasteboard.general.string = say
                        } label: {
                            if compact { Image(systemName: "doc.on.doc") } else { Label("Copy", systemImage: "doc.on.doc") }
                        }
                        .help("Copy")
                        if putUndo[i] != nil {
                            Button {
                                undoPut(i)
                            } label: {
                                if compact { Image(systemName: "arrow.uturn.backward") } else { Label("Undo", systemImage: "arrow.uturn.backward") }
                            }
                            .help("Put your own answer back")
                            .accessibilityIdentifier("grindStepUndo-\(i)")
                        }
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                    if let old = putUndo[i]?.old {
                        Text("Your answer was: \(old.trimmingCharacters(in: .whitespaces))")
                            .font(.caption2).foregroundStyle(.secondary).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.page, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background((r.verdict?.color ?? Theme.accent).opacity(0.1),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    /// Green steps fold to one line on their own; any step folds or unfolds from its title.
    /// In a rehearsal every step is green and meant to be read, so nothing folds on its own.
    private func isCollapsed(_ i: Int, _ st: StepState) -> Bool {
        if let manual = folded[i] { return manual }
        return !rehearsal && st.verdict == .good && !st.waiting
    }

    private func toggleCollapsed(_ i: Int, _ st: StepState) {
        guard st.feedback != nil || st.ticked || folded[i] != nil else { return }
        withAnimation(.easeInOut(duration: 0.15)) { folded[i] = !isCollapsed(i, st) }
    }

    @ViewBuilder private func stepIcon(_ st: StepState) -> some View {
        Group {
            if st.waiting {
                Image(systemName: "ellipsis.circle").foregroundStyle(.secondary)
            } else if let v = st.verdict {
                Image(systemName: v.symbol).foregroundStyle(v.color)
            } else if st.ticked {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good)
            } else {
                Image(systemName: "checkmark.circle").foregroundStyle(.secondary)
            }
        }
        .font(.title3)
    }

    /// Writes `text` into the editor as step `i`'s note (`// 3. ...`): it replaces that step's
    /// existing note line if there is one, otherwise it goes after the notes for earlier steps.
    private func putInEditor(_ i: Int, _ text: String) {
        let n = i + 1
        let line = "// \(n). \(text)"
        var lines = code.isEmpty ? [] : code.components(separatedBy: "\n")
        func stepNumber(_ l: String) -> Int? {
            let t = l.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("//") else { return nil }
            let digits = t.dropFirst(2).trimmingCharacters(in: .whitespaces).prefix { $0.isNumber }
            return Int(digits)
        }
        // Remember what the user had, so Undo can put it back. A second "Put in editor" keeps the
        // first original, not the suggestion it replaced.
        let earlier = putUndo[i]
        if let at = lines.firstIndex(where: { stepNumber($0) == n }) {
            let old = lines[at]
            putUndo[i] = (earlier != nil && earlier?.new == old) ? (earlier!.old, line) : (old, line)
            lines[at] = line
        } else if let before = lines.lastIndex(where: { (stepNumber($0) ?? .max) < n }) {
            putUndo[i] = (nil, line)
            lines.insert(line, at: before + 1)
        } else {
            putUndo[i] = (nil, line)
            lines.insert(line, at: 0)
        }
        code = lines.joined(separator: "\n")
    }

    /// Takes back "Put in editor" for step `i`: the suggested line goes back to what the user had
    /// (or is removed if it was added). Anything typed elsewhere since is kept.
    private func undoPut(_ i: Int) {
        guard let u = putUndo[i] else { return }
        var lines = code.components(separatedBy: "\n")
        if let at = lines.firstIndex(of: u.new) {
            if let old = u.old { lines[at] = old } else { lines.remove(at: at) }
            code = lines.joined(separator: "\n")
        } else if let old = u.old {
            // The suggested line was edited since; add the original back next to it rather than lose it.
            code += (code.hasSuffix("\n") || code.isEmpty ? "" : "\n") + old
        }
        putUndo[i] = nil
    }

    /// The one system prompt for every call on this problem (cached after the first).
    private func grindSystem(_ p: Problem, _ topic: Topic) -> String {
        TutorContext.grindSystem(WriteCatalog.problem(p, in: topic), topic: topic)
    }

    /// Judges every step in one call (a final pass); each step gets its own verdict, feedback,
    /// suggestion and follow-up thread, as if checked on its own.
    private func checkAll(_ p: Problem, _ topic: Topic) {
        guard let client = app.claude else { return }
        let system = grindSystem(p, topic)
        let ask = TutorContext.grindAllStepsAsk(steps: Self.talk, mayReveal: hinted || showSolution, editor: code)
        checkingAll = true
        checkAllError = nil
        Task {
            defer { checkingAll = false }
            do {
                let reply = try await client.complete(system: system, messages: [.init(role: "user", content: ask)],
                                                      effort: "low", schema: TutorContext.grindAllStepsSchema,
                                                      thinkingOff: true, maxTokens: 4000)
                guard let json = try? JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any],
                      let items = json["steps"] as? [[String: Any]] else {
                    checkAllError = "Couldn't read Claude's answer. Try again."
                    return
                }
                for item in items {
                    guard let n = item["number"] as? Int, (1...Self.talk.count).contains(n) else { continue }
                    let i = n - 1
                    let verdict = StepState.Verdict(rawValue: (item["verdict"] as? String ?? "").lowercased())
                    let feedback = (item["feedback"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let say = (item["say"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    var st = steps[i] ?? StepState()
                    st.archive(before: client.model.rawValue)
                    st.verdict = verdict
                    st.feedback = feedback.isEmpty ? nil : feedback
                    st.suggestion = (verdict == .good || say.isEmpty) ? nil : say
                    st.ticked = true
                    st.model = client.model.rawValue
                    st.error = nil
                    // Its own thread, so follow-up questions about this step know what was said.
                    var said = "\((verdict?.rawValue ?? "").uppercased())\n\(feedback)"
                    if let s = st.suggestion { said += "\nSAY: \(s)" }
                    st.thread = [.init(role: "user", content: "Judge step \(n), \"\(Self.talk[i].title)\", from my editor:\n```\n\(code)\n```"),
                                 .init(role: "assistant", content: said)]
                    steps[i] = st
                    folded[i] = nil
                }
            } catch {
                checkAllError = error.localizedDescription
            }
        }
    }

    /// Rehearsal mode: one call writes what to say for every step. The notes go in the editor
    /// above the reference solution, and each step shows why an interviewer wants to hear it,
    /// with a follow-up box so details can be asked about. The sitting becomes a new draft
    /// marked as a rehearsal; completed sessions are never overwritten.
    private func rehearse(_ p: Problem, _ topic: Topic) {
        guard let client = app.claude, !rehearsing else { return }
        let system = grindSystem(p, topic)
        let ask = TutorContext.grindRehearsalAsk(steps: Self.talk)
        rehearsing = true
        rehearsalError = nil
        Task {
            defer { rehearsing = false }
            do {
                let reply = try await client.complete(system: system, messages: [.init(role: "user", content: ask)],
                                                      effort: "medium", schema: TutorContext.grindRehearsalSchema,
                                                      thinkingOff: true, maxTokens: 12000)
                guard let items = GrindRehearsal.parse(reply, count: Self.talk.count),
                      items.count == Self.talk.count else {
                    rehearsalError = "Claude didn't write all \(Self.talk.count) steps. Try again."
                    return
                }
                // A rehearsal is its own sitting: whatever was here is saved where it belongs
                // first, then it is never written over a completed session or offered back.
                saveTask?.cancel()
                saveDraft()
                sessionIndex = nil
                offerLast = nil
                putUndo = [:]
                notesUndo = nil
                runResult = nil
                review = nil
                reviewModel = nil
                reviewCompare = []
                reviewThread = []
                rehearsal = true
                hinted = true
                gaveUp = true
                folded = [:]
                var fresh: [Int: StepState] = [:]
                for item in items {
                    let i = item.number - 1
                    var st = StepState(ticked: true, verdict: .good,
                                       feedback: item.why.isEmpty ? "A model answer to read out loud." : item.why)
                    st.model = client.model.rawValue
                    // The exchange follow-up questions build on: the script is in the editor,
                    // and quoted here so Claude knows exactly what it wrote for this step.
                    st.thread = [
                        .init(role: "user", content: "Rehearsal: write what I should say out loud for step \(item.number), \"\(Self.talk[i].title)\", and why the interviewer wants to hear it. I have the reference solution open, so you may name the pattern, idea, cost and code."),
                        .init(role: "assistant", content: "GOOD\n\(st.feedback ?? "")\nSAY: \(item.say)"),
                    ]
                    fresh[i] = st
                }
                steps = fresh
                code = GrindRehearsal.editor(items, code: p.code)
            } catch {
                rehearsalError = error.localizedDescription
            }
        }
    }

    /// "Show me": one step of the rehearsal at a time, for working a new problem step by step.
    private func showMeButton(_ i: Int, _ p: Problem, _ topic: Topic) -> some View {
        Button {
            rehearseStep(i, p, topic)
        } label: {
            Label("Show me what to say", systemImage: "text.quote")
        }
        .help("Claude writes this one step's script into the editor, with why the interviewer wants to hear it")
        .accessibilityIdentifier("grindStepShow-\(i)")
    }

    /// Writes one step's script into the editor (step 7 brings the reference code with it when
    /// the editor has none) and shows why the interviewer wants to hear it. Anything the step
    /// already had in the editor can be put back with Undo.
    private func rehearseStep(_ i: Int, _ p: Problem, _ topic: Topic) {
        guard let client = app.claude, steps[i]?.waiting != true else { return }
        let n = i + 1
        let talk = Self.talk[i]
        let system = grindSystem(p, topic)
        let ask = TutorContext.grindRehearsalStepAsk(number: n, step: talk.title, detail: talk.detail)
        steps[i, default: StepState()].waiting = true
        steps[i]?.error = nil
        Task {
            do {
                let reply = try await client.complete(system: system, messages: [.init(role: "user", content: ask)],
                                                      effort: "medium", schema: TutorContext.grindRehearsalSchema,
                                                      thinkingOff: true, maxTokens: 4000)
                guard let item = GrindRehearsal.parse(reply, count: Self.talk.count)?.first(where: { $0.number == n }) else {
                    steps[i]?.error = "Couldn't read Claude's answer. Try again."
                    steps[i]?.waiting = false
                    return
                }
                let (text, replaced) = GrindRehearsal.insert(item, into: code, reference: p.code)
                let line = GrindRehearsal.note(item)
                let earlier = putUndo[i]
                putUndo[i] = (earlier != nil && earlier?.new == replaced) ? (earlier!.old, line) : (replaced, line)
                code = text
                hinted = true
                if n == GrindRehearsal.codeStep { gaveUp = true }
                var st = steps[i] ?? StepState()
                st.archive(before: client.model.rawValue)
                st.ticked = true
                st.verdict = .good
                st.feedback = item.why.isEmpty ? "A model answer to read out loud." : item.why
                st.suggestion = item.say
                st.model = client.model.rawValue
                st.thread = [
                    .init(role: "user", content: "Rehearsal: write what I should say out loud for step \(n), \"\(talk.title)\", and why the interviewer wants to hear it. I have the reference solution open, so you may name the pattern, idea, cost and code."),
                    .init(role: "assistant", content: "GOOD\n\(st.feedback ?? "")\nSAY: \(item.say)"),
                ]
                st.waiting = false
                steps[i] = st
                folded[i] = false
            } catch {
                steps[i]?.error = error.localizedDescription
                steps[i]?.waiting = false
            }
        }
    }

    /// Without a Claude key the check mark just ticks; with one it sends this step to Claude.
    private func check(_ i: Int, _ p: Problem, _ topic: Topic) {
        let text = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let client = app.claude, !text.isEmpty else {
            steps[i, default: StepState()].ticked.toggle()
            return
        }
        let step = Self.talk[i]
        let system = grindSystem(p, topic)
        let message = TutorContext.grindStepAsk(number: i + 1, step: step.title, detail: step.detail,
                                                mayReveal: hinted || showSolution, editor: code)
        steps[i, default: StepState()].waiting = true
        steps[i]?.error = nil
        Task {
            do {
                let reply = try await client.complete(system: system,
                                                      messages: [.init(role: "user", content: message)],
                                                      effort: "low", thinkingOff: true, maxTokens: 800)
                steps[i]?.archive(before: client.model.rawValue)
                let (verdict, parsed) = StepState.Verdict.parse(reply)
                let (body, suggestion) = StepState.splitSuggestion(parsed)
                steps[i]?.suggestion = suggestion
                steps[i]?.model = client.model.rawValue
                folded[i] = nil
                steps[i]?.thread = [.init(role: "user", content: message), .init(role: "assistant", content: reply)]
                steps[i]?.verdict = verdict
                steps[i]?.feedback = body
                steps[i]?.ticked = true
            } catch {
                steps[i]?.error = error.localizedDescription
            }
            steps[i]?.waiting = false
        }
    }

    // MARK: - Solution beside the editor

    private func solutionPanel(_ p: Problem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("A reference solution").font(.headline)
                CodeBlock(code: p.code, size: 13, copyable: true)
                ProseText(p.insight).font(.callout)
                Text("Time \(p.time), space \(p.space). \(p.complexityWhy)")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Read it, then hide it and type it yourself: that's still practice.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .textSelection(.enabled)
            .padding(16)
        }
        .background(Theme.page)
    }

    /// Copies a complete prompt for any chatbot in a browser: no API key needed.
    private func chatbotMenu(_ p: Problem, _ topic: Topic) -> some View {
        Menu {
            Button("With the reference solution (more accurate)") { copyPrompt(p, withSolution: true) }
            Button("Without the solution (no spoilers)") { copyPrompt(p, withSolution: false) }
        } label: {
            Label(copiedPrompt ? "Copied: paste it into ChatGPT, Claude or Gemini" : "Copy for chatbot",
                  systemImage: copiedPrompt ? "checkmark" : "doc.on.clipboard")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Copies the problem, the 10 steps, the review format and your editor, to paste into any chatbot")
        .accessibilityIdentifier("grindCopyPrompt")
    }

    private func copyPrompt(_ p: Problem, withSolution: Bool) {
        UIPasteboard.general.string = TutorContext.grindChatbotPrompt(
            title: p.title, prompt: p.prompt, steps: Self.talk, editor: code,
            solution: withSolution ? p.code : nil, insight: withSolution ? p.insight : nil)
        copiedPrompt = true
        Task {
            try? await Task.sleep(for: .seconds(4))
            copiedPrompt = false
        }
    }

    /// Switches the model for the next Claude call, mid-problem, to compare their feedback.
    @ViewBuilder private var modelMenu: some View {
        if app.hasClaudeKey {
            let current = ClaudeModel(rawValue: app.settings.model) ?? .opus
            Menu {
                Picker("Model", selection: Binding(
                    get: { current },
                    set: { m in app.progress.mutate { $0.settings.model = m.rawValue } })) {
                    ForEach(ClaudeModel.allCases) { Text($0.title).tag($0) }
                }
                if ClaudeCLI.path != nil {
                    Picker("Run with", selection: Binding(
                        get: { app.settings.useClaudeCode },
                        set: { v in app.progress.mutate { $0.settings.useClaudeCode = v } })) {
                        Text("Claude Code (your Claude plan)").tag(true)
                        if app.hasAPIKey { Text("API key (pay per call)").tag(false) }
                    }
                }
            } label: {
                Label(app.usingClaudeCode ? "\(current.short) · Claude Code" : "\(current.short) · API",
                      systemImage: "cpu")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Model for the next check. Each feedback shows which model wrote it.")
            .accessibilityIdentifier("grindModel")
        }
    }

    @ViewBuilder private func modelLabel(_ raw: String?) -> some View {
        if let m = raw.flatMap(ClaudeModel.init(rawValue:)) {
            Text(m.short).font(.caption2).foregroundStyle(.secondary)
        }
    }

    /// Seconds on the clock: time since the problem was opened, minus time paused.
    private func elapsed(at now: Date) -> Int {
        max(0, Int((pausedAt ?? now).timeIntervalSince(started) - pausedTotal))
    }

    private func togglePause() {
        guard Date.now.timeIntervalSince(lastToggle) > 0.4 else { return }
        lastToggle = .now
        if let p = pausedAt {
            pausedTotal += Date.now.timeIntervalSince(p)
            pausedAt = nil
        } else {
            pausedAt = .now
        }
    }

    /// While paused, any click or typing starts the clock again.
    private func resumeIfPaused() {
        guard pausedAt != nil else { return }
        togglePause()
    }

    /// Minutes and seconds since the problem was opened, not counting pauses; amber after 20,
    /// red after 35. The button next to it pauses and resumes.
    private var clock: some View {
        HStack(spacing: 4) {
            TimelineView(.periodic(from: started, by: 1)) { ctx in
                let s = elapsed(at: ctx.date)
                Label(String(format: "%d:%02d", s / 60, s % 60), systemImage: "timer")
                    .monospacedDigit()
                    .foregroundStyle(pausedAt != nil ? .secondary
                                     : s >= 35 * 60 ? Theme.bad : s >= 20 * 60 ? Theme.warn : .secondary)
                    .opacity(pausedAt != nil ? 0.6 : 1)
            }
            Button(action: togglePause) {
                Image(systemName: pausedAt == nil ? "pause.fill" : "play.fill")
            }
            .buttonStyle(.borderless)
            .help(pausedAt == nil ? "Pause the clock" : "Resume the clock")
            .accessibilityLabel(pausedAt == nil ? "Pause" : "Resume")
            .accessibilityIdentifier("grindPause")
            if pausedAt != nil {
                Text("Paused").font(.caption.weight(.semibold)).foregroundStyle(Theme.warn)
            }
        }
        .font(.callout)
    }

    /// "I'm done" ends the session: it is saved as completed (numbered), and the review that
    /// follows stays attached to it. Done again after "Keep writing" updates the same session.
    private func finish() {
        finishedSeconds = elapsed(at: .now)
        saveTask?.cancel()
        if sessionIndex == nil {
            let w = work
            let seconds = finishedSeconds
            var index = 0
            app.progress.mutate { data in
                var rec = data.grind[problemID] ?? GrindRecord()
                rec.record(.alone, seconds: seconds, work: w)
                index = rec.history.count - 1
                data.grind[problemID] = rec
            }
            sessionIndex = index
        } else {
            saveDraft()
            if let idx = sessionIndex {
                let seconds = finishedSeconds
                app.progress.mutate { data in
                    guard var rec = data.grind[problemID], rec.history.indices.contains(idx) else { return }
                    rec.history[idx].seconds = seconds
                    data.grind[problemID] = rec
                }
            }
        }
        withAnimation { stage = .review }
    }

    /// "Session 3": the one being worked on, counting completed ones before it.
    private var sessionNumber: Int {
        sessionIndex.map { $0 + 1 } ?? ((app.progress.data.grind[problemID]?.history.count ?? 0) + 1)
    }

    // MARK: - Review

    private func reviewStage(_ p: Problem, _ topic: Topic) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if wide {
                        HStack(alignment: .top, spacing: 12) {
                            codeColumn("Your code", code)
                            codeColumn("A reference solution", p.code)
                        }
                    } else {
                        codeColumn("Your code", code)
                        codeColumn("A reference solution", p.code)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("The idea").font(.headline)
                        ProseText(p.insight).font(.callout)
                        if let trace = p.trace { FigureBlock(trace) }
                        Text("Time \(p.time), space \(p.space). \(p.complexityWhy)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .textSelection(.enabled)
                    .card()
                    if let review {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Label("Claude, as the interviewer", systemImage: "sparkles")
                                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Spacer()
                                if reviewCompare.isEmpty { modelLabel(reviewModel) }
                            }
                            if reviewCompare.isEmpty {
                                RichText(text: review).font(.callout).textSelection(.enabled)
                            } else {
                                let all = ([StepResult(model: reviewModel, feedback: review)] + reviewCompare)
                                    .sorted { $0.order < $1.order }
                                HStack(alignment: .top, spacing: 10) {
                                    ForEach(Array(all.enumerated()), id: \.offset) { _, r in
                                        VStack(alignment: .leading, spacing: 6) {
                                            modelLabel(r.model)
                                            RichText(text: r.feedback ?? "").font(.callout).textSelection(.enabled)
                                        }
                                        .padding(8)
                                        .frame(maxWidth: .infinity, alignment: .topLeading)
                                        .background(Theme.page, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }
                                }
                                Text("Follow-up questions go to \(ClaudeModel(rawValue: reviewModel ?? "")?.short ?? "the latest review").")
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                            if !reviewThread.isEmpty {
                                Divider()
                                FollowUpBox(system: grindSystem(p, topic),
                                            thread: $reviewThread, shownElsewhere: 2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                    if waiting { ProgressView("Claude is reading your code…").font(.caption) }
                    if let reviewError {
                        Label(reviewError, systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(Theme.bad)
                    }
                    Text("Your code doesn't have to match. Ask: would it give the right answer, at the same cost?")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(16)
                .frame(maxWidth: 1100, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            VStack(spacing: 8) {
                HStack(spacing: 12) {
                    if app.hasClaudeKey && !code.isEmpty {
                        Button(review == nil ? "Check my code" : "Check my code again") { askClaude(p, topic) }
                            .disabled(waiting)
                            .accessibilityIdentifier("grindCheck")
                        modelMenu
                    }
                    Button("Keep writing") {
                        withAnimation { stage = .solve }
                    }
                    chatbotMenu(p, topic)
                    Spacer()
                    }
                HStack(spacing: 8) {
                    Spacer()
                    Text("Session \(sessionNumber) saved").font(.caption).foregroundStyle(.secondary)
                    Button {
                        nextProblem()
                    } label: {
                        Label("Next problem", systemImage: "arrow.right.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("grindNext")
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
    }


    private func codeColumn(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("(nothing written)").font(.callout).foregroundStyle(.secondary)
            } else {
                CodeBlock(code: text, size: 13, copyable: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Saves the session's last changes and moves on.
    private func nextProblem() {
        saveTask?.cancel()
        saveDraft()
        marked = true
        onFinish()
    }

    private func askClaude(_ p: Problem, _ topic: Topic) {
        guard let client = app.claude else { return }
        let item = WriteCatalog.problem(p, in: topic)
        waiting = true
        reviewError = nil
        let system = TutorContext.grindSystem(item, topic: topic)
        let ask = ClaudeClient.Message(role: "user", content: TutorContext.grindReviewAsk(editor: code))
        Task {
            do {
                let reply = try await client.complete(system: system, messages: [ask], effort: "low")
                let newModel = client.model.rawValue
                if let old = review, reviewModel != newModel {
                    reviewCompare.removeAll { $0.model == reviewModel }
                    reviewCompare.append(StepResult(model: reviewModel, feedback: old))
                }
                reviewCompare.removeAll { $0.model == newModel }
                review = reply
                reviewModel = newModel
                reviewThread = [ask, .init(role: "assistant", content: reply)]
            } catch {
                reviewError = error.localizedDescription
            }
            waiting = false
        }
    }

    private func bar<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 12) { content() }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(.bar)
    }
}

extension StepState.Verdict {
    var symbol: String {
        switch self {
        case .good: "checkmark.circle.fill"
        case .almost: "exclamationmark.circle.fill"
        case .missing: "xmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .good: Theme.good
        case .almost: Theme.warn
        case .missing: Theme.bad
        }
    }

    var word: String {
        switch self {
        case .good: "Good"
        case .almost: "Almost"
        case .missing: "Missing"
        }
    }
}

/// Calls `action` on every click or tap anywhere in the window, without taking it away from
/// whatever was clicked (including UIKit views such as the code editor).
private struct AnyClickWatcher: UIViewRepresentable {
    let action: () -> Void

    func makeUIView(context: Context) -> Probe {
        let v = Probe()
        v.coordinator = context.coordinator
        v.isUserInteractionEnabled = false
        return v
    }

    func updateUIView(_ view: Probe, context: Context) { context.coordinator.action = action }

    static func dismantleUIView(_ view: Probe, coordinator: Coordinator) { coordinator.detach() }

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    final class Probe: UIView {
        weak var coordinator: Coordinator?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            coordinator?.attach(to: window)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var action: () -> Void
        private var recognizer: UITapGestureRecognizer?

        init(action: @escaping () -> Void) { self.action = action }

        func attach(to window: UIWindow?) {
            detach()
            guard let window else { return }
            let r = UITapGestureRecognizer(target: self, action: #selector(tapped))
            r.cancelsTouchesInView = false
            r.delaysTouchesBegan = false
            r.delaysTouchesEnded = false
            r.delegate = self
            window.addGestureRecognizer(r)
            recognizer = r
        }

        func detach() {
            if let r = recognizer { r.view?.removeGestureRecognizer(r) }
            recognizer = nil
        }

        @objc private func tapped() { action() }

        func gestureRecognizer(_ g: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
