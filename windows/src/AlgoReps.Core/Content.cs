using System.Text.Json;
using System.Text.RegularExpressions;

namespace AlgoReps.Core;

/// One problem: the statement, the reference solution and why it works.
public sealed record Problem(
    string Id, string Title, string Difficulty, string Prompt, string Insight, string Code,
    string Time, string Space, string ComplexityWhy, string? Trace = null, string? Source = null);

/// A topic (lesson) as far as Grind needs it: its id, title and problems.
public sealed record Topic(string Id, string Title, IReadOnlyList<Problem> Problems);

/// One entry of the C# cheat sheet.
public sealed record CheatSheetEntry(string Title, string When, string Code);

/// The bundled content (the same JSON files the iOS and Mac app use).
public sealed class ContentStore
{
    static readonly JsonSerializerOptions Options = new() { PropertyNameCaseInsensitive = true };

    sealed record TopicFile(string Id, string Title, List<Problem>? Problems);
    sealed record TrackFile(List<TrackEntry> Tracks);
    sealed record TrackEntry(string Id, List<string> Topics);

    readonly Dictionary<string, (Problem Problem, Topic Topic)> _problems = new();
    readonly Dictionary<string, Topic> _topics = new();

    /// Topics in the app's curriculum order (tracks.json).
    public IReadOnlyList<Topic> Topics { get; }
    public GrindBlocks? Blocks { get; }
    public IReadOnlyList<CheatSheetEntry> CheatSheet { get; }
    public IReadOnlyList<string> LoadErrors { get; }

    public ContentStore(string folder)
    {
        var errors = new List<string>();
        var practice = new Dictionary<string, List<Problem>>();
        var practicePath = Path.Combine(folder, "practice.json");
        if (File.Exists(practicePath))
        {
            try { practice = JsonSerializer.Deserialize<Dictionary<string, List<Problem>>>(File.ReadAllText(practicePath), Options) ?? new(); }
            catch (Exception e) { errors.Add($"practice.json: {e.Message}"); }
        }

        var order = new List<string>();
        try
        {
            var tracks = JsonSerializer.Deserialize<TrackFile>(File.ReadAllText(Path.Combine(folder, "tracks.json")), Options);
            foreach (var t in tracks?.Tracks ?? []) order.AddRange(t.Topics);
        }
        catch (Exception e) { errors.Add($"tracks.json: {e.Message}"); }

        var topics = new List<Topic>();
        foreach (var id in order.Distinct())
        {
            var path = Path.Combine(folder, id + ".json");
            if (!File.Exists(path)) { errors.Add($"{id}.json is missing"); continue; }
            try
            {
                var file = JsonSerializer.Deserialize<TopicFile>(File.ReadAllText(path), Options)!;
                var problems = (file.Problems ?? []).Concat(practice.GetValueOrDefault(id) ?? []).ToList();
                var topic = new Topic(file.Id, file.Title, problems);
                topics.Add(topic);
                _topics[topic.Id] = topic;
                foreach (var p in problems) _problems.TryAdd(p.Id, (p, topic));
            }
            catch (Exception e) { errors.Add($"{id}.json: {e.Message}"); }
        }
        Topics = topics;

        try { Blocks = JsonSerializer.Deserialize<GrindBlocks>(File.ReadAllText(Path.Combine(folder, "grind.json")), Options); }
        catch (Exception e) { errors.Add($"grind.json: {e.Message}"); }

        try { CheatSheet = JsonSerializer.Deserialize<List<CheatSheetEntry>>(File.ReadAllText(Path.Combine(folder, "cheatsheet.json")), Options) ?? []; }
        catch (Exception e) { CheatSheet = []; errors.Add($"cheatsheet.json: {e.Message}"); }

        LoadErrors = errors;
    }

    public (Problem Problem, Topic Topic)? Find(string id) => _problems.TryGetValue(id, out var p) ? p : null;
    public Topic? TopicById(string id) => _topics.GetValueOrDefault(id);
    public int ProblemCount => _problems.Count;

    /// Problem ids of a topic: the lesson's own problems, then the practice ones.
    public IReadOnlyList<string> ProblemIds(string topicId) =>
        _topics.TryGetValue(topicId, out var t) ? t.Problems.Select(p => p.Id).ToList() : [];

    /// Topics that have problems, for the "All problems" list.
    public IEnumerable<Topic> TopicsWithProblems => Topics.Where(t => t.Problems.Count > 0);

    /// Next to the executable when installed; the repo's shared folder when run from source.
    public static string FindFolder(string start)
    {
        var bundled = Path.Combine(start, "Content");
        if (File.Exists(Path.Combine(bundled, "tracks.json"))) return bundled;
        for (var dir = new DirectoryInfo(start); dir != null; dir = dir.Parent)
        {
            var shared = Path.Combine(dir.FullName, "Interviewer", "Resources", "Content");
            if (File.Exists(Path.Combine(shared, "tracks.json"))) return shared;
        }
        return bundled;
    }
}

/// The content's light markup: `{{topic-id}}` lesson links, `code` and **bold**.
public static partial class Prose
{
    [GeneratedRegex(@"\{\{([a-z0-9-]+)(?:\|([^}]*))?\}\}")]
    private static partial Regex LinkPattern();

    /// Lesson links replaced by their labels; for prompts sent to Claude.
    public static string Plain(string text, Func<string, string?>? topicTitle = null) =>
        LinkPattern().Replace(text, m => m.Groups[2].Success ? m.Groups[2].Value : topicTitle?.Invoke(m.Groups[1].Value) ?? m.Groups[1].Value);

    /// For showing as plain text: links as labels, and the `code` and **bold** marks removed.
    public static string Display(string text, Func<string, string?>? topicTitle = null) =>
        Plain(text, topicTitle).Replace("**", "").Replace("`", "");
}
