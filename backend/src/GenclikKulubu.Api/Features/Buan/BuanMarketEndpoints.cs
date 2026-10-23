using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Buan;

/// <summary>/buan/rewards (?cat=&affordable=), /rewards/{id}, /rewards/{id}/redeem (Idempotency-Key)</summary>
public static class BuanMarketEndpoints
{
    public static void MapBuanMarketEndpoints(this RouteGroupBuilder g)
    {
        g.MapGet("/rewards", async (AppDb db, CurrentUser me, BuanLedger ledger, string? cat, bool? affordable) =>
        {
            var uid = me.Require();
            var q = db.Rewards.AsQueryable();
            if (!string.IsNullOrEmpty(cat)) q = q.Where(r => r.CategoryId == cat);
            if (affordable == true) { var balance = (await ledger.OpenWallet(uid)).Balance; q = q.Where(r => r.Price <= balance); }
            var cats = await db.RewardCategories.OrderBy(c => c.Order).ToListAsync();
            var items = await q.OrderBy(r => r.Order).ToListAsync();
            return Ok.Data(new
            {
                categories = cats.Select(c => new { c.Id, c.Label }),
                items = items.Select(r => View(r, cats)),
            });
        }).RequireMember();

        g.MapGet("/rewards/{id}", async (string id, AppDb db) =>
        {
            var r = await db.Rewards.FindAsync(id) ?? throw ApiException.NotFound("Ödül");
            return Ok.Data(View(r, await db.RewardCategories.ToListAsync()));
        }).RequireMember();

        // Kurallar: bakiye ≥ fiyat, stok, kişi başı limit (dönem), "ilk N" → 409. Düşüm ledger üzerinden; aynı Idempotency-Key → aynı kod.
        g.MapPost("/rewards/{id}/redeem", async (string id, AppDb db, CurrentUser me, BuanLedger ledger, HttpRequest http) =>
        {
            var uid = me.Require();
            return await BuanIdem.Run(db, http, uid, async () =>
            {
                var r = await db.Rewards.FindAsync(id) ?? throw ApiException.NotFound("Ödül");
                var wallet = await ledger.OpenWallet(uid);
                if (wallet.Balance < r.Price) throw ApiException.Conflict($"Yetersiz BUAN: {r.Price - wallet.Balance:N0} BUAN daha gerekli".Replace(',', '.'));
                if (r.Stock is <= 0) throw ApiException.Conflict("Bu ödülün stoğu tükendi");
                if (r.FirstN is not null && r.FirstNLeft is <= 0) throw ApiException.Conflict($"İlk {r.FirstN} kişi kontenjanı doldu");
                if (r.PerPersonLimit is { } limit)
                {
                    var from = PeriodStart(r.PerPersonPeriod);
                    var used = await db.Redemptions.CountAsync(x => x.UserId == uid && x.RewardId == id && x.CreatedAt >= from);
                    if (used >= limit) throw ApiException.Conflict(PeriodLabel(r.PerPersonPeriod, limit));
                }
                var redemption = new Redemption { UserId = uid, RewardId = id, Code = $"{r.CodePrefix}-{Code(4)}", ExpiresAt = Tr.EndOfDayUtc(Tr.Today.AddDays(r.ValidDays)) };
                var balance = await ledger.Debit(uid, r.Price, r.Title, $"redeem:{redemption.Id}");
                if (r.Stock is { } s) r.Stock = s - 1;
                if (r.FirstNLeft is { } n) r.FirstNLeft = n - 1;
                db.Redemptions.Add(redemption);
                await db.SaveChangesAsync();
                return (new { redemption.Code, info = r.RedeemInfo, balance, redemption.ExpiresAt }, "Takas tamamlandı");
            });
        }).RequireMember();
    }

    private static object View(Reward r, List<RewardCategory> cats) => new
    {
        r.Id, r.CategoryId, categoryLabel = cats.FirstOrDefault(c => c.Id == r.CategoryId)?.Label ?? "", r.Title, r.Price, r.Tile, r.Icon,
        r.Description, r.Rules, r.RedeemInfo, r.Stock, r.PerPersonLimit, r.PerPersonPeriod, r.FirstN, r.FirstNLeft, r.Tag, r.Featured, r.LimitNote,
    };

    private static DateTime PeriodStart(string period) => period switch
    {
        "day" => Tr.StartOfDayUtc(Tr.Today),
        "week" => Tr.StartOfDayUtc(Tr.WeekStart(Tr.Today)),
        "month" => Tr.StartOfDayUtc(Tr.MonthStart(Tr.Today)),
        _ => DateTime.MinValue,
    };

    private static string PeriodLabel(string period, int limit) => period switch
    {
        "day" => $"Bu ödülü günde en fazla {limit} kez alabilirsin",
        "week" => $"Bu ödülü haftada en fazla {limit} kez alabilirsin",
        "month" => $"Bu ödülü ayda en fazla {limit} kez alabilirsin",
        _ => $"Bu ödülü en fazla {limit} kez alabilirsin",
    };

    /// <summary>Karıştırılabilir karakterler (0/O, 1/I) hariç kod.</summary>
    private static string Code(int len)
    {
        const string alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
        return new string(Enumerable.Range(0, len).Select(_ => alphabet[System.Security.Cryptography.RandomNumberGenerator.GetInt32(alphabet.Length)]).ToArray());
    }
}
