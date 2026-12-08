import Foundation

/// "Analyze in Terminal": opens Terminal with an interactive Claude Code session that reads every
/// Grind session, writes an analysis of common mistakes to a dated file and then quizzes the
/// learner. Mac only; runs on the Claude plan through the CLI.
enum Coach {
    /// Application Support/<bundle id>/coach
    static var folder: URL {
        AppPaths.dataFolder.appendingPathComponent("coach", isDirectory: true)
    }
    static var analyses: URL { folder.appendingPathComponent("analyses", isDirectory: true) }

    static var available: Bool { ClaudeCLI.path != nil }

    /// Writes the notebook and the prompt, then opens Terminal on them.
    static func open(notebook: String, interviewDate: Date? = nil) throws {
        guard let claude = ClaudeCLI.path else { throw ClaudeError.cli("not installed on this Mac.") }
        let fm = FileManager.default
        try fm.createDirectory(at: analyses, withIntermediateDirectories: true)
        try notebook.write(to: folder.appendingPathComponent("notebook.md"), atomically: true, encoding: .utf8)
        let content = Bundle.main.resourceURL?.appendingPathComponent("Content").path ?? ""
        try prompt(content: content, interviewDate: interviewDate).write(to: folder.appendingPathComponent("prompt.md"), atomically: true, encoding: .utf8)

        let script = folder.appendingPathComponent("analyze.command")
        try """
        #!/bin/zsh
        cd \(quote(folder.path))
        clear
        exec \(quote(claude)) --add-dir \(quote(content)) "$(cat prompt.md)"

        """.write(to: script, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        _ = try ClaudeCLI.run("/usr/bin/open", ["-a", "Terminal", script.path], input: "", timeout: 20)
    }

    static func prompt(content: String, interviewDate: Date? = nil) -> String {
        let today = Date.now.formatted(.iso8601.year().month().day())
        let when = interviewDate.map { " on " + $0.formatted(date: .long, time: .omitted) } ?? ""
        return """
        You're my interview coach. I'm preparing for a software engineer coding \
        interview in C#\(when). In my app, AlgoReps, I solve problems in a plain editor \
        like the real interview: I write notes for 10 steps of what I'd say out loud (restate, \
        clarify, example, brute force, pattern and idea, cost, code while explaining, trace, edge \
        cases, wrap up), then my C# code. Claude graded each step GOOD, ALMOST or MISSING and \
        sometimes reviewed my code.

        Files in this folder:
        - notebook.md: every session so far, with my code, the verdicts, the feedback and my follow-up questions.
        - analyses/: your earlier analyses, if any (read them to see what changed).
        - The app's lessons and problems are JSON files in \(content) (titles and ids are in each file).

        Please:
        1. Read notebook.md and any earlier analyses.
        2. Find my 3 to 5 most common mistakes. For each: a short quote from my work, why it \
        costs points in an interview, and the fix. Group them as interview communication, \
        algorithm and complexity reasoning, and C# knowledge.
        3. Say which of the 10 steps are weakest, and what improved since the last analysis.
        4. A plan for the next few days: which lessons to reread (by title) and which problems to redo.
        5. Save it as analyses/\(today).md. Keep it short enough to read in five minutes.
        6. Then give me a short summary here, and quiz me on my weakest C# area, one question at \
        a time, waiting for my answer and correcting it, until I say stop.

        Be direct and brief. Plain language; no long lectures.
        """
    }

    private static func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
}
