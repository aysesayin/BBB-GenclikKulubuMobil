using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Buan;

/// <summary>/buan/wallet, /level, /streak, /transactions</summary>
public static class BuanWalletEndpoints
{
    public static void MapBuanWalletEndpoints(this RouteGroupBuilder g)
    {
        g.MapGet("/wallet", async (AppDb db, CurrentUser me, BuanLedger ledger) =>
        {
            var w = await ledger.OpenWallet(me.Require());
            await db.SaveChangesAsync();
            return Ok.Data(new { w.Balance, w.Pending });
        }).RequireMember();

        g.MapGet("/level", async (AppDb db, CurrentUser me, BuanLedger ledger) =>
        {
            var w = await ledger.OpenWallet(me.Require());
            return Ok.Data(await Level(ledger, w.LifetimeEarned));
        }).RequireMember();

        g.MapGet("/streak", async (AppDb db, CurrentUser me, BuanLedger ledger) =>
        {
            var uid = me.Require();
            var today = Tr.Today;
            var weekStart = Tr.WeekStart(today);
            var done = (await db.StreakDays.Where(s => s.UserId == uid && s.Date >= weekStart).Select(s => s.Date).ToListAsync()).ToHashSet();
            return Ok.Data(new
            {
                days = await ledger.StreakLength(uid, today),
                bonusDay = await ledger.Rule("streak.bonusDay", 10),
                bonusAmount = await ledger.Rule("streak.bonusAmount", 500),
                week = Enumerable.Range(0, 7).Select(i => weekStart.AddDays(i)).Select(d => new { date = Tr.StartOfDayUtc(d), done = done.Contains(d), today = d == today }),
            });
        }).RequireMember();

        // ?type=all|earn|spend&cursor= — imleç: son öğenin "ticks|id" değeri. Özet: içinde bulunulan ay (TR).
        g.MapGet("/transactions", async (AppDb db, CurrentUser me, string? type, string? cursor, int? pageSize) =>
        {
            var uid = me.Require();
            var take = Math.Clamp(pageSize ?? 20, 1, 100);
            var q = db.BuanTransactions.Where(t => t.UserId == uid);
            q = type switch { "earn" => q.Where(t => t.Amount > 0), "spend" => q.Where(t => t.Amount < 0), _ => q };
            if (cursor is not null && Cursor.TryParse(cursor, out var at, out var id))
                q = q.Where(t => t.CreatedAt < at || (t.CreatedAt == at && string.Compare(t.Id, id) < 0));
            var items = await q.OrderByDescending(t => t.CreatedAt).ThenByDescending(t => t.Id).Take(take + 1).ToListAsync();
            var next = items.Count > take ? Cursor.Make(items[take - 1]) : null;
            items = items.Take(take).ToList();

            var monthStart = Tr.MonthStart(Tr.Today);
            var from = Tr.StartOfDayUtc(monthStart);
            var month = await db.BuanTransactions.Where(t => t.UserId == uid && t.CreatedAt >= from).Select(t => t.Amount).ToListAsync();
            return Ok.Data(new
            {
                items = items.Select(t => new { t.Id, t.Title, t.Amount, t.CreatedAt }),
                nextCursor = next,
                summary = new { month = Tr.StartOfDayUtc(monthStart), earned = month.Where(a => a > 0).Sum(), spent = -month.Where(a => a < 0).Sum() },
            });
        }).RequireMember();
    }

    /// <summary>Seviye: "levels" kuralı "Ad:eşik,…" — ömür boyu kazanılan puana göre.</summary>
    public static async Task<object> Level(BuanLedger ledger, int lifetime)
    {
        var tiers = (await ledger.RuleText("levels", "Çaylak:0,Gezgin:5000,Kâşif:12000,Efsane:32000,Bursa Elçisi:60000"))
            .Split(',').Select(x => x.Split(':')).Select(x => (name: x[0], min: int.Parse(x[1]))).ToList();
        var idx = tiers.FindLastIndex(t => t.min <= lifetime);
        if (idx < 0) idx = 0;
        var next = idx + 1 < tiers.Count ? tiers[idx + 1] : ((string name, int min)?)null;
        var span = next is { } n ? n.min - tiers[idx].min : 1;
        return new
        {
            level = idx + 1,
            name = tiers[idx].name,
            nextName = next?.name,
            pointsToNext = next is { } nn ? Math.Max(0, nn.min - lifetime) : 0,
            progress = next is null ? 1.0 : Math.Round(Math.Clamp((lifetime - tiers[idx].min) / (double)span, 0, 1), 2),
            tiers = tiers.Select(t => t.name),
        };
    }

    private static class Cursor
    {
        public static string Make(BuanTransaction t) => Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes($"{t.CreatedAt.Ticks}|{t.Id}"));
        public static bool TryParse(string s, out DateTime at, out string id)
        {
            at = default; id = "";
            try
            {
                var parts = System.Text.Encoding.UTF8.GetString(Convert.FromBase64String(s)).Split('|', 2);
                if (parts.Length != 2 || !long.TryParse(parts[0], out var ticks)) return false;
                at = new DateTime(ticks, DateTimeKind.Utc); id = parts[1];
                return true;
            }
            catch { return false; }
        }
    }
}
