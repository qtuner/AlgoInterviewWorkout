using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace AlgoReps.Core;

/// One day of a plan Claude made: a short title and the problem ids, in order.
public sealed class AiDay
{
    public string Title { get; set; } = "";
    public List<string> Problems { get; set; } = [];
}

/// A Grind plan picked by Claude for one interview date. It is used while the interview date
/// and the plan's start are still the ones it was made for; otherwise the standard plan shows.
public sealed class AiPlan
{
    public DateOnly InterviewDate { get; set; }
    public DateOnly Start { get; set; }
    public string Model { get; set; } = "";
    public DateTime Made { get; set; }
    /// Claude's one or two sentences on how it chose.
    public string Why { get; set; } = "";
    public List<AiDay> Days { get; set; } = [];

    public bool IsFor(DateOnly? interview, DateOnly? start) => interview == InterviewDate && start == Start;

    /// The dated days, from the start.
    public List<GrindDay> GrindDays() =>
        Days.Select((d, i) => new GrindDay(Start.AddDays(i), d.Title, d.Problems)).ToList();
}

/// Asks Claude to pick the best problems for the days left before the interview, instead of
/// the standard round-robin plan. The same prompt as the iOS and Mac app (Services/GrindPicker.swift).
public static class GrindPicker
{
    public const string System = """
        You plan the practice schedule inside a study app for an experienced software engineer preparing for the coding rounds of a software engineering interview loop. They write C# in interviews and solve each problem from scratch in a plain editor, talking through it like the real thing, with an AI interviewer judging each step. You are given the days left, how many problems fit in a day, the whole catalogue of problems with their topics, the app's hand-picked classics for each group of topics, and what the learner has done so far. Pick the problems that will raise their interview performance the most and spread them over the days.

        How to choose: every pattern group must appear, however few days there are; cover the classics first, then add problems that teach a different twist of the same pattern rather than near-duplicates. Prefer problems that come up often in big-company interviews. Order each day from the easier to the harder problem, and keep related patterns on the same or adjacent days so one day's work reinforces the next. Leave the last day lighter, for review. Problems already completed are not repeated unless it took the learner a long time or several sessions, in which case one repeat late in the plan is worth it; unfinished work goes early. Use only problem ids from the catalogue, each at most once. Day titles are at most six words naming the patterns.
        """;

    /// The user message: the time left, the catalogue, the classics and the learner's record.
    public static string Ask(int dayCount, int perDay, GrindBlocks blocks, IEnumerable<Topic> topics,
                             IReadOnlyDictionary<string, GrindRecord> progress, DateOnly interview)
    {
        var sb = new StringBuilder();
        sb.Append($"The interview is on {interview.ToString("d MMMM yyyy", CultureInfo.InvariantCulture)}. ");
        sb.Append($"There are {dayCount} practice day{(dayCount == 1 ? "" : "s")} left before it, and about {perDay} problems fit in a day. ");
        sb.Append($"Give me exactly {dayCount} day{(dayCount == 1 ? "" : "s")}, each with its problem ids in the order to do them, and one or two sentences on how you chose.\n\n");

        sb.Append("Pattern groups and the app's hand-picked classics for each:\n");
        foreach (var b in blocks.Blocks)
            sb.Append($"- {b.Title} (topics: {string.Join(", ", b.Topics)}): {string.Join(", ", b.Picks)}\n");

        sb.Append("\nCatalogue, one problem a line as id | title | difficulty | topic:\n");
        foreach (var t in topics)
            foreach (var p in t.Problems)
                sb.Append($"{p.Id} | {p.Title} | {p.Difficulty} | {t.Id}\n");

        var done = progress.Where(kv => kv.Value.Done).ToList();
        var open = progress.Where(kv => kv.Value.InProgress).Select(kv => kv.Key).ToList();
        sb.Append("\nThe learner so far: ");
        if (done.Count == 0 && open.Count == 0) sb.Append("nothing attempted yet.\n");
        else
        {
            sb.Append($"{done.Count} completed, {open.Count} in progress.\n");
            foreach (var (id, r) in done)
            {
                var minutes = Math.Max(1, r.History.Sum(h => h.Seconds) / 60);
                sb.Append($"- {id}: completed, {r.History.Count} session{(r.History.Count == 1 ? "" : "s")}, {minutes} min in all\n");
            }
            foreach (var id in open) sb.Append($"- {id}: started, not finished\n");
        }
        return sb.ToString();
    }

    public static JsonObject Schema() => new()
    {
        ["type"] = "object",
        ["properties"] = new JsonObject
        {
            ["days"] = new JsonObject
            {
                ["type"] = "array",
                ["items"] = new JsonObject
                {
                    ["type"] = "object",
                    ["properties"] = new JsonObject
                    {
                        ["title"] = new JsonObject { ["type"] = "string" },
                        ["problems"] = new JsonObject { ["type"] = "array", ["items"] = new JsonObject { ["type"] = "string" } },
                    },
                    ["required"] = new JsonArray("title", "problems"),
                    ["additionalProperties"] = false,
                },
            },
            ["why"] = new JsonObject { ["type"] = "string" },
        },
        ["required"] = new JsonArray("days", "why"),
        ["additionalProperties"] = false,
    };

    /// Reads Claude's answer into days the app can show: unknown and repeated ids are dropped,
    /// extra days are folded into the last one, and a day with nothing left is skipped.
    /// Throws when nothing usable came back.
    public static (List<AiDay> Days, string Why) Parse(string json, int dayCount, Func<string, bool> isKnown)
    {
        JsonNode? root;
        try { root = JsonNode.Parse(json); }
        catch (JsonException) { root = null; }
        var items = root?["days"]?.AsArray();
        if (items is null) throw new ClaudeException("Couldn't read Claude's plan. Try again.");

        var used = new HashSet<string>();
        var days = new List<AiDay>();
        foreach (var item in items)
        {
            var ids = (item?["problems"]?.AsArray() ?? [])
                .Select(n => (string?)n ?? "").Select(s => s.Trim())
                .Where(id => id.Length > 0 && isKnown(id) && used.Add(id)).ToList();
            if (ids.Count == 0) continue;
            var title = ((string?)item?["title"] ?? "").Trim();
            if (days.Count < Math.Max(1, dayCount)) days.Add(new AiDay { Title = title, Problems = ids });
            else days[^1].Problems.AddRange(ids);
        }
        if (days.Count == 0) throw new ClaudeException("Claude's plan named no problems from the catalogue. Try again.");
        var why = ((string?)root?["why"] ?? "").Trim();
        return (days, why);
    }

    /// One call: builds the request, asks, and checks the answer.
    public static async Task<AiPlan> PlanAsync(IClaude claude, ContentStore content, GrindBlocks blocks,
                                               IReadOnlyDictionary<string, GrindRecord> progress,
                                               DateOnly start, DateOnly interview, CancellationToken cancel = default)
    {
        var dayCount = GrindPlan.DayCount(start, interview, blocks);
        var ask = Ask(dayCount, blocks.PerDay, blocks, content.TopicsWithProblems, progress, interview);
        var reply = await claude.CompleteAsync(System, [Message.User(ask)], "medium", Schema(), maxTokens: 8000, cancel: cancel);
        var (days, why) = Parse(reply, dayCount, id => content.Find(id) is not null);
        return new AiPlan
        {
            InterviewDate = interview, Start = start, Model = claude.Model, Made = DateTime.Now, Why = why, Days = days,
        };
    }
}
