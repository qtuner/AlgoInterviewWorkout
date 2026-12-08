using System.Text.Json;
using System.Text.Json.Serialization;

namespace AlgoReps.Core;

public sealed record Message(string Role, string Content)
{
    public static Message User(string text) => new("user", text);
    public static Message Assistant(string text) => new("assistant", text);
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum Verdict { Good, Almost, Missing }

/// The steps of a coding round, in order: what to say out loud.
public static class Steps
{
    public static readonly IReadOnlyList<(string Title, string Detail)> Talk =
    [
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
    ];

    /// Reads the leading GOOD / ALMOST / MISSING line and returns the rest.
    public static (Verdict? Verdict, string Text) ParseVerdict(string reply)
    {
        var trimmed = reply.Trim();
        var newline = trimmed.IndexOfAny(['\r', '\n']);
        var first = newline < 0 ? trimmed : trimmed[..newline];
        var word = new string(first.ToUpperInvariant().Where(char.IsLetter).ToArray());
        Verdict? v = word.StartsWith("GOOD") ? Verdict.Good
            : word.StartsWith("ALMOST") ? Verdict.Almost
            : word.StartsWith("MISSING") ? Verdict.Missing : null;
        return v is null ? (null, trimmed) : (v, trimmed[first.Length..].Trim());
    }

    /// Splits off a trailing "SAY: ..." line: (feedback without it, the suggestion).
    public static (string Feedback, string? Suggestion) SplitSuggestion(string text)
    {
        var lines = text.Replace("\r\n", "\n").Split('\n').ToList();
        var i = lines.FindLastIndex(l => l.Trim().Replace("*", "").ToUpperInvariant().StartsWith("SAY:"));
        if (i < 0) return (text, null);
        var say = lines[i].Trim().Replace("*", "")[4..].Trim(' ', '"', '“', '”');
        lines.RemoveAt(i);
        return (string.Join("\n", lines).Trim(), say.Length == 0 ? null : say);
    }
}

/// One step's state: ticked, Claude's verdict, and the exchange with follow-up questions.
public sealed class StepState
{
    public bool Ticked { get; set; }
    public Verdict? Verdict { get; set; }
    public string? Feedback { get; set; }
    public string? Suggestion { get; set; }
    public string? Model { get; set; }
    /// The exchange that produced the feedback, then follow-up questions and answers.
    public List<Message> Thread { get; set; } = [];

    [JsonIgnore] public IEnumerable<Message> FollowUps => Thread.Skip(2);
}

/// Everything on screen for one sitting with a problem.
public sealed class GrindWork
{
    /// What a new problem's editor starts with: prompts for the first two steps.
    public static readonly string Starter =
        $"// 1. Restate the problem here{Environment.NewLine}// 2. Ask clarifying questions here{Environment.NewLine}";

    /// The starter's lines, so they can be told apart from what the learner wrote.
    public static readonly IReadOnlyList<string> StarterLines =
        Starter.Split(['\r', '\n'], StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);

    static bool IsStarterLine(string line) => StarterLines.Contains(line.Trim());

    /// True when the code is blank or holds nothing but the starter's own lines (a stray
    /// newline or a deleted placeholder doesn't make it work in progress).
    public static bool IsBlank(string code) =>
        string.IsNullOrWhiteSpace(code) || code.Split('\n').All(l => l.Trim().Length == 0 || IsStarterLine(l));

    /// The code without the app's own placeholder lines: what Claude and the clipboard get, so
    /// an untouched "// 2. Ask clarifying questions here" isn't judged as the learner's question.
    public static string WithoutStarter(string code)
    {
        if (!StarterLines.Any(l => code.Contains(l))) return code;
        var newline = code.Contains("\r\n") ? "\r\n" : "\n";
        return string.Join(newline, code.Replace("\r\n", "\n").Split('\n').Where(l => !IsStarterLine(l)));
    }

    public string Code { get; set; } = "";
    public Dictionary<int, StepState> Steps { get; set; } = [];
    public bool Hinted { get; set; }
    public bool SawSolution { get; set; }
    public string? Review { get; set; }
    public string? ReviewModel { get; set; }
    public List<Message> ReviewThread { get; set; } = [];
    public DateTime Saved { get; set; } = DateTime.Now;

    [JsonIgnore]
    public bool IsEmpty => IsBlank(Code) && Steps.Count == 0 && Review is null;
}

public sealed record GrindAttempt(DateTime Date, int Seconds, GrindWork Work);

/// How one problem went: its sessions and any unfinished work.
public sealed class GrindRecord
{
    public GrindWork? Draft { get; set; }
    public List<GrindAttempt> History { get; set; } = [];

    [JsonIgnore] public bool Done => History.Count > 0;
    [JsonIgnore] public bool InProgress => Draft is { IsEmpty: false };
    [JsonIgnore] public bool HasNotes => Done || InProgress;
}

public sealed class Settings
{
    public DateOnly? InterviewDate { get; set; }
    /// First day of the plan; reset when the interview date changes so days don't shift.
    public DateOnly? GrindStart { get; set; }
    /// The plan Claude picked for the current interview date, if asked; null means the standard plan.
    public AiPlan? AiPlan { get; set; }
    public string Model { get; set; } = ClaudeModels.Haiku;
    public bool UseClaudeCode { get; set; }
    /// "System" (follow Windows), "Light" or "Dark".
    public string Theme { get; set; } = "System";
    /// What the scratchpad window holds; null when it is empty or still the starter.
    public string? ScratchCode { get; set; }
}

public sealed class ProgressData
{
    public Settings Settings { get; set; } = new();
    public Dictionary<string, GrindRecord> Grind { get; set; } = [];
}

/// Progress saved as JSON in one file.
public sealed class ProgressStore
{
    static readonly JsonSerializerOptions Options = new() { WriteIndented = false };
    readonly string? _path;

    public ProgressData Data { get; private set; } = new();

    /// `path` null keeps everything in memory (tests).
    public ProgressStore(string? path)
    {
        _path = path;
        if (path is not null && File.Exists(path))
        {
            try { Data = JsonSerializer.Deserialize<ProgressData>(File.ReadAllText(path), Options) ?? new(); }
            catch (JsonException)
            {
                // Keep the unreadable file for recovery rather than overwrite it.
                File.Copy(path, path + ".unreadable-" + DateTime.Now.ToString("yyyyMMdd-HHmmss"), overwrite: true);
            }
        }
    }

    public GrindRecord Record(string problemId)
    {
        if (!Data.Grind.TryGetValue(problemId, out var r)) Data.Grind[problemId] = r = new GrindRecord();
        return r;
    }

    public void Save()
    {
        if (_path is null) return;
        Directory.CreateDirectory(Path.GetDirectoryName(_path)!);
        var temp = _path + ".tmp";
        File.WriteAllText(temp, JsonSerializer.Serialize(Data, Options));
        File.Move(temp, _path, overwrite: true);
    }
}
