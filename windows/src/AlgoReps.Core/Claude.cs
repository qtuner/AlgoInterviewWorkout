using System.Diagnostics;
using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace AlgoReps.Core;

public static class ClaudeModels
{
    public const string Opus = "claude-opus-5-5";
    public const string Sonnet = "claude-sonnet-5-5";
    public const string Haiku = "claude-haiku-5-5";

    public static readonly IReadOnlyList<(string Id, string Title)> All =
        [(Haiku, "Haiku 5.5 (cheapest)"), (Sonnet, "Sonnet 5.5 (cheaper)"), (Opus, "Opus 5.5 (best)")];

    public static string Short(string? id) => id switch
    {
        Opus => "Opus 5.5", Sonnet => "Sonnet 5.5", Haiku => "Haiku 5.5", _ => id ?? "",
    };
}

public sealed class ClaudeException(string message) : Exception(message);

/// One Claude call: a system prompt and a conversation in, the reply's text out.
public interface IClaude
{
    string Model { get; }
    Task<string> CompleteAsync(string system, IReadOnlyList<Message> messages, string effort = "low",
                               JsonObject? schema = null, bool thinkingOff = false, int maxTokens = 16000,
                               CancellationToken cancel = default);
}

/// The Messages API over HttpClient, paid per call with an API key.
public sealed class ClaudeApi(string apiKey, string model, HttpClient? http = null) : IClaude
{
    public const string Endpoint = "https://api.anthropic.com/v1/messages";
    public const string ApiVersion = "2026-10-21";
    public const string FallbackBeta = "server-side-fallback-2026-07-01";

    static readonly HttpClient Shared = new() { Timeout = TimeSpan.FromSeconds(180) };
    readonly HttpClient _http = http ?? Shared;

    public string Model => model;

    public HttpRequestMessage MakeRequest(string system, IReadOnlyList<Message> messages, string effort,
                                          JsonObject? schema, bool thinkingOff, int maxTokens)
    {
        var output = new JsonObject { ["effort"] = effort };
        if (schema is not null) output["format"] = new JsonObject { ["type"] = "json_schema", ["schema"] = schema };
        var body = new JsonObject
        {
            ["model"] = model,
            ["max_tokens"] = maxTokens,
            // Cached on its own: every check on a problem shares it. One hour, for long pauses.
            ["system"] = new JsonArray(new JsonObject
            {
                ["type"] = "text", ["text"] = system,
                ["cache_control"] = new JsonObject { ["type"] = "ephemeral", ["ttl"] = "1h" },
            }),
            ["messages"] = new JsonArray(messages.Select(m => (JsonNode)new JsonObject { ["role"] = m.Role, ["content"] = m.Content }).ToArray()),
            ["output_config"] = output,
            ["cache_control"] = new JsonObject { ["type"] = "ephemeral" },
        };
        // Thinking is billed as output; short judgements don't need it.
        var fallbacks = model != ClaudeModels.Haiku;
        if (thinkingOff)
        {
            if (model == ClaudeModels.Haiku) body["thinking"] = new JsonObject { ["type"] = "disabled" };
            else if (model == ClaudeModels.Sonnet)
            {
                body["thinking"] = new JsonObject { ["type"] = "between_tools" };
                fallbacks = false; // the fallback model doesn't accept between_tools
            }
        }
        var request = new HttpRequestMessage(HttpMethod.Post, Endpoint);
        request.Headers.Add("x-api-key", apiKey);
        request.Headers.Add("anthropic-version", ApiVersion);
        if (fallbacks)
        {
            body["fallbacks"] = "default";
            request.Headers.Add("anthropic-beta", FallbackBeta);
        }
        request.Content = new StringContent(body.ToJsonString(), Encoding.UTF8);
        request.Content.Headers.ContentType = new MediaTypeHeaderValue("application/json");
        return request;
    }

    /// The text of a response, surfacing refusals and truncation.
    public static string ParseCompletion(string json)
    {
        var root = JsonNode.Parse(json) ?? throw new ClaudeException("Unexpected response from the API.");
        switch ((string?)root["stop_reason"])
        {
            case "refusal": throw new ClaudeException("Claude declined to answer that one.");
            case "max_tokens": throw new ClaudeException("The reply was cut off. Try asking for something shorter.");
        }
        var text = string.Concat((root["content"]?.AsArray() ?? []).Where(b => (string?)b?["type"] == "text").Select(b => (string?)b?["text"]));
        return text.Length > 0 ? text : throw new ClaudeException("Unexpected response from the API.");
    }

    public static string ErrorMessage(int status, string body)
    {
        string? message = null;
        try { message = (string?)JsonNode.Parse(body)?["error"]?["message"]; } catch (JsonException) { }
        return status switch
        {
            401 => "The API key was rejected. Check it in Settings.",
            402 or 403 => "This API key can't make that request (billing or permissions).",
            404 => "That model isn't available to this API key. Pick another one.",
            429 => "Rate limited. Give it a moment and try again.",
            >= 500 => $"Claude is busy right now ({status}). Try again. {message}",
            _ => $"Request failed ({status}). {message}",
        };
    }

    public async Task<string> CompleteAsync(string system, IReadOnlyList<Message> messages, string effort = "low",
                                            JsonObject? schema = null, bool thinkingOff = false, int maxTokens = 16000,
                                            CancellationToken cancel = default)
    {
        var last = "Unexpected response from the API.";
        for (var attempt = 0; attempt < 3; attempt++)
        {
            if (attempt > 0) await Task.Delay(attempt == 1 ? 1500 : 4000, cancel);
            using var request = MakeRequest(system, messages, effort, schema, thinkingOff, maxTokens);
            HttpResponseMessage response;
            try { response = await _http.SendAsync(request, cancel); }
            catch (HttpRequestException e) { last = "Network problem: " + e.Message; continue; }
            catch (TaskCanceledException) when (!cancel.IsCancellationRequested) { last = "Network problem: timed out."; continue; }
            using (response)
            {
                var body = await response.Content.ReadAsStringAsync(cancel);
                var status = (int)response.StatusCode;
                if (response.StatusCode == HttpStatusCode.OK) return ParseCompletion(body);
                last = ErrorMessage(status, body);
                if (status != 429 && status < 500) break;
            }
        }
        throw new ClaudeException(last);
    }
}

/// Claude Code's CLI on this computer (`claude -p`): billed to the Claude plan, not API credits.
public sealed class ClaudeCli(string path, string model) : IClaude
{
    public string Model => model;

    /// Where the CLI is installed, if it is: the PATH, then the native installer's folder.
    public static string? Find()
    {
        var names = OperatingSystem.IsWindows() ? new[] { "claude.exe" } : ["claude"];
        var dirs = (Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator).ToList();
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        dirs.Add(Path.Combine(home, ".local", "bin"));
        dirs.Add(Path.Combine(home, ".claude", "local"));
        foreach (var dir in dirs.Where(d => d.Length > 0))
            foreach (var name in names)
            {
                var full = Path.Combine(dir, name);
                if (File.Exists(full)) return full;
            }
        return null;
    }

    /// The conversation as one prompt: the CLI takes a single message.
    public static string Prompt(IReadOnlyList<Message> messages)
    {
        if (messages.Count <= 1) return messages.LastOrDefault()?.Content ?? "";
        var earlier = string.Join("\n\n", messages.Take(messages.Count - 1).Select(m => (m.Role == "user" ? "[Me]\n" : "[You]\n") + m.Content));
        return $"Our conversation so far:\n\n{earlier}\n\n[Me, now]\n{messages[^1].Content}";
    }

    public static List<string> Arguments(string system, string model, string effort, JsonObject? schema)
    {
        var args = new List<string>
        {
            "-p", "--model", model, "--effort", effort, "--system-prompt", system,
            "--tools", "", "--no-session-persistence", "--output-format", "json",
            "--setting-sources", "", "--strict-mcp-config", "--disable-slash-commands",
        };
        if (schema is not null) { args.Add("--json-schema"); args.Add(schema.ToJsonString()); }
        return args;
    }

    /// Reads the CLI's `--output-format json` result.
    public static string Parse(string output, bool schema)
    {
        JsonNode? root;
        try { root = JsonNode.Parse(output); }
        catch (JsonException) { root = null; }
        if (root is null)
        {
            var text = output.Trim();
            throw new ClaudeException("Claude Code: " + (text.Length == 0 ? "no answer." : text[..Math.Min(300, text.Length)]));
        }
        if ((bool?)root["is_error"] == true)
            throw new ClaudeException("Claude Code: " + ((string?)root["result"] ?? "it reported an error."));
        if (schema && root["structured_output"] is { } structured) return structured.ToJsonString();
        var result = (string?)root["result"];
        return string.IsNullOrEmpty(result) ? throw new ClaudeException("Claude Code gave no answer.") : result;
    }

    public async Task<string> CompleteAsync(string system, IReadOnlyList<Message> messages, string effort = "low",
                                            JsonObject? schema = null, bool thinkingOff = false, int maxTokens = 16000,
                                            CancellationToken cancel = default)
    {
        var info = new ProcessStartInfo(path)
        {
            RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true,
            UseShellExecute = false, CreateNoWindow = true,
            StandardOutputEncoding = Encoding.UTF8, StandardErrorEncoding = Encoding.UTF8,
            // An empty folder, so no project's CLAUDE.md or settings get pulled in.
            WorkingDirectory = Path.GetTempPath(),
        };
        foreach (var a in Arguments(system, model, effort, schema)) info.ArgumentList.Add(a);
        using var process = Process.Start(info) ?? throw new ClaudeException("Claude Code: couldn't start.");
        var stdout = process.StandardOutput.ReadToEndAsync(cancel);
        var stderr = process.StandardError.ReadToEndAsync(cancel);
        await process.StandardInput.WriteAsync(Prompt(messages));
        process.StandardInput.Close();
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancel);
        timeout.CancelAfter(TimeSpan.FromSeconds(180));
        try { await process.WaitForExitAsync(timeout.Token); }
        catch (OperationCanceledException)
        {
            try { process.Kill(entireProcessTree: true); } catch (InvalidOperationException) { }
            throw new ClaudeException(cancel.IsCancellationRequested ? "Cancelled." : "Claude Code: no answer after 180 seconds.");
        }
        var output = await stdout;
        if (process.ExitCode != 0 && output.Length == 0)
        {
            var err = (await stderr).Trim();
            throw new ClaudeException("Claude Code: " + (err.Length == 0 ? $"it stopped with status {process.ExitCode}." : err[..Math.Min(300, err.Length)]));
        }
        return Parse(output, schema is not null);
    }
}
