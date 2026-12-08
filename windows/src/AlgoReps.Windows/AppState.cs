using System.IO;
using System.Security.Cryptography;
using System.Text;
using AlgoReps.Core;

namespace AlgoReps.Windows;

/// The content, the saved progress and the settings, shared by every screen.
public sealed class AppState
{
    public static AppState Current { get; } = new();

    /// %APPDATA%\AlgoReps, or ALGOREPS_DATA when set (screenshots and tests use a scratch folder).
    public static string DataFolder => Environment.GetEnvironmentVariable("ALGOREPS_DATA") is { Length: > 0 } custom
        ? custom
        : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "AlgoReps");

    public ContentStore Content { get; }
    public ProgressStore Store { get; }
    public Settings Settings => Store.Data.Settings;
    public string? CliPath { get; private set; }

    AppState()
    {
        Content = new ContentStore(ContentStore.FindFolder(AppContext.BaseDirectory));
        Store = new ProgressStore(Path.Combine(DataFolder, "progress.json"));
        if (Settings.GrindStart is null)
        {
            Settings.GrindStart = Today;
            Store.Save();
        }
        RefreshTools();
    }

    public static DateOnly Today => DateOnly.FromDateTime(DateTime.Now);

    /// Looks for Claude Code again (after it is installed while the app runs).
    public void RefreshTools() => CliPath = ClaudeCli.Find();

    public string? TopicTitle(string id) => Content.TopicById(id)?.Title;

    /// The plan's days, from its start to the day before the interview: Claude's picks when it
    /// made them for this date, otherwise the standard plan.
    public IReadOnlyList<GrindDay> Days => AiPlanInUse is { } ai ? ai.GrindDays()
        : Content.Blocks is { } b ? GrindPlan.Days(b, Settings.GrindStart ?? Today, Settings.InterviewDate, Content.ProblemIds)
        : [];

    /// Claude's plan, if there is one for the current interview date and start.
    public AiPlan? AiPlanInUse => Settings.AiPlan is { } ai && Settings.InterviewDate is not null
        && ai.IsFor(Settings.InterviewDate, Settings.GrindStart) ? ai : null;

    /// Sets (or clears) the interview date and starts the plan again from today. A plan Claude
    /// made for another date no longer applies.
    public void SetInterviewDate(DateOnly? date)
    {
        Settings.InterviewDate = date;
        Settings.GrindStart = Today;
        if (date is null) Settings.AiPlan = null;
        PlanningError = null;
        Store.Save();
    }

    /// Back to the standard plan.
    public void ClearAiPlan()
    {
        Settings.AiPlan = null;
        PlanningError = null;
        Store.Save();
    }

    public bool Planning { get; private set; }
    public string? PlanningError { get; private set; }

    /// Asks Claude to pick the problems for the days up to the interview. The answer is kept
    /// only if the date is still the one it was asked for.
    public async Task PlanWithClaudeAsync()
    {
        if (Planning || Settings.InterviewDate is not { } interview || Content.Blocks is not { } blocks) return;
        if (Claude is not { } claude) { PlanningError = "Connect Claude in Settings first."; return; }
        var start = Settings.GrindStart ?? Today;
        Planning = true;
        PlanningError = null;
        try
        {
            var plan = await GrindPicker.PlanAsync(claude, Content, blocks, Store.Data.Grind, start, interview);
            if (Settings.InterviewDate == interview && Settings.GrindStart == start)
            {
                Settings.AiPlan = plan;
                Store.Save();
            }
        }
        catch (ClaudeException e) { PlanningError = e.Message; }
        catch (Exception e) { PlanningError = e.Message; }
        finally { Planning = false; }
    }

    public GrindRecord? Record(string id) => Store.Data.Grind.GetValueOrDefault(id);

    /// Unfinished work first, then today's first open problem, then any open one.
    public string? NextProblem()
    {
        var days = Days;
        bool Open(string id) => Record(id)?.Done != true;
        return days.SelectMany(d => d.Problems).FirstOrDefault(id => Record(id)?.InProgress == true)
            ?? GrindDay.Today(days, Today)?.Problems.FirstOrDefault(Open)
            ?? days.SelectMany(d => d.Problems).FirstOrDefault(Open);
    }

    // MARK: Claude

    public bool UsingClaudeCode => Settings.UseClaudeCode && CliPath is not null;

    /// Who answers: Claude Code (the Claude plan) when chosen, else the API key; null if neither.
    public IClaude? Claude => UsingClaudeCode ? new ClaudeCli(CliPath!, Settings.Model)
        : ApiKey is { } key ? new ClaudeApi(key, Settings.Model) : null;

    static string KeyFile => Path.Combine(DataFolder, "apikey.bin");

    /// The API key, encrypted for this Windows user (DPAPI).
    public string? ApiKey
    {
        get
        {
            try
            {
                if (!File.Exists(KeyFile)) return null;
                var raw = ProtectedData.Unprotect(File.ReadAllBytes(KeyFile), null, DataProtectionScope.CurrentUser);
                var key = Encoding.UTF8.GetString(raw).Trim();
                return key.Length == 0 ? null : key;
            }
            catch (CryptographicException) { return null; }
        }
        set
        {
            var key = value?.Trim() ?? "";
            if (key.Length == 0) { File.Delete(KeyFile); return; }
            Directory.CreateDirectory(DataFolder);
            File.WriteAllBytes(KeyFile, ProtectedData.Protect(Encoding.UTF8.GetBytes(key), null, DataProtectionScope.CurrentUser));
        }
    }
}
