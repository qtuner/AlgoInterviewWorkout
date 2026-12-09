using System.Text.Json.Nodes;
using AlgoReps.Core;

namespace AlgoReps.Core.Tests;

public class GrindPlanTests
{
    static readonly GrindBlocks Blocks = new(3, 4,
    [
        new("A", ["a1", "a2"], ["a1-p1", "a2-p1"]),
        new("B", ["b"], ["b-p1", "a1-p2"]),
    ]);

    static IReadOnlyList<string> Problems(string topic) => topic switch
    {
        "a1" => ["a1-p1", "a1-p2", "a1-x1", "a1-x2"], "a2" => ["a2-p1", "a2-x1"], "b" => ["b-p1", "b-x1", "b-x2"], _ => [],
    };

    static DateOnly Day(int d) => new(2027, 3, d);
    static List<GrindDay> Days(int start, int? interview) => GrindPlan.Days(Blocks, Day(start), interview is { } i ? Day(i) : null, Problems);

    [Fact]
    public void PoolsTakePicksFirstThenTopicsInTurnWithoutRepeats()
    {
        var pools = GrindPlan.Pools(Blocks, Problems);
        Assert.Equal(["a1-p1", "a2-p1", "a1-x1", "a2-x1", "a1-x2"], pools[0]);
        Assert.Equal(["b-p1", "a1-p2", "b-x1", "b-x2"], pools[1]);
    }

    [Fact]
    public void DaysRunFromTheStartToTheDayBeforeTheInterview()
    {
        var d = Days(1, 4);
        Assert.Equal([Day(1), Day(2), Day(3)], d.Select(x => x.Date));
        Assert.Equal(["a1-p1", "a2-p1", "a1-x1", "a2-x1", "a1-x2", "b-p1", "a1-p2", "b-x1", "b-x2"], d.SelectMany(x => x.Problems));
        Assert.Equal(["A", "A; B", "B"], d.Select(x => x.Title));
    }

    [Fact]
    public void AShortRunStillCoversEveryBlock() =>
        Assert.Equal(["a1-p1", "a2-p1", "b-p1"], Assert.Single(Days(1, 2)).Problems);

    [Fact]
    public void MoreDaysThanProblemsSpreadsWhatThereIs()
    {
        var d = Days(1, 20);
        Assert.Equal(9, d.Count);
        Assert.All(d, x => Assert.Single(x.Problems));
    }

    [Fact]
    public void NoDateOrAPastDate()
    {
        Assert.Equal([3, 2, 2, 2], Days(1, null).Select(x => x.Problems.Count));
        Assert.Equal(Day(10), Assert.Single(Days(10, 5)).Date);
    }

    [Fact]
    public void TodayIsTheLatestDayNotAfterToday()
    {
        var d = Days(1, 4);
        Assert.Equal(Day(1), GrindDay.Today(d, Day(1).AddDays(-5))!.Date);
        Assert.Equal(Day(2), GrindDay.Today(d, Day(2))!.Date);
        Assert.Equal(Day(3), GrindDay.Today(d, Day(25))!.Date);
    }
}

public class ContentTests
{
    internal static readonly ContentStore Content = new(ContentStore.FindFolder(AppContext.BaseDirectory));

    [Fact]
    public void LoadsTheSharedContent()
    {
        Assert.Empty(Content.LoadErrors);
        Assert.Equal(442, Content.ProblemCount);
        Assert.Equal(37, Content.TopicsWithProblems.Count());
        Assert.NotEmpty(Content.CheatSheet);
        var p = Content.Find("hash-tables-p2")!.Value;
        Assert.Equal("Longest consecutive run", p.Problem.Title);
        Assert.Equal("hash-tables", p.Topic.Id);
    }

    [Fact]
    public void TheBundledBlocksMakeAPlanFromRealProblems()
    {
        var blocks = Content.Blocks!;
        Assert.All(blocks.Blocks.SelectMany(b => b.Picks), id => Assert.NotNull(Content.Find(id)));
        Assert.All(blocks.Blocks.SelectMany(b => b.Topics), id => Assert.NotNull(Content.TopicById(id)));
        var days = GrindPlan.Days(blocks, new DateOnly(2027, 3, 1), new DateOnly(2027, 3, 10), Content.ProblemIds);
        Assert.Equal(9, days.Count);
        var all = days.SelectMany(d => d.Problems).ToList();
        Assert.Equal(9 * blocks.PerDay, all.Count);
        Assert.Equal(all.Count, all.Distinct().Count());
        var longRun = GrindPlan.Days(blocks, new DateOnly(2027, 3, 1), new DateOnly(2027, 4, 30), Content.ProblemIds);
        Assert.True(longRun.Sum(d => d.Problems.Count) > 300);
    }

    [Fact]
    public void ProseLinksBecomeLabels()
    {
        Assert.Equal("see Caches or the cache", Prose.Plain("see {{caches}} or {{caches|the cache}}", id => id == "caches" ? "Caches" : null));
        Assert.Equal("use HashSet now", Prose.Display("use `HashSet` **now**"));
    }
}

public class StepTests
{
    [Fact]
    public void ParsesTheVerdictLine()
    {
        Assert.Equal((Verdict.Almost, "Close.\nSAY: x"), Steps.ParseVerdict("**ALMOST**\nClose.\nSAY: x"));
        Assert.Equal((Verdict.Good, ""), Steps.ParseVerdict("GOOD"));
        Assert.Equal((null, "No verdict here"), Steps.ParseVerdict(" No verdict here "));
    }

    [Fact]
    public void SplitsTheSuggestion()
    {
        Assert.Equal(("Feedback.", "Say this."), Steps.SplitSuggestion("Feedback.\n**SAY:** \"Say this.\""));
        Assert.Equal(("Only feedback.", null), Steps.SplitSuggestion("Only feedback."));
    }

    [Fact]
    public void PromptsAskForTheRightStep()
    {
        var ask = Prompts.StepAsk(3, mayReveal: false, editor: "// 3. example");
        Assert.StartsWith("Judge step 3, \"Work the example by hand\": Walk through", ask);
        Assert.Contains("do not reveal the pattern", ask);
        Assert.Contains("at most 60 words", ask);
        Assert.Contains("at most 150 words", Prompts.StepAsk(7, true, ""));
        Assert.Contains("10. Wrap up: ", Prompts.AllStepsAsk(false, ""));
        var p = ContentTests.Content.Find("hash-tables-p2")!.Value;
        var system = Prompts.System(p.Problem, p.Topic);
        Assert.Contains("Problem: Longest consecutive run", system);
        Assert.Contains("Pattern: Hash Tables and Hashing Patterns.", system);
        Assert.DoesNotContain("{{", system);
    }
}

public class ClaudeTests
{
    [Fact]
    public async Task BuildsTheApiRequest()
    {
        var api = new ClaudeApi("sk-test", ClaudeModels.Haiku);
        using var request = api.MakeRequest("sys", [Message.User("hi")], "low", Prompts.AllStepsSchema(), thinkingOff: true, maxTokens: 800);
        Assert.Equal("sk-test", request.Headers.GetValues("x-api-key").Single());
        Assert.False(request.Headers.Contains("anthropic-beta"));          // Haiku: no fallbacks
        var body = JsonNode.Parse(await request.Content!.ReadAsStringAsync())!;
        Assert.Equal("claude-haiku-5-5", (string?)body["model"]);
        Assert.Equal("disabled", (string?)body["thinking"]!["type"]);
        Assert.Equal("1h", (string?)body["system"]![0]!["cache_control"]!["ttl"]);
        Assert.Equal("json_schema", (string?)body["output_config"]!["format"]!["type"]);
        Assert.Equal("hi", (string?)body["messages"]![0]!["content"]);

        using var opus = new ClaudeApi("k", ClaudeModels.Opus).MakeRequest("s", [Message.User("x")], "low", null, false, 100);
        Assert.Equal(ClaudeApi.FallbackBeta, opus.Headers.GetValues("anthropic-beta").Single());
    }

    [Fact]
    public void ParsesApiResponses()
    {
        Assert.Equal("ab", ClaudeApi.ParseCompletion("""{"stop_reason":"end_turn","content":[{"type":"thinking","thinking":"x"},{"type":"text","text":"a"},{"type":"text","text":"b"}]}"""));
        Assert.Throws<ClaudeException>(() => ClaudeApi.ParseCompletion("""{"stop_reason":"refusal","content":[]}"""));
        Assert.Contains("rejected", ClaudeApi.ErrorMessage(401, "{}"));
    }

    [Fact]
    public void BuildsAndReadsClaudeCodeCalls()
    {
        var args = ClaudeCli.Arguments("sys", ClaudeModels.Haiku, "low", Prompts.AllStepsSchema());
        Assert.Equal(["-p", "--model", "claude-haiku-5-5", "--effort", "low", "--system-prompt", "sys"], args.Take(7));
        Assert.Equal("--json-schema", args[^2]);
        Assert.Equal("q", ClaudeCli.Prompt([Message.User("q")]));
        Assert.Equal("Our conversation so far:\n\n[Me]\na\n\n[You]\nb\n\n[Me, now]\nc",
                     ClaudeCli.Prompt([Message.User("a"), Message.Assistant("b"), Message.User("c")]));
        Assert.Equal("hello", ClaudeCli.Parse("""{"is_error":false,"result":"hello"}""", schema: false));
        Assert.Equal("""{"steps":[]}""", ClaudeCli.Parse("""{"result":"","structured_output":{"steps":[]}}""", schema: true));
        Assert.Throws<ClaudeException>(() => ClaudeCli.Parse("""{"is_error":true,"result":"logged out"}""", false));
    }
}

/// Answers every call with the next canned reply, and records what was sent.
sealed class FakeClaude(params string[] replies) : IClaude
{
    readonly Queue<string> _replies = new(replies);
    public List<(string System, List<Message> Messages)> Calls { get; } = [];
    public string Model => ClaudeModels.Sonnet;

    public Task<string> CompleteAsync(string system, IReadOnlyList<Message> messages, string effort = "low", JsonObject? schema = null,
                                      bool thinkingOff = false, int maxTokens = 16000, CancellationToken cancel = default)
    {
        Calls.Add((system, messages.ToList()));
        return _replies.TryDequeue(out var r) ? Task.FromResult(r) : throw new ClaudeException("offline");
    }
}

public class SessionTests
{
    static GrindSession NewSession(ProgressStore store)
    {
        var p = ContentTests.Content.Find("hash-tables-p2")!.Value;
        return new GrindSession(p.Problem, p.Topic, store);
    }

    [Fact]
    public async Task ChecksAStepAndKeepsTheThread()
    {
        var store = new ProgressStore(null);
        var s = NewSession(store);
        s.Work.Code = "// 1. longest run";
        await s.CheckStepAsync(new FakeClaude("ALMOST\nSay what is returned.\nSAY: Return the run's length."), 0);
        var step = s.Step(0);
        Assert.Equal(Verdict.Almost, step.Verdict);
        Assert.Equal("Say what is returned.", step.Feedback);
        Assert.Equal("Return the run's length.", step.Suggestion);
        Assert.Equal(2, step.Thread.Count);
        Assert.Same(s.Work, store.Data.Grind["hash-tables-p2"].Draft);     // saved as the draft
    }

    [Fact]
    public void TheUntouchedStarterIsNotWork()
    {
        Assert.StartsWith("// 1. Restate the problem here", GrindWork.Starter);
        Assert.Contains("// 2. Ask clarifying questions here", GrindWork.Starter);
        Assert.True(new GrindWork { Code = GrindWork.Starter }.IsEmpty);
        Assert.True(new GrindWork { Code = "  " + GrindWork.Starter.Trim() + "\n\n" }.IsEmpty);
        Assert.False(new GrindWork { Code = GrindWork.Starter + "int x = 1;" }.IsEmpty);
        // A stray newline, or one placeholder deleted, is still not work.
        Assert.True(new GrindWork { Code = GrindWork.Starter + Environment.NewLine }.IsEmpty);
        Assert.True(new GrindWork { Code = GrindWork.StarterLines[0] + "\r\n\r\n" }.IsEmpty);
        Assert.False(new GrindWork { Code = GrindWork.StarterLines[0] + ": find the longest run" }.IsEmpty);

        // Saving a session whose editor still holds only the starter leaves no draft behind.
        var store = new ProgressStore(null);
        var s = NewSession(store);
        s.Work.Code = GrindWork.Starter;
        s.Save();
        Assert.Null(store.Data.Grind.GetValueOrDefault("hash-tables-p2")?.Draft);
    }

    [Fact]
    public async Task ClaudeNeverSeesThePlaceholders()
    {
        var code = GrindWork.StarterLines[0] + ": longest run of consecutive ints\r\n" + GrindWork.StarterLines[1] + "\r\nint x = 1;\r\n";
        Assert.Equal(GrindWork.StarterLines[0] + ": longest run of consecutive ints\r\nint x = 1;\r\n", GrindWork.WithoutStarter(code));
        Assert.Equal("int x = 1;", GrindWork.WithoutStarter("int x = 1;"));

        var claude = new FakeClaude("MISSING\nNothing yet.\nSAY: Can it be empty?", """{"steps":[]}""", "Fine.");
        var s = NewSession(new ProgressStore(null));
        s.Work.Code = code;
        await s.CheckStepAsync(claude, 1);
        await s.CheckAllAsync(claude);
        await s.ReviewAsync(claude);
        foreach (var (_, messages) in claude.Calls)
            Assert.DoesNotContain("questions here", messages[0].Content);
        Assert.DoesNotContain("questions here", s.Step(1).Thread[0].Content);
        Assert.Contains("longest run of consecutive ints", s.Step(1).Thread[0].Content);
    }

    [Fact]
    public async Task ChecksAllStepsFromJson()
    {
        var s = NewSession(new ProgressStore(null));
        await s.CheckAllAsync(new FakeClaude("""{"steps":[{"number":1,"verdict":"GOOD","feedback":"Clear.","say":"ignored"},{"number":7,"verdict":"ALMOST","feedback":"Bug on line 3.","say":"Fix it."},{"number":42,"verdict":"GOOD","feedback":"","say":""}]}"""));
        Assert.Equal(Verdict.Good, s.Step(0).Verdict);
        Assert.Null(s.Step(0).Suggestion);                                // GOOD has no suggestion
        Assert.Equal("Fix it.", s.Step(6).Suggestion);
        Assert.Equal(2, s.Work.Steps.Count);                              // step 42 ignored
        await Assert.ThrowsAsync<ClaudeException>(() => s.CheckAllAsync(new FakeClaude("not json")));
    }

    [Fact]
    public async Task AFailedFollowUpLeavesTheThreadAsItWas()
    {
        var s = NewSession(new ProgressStore(null));
        var thread = new List<Message> { Message.User("q"), Message.Assistant("a") };
        await s.AskAsync(new FakeClaude("GOOD\nBecause."), thread, "why?");
        Assert.Equal(4, thread.Count);
        Assert.Equal("Because.", thread[^1].Content);
        Assert.StartsWith(Prompts.FollowUpMarker, thread[2].Content);
        await Assert.ThrowsAsync<ClaudeException>(() => s.AskAsync(new FakeClaude(), thread, "again?"));
        Assert.Equal(4, thread.Count);
    }

    [Fact]
    public async Task FinishingSavesASessionAndLaterChangesGoToIt()
    {
        var path = Path.Combine(Path.GetTempPath(), $"algoreps-test-{Guid.NewGuid()}.json");
        try
        {
            var store = new ProgressStore(path);
            var s = NewSession(store);
            s.Work.Code = "int x = 1;";
            s.Save();
            s.Finish(600);
            await s.ReviewAsync(new FakeClaude("Looks correct."));
            var reloaded = new ProgressStore(path);
            var r = reloaded.Data.Grind["hash-tables-p2"];
            Assert.True(r.Done);
            Assert.Null(r.Draft);
            Assert.Equal("Looks correct.", r.History.Single().Work.Review);
            Assert.Equal(600, r.History.Single().Seconds);
            var md = Notebook.Problem(ContentTests.Content, reloaded, "hash-tables-p2");
            Assert.Contains("## Longest consecutive run", md);
            Assert.Contains("**Code review**\nLooks correct.", md);
        }
        finally { File.Delete(path); }
    }
}

public class RunnerTests
{
    const string Messy = """
        1. Restate: longest run of consecutive ints, unsorted, duplicates allowed
        2. Clarify: empty array returns 0? negatives allowed?
        3. Example: set = {6, 2, 100, 3, 5, 4, 101} gives 5
        try a HashSet, do it in one pass
        if it's empty return 0
        // 4. already a comment
        Time O(n); space O(n)

        int LongestRun(int[] nums)
        {
            var set = new HashSet<int>(nums);
            int best = 0;
            foreach (int x in set)
            {
                if (set.Contains(x - 1)) continue;
                int y = x;
                while (set.Contains(y + 1))
                    y++;
                best = Math.Max(best, y - x + 1);
            }
            return best;
        }
        6. Trace: 2 starts a run, 100 starts a run
        Console.WriteLine(LongestRun(
            new[] {6, 2, 100, 3, 5, 2, 4, 101}));
        """;

    [Fact]
    public void CommentsOutOnlyTheNotes()
    {
        var output = CSharpRunner.CommentOutNotes(Messy);
        Assert.Equal(
        [
            "// 1. Restate: longest run of consecutive ints, unsorted, duplicates allowed",
            "// 2. Clarify: empty array returns 0? negatives allowed?",
            "// 3. Example: set = {6, 2, 100, 3, 5, 4, 101} gives 5",
            "// try a HashSet, do it in one pass",
            "// if it's empty return 0",
            "// 4. already a comment",
            "// Time O(n); space O(n)",
            "// 6. Trace: 2 starts a run, 100 starts a run",
        ], output.Split('\n').Select(l => l.TrimEnd('\r')).Where(l => l.StartsWith("// ")));
        Assert.Equal(output, CSharpRunner.CommentOutNotes(output));
        Assert.Equal("// note\r\nint x = 1;", CSharpRunner.CommentOutNotes("note\r\nint x = 1;"));
    }

    [Fact]
    public void EveryScratchSnippetRuns()
    {
        Assert.NotNull(CSharpRunner.DotnetPath());
        Assert.Equal(RunKind.Ran, CSharpRunner.Run(Scratch.Starter, CSharpRunner.ScratchFolder).Kind);
        foreach (var (title, code) in Scratch.Snippets)
        {
            var r = CSharpRunner.Run(code, CSharpRunner.ScratchFolder);
            Assert.True(r.Kind == RunKind.Ran, $"{title}: {r.Kind}\n{r.Output}");
            Assert.NotEmpty(r.Output);
        }
    }

    [Fact]
    public void RunsCompilesCrashesAndStops()
    {
        Assert.NotNull(CSharpRunner.DotnetPath());
        var ok = CSharpRunner.Run(CSharpRunner.CommentOutNotes(Messy));
        Assert.Equal(RunKind.Ran, ok.Kind);
        Assert.Equal("5", ok.Output);

        var bad = CSharpRunner.Run("int x = 1\nConsole.WriteLine(x);");
        Assert.Equal(RunKind.CompileError, bad.Kind);
        Assert.StartsWith("Solution.cs(1,10): error CS1003", bad.Output);

        var crash = CSharpRunner.Run("int[] a = new int[2];\nConsole.WriteLine(\"hi\");\nConsole.WriteLine(a[5]);");
        Assert.Equal(RunKind.Crashed, crash.Kind);
        Assert.Contains("hi", crash.Output);
        Assert.Contains("IndexOutOfRangeException", crash.Output);
        Assert.Contains("Solution.cs:line 3", crash.Output);

        var loop = CSharpRunner.Run("while (true) { }");
        Assert.Equal(RunKind.TimedOut, loop.Kind);

        var spam = CSharpRunner.Run("while (true) Console.WriteLine(\"spam spam spam\");");
        Assert.Equal(RunKind.TimedOut, spam.Kind);
        Assert.True(spam.Output.Length < CSharpRunner.OutputCap + 200);
    }
}

public class GrindPickerTests
{
    static bool Known(string id) => id.StartsWith("ok-");

    [Fact]
    public void KeepsOnlyKnownIdsOnceAndFoldsExtraDays()
    {
        var json = """
            {"days":[{"title":"Hash maps","problems":["ok-1","nope","ok-2","ok-1"]},
                     {"title":"Empty","problems":["bad"]},
                     {"title":"Trees","problems":["ok-3"]},
                     {"title":"Extra","problems":["ok-4","ok-2"]}],
             "why":"Classics first."}
            """;
        var (days, why) = GrindPicker.Parse(json, dayCount: 2, Known);
        Assert.Equal("Classics first.", why);
        Assert.Equal(2, days.Count);
        Assert.Equal(["ok-1", "ok-2"], days[0].Problems);
        Assert.Equal("Hash maps", days[0].Title);
        Assert.Equal(["ok-3", "ok-4"], days[1].Problems);   // the extra day folded into the last
    }

    [Fact]
    public void GarbageOrNothingUsableIsAnError()
    {
        Assert.Throws<ClaudeException>(() => GrindPicker.Parse("not json", 3, Known));
        Assert.Throws<ClaudeException>(() => GrindPicker.Parse("""{"why":"x"}""", 3, Known));
        Assert.Throws<ClaudeException>(() => GrindPicker.Parse("""{"days":[{"title":"t","problems":["zzz"]}],"why":""}""", 3, Known));
    }

    [Fact]
    public void ThePlanAppliesOnlyToTheDateItWasMadeFor()
    {
        var plan = new AiPlan { InterviewDate = new DateOnly(2027, 3, 10), Start = new DateOnly(2027, 3, 1),
                                Days = [new AiDay { Title = "A", Problems = ["x"] }, new AiDay { Title = "B", Problems = ["y"] }] };
        Assert.True(plan.IsFor(new DateOnly(2027, 3, 10), new DateOnly(2027, 3, 1)));
        Assert.False(plan.IsFor(new DateOnly(2027, 3, 11), new DateOnly(2027, 3, 1)));
        Assert.False(plan.IsFor(new DateOnly(2027, 3, 10), new DateOnly(2027, 3, 2)));
        var days = plan.GrindDays();
        Assert.Equal([new DateOnly(2027, 3, 1), new DateOnly(2027, 3, 2)], days.Select(d => d.Date));
        Assert.Equal(["x"], days[0].Problems);
    }

    [Fact]
    public void ThePlanSurvivesSaveAndReload()
    {
        var path = Path.Combine(Path.GetTempPath(), "algoreps-test-" + Guid.NewGuid() + ".json");
        try
        {
            var store = new ProgressStore(path);
            store.Data.Settings.InterviewDate = new DateOnly(2027, 3, 10);
            store.Data.Settings.AiPlan = new AiPlan { InterviewDate = new DateOnly(2027, 3, 10), Start = new DateOnly(2027, 3, 1),
                                                     Model = ClaudeModels.Haiku, Why = "w", Days = [new AiDay { Title = "A", Problems = ["x", "y"] }] };
            store.Save();
            var again = new ProgressStore(path).Data.Settings.AiPlan!;
            Assert.Equal(new DateOnly(2027, 3, 1), again.Start);
            Assert.Equal(["x", "y"], Assert.Single(again.Days).Problems);
            Assert.Equal("w", again.Why);
        }
        finally { File.Delete(path); }
    }

    [Fact]
    public void TheAskListsEveryProblemAndTheLearnersRecord()
    {
        var content = ContentTests.Content;
        var progress = new Dictionary<string, GrindRecord>
        {
            ["hash-tables-p2"] = new() { History = [new GrindAttempt(DateTime.Now, 900, new GrindWork())] },
            ["heap-p1"] = new() { Draft = new GrindWork { Code = "int x;" } },
        };
        var ask = GrindPicker.Ask(3, 6, content.Blocks!, content.TopicsWithProblems, progress, new DateOnly(2027, 3, 10));
        Assert.Contains("exactly 3 days", ask);
        Assert.Contains("hash-tables-p2 | Longest consecutive run | ", ask);
        Assert.Contains("hash-tables-p2: completed, 1 session, 15 min", ask);
        Assert.Contains("heap-p1: started, not finished", ask);
        Assert.Equal(content.ProblemCount, ask.Split('\n').Count(l => l.Contains(" | ") && !l.StartsWith("Catalogue")));
        Assert.True(ask.Length < 40_000, $"ask is {ask.Length} chars");
    }
}

public class RehearsalTests
{
    static string[] Lines(string text) => text.Split('\n').Select(l => l.TrimEnd('\r')).ToArray();
    static GrindRehearsal.Step S(int n, string say) => new(n, say, "");

    [Fact]
    public void ParsesStepsInOrderDroppingBadOnes()
    {
        const string reply = """
            {"steps":[
              {"number":2,"say":"Can the array be empty? I'll assume it has at least two numbers.","why":"Shows you check inputs."},
              {"number":1,"say":"I'm given numbers and a target,\nand return two indices.","why":"Confirms you understood."},
              {"number":1,"say":"Second answer for step one wins.","why":"Later entry replaces earlier."},
              {"number":11,"say":"Out of range.","why":""},
              {"number":3,"say":"","why":"Empty say is dropped."}
            ]}
            """;
        var steps = GrindRehearsal.Parse(reply, 10)!;
        Assert.Equal([1, 2], steps.Select(s => s.Number));
        Assert.Equal("Second answer for step one wins.", steps[0].Say);
        Assert.Equal("Shows you check inputs.", steps[1].Why);
        Assert.Null(GrindRehearsal.Parse("not json", 10));
        Assert.Null(GrindRehearsal.Parse("{\"steps\":[]}", 10));
    }

    [Fact]
    public void EditorSpacesTheNotesAndPutsTheCodeUnderStep7()
    {
        var text = GrindRehearsal.Editor(
            [S(1, "Restate it.\nSecond line."), S(7, "seen holds each value's index."), S(8, "Trace it.")],
            "int[] TwoSum(int[] a) {\n    return a;\n}\n");
        Assert.Equal(
        [
            "// 1. Restate it. Second line.", "", "// 7. seen holds each value's index.", "",
            "int[] TwoSum(int[] a) {", "    return a;", "}", "", "// 8. Trace it.",
        ], Lines(text));
        // Every note is a line "Comment out notes" leaves alone.
        Assert.Equal(text, CSharpRunner.CommentOutNotes(text));
    }

    [Fact]
    public void InsertingOneStepKeepsOrderBlankLinesAndBringsTheCodeWithStep7()
    {
        const string reference = "int F() {\n    return 1;\n}";
        var (text, replaced) = GrindRehearsal.Insert(S(1, "One."), "", reference);
        Assert.Equal("// 1. One.", text);
        Assert.Null(replaced);
        (text, _) = GrindRehearsal.Insert(S(3, "Three."), text, reference);
        Assert.Equal(["// 1. One.", "", "// 3. Three."], Lines(text));
        (text, _) = GrindRehearsal.Insert(S(2, "Two."), text, reference);
        Assert.Equal(["// 1. One.", "", "// 2. Two.", "", "// 3. Three."], Lines(text));
        (text, _) = GrindRehearsal.Insert(S(7, "Seven."), text, reference);
        Assert.Equal(["// 1. One.", "", "// 2. Two.", "", "// 3. Three.", "", "// 7. Seven.", "", "int F() {", "    return 1;", "}"], Lines(text));
        (text, _) = GrindRehearsal.Insert(S(8, "Eight."), text, reference);
        Assert.EndsWith("}\n\n// 8. Eight.", text);
        (text, replaced) = GrindRehearsal.Insert(S(7, "Seven again."), text, reference);
        Assert.Equal("// 7. Seven.", replaced);
        Assert.Equal(2, text.Split("int F()").Length);
        // With the learner's own code present, step 7 does not add the reference.
        var own = GrindRehearsal.Insert(S(7, "Mine."), "// 1. x\r\nint G() { return 2; }", reference).Text;
        Assert.DoesNotContain("int F()", own);
        Assert.Equal("// 1. x\r\nint G() { return 2; }\r\n\r\n// 7. Mine.", own);
    }

    [Fact]
    public void RehearsalFlagRoundTripsAndOldWorkLoads()
    {
        var w = new GrindWork { Code = "x", Rehearsal = true };
        var back = System.Text.Json.JsonSerializer.Deserialize<GrindWork>(System.Text.Json.JsonSerializer.Serialize(w))!;
        Assert.True(back.Rehearsal);
        var old = System.Text.Json.JsonSerializer.Deserialize<GrindWork>("{\"Code\":\"y\",\"Steps\":{}}")!;
        Assert.False(old.Rehearsal);
        Assert.Equal("y", old.Code);
    }

    [Fact]
    public void AsksNameEveryStepAndTheSchemaHoldsSayAndWhy()
    {
        var ask = Prompts.RehearsalAsk();
        for (var i = 0; i < Steps.Talk.Count; i++) Assert.Contains($"{i + 1}. {Steps.Talk[i].Title}", ask);
        Assert.Contains("first person", ask);
        var seven = Prompts.RehearsalStepAsk(7);
        Assert.Contains("reference code", seven);
        Assert.Contains("Return only step 7", seven);
        var schema = Prompts.RehearsalSchema();
        Assert.Equal(["number", "say", "why"], schema["properties"]!["steps"]!["items"]!["required"]!.AsArray().Select(n => (string)n!));
    }

    [Fact]
    public void TextSizeClampsAndMapsToAScale()
    {
        var s = new Settings { TextSize = 99 };
        Assert.Equal(Settings.TextSizeNames.Length - 1, s.TextSize);
        s.TextSize = -3;
        Assert.Equal(0, s.TextSize);
        Assert.Equal(1.0, Settings.TextScale(0));
        Assert.Equal(1.8, Settings.TextScale(99));
        var old = System.Text.Json.JsonSerializer.Deserialize<Settings>("{}")!;
        Assert.Equal(0, old.TextSize);
    }

    [Fact]
    public void NotebookMarksRehearsals()
    {
        var store = new ProgressStore(null);
        var content = new ContentStore(ContentStore.FindFolder(AppContext.BaseDirectory));
        var id = content.Topics.SelectMany(t => t.Problems).First().Id;
        store.Record(id).Draft = new GrindWork { Code = "int x;", Rehearsal = true };
        var text = Notebook.Problem(content, store, id);
        Assert.Contains("in progress, rehearsal", text);
        Assert.Contains("_Rehearsal:", text);
    }
}
