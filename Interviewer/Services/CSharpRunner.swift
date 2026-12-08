import Foundation

/// Compiles and runs the editor's C# with the .NET SDK on this Mac (Mac app only: iOS can't
/// run programs). The editor is one file-based C# program, so top-level statements such as
/// `Console.WriteLine(LongestRun(new[] {1, 2}));` run as written; the usual namespaces
/// (System, System.Linq, System.Collections.Generic, ...) are imported automatically.
///
/// It builds first and then starts the built program itself, rather than `dotnet run`, so an
/// endless loop can be stopped: killing `dotnet run` leaves its child program running.
enum CSharpRunner {
    struct Result: Equatable {
        enum Kind: Equatable { case ran, compileError, crashed, timedOut, failed }
        var kind: Kind
        var output: String
        var exitCode: Int32 = 0
        var seconds: Double = 0
    }

    static let fileName = "Solution.cs"
    static let runTimeout: TimeInterval = 5
    static let buildTimeout: TimeInterval = 90
    /// Output kept from a run; a print in an endless loop is stopped once it reaches this.
    static let outputCap = 64_000

    static var dotnetPath: String? {
        #if targetEnvironment(macCatalyst)
        let home = NSHomeDirectory()
        let candidates = ["/opt/homebrew/bin/dotnet", "/usr/local/share/dotnet/dotnet",
                          "/usr/local/bin/dotnet", "\(home)/.dotnet/dotnet"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
        #else
        return nil
        #endif
    }

    static var isAvailable: Bool { dotnetPath != nil }

    /// One fixed folder, so the SDK's build cache makes runs after the first one quick.
    private static var folder: URL {
        URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AlgoRepsRun", isDirectory: true)
    }

    static func run(_ code: String) async -> Result {
        await Task.detached(priority: .userInitiated) { runNow(code) }.value
    }

    private static func runNow(_ code: String) -> Result {
        guard let dotnet = dotnetPath else {
            return Result(kind: .failed, output: "The .NET SDK isn't installed on this Mac.")
        }
        let fm = FileManager.default
        let dir = folder
        let source = dir.appendingPathComponent(fileName)
        let out = dir.appendingPathComponent("out", isDirectory: true)
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try code.write(to: source, atomically: true, encoding: .utf8)
        } catch {
            return Result(kind: .failed, output: "Couldn't write the file: \(error.localizedDescription)")
        }
        let started = Date.now

        let build = launch(dotnet, ["build", fileName, "-o", out.path, "-v", "q", "-nologo", "-clp:NoSummary"],
                           in: dir, timeout: buildTimeout)
        if build.timedOut {
            return Result(kind: .timedOut, output: "Compiling took over \(Int(buildTimeout)) seconds and was stopped.")
        }
        guard build.status == 0 else {
            let text = clean(build.output, dir: dir)
            let errors = unique(text.components(separatedBy: "\n").filter { $0.contains("error") })
            return Result(kind: .compileError, output: errors.isEmpty ? text : errors.joined(separator: "\n"),
                          exitCode: build.status)
        }

        let program = out.appendingPathComponent((fileName as NSString).deletingPathExtension).path
        let run = launch(program, [], in: dir, timeout: runTimeout)
        let seconds = Date.now.timeIntervalSince(started)
        var text = clean(run.output, dir: dir)
        if run.truncated { text += "\n… output cut off after \(outputCap / 1000) KB." }
        if run.timedOut {
            return Result(kind: .timedOut,
                          output: text + (text.isEmpty ? "" : "\n") + "Stopped after \(Int(runTimeout)) seconds: an endless loop?",
                          seconds: seconds)
        }
        if run.truncated { return Result(kind: .timedOut, output: text, seconds: seconds) }
        return Result(kind: run.status == 0 ? .ran : .crashed, output: text, exitCode: run.status, seconds: seconds)
    }

    /// Removes the temporary folder from paths, so errors read `Solution.cs(9,40): ...`.
    private static func clean(_ text: String, dir: URL) -> String {
        var t = text
        // The longer form first, or replacing the shorter one leaves "/private" behind.
        for prefix in ["/private" + dir.path + "/", dir.path + "/"] {
            t = t.replacingOccurrences(of: prefix, with: "")
        }
        // The build appends the project path to each error: " [/…/Solution.csproj]".
        t = t.replacingOccurrences(of: #" \[[^\]]*\.csproj\]"#, with: "", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func unique(_ lines: [String]) -> [String] {
        var seen = Set<String>()
        return lines.filter { seen.insert($0).inserted }
    }

    // MARK: - Notes to comments

    /// Puts `// ` before every line that reads as a note rather than C#, so the editor compiles.
    /// Blank lines, comments and code are left alone. A line counts as code when it is inside
    /// braces, ends like a statement (`;`, `{`, `(`, `=>`, a closing `}`), starts like one (`{`,
    /// `}`, `.`, `if (`, `for (`, `else` ...), or is a header whose next line is `{` or `.`.
    static func commentOutNotes(_ code: String) -> String {
        let lines = code.components(separatedBy: "\n")
        let trimmed = lines.map { $0.trimmingCharacters(in: .whitespaces) }
        func next(after i: Int) -> String? {
            trimmed[(i + 1)...].first { !$0.isEmpty }
        }
        var depth = 0
        var parens = 0
        var inBlockComment = false
        var out: [String] = []
        for (i, line) in lines.enumerated() {
            let t = trimmed[i]
            if inBlockComment {
                if t.contains("*/") { inBlockComment = false }
                out.append(line)
                continue
            }
            if t.isEmpty || t.hasPrefix("//") {
                out.append(line)
                continue
            }
            if t.hasPrefix("/*") {
                inBlockComment = !t.contains("*/")
                out.append(line)
                continue
            }
            if depth > 0 || parens > 0 || looksLikeCode(t, next: next(after: i)) {
                let change = nesting(t)
                depth = max(0, depth + change.braces)
                parens = max(0, parens + change.parens)
                out.append(line)
            } else {
                let indent = line.prefix { $0 == " " || $0 == "\t" }
                out.append(indent + "// " + t)
            }
        }
        return out.joined(separator: "\n")
    }

    private static func looksLikeCode(_ t: String, next: String?) -> Bool {
        let code = t.components(separatedBy: "//").first!.trimmingCharacters(in: .whitespaces)
        if [";", "{", "(", "=>"].contains(where: { code.hasSuffix($0) }) { return true }
        // A trailing `}` alone isn't enough: a note such as "set = {6, 2, 100}" ends with one.
        if code.hasSuffix("}"), code.hasPrefix("}") || code.contains(";") { return true }
        if ["{", "}", "."].contains(where: { code.hasPrefix($0) }) { return true }
        // Statements that end in `)` with the body on the next line, e.g. `while (ok)`.
        let heads = ["if", "for", "foreach", "while", "switch", "catch", "using", "lock"]
        if heads.contains(where: { code.hasPrefix($0 + " (") || code.hasPrefix($0 + "(") }) { return true }
        // Bare keywords count only alone or before a brace or `if (`, so a note such as
        // "try a HashSet" or "do it in one pass" stays a note.
        let bare = ["else", "try", "finally", "do", "catch"]
        if bare.contains(where: { code == $0 || code.hasPrefix($0 + " {") || code.hasPrefix($0 + "{") })
            || code.hasPrefix("else if (") || code.hasPrefix("else if(") {
            return true
        }
        if let next, next.hasPrefix("{") || next.hasPrefix(".") { return true }
        return false
    }

    /// Opening minus closing braces and parentheses, ignoring those in strings, chars and a
    /// trailing comment.
    private static func nesting(_ t: String) -> (braces: Int, parens: Int) {
        var n = 0, p = 0
        var quote: Character?
        var prev: Character = " "
        for c in t {
            if let q = quote {
                if c == q && prev != "\\" { quote = nil }
            } else if c == "\"" || c == "'" {
                quote = c
            } else if c == "/" && prev == "/" {
                break
            } else if c == "{" { n += 1 } else if c == "}" { n -= 1 }
            else if c == "(" { p += 1 } else if c == ")" { p -= 1 }
            prev = c
        }
        return (n, p)
    }

    // MARK: - Launching

    private struct Launched {
        var output = ""
        var status: Int32 = 0
        var timedOut = false
        var truncated = false
    }

    /// Runs a program with stdout and stderr merged, an empty stdin, a time limit and an
    /// output cap. Uses NSTask by name: Mac Catalyst's Foundation doesn't expose `Process`.
    private static func launch(_ path: String, _ args: [String], in dir: URL, timeout: TimeInterval) -> Launched {
        guard let taskClass = NSClassFromString("NSTask") as? NSObject.Type else {
            return Launched(output: "This device can't run programs.", status: -1)
        }
        let task = taskClass.init()
        let pipe = Pipe()
        var env = ProcessInfo.processInfo.environment
        env["DOTNET_NOLOGO"] = "1"
        env["DOTNET_CLI_TELEMETRY_OPTOUT"] = "1"
        env["DOTNET_SKIP_FIRST_TIME_EXPERIENCE"] = "1"
        task.setValue(URL(fileURLWithPath: path), forKey: "executableURL")
        task.setValue(args, forKey: "arguments")
        task.setValue(dir, forKey: "currentDirectoryURL")
        task.setValue(env, forKey: "environment")
        task.setValue(FileHandle.nullDevice, forKey: "standardInput")
        task.setValue(pipe, forKey: "standardOutput")
        task.setValue(pipe, forKey: "standardError")

        let lock = NSLock()
        var data = Data()
        var truncated = false
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            lock.lock()
            defer { lock.unlock() }
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            if data.count < outputCap {
                data.append(chunk.prefix(outputCap - data.count))
            } else if !truncated {
                truncated = true
                if let pid = task.value(forKey: "processIdentifier") as? Int32, pid > 0 { kill(pid, SIGKILL) }
            }
        }

        // NSTask raises an Objective-C exception (which Swift can't catch) for a missing program.
        guard FileManager.default.isExecutableFile(atPath: path) else {
            pipe.fileHandleForReading.readabilityHandler = nil
            return Launched(output: "Couldn't find \(path).", status: -1)
        }
        task.perform(NSSelectorFromString("launch"))

        // Wait for the process to exit, not for the pipe to close: the build leaves helper
        // servers running that keep the pipe open.
        let exited = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            task.perform(NSSelectorFromString("waitUntilExit"))
            exited.signal()
        }
        var timedOut = false
        if exited.wait(timeout: .now() + timeout) == .timedOut {
            timedOut = true
            // SIGKILL: a busy loop must not get a chance to ignore it.
            if let pid = task.value(forKey: "processIdentifier") as? Int32, pid > 0 { kill(pid, SIGKILL) }
            _ = exited.wait(timeout: .now() + 2)
        }
        // Let the last of the output arrive, then stop reading.
        Thread.sleep(forTimeInterval: 0.1)
        pipe.fileHandleForReading.readabilityHandler = nil
        let status = Int32((task.value(forKey: "terminationStatus") as? Int) ?? 0)
        lock.lock()
        defer { lock.unlock() }
        return Launched(output: String(decoding: data, as: UTF8.self), status: status,
                        timedOut: timedOut, truncated: truncated)
    }
}
