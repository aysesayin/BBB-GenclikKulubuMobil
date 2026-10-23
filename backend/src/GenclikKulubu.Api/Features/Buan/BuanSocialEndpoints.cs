using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Buan;

/// <summary>/buan/leaderboard (?scope=global|district|friends&district=), /leaderboard/me, /badges, /referral</summary>
public static class BuanSocialEndpoints
{
    public static void MapBuanSocialEndpoints(this RouteGroupBuilder g)
    {
        g.MapGet("/leaderboard", async (AppDb db, CurrentUser me, BuanLedger ledger, string? scope, string? district) =>
        {
            var l = await League(db, ledger, me.Require(), scope ?? "global", district);
            return Ok.Data(new { l.scope, l.tierName, l.promoteTo, l.relegateTo, l.promoteCount, l.relegateCount, l.seasonEndsAt, l.entries, l.me, l.pointsToPromotion, l.districtId, l.districts });
        }).RequireMember();

        g.MapGet("/leaderboard/me", async (AppDb db, CurrentUser me, BuanLedger ledger) =>
        {
            var l = await League(db, ledger, me.Require(), "global", null);
            return Ok.Data(new { l.tierName, l.promoteTo, l.relegateTo, l.seasonEndsAt, l.me, l.pointsToPromotion, l.districtId });
        }).RequireMember();

        g.MapGet("/badges", async (AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            var mine = await db.UserBadges.Where(b => b.UserId == uid).ToListAsync();
            var defs = await db.Badges.OrderBy(b => b.Order).ToListAsync();
            return Ok.Data(defs.Select(b =>
            {
                var ub = mine.FirstOrDefault(x => x.BadgeId == b.Id);
                var earned = ub?.EarnedAt is not null;
                return new { b.Id, b.Title, b.Icon, b.Tile, earned, description = earned ? b.Description : "", condition = earned ? "" : ub?.Progress ?? b.Condition, earnedAt = ub?.EarnedAt };
            }));
        }).RequireMember();

        g.MapGet("/referral", async (AppDb db, CurrentUser me, BuanLedger ledger) =>
        {
            var uid = me.Require();
            var user = await db.Users.FindAsync(uid) ?? throw ApiException.Unauthorized();
            if (user.ReferralCode is null) { user.ReferralCode = $"GK-{Crypto.Code(4)}"; await db.SaveChangesAsync(); }
            var weekFrom = Tr.StartOfDayUtc(Tr.WeekStart(Tr.Today));
            var invitees = await db.Invitees.Where(i => i.InviterUserId == uid).OrderBy(i => i.CreatedAt).ToListAsync();
            return Ok.Data(new
            {
                code = user.ReferralCode,
                link = await ledger.RuleText("referral.linkBase", "https://genclik.bursa.bel.tr/davet/") + user.ReferralCode,
                inviterReward = await ledger.Rule("referral.inviterReward", 2000),
                inviteeReward = await ledger.Rule("referral.inviteeReward", 500),
                weeklyLimit = await ledger.Rule("referral.weeklyLimit", 1),
                weeklyUsed = invitees.Count(i => i.RewardedAt >= weekFrom),
                nextResetAt = Tr.NextMondayUtc(),
                invitees = invitees.Select(i => new { i.Id, i.Name, i.Initials, i.Status, i.Reward }),
            });
        }).RequireMember();
    }

    private static async Task<(string scope, string tierName, string promoteTo, string relegateTo, int promoteCount, int relegateCount, DateTime seasonEndsAt,
        IEnumerable<object> entries, object? me, int? pointsToPromotion, string? districtId, IEnumerable<object> districts)>
        League(AppDb db, BuanLedger ledger, string uid, string scope, string? district)
    {
        var user = await db.Users.FindAsync(uid) ?? throw ApiException.Unauthorized();
        var weekStart = Tr.WeekStart(Tr.Today);
        // Bu hafta için satır yoksa son dolu hafta gösterilir. TODO(varsayım): haftalık lig kapanışı/terfi panel-işi ile yapılır.
        var latest = await db.LeaderboardEntries.Where(e => e.WeekStart <= weekStart).OrderByDescending(e => e.WeekStart).Select(e => e.WeekStart).FirstOrDefaultAsync();
        var rows = await db.LeaderboardEntries.Where(e => e.WeekStart == latest).ToListAsync();

        var mine = rows.FirstOrDefault(e => e.UserId == uid);
        var myDistrict = user.DistrictId is null ? null : user.DistrictId.StartsWith("dst-") ? user.DistrictId : "dst-" + user.DistrictId;
        if (mine is null)
        {
            var from = Tr.StartOfDayUtc(weekStart);
            var pts = await db.BuanTransactions.Where(t => t.UserId == uid && t.Amount > 0 && t.CreatedAt >= from).SumAsync(t => t.Amount);
            mine = new LeaderboardEntry { UserId = uid, Name = Tr.MaskName(user.FirstName, user.LastName), Initials = user.Initials, Points = pts, DistrictId = myDistrict };
            rows.Add(mine);
        }
        var districtId = scope == "district" ? district ?? mine.DistrictId ?? myDistrict : mine.DistrictId ?? myDistrict;
        var filtered = scope switch
        {
            "district" => rows.Where(e => e.DistrictId == districtId),
            "friends" => rows.Where(e => e.IsFriend || e.UserId == uid),
            _ => rows,
        };
        var ranked = filtered.OrderByDescending(e => e.Points).ThenBy(e => e.Name).Select((e, i) => (e, rank: i + 1)).ToList();
        var promoteCount = await ledger.Rule("league.promoteCount", 10);
        var myRank = ranked.First(x => x.e.UserId == uid).rank;
        var threshold = ranked.Count >= promoteCount ? ranked[promoteCount - 1].e.Points : 0;
        object View(LeaderboardEntry e, int rank) => new { rank, e.UserId, e.Name, e.Initials, e.Points, isMe = e.UserId == uid, e.IsFriend, e.DistrictId };
        return (
            scope, await ledger.RuleText("league.tierName", "Gümüş"), await ledger.RuleText("league.promoteTo", "Altın"), await ledger.RuleText("league.relegateTo", "Bronz"),
            promoteCount, await ledger.Rule("league.relegateCount", 3), Tr.EndOfDayUtc(weekStart.AddDays(6)),
            ranked.Select(x => View(x.e, x.rank)).ToList(), View(mine, myRank),
            myRank <= promoteCount ? 0 : Math.Max(0, threshold - mine.Points), districtId,
            (await db.Districts.OrderBy(d => d.Order).ToListAsync()).Select(d => (object)new { d.Id, d.Name }).ToList());
    }
}
