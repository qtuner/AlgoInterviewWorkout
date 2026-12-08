import Foundation

/// Asks Claude through the Claude Code CLI installed on this Mac (`claude -p`), so the Claude
/// plan the CLI is signed in with pays instead of API credits. Mac only: iOS can't run programs.
///
/// Mac Catalyst has no `Process` API, but the app isn't sandboxed and macOS's NSTask class is
/// there at run time, so it is driven through the Objective-C runtime.
enum ClaudeCLI {
    /// Where the CLI is installed, if it is.
    static var path: String? {
        #if targetEnvironment(macCatalyst)
        let home = NSHomeDirectory()
        let candidates = ["\(home)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude",
                          "\(home)/.claude/local/claude", "\(home)/.npm-global/bin/claude"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
        #else
        return nil
        #endif
    }

    /// The conversation as one prompt: the CLI takes a single message, so earlier turns are
    /// quoted before the last one.
    static func prompt(_ messages: [ClaudeClient.Message]) -> String {
        guard messages.count > 1, let last = messages.last else { return messages.last?.content ?? "" }
        let earlier = messages.dropLast().map { m in
            (m.role == "user" ? "[Me]\n" : "[You]\n") + m.content
        }.joined(separator: "\n\n")
        return "Our conversation so far:\n\n\(earlier)\n\n[Me, now]\n\(last.content)"
    }

    static func arguments(system: String, model: ClaudeModel, effort: String, schema: [String: Any]?) -> [String] {
        var args = ["-p", "--model", model.rawValue, "--effort", effort,
                    "--system-prompt", system,
                    "--tools", "", "--no-session-persistence", "--output-format", "json",
                    "--setting-sources", "", "--strict-mcp-config", "--disable-slash-commands"]
        if let schema, let data = try? JSONSerialization.data(withJSONObject: schema),
           let text = String(data: data, encoding: .utf8) {
            args += ["--json-schema", text]
        }
        return args
    }

    /// Reads the CLI's `--output-format json` result.
    static func parse(_ data: Data, schema: Bool) throws -> String {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw ClaudeError.cli(text.isEmpty ? "no answer." : String(text.prefix(300)))
        }
        if json["is_error"] as? Bool == true {
            throw ClaudeError.cli((json["result"] as? String).map { String($0.prefix(300)) } ?? "it reported an error.")
        }
        if schema, let structured = json["structured_output"],
           let out = try? JSONSerialization.data(withJSONObject: structured),
           let text = String(data: out, encoding: .utf8) {
            return text
        }
        guard let result = json["result"] as? String, !result.isEmpty else { throw ClaudeError.badResponse }
        return result
    }

    static func complete(system: String, messages: [ClaudeClient.Message], model: ClaudeModel,
                         effort: String, schema: [String: Any]?) async throws -> String {
        guard let path else { throw ClaudeError.cli("not installed on this Mac.") }
        let args = arguments(system: system, model: model, effort: effort, schema: schema)
        let input = prompt(messages)
        let data = try await Task.detached(priority: .userInitiated) {
            try run(path, args, input: input, timeout: 180)
        }.value
        return try parse(data, schema: schema != nil)
    }

    /// Runs the program, feeding `input` on stdin; returns stdout.
    static func run(_ path: String, _ args: [String], input: String, timeout: TimeInterval) throws -> Data {
        guard let taskClass = NSClassFromString("NSTask") as? NSObject.Type else {
            throw ClaudeError.cli("this device can't run programs.")
        }
        let task = taskClass.init()
        let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        task.setValue(URL(fileURLWithPath: path), forKey: "executableURL")
        task.setValue(args, forKey: "arguments")
        // An empty folder, so no project's CLAUDE.md or settings get pulled in.
        task.setValue(URL(fileURLWithPath: NSTemporaryDirectory()), forKey: "currentDirectoryURL")
        task.setValue(stdin, forKey: "standardInput")
        task.setValue(stdout, forKey: "standardOutput")
        task.setValue(stderr, forKey: "standardError")
        task.perform(NSSelectorFromString("launch"))

        // Read both outputs while writing, so a full pipe can't stall either side.
        var out = Data(), err = Data()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async { out = stdout.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        group.enter()
        DispatchQueue.global().async { err = stderr.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        stdin.fileHandleForWriting.write(Data(input.utf8))
        try? stdin.fileHandleForWriting.close()

        if group.wait(timeout: .now() + timeout) == .timedOut {
            task.perform(NSSelectorFromString("terminate"))
            throw ClaudeError.cli("no answer after \(Int(timeout)) seconds.")
        }
        task.perform(NSSelectorFromString("waitUntilExit"))
        let status = (task.value(forKey: "terminationStatus") as? Int) ?? 0
        if status != 0, out.isEmpty {
            let message = String(data: err, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw ClaudeError.cli(message.isEmpty ? "it stopped with status \(status)." : String(message.prefix(300)))
        }
        return out
    }
}
