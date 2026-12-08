using System.Diagnostics;
using System.Text;
using System.Text.RegularExpressions;

namespace AlgoReps.Core;

public enum RunKind { Ran, CompileError, Crashed, TimedOut, Failed }

public sealed record RunResult(RunKind Kind, string Output, int ExitCode = 0, double Seconds = 0);

/// Compiles and runs the editor's C# with the .NET SDK, as a file-based program: top-level
/// statements such as `Console.WriteLine(Solve(new[] {1, 2}));` run as written, and the usual
/// namespaces are imported. It builds first and then starts the built program itself, so an
/// endless loop can be killed.
public static partial class CSharpRunner
{
    public const string FileName = "Solution.cs";
    public static TimeSpan RunTimeout = TimeSpan.FromSeconds(5);
    public static TimeSpan BuildTimeout = TimeSpan.FromSeconds(90);
    public const int OutputCap = 64_000;

    /// `dotnet` on the PATH or in its usual install folders.
    public static string? DotnetPath()
    {
        var name = OperatingSystem.IsWindows() ? "dotnet.exe" : "dotnet";
        var dirs = (Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator).ToList();
        if (OperatingSystem.IsWindows())
            dirs.Add(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "dotnet"));
        else
            dirs.AddRange(["/opt/homebrew/bin", "/usr/local/share/dotnet", "/usr/local/bin",
                           Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".dotnet")]);
        return dirs.Where(d => d.Length > 0).Select(d => Path.Combine(d, name)).FirstOrDefault(File.Exists);
    }

    /// One fixed folder, so the SDK's build cache makes later runs quick.
    public static string Folder => Path.Combine(Path.GetTempPath(), "AlgoRepsRun");
    /// The scratchpad's own build folder, so it can run while a problem's editor does.
    public static string ScratchFolder => Path.Combine(Path.GetTempPath(), "AlgoRepsScratch");

    public static Task<RunResult> RunAsync(string code, string? folder = null) => Task.Run(() => Run(code, folder));

    public static RunResult Run(string code, string? folder = null)
    {
        if (DotnetPath() is not { } dotnet)
            return new(RunKind.Failed, "The .NET SDK isn't installed. Get it from https://dot.net and restart the app.");
        var dir = folder ?? Folder;
        var outDir = Path.Combine(dir, "out");
        try
        {
            Directory.CreateDirectory(dir);
            File.WriteAllText(Path.Combine(dir, FileName), code);
        }
        catch (IOException e) { return new(RunKind.Failed, "Couldn't write the file: " + e.Message); }
        var watch = Stopwatch.StartNew();

        var build = Launch(dotnet, ["build", FileName, "-o", outDir, "-v", "q", "-nologo", "-clp:NoSummary"], dir, BuildTimeout);
        if (build.TimedOut) return new(RunKind.TimedOut, $"Compiling took over {BuildTimeout.TotalSeconds:0} seconds and was stopped.");
        if (build.Status != 0)
        {
            var text = Clean(build.Output, dir);
            var errors = text.Split('\n').Where(l => l.Contains("error")).Distinct().ToList();
            return new(RunKind.CompileError, errors.Count == 0 ? text : string.Join("\n", errors), build.Status);
        }

        var exe = Path.Combine(outDir, Path.GetFileNameWithoutExtension(FileName) + (OperatingSystem.IsWindows() ? ".exe" : ""));
        var run = Launch(exe, [], dir, RunTimeout);
        var seconds = watch.Elapsed.TotalSeconds;
        var output = Clean(run.Output, dir);
        if (run.Truncated) output += $"\n… output cut off after {OutputCap / 1000} KB.";
        if (run.TimedOut)
            return new(RunKind.TimedOut, output + (output.Length == 0 ? "" : "\n") + $"Stopped after {RunTimeout.TotalSeconds:0} seconds: an endless loop?", Seconds: seconds);
        if (run.Truncated) return new(RunKind.TimedOut, output, Seconds: seconds);
        return new(run.Status == 0 ? RunKind.Ran : RunKind.Crashed, output, run.Status, seconds);
    }

    [GeneratedRegex(@" \[[^\]]*\.csproj\]")]
    private static partial Regex ProjectSuffix();

    /// Removes the temporary folder from paths, so errors read `Solution.cs(9,40): ...`.
    static string Clean(string text, string dir)
    {
        var t = text.Replace("\r\n", "\n");
        var full = Path.GetFullPath(dir).TrimEnd(Path.DirectorySeparatorChar) + Path.DirectorySeparatorChar;
        foreach (var prefix in new[] { "/private" + full, full })
            t = t.Replace(prefix, "", OperatingSystem.IsWindows() ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal);
        return ProjectSuffix().Replace(t, "").Trim();
    }

    sealed record Launched(string Output, int Status, bool TimedOut = false, bool Truncated = false);

    /// Runs a program with stdout and stderr merged, no stdin, a time limit and an output cap.
    /// Waits for the process to exit, not for its pipes to close: the build leaves helper
    /// servers running that keep them open.
    static Launched Launch(string path, IEnumerable<string> args, string dir, TimeSpan timeout)
    {
        if (!File.Exists(path)) return new($"Couldn't find {path}.", -1);
        var info = new ProcessStartInfo(path)
        {
            WorkingDirectory = dir, UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardOutput = true, RedirectStandardError = true, RedirectStandardInput = true,
            StandardOutputEncoding = Encoding.UTF8, StandardErrorEncoding = Encoding.UTF8,
        };
        foreach (var a in args) info.ArgumentList.Add(a);
        info.Environment["DOTNET_NOLOGO"] = "1";
        info.Environment["DOTNET_CLI_TELEMETRY_OPTOUT"] = "1";
        info.Environment["DOTNET_SKIP_FIRST_TIME_EXPERIENCE"] = "1";

        var output = new StringBuilder();
        var truncated = false;
        using var process = new Process { StartInfo = info };
        void Append(string? line)
        {
            if (line is null) return;
            lock (output)
            {
                if (output.Length < OutputCap) output.Append(line).Append('\n');
                else if (!truncated)
                {
                    truncated = true;
                    try { process.Kill(entireProcessTree: true); } catch (InvalidOperationException) { }
                }
            }
        }
        process.OutputDataReceived += (_, e) => Append(e.Data);
        process.ErrorDataReceived += (_, e) => Append(e.Data);
        process.Start();
        process.StandardInput.Close();
        process.BeginOutputReadLine();
        process.BeginErrorReadLine();

        var timedOut = !process.WaitForExit(timeout);
        if (timedOut)
        {
            try { process.Kill(entireProcessTree: true); } catch (InvalidOperationException) { }
            process.WaitForExit(2000);
        }
        Thread.Sleep(100); // let the last of the output arrive
        lock (output) return new(output.ToString(), timedOut ? -1 : process.ExitCode, timedOut, truncated);
    }

    // MARK: Notes to comments

    /// Puts `// ` before every line that reads as a note rather than C#, so the editor compiles.
    /// The same rules as the Mac app: a line is code when it is inside braces or an open call,
    /// ends like a statement (`;`, `{`, `(`, `=>`, a closing `}`), starts like one (`{`, `}`,
    /// `.`, `if (`, `for (`, `else` ...), or is a header whose next line is `{` or `.`.
    public static string CommentOutNotes(string code)
    {
        var newline = code.Contains("\r\n") ? "\r\n" : "\n";
        var lines = code.Replace("\r\n", "\n").Split('\n');
        var trimmed = lines.Select(l => l.Trim(' ', '\t')).ToArray();
        string? Next(int i) => trimmed.Skip(i + 1).FirstOrDefault(t => t.Length > 0);
        int depth = 0, parens = 0;
        var inBlock = false;
        var result = new List<string>();
        for (var i = 0; i < lines.Length; i++)
        {
            var line = lines[i];
            var t = trimmed[i];
            if (inBlock)
            {
                if (t.Contains("*/")) inBlock = false;
                result.Add(line);
                continue;
            }
            if (t.Length == 0 || t.StartsWith("//")) { result.Add(line); continue; }
            if (t.StartsWith("/*")) { inBlock = !t.Contains("*/"); result.Add(line); continue; }
            if (depth > 0 || parens > 0 || LooksLikeCode(t, Next(i)))
            {
                var (b, p) = Nesting(t);
                depth = Math.Max(0, depth + b);
                parens = Math.Max(0, parens + p);
                result.Add(line);
            }
            else
            {
                var indent = new string(line.TakeWhile(c => c is ' ' or '\t').ToArray());
                result.Add(indent + "// " + t);
            }
        }
        return string.Join(newline, result);
    }

    static bool LooksLikeCode(string t, string? next)
    {
        var slash = t.IndexOf("//", StringComparison.Ordinal);
        var code = (slash >= 0 ? t[..slash] : t).Trim();
        if (new[] { ";", "{", "(", "=>" }.Any(code.EndsWith)) return true;
        // A trailing `}` alone isn't enough: a note such as "set = {6, 2, 100}" ends with one.
        if (code.EndsWith('}') && (code.StartsWith('}') || code.Contains(';'))) return true;
        if (code.StartsWith('{') || code.StartsWith('}') || code.StartsWith('.')) return true;
        // Statements that end in `)` with the body on the next line, e.g. `while (ok)`.
        string[] heads = ["if", "for", "foreach", "while", "switch", "catch", "using", "lock"];
        if (heads.Any(h => code.StartsWith(h + " (") || code.StartsWith(h + "("))) return true;
        // Bare keywords count only alone or before a brace or `if (`, so a note such as
        // "try a HashSet" or "do it in one pass" stays a note.
        string[] bare = ["else", "try", "finally", "do", "catch"];
        if (bare.Any(k => code == k || code.StartsWith(k + " {") || code.StartsWith(k + "{"))
            || code.StartsWith("else if (") || code.StartsWith("else if(")) return true;
        return next is not null && (next.StartsWith('{') || next.StartsWith('.'));
    }

    /// Opening minus closing braces and parentheses, ignoring strings, chars and a trailing comment.
    static (int Braces, int Parens) Nesting(string t)
    {
        int n = 0, p = 0;
        char? quote = null;
        var prev = ' ';
        foreach (var c in t)
        {
            if (quote is { } q) { if (c == q && prev != '\\') quote = null; }
            else if (c is '"' or '\'') quote = c;
            else if (c == '/' && prev == '/') break;
            else if (c == '{') n++;
            else if (c == '}') n--;
            else if (c == '(') p++;
            else if (c == ')') p--;
            prev = c;
        }
        return (n, p);
    }
}
