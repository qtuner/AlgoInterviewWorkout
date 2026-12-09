using System.Text.Json.Nodes;

namespace AlgoReps.Core;

/// Everything sent to Claude about a Grind problem. Kept word for word in step with the iOS
/// and Mac app (Services/Tutor.swift) so both versions judge the same way.
public static class Prompts
{
    public const string Persona = """
        You are a coach inside a study app that helps an experienced software engineer prepare for the coding rounds of a software engineering interview loop. They write C# in interviews. They are drilling the standard algorithm templates until they can type them without reinventing them. They are at a keyboard on a computer.

        How to reply: lead with the answer. Keep it short unless they ask for depth. Name the specific mistake instead of re-teaching the topic. Use plain prose with inline `code` and **bold**, and fenced code blocks for code; no headings or tables. Code is C#, 4-space indent, opening brace on the same line. The reference solution was written without a compiler: if it looks wrong, say so.
        """;

    /// How strict a step verdict should be: a fair interviewer's bar, not a checklist.
    public const string Bar = """
        How to grade a step: GOOD means a fair interviewer would nod and move on. It does not need perfect wording, every item in the step's hint, or the pattern's textbook name when the idea itself is clear. Small slips, typos, extra or odd questions and nice-to-haves go in the feedback as a tip, but the verdict stays GOOD. Use ALMOST only for a gap that would really cost points in the interview: a wrong cost, a flaw in the idea, or the heart of the step left out. Use MISSING only when the step is wrong or not there. If the learner corrected something later in the editor (in a later step or note), judge the corrected version. Notes in plain prose before the code count as explaining the code.

        Step 7, "Code while you explain", also judges the code itself, as an interviewer reading it: does it give the right result? Code that would return wrong results or not compile is ALMOST (never GOOD); MISSING is only for no code written yet. Name each real bug with the line it is on and the fix, logic errors first (wrong output, a value never updated), then lines that won't compile. Plain-editor guesses at a method name are fine if you say the right one.
        """;

    /// One system prompt for every call on a problem, so it is read from the prompt cache.
    public static string System(Problem p, Topic topic, Func<string, string?>? topicTitle = null)
    {
        var brief = $"Problem: {p.Title}\n{p.Prompt}";
        brief += $"\n\nReference solution (any correct approach is fine, not only this one):\n```\n{p.Code}\n```";
        brief += "\n\nKey idea: " + p.Insight;
        brief += $"\n\nTime {p.Time}, space {p.Space}. {p.ComplexityWhy}";
        brief += $"\n\nPattern: {topic.Title}.";
        var role = """
            The learner is practising a coding interview on this problem in a plain editor, with nothing run. They write notes for each step of what they would say out loud (often as numbered comments) and then their C# code. You play the interviewer. Each message tells you what to do: judge one step, review the code, or answer a follow-up question about your earlier feedback. Be direct and brief.
            """;
        return Prose.Plain(string.Join("\n\n", Persona, role, Bar, brief), topicTitle);
    }

    static string Reveal(bool mayReveal, bool singleStep) => mayReveal
        ? "I have seen the hint or the solution, so you may name the pattern, idea and cost."
        : singleStep
            ? "I have not seen the hint or the solution: do not reveal the pattern, key idea, cost or code. If I'm off track, ask the one question that would steer me."
            : "I have not seen the hint or the solution: do not reveal the pattern, key idea, cost or code; if I'm off track, ask the one question that would steer me.";

    /// The user message asking to judge one step from the editor.
    public static string StepAsk(int number, bool mayReveal, string editor)
    {
        var (step, detail) = Steps.Talk[number - 1];
        var length = number == 7
            ? "at most 150 words: what was good, then each bug in the code as a short list (line, what's wrong, the fix)"
            : "at most 60 words: what was good and the one most important thing to add or fix";
        return $"""
            Judge step {number}, "{step}": {detail}

            Find what I wrote for this step in my editor below and judge only this step, as an interviewer listening would. If nothing covers it yet, the verdict is MISSING.

            Start your reply with exactly one word on its own line: GOOD (a fair interviewer would move on), ALMOST (a gap that would really cost points) or MISSING (wrong, or the key part absent). Then {length}. Unless the verdict is GOOD, end with one last line that starts with "SAY:" and gives a version of this step that would earn GOOD, in one or two plain sentences (no code, no markdown).
            {Reveal(mayReveal, true)}

            My editor:
            ```
            {editor}
            ```
            """;
    }

    /// The user message asking to judge every step at once (answered as JSON, see the schema).
    public static string AllStepsAsk(bool mayReveal, string editor)
    {
        var list = string.Join("\n", Steps.Talk.Select((s, i) => $"{i + 1}. {s.Title}: {s.Detail}"));
        return $"""
            Judge every step below from my editor, as an interviewer listening would. For each step give a verdict: GOOD (a fair interviewer would move on), ALMOST (a gap that would really cost points) or MISSING (wrong, or nothing written for it yet). Feedback is at most 40 words: what was good and the one thing to add or fix ("Not written yet." when nothing covers it); for step 7, up to 100 words listing each bug in the code with its line and fix. Unless the verdict is GOOD, "say" is a version of the step that would earn GOOD, in one or two plain sentences; otherwise it is empty.
            {Reveal(mayReveal, false)}

            Steps:
            {list}

            My editor:
            ```
            {editor}
            ```
            """;
    }

    public static JsonObject AllStepsSchema() => new()
    {
        ["type"] = "object",
        ["properties"] = new JsonObject
        {
            ["steps"] = new JsonObject
            {
                ["type"] = "array",
                ["items"] = new JsonObject
                {
                    ["type"] = "object",
                    ["properties"] = new JsonObject
                    {
                        ["number"] = new JsonObject { ["type"] = "integer" },
                        ["verdict"] = new JsonObject { ["type"] = "string", ["enum"] = new JsonArray("GOOD", "ALMOST", "MISSING") },
                        ["feedback"] = new JsonObject { ["type"] = "string" },
                        ["say"] = new JsonObject { ["type"] = "string" },
                    },
                    ["required"] = new JsonArray("number", "verdict", "feedback", "say"),
                    ["additionalProperties"] = false,
                },
            },
        },
        ["required"] = new JsonArray("steps"),
        ["additionalProperties"] = false,
    };

    /// Rehearsal mode: asks for a model answer to read out loud for every step (answered as
    /// JSON, see the schema). The editor will hold the reference solution, so the narration
    /// and the trace must match that code.
    public static string RehearsalAsk()
    {
        var list = string.Join("\n", Steps.Talk.Select((s, i) => $"{i + 1}. {s.Title}: {s.Detail}"));
        return $"""
            Rehearsal: I haven't worked this problem. Instead of judging me, write what I should say out loud for every step below, so I can read it aloud and learn the shape of a good interview answer. I have the reference solution open, and my editor will contain exactly that code, so talk about that code: its variable names, its loops and its conditions.

            For each step, "say" is the script, in the first person, in plain spoken sentences a candidate would actually say (no markdown, no code blocks; a variable or method name in words is fine): steps 1 to 6 and 9 to 10 in two to four sentences each; step 7 in four to eight sentences, walking through the reference code top to bottom and saying what each variable holds and why each loop or condition is there; step 8 in three to six sentences, tracing the given example through that code with the actual values. The clarifying questions in step 2 should be the ones that matter for this problem, with the answer I would assume. The cost in steps 6 and 10 must match the reference solution's.

            "why" is one or two sentences, at most 40 words, on what the interviewer is listening for in this step and what would lose points.

            Steps:
            {list}
            """;
    }

    /// Rehearsal, one step at a time: the same script and "why" for a single step (answered
    /// as JSON with the same schema, holding just that step).
    public static string RehearsalStepAsk(int number)
    {
        var (step, detail) = Steps.Talk[number - 1];
        var length = number switch
        {
            7 => "four to eight sentences, walking through the reference code top to bottom and saying what each variable holds and why each loop or condition is there",
            8 => "three to six sentences, tracing the given example through the reference code with the actual values",
            2 => "two to four sentences: the clarifying questions that matter for this problem, each with the answer I would assume",
            6 or 10 => "two to four sentences; the cost must match the reference solution's",
            _ => "two to four sentences",
        };
        return $"""
            Rehearsal: I haven't worked this problem. Instead of judging me, write what I should say out loud for step {number}, "{step}": {detail}

            I have the reference solution open and I'm learning the shape of a good interview answer, so talk about that code: its variable names, its loops and its conditions. "say" is the script, in the first person, in plain spoken sentences a candidate would actually say (no markdown, no code blocks; a variable or method name in words is fine), in {length}. "why" is one or two sentences, at most 40 words, on what the interviewer is listening for in this step and what would lose points. Return only step {number}.
            """;
    }

    public static JsonObject RehearsalSchema() => new()
    {
        ["type"] = "object",
        ["properties"] = new JsonObject
        {
            ["steps"] = new JsonObject
            {
                ["type"] = "array",
                ["items"] = new JsonObject
                {
                    ["type"] = "object",
                    ["properties"] = new JsonObject
                    {
                        ["number"] = new JsonObject { ["type"] = "integer" },
                        ["say"] = new JsonObject { ["type"] = "string" },
                        ["why"] = new JsonObject { ["type"] = "string" },
                    },
                    ["required"] = new JsonArray("number", "say", "why"),
                    ["additionalProperties"] = false,
                },
            },
        },
        ["required"] = new JsonArray("steps"),
        ["additionalProperties"] = false,
    };

    /// The user message asking for an interviewer's review of the finished code.
    public static string ReviewAsk(string editor) => $"""
        I'm done. Review my code as a senior interviewer would. In at most 150 words: say whether it would compile and give correct results, with the time and space cost. Then list each real bug with the line it is on and the fix, and any edge case it misses. If it is correct, say so in one line and name the one follow-up question an interviewer would most likely ask.

        My code:
        ```
        {editor}
        ```
        """;

    /// Tells Claude a turn is a question, not a new thing to judge.
    public const string FollowUpMarker = "[Follow-up question about your feedback. Answer it directly in at most 120 words, as a helpful interviewer. No GOOD/ALMOST/MISSING line.]\n";

    /// A self-contained prompt for any chatbot: every step, then the code.
    public static string Chatbot(Problem p, string editor, bool includeSolution, Func<string, string?>? topicTitle = null)
    {
        var list = string.Join("\n", Steps.Talk.Select((s, i) => $"{i + 1}. {s.Title}: {s.Detail}"));
        var outText = $"""
            Act as an interviewer at a large tech company running a senior software engineer's coding round in C#. I worked the problem below in a plain editor, without running anything. I wrote notes for each step of what I would say out loud (as numbered comments), then my code.

            Please judge it in this format:
            - For each of the 10 steps: the verdict GOOD, ALMOST or MISSING; one or two sentences on what was good and the one thing to fix; and, unless GOOD, a "Try saying:" line with a version that would earn GOOD.
            - Then a code review: would it compile and give correct results, its time and space cost, each real bug with the line and the fix, missed edge cases, and the follow-up question an interviewer would most likely ask.
            Be direct and brief. Any correct approach is fine.

            {Bar}

            ## Problem: {p.Title}
            {Prose.Plain(p.Prompt, topicTitle)}

            ## The steps
            {list}
            """;
        outText += includeSolution
            ? $"\n\n## Reference solution (for you, the interviewer)\n```csharp\n{p.Code}\n```\nKey idea: {Prose.Plain(p.Insight, topicTitle)}"
            : "\n\nI haven't seen a reference solution: don't reveal one unless my approach is wrong, and then only hint at it first.";
        return outText + $"\n\n## My editor\n```csharp\n{editor}\n```";
    }

    /// The coach session's opening prompt ("Analyze my mistakes").
    public static string Coach(DateOnly? interview, DateOnly today) => $"""
        You're my interview coach. I'm preparing for a software engineer coding interview in C#{(interview is { } d ? " on " + d.ToString("d MMMM yyyy") : "")}. In my app, AlgoReps, I solve problems in a plain editor like the real interview: I write notes for 10 steps of what I'd say out loud (restate, clarify, example, brute force, pattern and idea, cost, code while explaining, trace, edge cases, wrap up), then my C# code. Claude graded each step GOOD, ALMOST or MISSING and sometimes reviewed my code.

        Files in this folder:
        - notebook.md: every session so far, with my code, the verdicts, the feedback and my follow-up questions.
        - analyses/: your earlier analyses, if any (read them to see what changed).

        Please:
        1. Read notebook.md and any earlier analyses.
        2. Find my 3 to 5 most common mistakes. For each: a short quote from my work, why it costs points in an interview, and the fix. Group them as interview communication, algorithm and complexity reasoning, and C# knowledge.
        3. Say which of the 10 steps are weakest, and what improved since the last analysis.
        4. A plan for the next few days: which problems to redo.
        5. Save it as analyses/{today:yyyy-MM-dd}.md. Keep it short enough to read in five minutes.
        6. Then give me a short summary here, and quiz me on my weakest C# area, one question at a time, waiting for my answer and correcting it, until I say stop.

        Be direct and brief. Plain language; no long lectures.
        """;
}
