using GenclikKulubu.Api.Data;
using GenclikKulubu.Api.Features.Buan;
using GenclikKulubu.Api.Features.Content;
using GenclikKulubu.Api.Features.Opportunities;
using GenclikKulubu.Api.Features.Services;
using GenclikKulubu.Api.Features.Users;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Integration;

/// <summary>
/// Modüller arası kancalar tek yerde bağlanır; modüller birbirini doğrudan referans almaz.
/// BUAN cüzdanı kaynak-of-truth: fırsat/puanlama ödülleri, ana sayfa cüzdanı ve profil seviyesi buradan beslenir.
/// </summary>
public static class ModuleWiring
{
    public static IServiceCollection AddModuleWiring(this IServiceCollection services)
    {
        services.AddScoped<IUserStatsProvider, BuanStatsProvider>();

        // Fırsat yakalama / puanlama → BUAN yükle (refId ile tekrarsız).
        OpportunityHooks.OnClaimed.Add((db, uid, pts, reason) => BuanApi.Credit(db, uid, pts, reason, $"opp-claim:{uid}:{reason}"));
        OpportunityHooks.OnRated.Add((db, uid, pts, reason) => BuanApi.Credit(db, uid, pts, reason, $"opp-rate:{uid}:{reason}"));

        // Ana sayfa cüzdan kartı → gerçek bakiye ve seri.
        ContentHooks.BalanceProvider = async (db, uid) =>
        {
            var w = await db.Wallets.AsNoTracking().FirstOrDefaultAsync(x => x.UserId == uid);
            if (w is null) return null;
            var streak = await new BuanLedger(db).StreakLength(uid, Tr.Today);
            return new HomeWalletDto(w.Balance, streak);
        };

        // Sepet ödemesinde onaylı indirim oranı (Users modülü).
        MemberDiscountProvider.RateOf = async (db, uid, discountId) =>
        {
            var d = await db.UserDiscounts.AsNoTracking()
                .FirstOrDefaultAsync(x => x.UserId == uid && x.Id == discountId && x.Status == "approved");
            return d?.Rate ?? 0;
        };
        return services;
    }
}

/// <summary>Profil seviyesi/bakiye/sayaçlar: BUAN cüzdanı + gerçek tablolar; eksikler seed anlık görüntüsünden.</summary>
public sealed class BuanStatsProvider(AppDb db) : IUserStatsProvider
{
    private readonly SnapshotUserStatsProvider _snapshot = new(db);

    public async Task<UserLevelInfo> LevelAsync(string userId, CancellationToken ct = default)
    {
        var w = await db.Wallets.AsNoTracking().FirstOrDefaultAsync(x => x.UserId == userId, ct);
        if (w is null) return await _snapshot.LevelAsync(userId, ct);
        var ledger = new BuanLedger(db);
        dynamic lv = await BuanWalletEndpoints.Level(ledger, w.LifetimeEarned);
        var streak = await ledger.StreakLength(userId, Tr.Today);
        return new UserLevelInfo((int)lv.level, (string)lv.name, w.Balance, streak);
    }

    public async Task<UserStatsInfo> StatsAsync(string userId, CancellationToken ct = default)
    {
        var s = await _snapshot.StatsAsync(userId, ct);
        var w = await db.Wallets.AsNoTracking().FirstOrDefaultAsync(x => x.UserId == userId, ct);
        var claims = await db.OpportunityClaims.CountAsync(c => c.UserId == userId, ct);
        var badges = await db.UserBadges.CountAsync(b => b.UserId == userId && b.EarnedAt != null, ct);
        var pendingPayments = await db.ServiceApplications.CountAsync(a => a.UserId == userId && a.Status == "pendingPayment", ct);
        var answered = db.SurveyAnswers.Where(a => a.UserId == userId).Select(a => a.SurveyId);
        // Anket tablosu boşsa (taslak modül) seed sayacı korunur.
        var openSurveys = await db.Surveys.AnyAsync(ct) ? await db.Surveys.CountAsync(x => x.Active && !answered.Contains(x.Id), ct) : s.OpenSurveys;
        return s with
        {
            TotalBuanEarned = w?.LifetimeEarned ?? s.TotalBuanEarned,
            OpportunitiesUsed = Math.Max(claims, s.OpportunitiesUsed),
            BadgeCount = Math.Max(badges, s.BadgeCount),
            PendingPayments = pendingPayments,
            OpenSurveys = openSurveys,
        };
    }

    // TODO(varsayım): districtRank seed anlık görüntüsünden gelir; lig tablosu ilçe bazında tam dolunca
    // haftalık LeaderboardEntry üzerinden hesaplanacak (demo seed'inde ilçe örneklemi küçük).
}
