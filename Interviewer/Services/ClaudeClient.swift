import Foundation
import Security

/// The Claude API key lives in the Keychain. The Mac build is not signed with a keychain
/// entitlement, so the Keychain refuses it there (errSecMissingEntitlement); on the Mac it then
/// goes in a file only this user can read, in the app's Application Support folder.
enum KeychainStore {
    private static let service = "com.algoreps.app"
    private static let account = "anthropic-api-key"
    /// Status of the last Keychain save, for a readable error in Settings.
    private(set) static var lastSaveStatus: OSStatus = errSecSuccess

    private static func query(account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    /// Mac-only fallback file, readable and writable by this user only.
    private static func fileURL(_ account: String) -> URL? {
        guard ProcessInfo.processInfo.isMacCatalystApp else { return nil }
        return AppPaths.dataFolder.appendingPathComponent(account)
    }

    static func read(account: String = account) -> String? {
        var q = query(account: account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
           let data = out as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty {
            return key
        }
        if let url = fileURL(account), let key = try? String(contentsOf: url, encoding: .utf8) {
            let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return nil
    }

    /// Saves (or, with nil, removes) the value; true when it can be read back.
    @discardableResult
    static func write(_ value: String?, account: String = account) -> Bool {
        SecItemDelete(query(account: account) as CFDictionary)
        if let url = fileURL(account) { try? FileManager.default.removeItem(at: url) }
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return true }
        var q = query(account: account)
        q[kSecValueData as String] = Data(trimmed.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        lastSaveStatus = SecItemAdd(q as CFDictionary, nil)
        if lastSaveStatus != errSecSuccess, let url = fileURL(account) {
            let fm = FileManager.default
            try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
            if fm.createFile(atPath: url.path, contents: Data(trimmed.utf8), attributes: [.posixPermissions: 0o600]) {
                try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            }
        }
        return read(account: account) == trimmed
    }

    static var apiKey: String? {
        get { read() }
        set { write(newValue) }
    }
}

enum ClaudeError: LocalizedError, Equatable {
    case http(status: Int, type: String?, message: String?)
    case refused
    case truncated
    case badResponse
    case network(String)
    case cli(String)

    var errorDescription: String? {
        switch self {
        case .http(401, _, _): "The API key was rejected. Check it in Settings."
        case .http(402, _, _), .http(403, _, _): "This API key can't make that request (billing or permissions)."
        case .http(404, _, _): "That model isn't available to this API key. Pick another in Settings."
        case .http(429, _, _): "Rate limited. Give it a moment and try again."
        case .http(let status, _, let message) where status >= 500:
            "Claude is busy right now (\(status)). Try again. \(message ?? "")"
        case .http(let status, _, let message): "Request failed (\(status)). \(message ?? "")"
        case .refused: "Claude declined to answer that one."
        case .truncated: "The reply was cut off. Try asking for something shorter."
        case .badResponse: "Unexpected response from the API."
        case .network(let message): "Network problem: \(message)"
        case .cli(let message): "Claude Code: \(message)"
        }
    }
}

/// Minimal Messages API client over URLSession (there is no official Swift SDK).
struct ClaudeClient {
    struct Message: Codable, Equatable {
        let role: String
        let content: String
    }

    enum StreamEvent: Equatable {
        case text(String)
        case stop(reason: String)
        case error(type: String?, message: String?)
        case other
    }

    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    static let apiVersion = "2026-10-21"
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    let apiKey: String
    let model: ClaudeModel
    /// Ask through the Claude Code CLI on this Mac (the Claude plan pays) instead of the API.
    var viaCLI = false
    var session: URLSession = .shared

    // MARK: - Request

    func makeRequest(system: String, messages: [Message], maxTokens: Int, effort: String,
                     schema: [String: Any]? = nil, stream: Bool, thinkingOff: Bool = false) throws -> URLRequest {
        var outputConfig: [String: Any] = ["effort": effort]
        if let schema {
            outputConfig["format"] = ["type": "json_schema", "schema": schema]
        }
        var body: [String: Any] = [
            "model": model.rawValue,
            "max_tokens": maxTokens,
            // The system prompt is cached on its own, so calls that share it (every check on a
            // Grind problem) read it back at a tenth of the price even when the message differs.
            // One-hour TTL: practising means long pauses between checks; each read resets the hour.
            "system": [["type": "text", "text": system, "cache_control": ["type": "ephemeral", "ttl": "1h"]]],
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
            "stream": stream,
            "output_config": outputConfig,
            // Caches the (stable) system prompt across the turns of a chat.
            "cache_control": ["type": "ephemeral"],
        ]
        // Thinking is billed as output. Short judgements don't need it: Haiku 5.5 turns it off
        // with "disabled", Sonnet 5.5 with "between_tools" (no tools here, so none at all).
        // Opus 5.5 can't turn it off; low effort keeps it short.
        var useFallbacks = model.supportsFallbacks
        if thinkingOff {
            switch model {
            case .haiku: body["thinking"] = ["type": "disabled"]
            case .sonnet:
                body["thinking"] = ["type": "between_tools"]
                // The server-side fallback model doesn't accept between_tools.
                useFallbacks = false
            case .opus: break
            }
        }
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        if useFallbacks {
            // If a safety classifier declines, the API re-runs on its recommended fallback.
            body["fallbacks"] = "default"
            request.setValue(Self.fallbackBeta, forHTTPHeaderField: "anthropic-beta")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    // MARK: - Parsing

    static func parseError(status: Int, body: Data) -> ClaudeError {
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let error = json?["error"] as? [String: Any]
        return .http(status: status, type: error?["type"] as? String, message: error?["message"] as? String)
    }

    /// Parses one SSE line. Only `data:` lines carry anything we need.
    static func parseStreamLine(_ line: String) -> StreamEvent? {
        guard line.hasPrefix("data:") else { return nil }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        guard let json = (try? JSONSerialization.jsonObject(with: Data(payload.utf8))) as? [String: Any],
              let type = json["type"] as? String else { return nil }
        switch type {
        case "content_block_delta":
            if let delta = json["delta"] as? [String: Any], delta["type"] as? String == "text_delta",
               let text = delta["text"] as? String {
                return .text(text)
            }
            return .other
        case "message_delta":
            if let delta = json["delta"] as? [String: Any], let reason = delta["stop_reason"] as? String {
                return .stop(reason: reason)
            }
            return .other
        case "error":
            let error = json["error"] as? [String: Any]
            return .error(type: error?["type"] as? String, message: error?["message"] as? String)
        default:
            return .other
        }
    }

    /// Extracts the text of a non-streaming response, surfacing refusals and truncation.
    static func parseCompletion(_ data: Data) throws -> String {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let content = json["content"] as? [[String: Any]] else { throw ClaudeError.badResponse }
        switch json["stop_reason"] as? String {
        case "refusal": throw ClaudeError.refused
        case "max_tokens": throw ClaudeError.truncated
        default: break
        }
        let text = content.filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }.joined()
        guard !text.isEmpty else { throw ClaudeError.badResponse }
        return text
    }

    private static func isRetryable(_ status: Int) -> Bool { status == 429 || status >= 500 }

    // MARK: - Calls

    /// Streams a reply as text deltas.
    func stream(system: String, messages: [Message], effort: String = "low") -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    if viaCLI {
                        continuation.yield(try await ClaudeCLI.complete(system: system, messages: messages,
                                                                        model: model, effort: effort, schema: nil))
                        continuation.finish()
                        return
                    }
                    let request = try makeRequest(system: system, messages: messages, maxTokens: 8000,
                                                  effort: effort, stream: true)
                    let (bytes, response) = try await session.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else { throw ClaudeError.badResponse }
                    guard http.statusCode == 200 else {
                        var body = Data()
                        for try await byte in bytes { body.append(byte) }
                        throw Self.parseError(status: http.statusCode, body: body)
                    }
                    for try await line in bytes.lines {
                        switch Self.parseStreamLine(line) {
                        case .text(let text): continuation.yield(text)
                        case .stop(let reason) where reason == "refusal": throw ClaudeError.refused
                        case .error(let type, let message):
                            throw ClaudeError.http(status: type == "overloaded_error" ? 529 : 500,
                                                   type: type, message: message)
                        default: break
                        }
                    }
                    continuation.finish()
                } catch let error as ClaudeError {
                    continuation.finish(throwing: error)
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: ClaudeError.network(error.localizedDescription))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// One non-streaming call, retried twice on rate limits and server errors.
    func complete(system: String, messages: [Message], effort: String = "medium",
                  schema: [String: Any]? = nil, thinkingOff: Bool = false,
                  maxTokens: Int = 16000) async throws -> String {
        if viaCLI {
            return try await ClaudeCLI.complete(system: system, messages: messages, model: model,
                                                effort: effort, schema: schema)
        }
        let request = try makeRequest(system: system, messages: messages, maxTokens: maxTokens,
                                      effort: effort, schema: schema, stream: false, thinkingOff: thinkingOff)
        var lastError: ClaudeError = .badResponse
        for attempt in 0..<3 {
            if attempt > 0 { try await Task.sleep(for: .seconds(attempt == 1 ? 1.5 : 4)) }
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else { throw ClaudeError.badResponse }
                guard http.statusCode == 200 else {
                    let error = Self.parseError(status: http.statusCode, body: data)
                    if Self.isRetryable(http.statusCode) {
                        lastError = error
                        continue
                    }
                    throw error
                }
                SpendLog.record(model: model, responseBody: data)
                return try Self.parseCompletion(data)
            } catch let error as ClaudeError {
                throw error
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = .network(error.localizedDescription)
            }
        }
        throw lastError
    }
}

/// What Claude calls have cost, per day, estimated from each response's `usage` and the
/// list prices (5-minute cache writes cost 1.25x input; cache reads 0.1x).
enum SpendLog {
    struct Day: Codable { var calls = 0; var dollars = 0.0 }

    private static let key = "claudeSpendByDay"

    /// (input, output) dollars per million tokens.
    static func price(_ m: ClaudeModel) -> (Double, Double) {
        switch m {
        case .opus: (4, 20)
        case .sonnet: (2, 10)
        case .haiku: (0.10, 0.50)
        }
    }

    /// Cache reads as a fraction of the input price (Opus 5.5 and Sonnet 5.5: 0.05; Haiku 0.1).
    static func readFactor(_ m: ClaudeModel) -> Double { m == .haiku ? 0.1 : 0.05 }

    static func cost(model: ClaudeModel, usage: [String: Any]) -> Double {
        func n(_ k: String, _ d: [String: Any] = usage) -> Double { Double(d[k] as? Int ?? 0) }
        let (inP, outP) = price(model)
        // Writes: 1.25x for the 5-minute cache, 2x for the 1-hour cache.
        var writes = n("cache_creation_input_tokens") * 1.25
        if let split = usage["cache_creation"] as? [String: Any] {
            writes = n("ephemeral_5m_input_tokens", split) * 1.25 + n("ephemeral_1h_input_tokens", split) * 2
        }
        let dollars = n("input_tokens") * inP + writes * inP
            + n("cache_read_input_tokens") * inP * readFactor(model)
            + n("output_tokens") * outP
        return dollars / 1_000_000
    }

    static func record(model: ClaudeModel, responseBody: Data, now: Date = .now) {
        guard let json = (try? JSONSerialization.jsonObject(with: responseBody)) as? [String: Any],
              let usage = json["usage"] as? [String: Any] else { return }
        var all = days()
        var d = all[DayKey.key(for: now)] ?? Day()
        d.calls += 1
        d.dollars += cost(model: model, usage: usage)
        all[DayKey.key(for: now)] = d
        if let raw = try? JSONEncoder().encode(all) { UserDefaults.standard.set(raw, forKey: key) }
    }

    static func days() -> [String: Day] {
        guard let raw = UserDefaults.standard.data(forKey: key),
              let all = try? JSONDecoder().decode([String: Day].self, from: raw) else { return [:] }
        return all
    }

    static func today(_ now: Date = .now) -> Day { days()[DayKey.key(for: now)] ?? Day() }
    static var total: Day {
        days().values.reduce(into: Day()) { $0.calls += $1.calls; $0.dollars += $1.dollars }
    }
}
