using System.Globalization;

namespace AlgoReps.Core;

/// `grind.json`: blocks of related topics, each with hand-picked problems first.
public sealed record GrindBlocks(int PerDay, int DaysWithoutDate, IReadOnlyList<GrindBlock> Blocks);

public sealed record GrindBlock(string Title, IReadOnlyList<string> Topics, IReadOnlyList<string> Picks);

/// One day of the Grind list.
public sealed record GrindDay(DateOnly Date, string Title, IReadOnlyList<string> Problems)
{
    /// "Wed 2 Dec"
    public string Label => Date.ToString("ddd d MMM", CultureInfo.CurrentCulture);

    /// Today's entry; before the first day it is the first, after the last it is the last.
    public static GrindDay? Today(IReadOnlyList<GrindDay> days, DateOnly today) =>
        days.LastOrDefault(d => d.Date <= today) ?? days.FirstOrDefault();
}

/// Spreads the problems over the days from the plan's start to the day before the interview.
/// The same rules as the iOS and Mac app (Models/Grind.swift).
public static class GrindPlan
{
    /// Practice days: from `start` up to, not including, the interview day; at least one.
    public static int DayCount(DateOnly start, DateOnly? interview, GrindBlocks blocks) =>
        interview is { } day ? Math.Max(1, day.DayNumber - start.DayNumber) : blocks.DaysWithoutDate;

    /// Each block's problems in the order they are chosen: its picks, then the rest of its
    /// topics' problems, one topic at a time in turn. A problem appears in one block only.
    public static List<List<string>> Pools(GrindBlocks blocks, Func<string, IReadOnlyList<string>> problemsByTopic)
    {
        var used = new HashSet<string>(blocks.Blocks.SelectMany(b => b.Picks));
        var pools = new List<List<string>>();
        foreach (var block in blocks.Blocks)
        {
            var pool = block.Picks.Where(p => p.Length > 0).ToList();
            var lists = block.Topics.Select(t => new Queue<string>(problemsByTopic(t).Where(id => !used.Contains(id)))).ToList();
            var i = 0;
            while (lists.Any(l => l.Count > 0))
            {
                if (lists[i].Count > 0)
                {
                    var id = lists[i].Dequeue();
                    if (used.Add(id)) pool.Add(id);
                }
                i = (i + 1) % lists.Count;
            }
            pools.Add(pool);
        }
        return pools;
    }

    /// About `PerDay` problems a day, taken from every block in turn so each gets covered
    /// however short the time; then kept in block order and cut into days.
    public static List<GrindDay> Days(GrindBlocks blocks, DateOnly start, DateOnly? interview,
                                      Func<string, IReadOnlyList<string>> problemsByTopic)
    {
        var count = DayCount(start, interview, blocks);
        var pools = Pools(blocks, problemsByTopic);
        var total = Math.Min(count * blocks.PerDay, pools.Sum(p => p.Count));
        if (total <= 0) return [];

        var take = new int[pools.Count];
        var chosen = 0;
        while (chosen < total)
        {
            for (var b = 0; b < pools.Count && chosen < total; b++)
            {
                if (take[b] < pools[b].Count) { take[b]++; chosen++; }
            }
        }
        var ordered = pools.SelectMany((pool, b) => pool.Take(take[b]).Select(id => (Id: id, Block: b))).ToList();

        // Days whose sizes differ by at most one; with more days than problems, the extra
        // days are left out.
        var dayTotal = Math.Min(count, ordered.Count);
        var days = new List<GrindDay>();
        var at = 0;
        for (var d = 0; d < dayTotal; d++)
        {
            var size = ordered.Count / dayTotal + (d < ordered.Count % dayTotal ? 1 : 0);
            var slice = ordered.GetRange(at, size);
            at += size;
            var titles = slice.Select(x => blocks.Blocks[x.Block].Title).Distinct().ToList();
            var title = titles.Count > 2 ? titles[0] + " and more" : string.Join("; ", titles);
            days.Add(new GrindDay(start.AddDays(d), title, slice.Select(x => x.Id).ToList()));
        }
        return days;
    }
}
