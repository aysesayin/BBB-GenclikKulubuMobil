using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Opportunities;

/// <summary>/opportunities/* — liste, kategoriler, detay, yakala, favori, cüzdan, değerlendirme. Şekiller `opportunity_service.dart` ile birebir.</summary>
public static class OpportunityEndpoints
{
    private const int EndingSoonDays = 5; // TODO(varsayım): "Bitmek üzere" = son 5 gün (mobil ile aynı)

    public static void MapOpportunityEndpoints(this RouteGroupBuilder api)
    {
        var g = api.MapGroup("/opportunities").WithTags("Opportunities");

        // ?cat=&filter=nearby|new|ending|favs&page=&pageSize=&lat=&lng=
        g.MapGet("", async (string? cat, string? filter, double? lat, double? lng, [AsParameters] Paging paging, AppDb db, CurrentUser me) =>
        {
            var now = DateTime.UtcNow;
            var q = db.Opportunities.Where(o => o.IsActive && o.ValidFrom <= now && o.ValidTo >= now);
            if (!string.IsNullOrWhiteSpace(cat)) q = q.Where(o => o.CategoryId == cat);
            switch (filter)
            {
                case "new": q = q.Where(o => o.IsNew); break;
                case "ending": var limit = now.Date.AddDays(EndingSoonDays + 1); q = q.Where(o => o.ValidTo < limit); break;
                case "favs":
                    if (me.Id is null) return Ok.Data(new { items = Array.Empty<OpportunityListDto>() }, paging.Meta(0));
                    q = q.Where(o => db.OpportunityFavorites.Any(f => f.UserId == me.Id && f.OpportunityId == o.Id));
                    break;
            }

            var total = await q.CountAsync();
            List<Opportunity> page;
            if (filter == "nearby")
            {
                // Mesafe veritabanında hesaplanmaz: filtrelenmiş küme belleğe alınıp ilk şubeye uzaklığa göre sıralanır.
                page = (await q.ToListAsync())
                    .OrderBy(o => OpportunityService.DistanceMeters(o, lat, lng) ?? int.MaxValue).ThenBy(o => o.SortOrder).ThenBy(o => o.Id)
                    .Skip(paging.Skip).Take(paging.Take).ToList();
            }
            else
            {
                var ordered = filter == "ending" ? q.OrderBy(o => o.ValidTo).ThenBy(o => o.SortOrder) : q.OrderBy(o => o.SortOrder).ThenBy(o => o.ValidTo);
                page = await ordered.ThenBy(o => o.Id).Skip(paging.Skip).Take(paging.Take).ToListAsync();
            }

            var favs = me.Id is null ? [] : await db.OpportunityFavorites.Where(f => f.UserId == me.Id).Select(f => f.OpportunityId).ToHashSetAsync();
            var items = page.Select(o => OpportunityService.ToListDto(o, favs.Contains(o.Id), lat, lng)).ToList();
            return Ok.Data(new { items }, paging.Meta(total));
        }).OptionalMember();

        g.MapGet("/categories", async (AppDb db) =>
            Ok.Data(await db.OpportunityCategories.OrderBy(c => c.UsageRank).ThenBy(c => c.Id)
                .Select(c => new { c.Id, c.Label, c.Icon, c.Tone, c.UsageRank }).ToListAsync()));

        // ?status=active|used|expired — cüzdan; tüm durumlar tek çağrıda (sayaçlar için).
        g.MapGet("/mine", async (string? status, AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            var now = DateTime.UtcNow;
            var rows = await db.OpportunityClaims.Where(c => c.UserId == uid)
                .Join(db.Opportunities, c => c.OpportunityId, o => o.Id, (c, o) => new { c, o })
                .OrderByDescending(x => x.c.ClaimedAt).ThenBy(x => x.c.Id).ToListAsync();
            var items = rows.Select(x => OpportunityService.ToWalletItem(x.c, x.o, now))
                .Where(w => string.IsNullOrWhiteSpace(status) || w.Status == status)
                .OrderBy(w => w.Status == ClaimState.Active ? 0 : w.Status == ClaimState.Used ? 1 : 2)
                .ThenBy(w => w.Status == ClaimState.Active ? w.ExpiresAt : null).ThenByDescending(w => w.UsedAt ?? w.ExpiresAt).ToList();
            return Ok.Data(new { items });
        }).RequireMember();

        g.MapGet("/{id}", async (string id, double? lat, double? lng, AppDb db, CurrentUser me) =>
        {
            var o = await db.Opportunities.FindAsync(id) ?? throw ApiException.NotFound("Fırsat");
            var cat = await db.OpportunityCategories.FindAsync(o.CategoryId);
            var user = me.Id is null ? null : await db.Users.FindAsync(me.Id);
            var fav = user is not null && await db.OpportunityFavorites.AnyAsync(f => f.UserId == user.Id && f.OpportunityId == id);
            var now = DateTime.UtcNow;
            var claimed = user is not null && await db.OpportunityClaims.AnyAsync(c => c.UserId == user.Id && c.OpportunityId == id && c.Status == ClaimState.Active && c.ExpiresAt >= now);
            return Ok.Data(OpportunityService.ToDetailDto(o, cat?.Label ?? "", fav, claimed, user, lat, lng));
        }).OptionalMember();

        g.MapPost("/{id}/claim", async (string id, HttpContext ctx, AppDb db, CurrentUser me) =>
        {
            var user = await db.Users.FindAsync(me.Require()) ?? throw ApiException.Unauthorized();
            var o = await db.Opportunities.FindAsync(id) ?? throw ApiException.NotFound("Fırsat");
            var key = ctx.Request.Headers["Idempotency-Key"].FirstOrDefault();
            return Ok.Data(await OpportunityService.ClaimAsync(db, o, user, key), message: "Fırsat senin!");
        }).RequireMember();

        g.MapPost("/{id}/favorite", async (string id, FavoriteRequest req, AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            if (!await db.Opportunities.AnyAsync(o => o.Id == id)) throw ApiException.NotFound("Fırsat");
            var existing = await db.OpportunityFavorites.FindAsync(uid, id);
            if (req.IsFavorite && existing is null) db.OpportunityFavorites.Add(new OpportunityFavorite { UserId = uid, OpportunityId = id });
            else if (!req.IsFavorite && existing is not null) db.OpportunityFavorites.Remove(existing);
            await db.SaveChangesAsync();
            return Ok.Data(new { ok = true, isFavorite = req.IsFavorite });
        }).RequireMember();

        g.MapPost("/{id}/rating", async (string id, RatingRequest req, AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            var o = await db.Opportunities.FindAsync(id) ?? throw ApiException.NotFound("Fırsat");
            return Ok.Data(await OpportunityService.RateAsync(db, o, uid, req), message: "Teşekkürler! Değerlendirmen alındı.");
        }).RequireMember();
    }
}
