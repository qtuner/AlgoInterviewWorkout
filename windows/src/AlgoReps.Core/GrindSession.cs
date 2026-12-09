using System.Text;
using System.Text.Json.Nodes;

namespace AlgoReps.Core;

/// One sitting with a problem: the work on screen and every Claude call made about it.
/// The UI shows `Work` and calls these methods; saving goes through the store.
public sealed class GrindSession(Problem problem, Topic topic, ProgressStore store, Func<string, string?>? topicTitle = null)
{
    public Problem Problem { get; } = problem;
    public Topic Topic { get; } = topic;
    public GrindWork Work { get; private set; } = store.Record(problem.Id).Draft ?? new GrindWork();
    /// Set once "I'm done" saved the sitting: later changes update that session.
    public int? SessionIndex { get; private set; }

    public string SystemPrompt => Prompts.System(Problem, Topic, topicTitle);
    /// What Claude is shown: the editor without the app's own placeholder lines.
    public string Editor => GrindWork.WithoutStarter(Work.Code);
    bool MayReveal => Work.Hinted || Work.SawSolution;

    public int SessionNumber => SessionIndex.GetValueOrDefault(store.Record(Problem.Id).History.Count) + 1;

    /// The last finished session, offered when the problem opens with nothing in progress.
    public GrindAttempt? LastAttempt => store.Record(Problem.Id) is { InProgress: false, History: [.., var last] } ? last : null;

    public void ContinueFrom(GrindAttempt attempt)
    {
        var r = store.Record(Problem.Id);
        Work = Clone(attempt.Work);
        SessionIndex = r.History.IndexOf(attempt);
    }

    static GrindWork Clone(GrindWork w) =>
        System.Text.Json.JsonSerializer.Deserialize<GrindWork>(System.Text.Json.JsonSerializer.Serialize(w))!;

    /// Saves the work: as the draft, or into the session "I'm done" created.
    public void Save()
    {
        var r = store.Record(Problem.Id);
        Work.Saved = DateTime.Now;
        if (SessionIndex is { } i && i < r.History.Count)
            r.History[i] = r.History[i] with { Work = Work };
        else
            r.Draft = Work.IsEmpty ? null : Work;
        store.Save();
    }

    public StepState Step(int i)
    {
        if (!Work.Steps.TryGetValue(i, out var s)) Work.Steps[i] = s = new StepState();
        return s;
    }

    /// Judges step `i` (0-based) from the editor.
    public async Task CheckStepAsync(IClaude claude, int i)
    {
        var ask = Prompts.StepAsk(i + 1, MayReveal, Editor);
        var reply = await claude.CompleteAsync(SystemPrompt, [Message.User(ask)], "low", thinkingOff: true, maxTokens: 800);
        var (verdict, rest) = Steps.ParseVerdict(reply);
        var (feedback, say) = Steps.SplitSuggestion(rest);
        var s = Step(i);
        s.Verdict = verdict;
        s.Feedback = feedback;
        s.Suggestion = say;
        s.Model = claude.Model;
        s.Ticked = true;
        s.Thread = [Message.User(ask), Message.Assistant(reply)];
        Save();
    }

    /// Judges every step in one call; each gets its own verdict and follow-up thread.
    public async Task CheckAllAsync(IClaude claude)
    {
        var ask = Prompts.AllStepsAsk(MayReveal, Editor);
        var reply = await claude.CompleteAsync(SystemPrompt, [Message.User(ask)], "low", Prompts.AllStepsSchema(), thinkingOff: true, maxTokens: 4000);
        JsonArray items;
        try { items = JsonNode.Parse(reply)?["steps"]?.AsArray() ?? throw new FormatException(); }
        catch (Exception e) when (e is FormatException or System.Text.Json.JsonException or InvalidOperationException)
        { throw new ClaudeException("Couldn't read Claude's answer. Try again."); }
        foreach (var item in items)
        {
            if (item?["number"]?.GetValue<int>() is not int n || n < 1 || n > Steps.Talk.Count) continue;
            var verdict = ((string?)item["verdict"])?.ToUpperInvariant() switch
            {
                "GOOD" => Verdict.Good, "ALMOST" => Verdict.Almost, "MISSING" => (Verdict?)Verdict.Missing, _ => null,
            };
            var feedback = ((string?)item["feedback"] ?? "").Trim();
            var say = ((string?)item["say"] ?? "").Trim();
            var s = Step(n - 1);
            s.Verdict = verdict;
            s.Feedback = feedback.Length == 0 ? null : feedback;
            s.Suggestion = verdict == Verdict.Good || say.Length == 0 ? null : say;
            s.Model = claude.Model;
            s.Ticked = true;
            var said = $"{verdict?.ToString().ToUpperInvariant()}\n{feedback}" + (s.Suggestion is { } x ? $"\nSAY: {x}" : "");
            s.Thread = [Message.User($"Judge step {n}, \"{Steps.Talk[n - 1].Title}\", from my editor:\n```\n{Editor}\n```"), Message.Assistant(said)];
        }
        Save();
    }

    static StepState RehearsedStep(int n, GrindRehearsal.Step item, string model, string? suggestion)
    {
        var why = item.Why.Length == 0 ? "A model answer to read out loud." : item.Why;
        return new StepState
        {
            Ticked = true, Verdict = Core.Verdict.Good, Feedback = why, Suggestion = suggestion, Model = model,
            // The exchange follow-up questions build on: the script is quoted so Claude knows what it wrote.
            Thread =
            [
                Message.User($"Rehearsal: write what I should say out loud for step {n}, \"{Steps.Talk[n - 1].Title}\", and why the interviewer wants to hear it. I have the reference solution open, so you may name the pattern, idea, cost and code."),
                Message.Assistant($"GOOD\n{why}\nSAY: {item.Say}"),
            ],
        };
    }

    /// Rehearsal mode: one call writes what to say for every step. The notes go in the editor
    /// with the reference solution under step 7, and each step shows why an interviewer wants
    /// to hear it. The sitting becomes a fresh draft marked as a rehearsal; a completed session
    /// is saved first and never overwritten.
    public async Task RehearseAsync(IClaude claude)
    {
        var reply = await claude.CompleteAsync(SystemPrompt, [Message.User(Prompts.RehearsalAsk())], "medium",
                                               Prompts.RehearsalSchema(), thinkingOff: true, maxTokens: 12000);
        var steps = GrindRehearsal.Parse(reply, Steps.Talk.Count);
        if (steps is null || steps.Count != Steps.Talk.Count)
            throw new ClaudeException($"Claude didn't write all {Steps.Talk.Count} steps. Try again.");
        if (SessionIndex is not null)
        {
            Save();
            SessionIndex = null;
            Work = new GrindWork();
        }
        Work.Review = null;
        Work.ReviewModel = null;
        Work.ReviewThread = [];
        Work.Rehearsal = true;
        Work.Hinted = true;
        Work.Steps = steps.ToDictionary(s => s.Number - 1, s => RehearsedStep(s.Number, s, claude.Model, null));
        Work.Code = GrindRehearsal.Editor(steps, Problem.Code);
        Save();
    }

    /// One step of the rehearsal: its script goes into the editor (step 7 brings the reference
    /// code when the editor has none) and the step shows why the interviewer wants to hear it.
    /// Returns the editor line the note replaced, if any.
    public async Task<string?> RehearseStepAsync(IClaude claude, int i)
    {
        var n = i + 1;
        var reply = await claude.CompleteAsync(SystemPrompt, [Message.User(Prompts.RehearsalStepAsk(n))], "medium",
                                               Prompts.RehearsalSchema(), thinkingOff: true, maxTokens: 4000);
        var item = GrindRehearsal.Parse(reply, Steps.Talk.Count)?.FirstOrDefault(s => s.Number == n)
            ?? throw new ClaudeException("Couldn't read Claude's answer. Try again.");
        var (text, replaced) = GrindRehearsal.Insert(item, Editor, Problem.Code);
        Work.Code = text;
        Work.Hinted = true;
        Work.Steps[i] = RehearsedStep(n, item, claude.Model, item.Say);
        Save();
        return replaced;
    }

    /// Asks a follow-up question in a thread (a step's, or the code review's).
    public async Task AskAsync(IClaude claude, List<Message> thread, string question)
    {
        thread.Add(Message.User(Prompts.FollowUpMarker + question));
        try
        {
            var reply = await claude.CompleteAsync(SystemPrompt, thread, "low", thinkingOff: true, maxTokens: 1000);
            thread.Add(Message.Assistant(Steps.ParseVerdict(reply).Text));
        }
        catch
        {
            if (thread.Count > 0 && thread[^1].Role == "user") thread.RemoveAt(thread.Count - 1);
            throw;
        }
        Save();
    }

    /// "I'm done": records the session (or updates it after "Keep writing").
    public void Finish(int seconds)
    {
        var r = store.Record(Problem.Id);
        Work.Saved = DateTime.Now;
        if (SessionIndex is { } i && i < r.History.Count)
            r.History[i] = new GrindAttempt(r.History[i].Date, seconds, Work);
        else
        {
            r.History.Add(new GrindAttempt(DateTime.Now, seconds, Work));
            SessionIndex = r.History.Count - 1;
            r.Draft = null;
        }
        store.Save();
    }

    /// The interviewer's review of the finished code.
    public async Task ReviewAsync(IClaude claude)
    {
        var ask = Message.User(Prompts.ReviewAsk(Editor));
        var reply = await claude.CompleteAsync(SystemPrompt, [ask], "low");
        Work.Review = reply;
        Work.ReviewModel = claude.Model;
        Work.ReviewThread = [ask, Message.Assistant(reply)];
        Save();
    }
}

/// The notebook as Markdown, for reading before the interview or for the coach.
public static class Notebook
{
    public static IEnumerable<(string Title, List<string> Ids)> Groups(ContentStore content, ProgressStore store, IReadOnlyList<GrindDay> days)
    {
        bool Noted(string id) => store.Data.Grind.TryGetValue(id, out var r) && r.HasNotes;
        foreach (var day in days)
        {
            var ids = day.Problems.Where(Noted).ToList();
            if (ids.Count > 0) yield return ($"{day.Label} · {day.Title}", ids);
        }
        var planned = days.SelectMany(d => d.Problems).ToHashSet();
        var others = content.Topics.SelectMany(t => t.Problems).Select(p => p.Id).Where(id => !planned.Contains(id) && Noted(id)).Distinct().ToList();
        if (others.Count > 0) yield return ("Other problems", others);
    }

    public static string All(ContentStore content, ProgressStore store, IReadOnlyList<GrindDay> days) =>
        string.Join("\n\n", Groups(content, store, days).Select(g => $"# {g.Title}\n\n" + string.Join("\n\n", g.Ids.Select(id => Problem(content, store, id)))));

    public static string Problem(ContentStore content, ProgressStore store, string id)
    {
        if (!store.Data.Grind.TryGetValue(id, out var r)) return "";
        var sb = new StringBuilder($"## {content.Find(id)?.Problem.Title ?? id}");
        if (r.Draft is { IsEmpty: false } d) sb.Append("\n\n").Append(Work($"Session {r.History.Count + 1}, in progress{(d.Rehearsal ? ", rehearsal" : "")}", d));
        for (var n = r.History.Count - 1; n >= 0; n--)
        {
            var a = r.History[n];
            sb.Append("\n\n").Append(Work($"Session {n + 1}, {(a.Work.Rehearsal ? "rehearsal" : "completed")} {a.Date:g}, {Math.Max(1, a.Seconds / 60)} min", a.Work));
        }
        return sb.ToString();
    }

    static string Work(string heading, GrindWork w)
    {
        var sb = new StringBuilder($"### {heading}");
        if (w.Rehearsal) sb.Append("\n\n_Rehearsal: the notes and code are Claude's model answers to read out loud, not the learner's own work. Don't grade them as the learner's._");
        sb.Append($"\n\n```csharp\n{w.Code}\n```");
        foreach (var (i, s) in w.Steps.OrderBy(kv => kv.Key).Select(kv => (kv.Key, kv.Value)))
        {
            if (s.Verdict is null && s.Feedback is null) continue;
            sb.Append($"\n\n**Step {i + 1}: {Steps.Talk[i].Title}**: {s.Verdict?.ToString().ToUpperInvariant() ?? "ticked"}");
            if (s.Feedback is { } f) sb.Append('\n').Append(f);
            if (s.Suggestion is { } say) sb.Append("\nTry saying: ").Append(say);
            sb.Append(QA(s.FollowUps));
        }
        if (w.Review is { } review) sb.Append($"\n\n**Code review**\n{review}").Append(QA(w.ReviewThread.Skip(2)));
        return sb.ToString();
    }

    static string QA(IEnumerable<Message> messages) => string.Concat(messages.Select(m => m.Role == "user"
        ? "\n\nQ: " + m.Content.Replace(Prompts.FollowUpMarker, "")
        : "\nA: " + m.Content));
}
