using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Services;

/// <summary>/coupons (bakiye + kuponlar), POST /coupons {code}, /coupons/movements.</summary>
public static class CouponEndpoints
{
    public static void MapCouponEndpoints(this RouteGroupBuilder api)
    {
        var g = api.MapGroup("/coupons").WithTags("Coupons");

        g.MapGet("", async (AppDb db, CurrentUser me) =>
        {
            var userId = me.Require();
            var items = await db.Coupons.Where(c => c.UserId == userId).OrderByDescending(c => c.CreatedAt).ToListAsync();
            return Ok.Data(new { balance = Balance(items), items = items.Select(Dto) });
        }).RequireMember();

        g.MapPost("", async (CouponRedeemRequest req, AppDb db, CurrentUser me) =>
        {
            var userId = me.Require();
            var code = (req.Code ?? "").Trim().ToUpperInvariant();
            if (code.Length == 0) throw ApiException.Validation("Kupon kodu gerekli", new FieldError("code", "required"));
            var t = await db.CouponTemplates.FindAsync(code) ?? throw ApiException.NotFound("Kupon kodu");
            if (t.ExpiresAt is { } exp && exp < ServiceClock.UtcNow) throw ApiException.Conflict("Bu kuponun süresi dolmuş");
            if (await db.Coupons.AnyAsync(c => c.UserId == userId && c.Code == code)) throw ApiException.Conflict("Bu kupon zaten eklenmiş");

            var c = new Coupon { UserId = userId, Title = t.Title, Kind = t.Kind, Value = t.Value, Source = "Kampanya", Code = code, ExpiresAt = t.ExpiresAt };
            db.Coupons.Add(c);
            db.CouponMovements.Add(new CouponMovement { UserId = userId, Title = $"Kupon eklendi · {code}", Kind = t.Kind, Value = t.Value });
            await db.SaveChangesAsync();
            return Ok.Data(Dto(c), message: "Kupon eklendi");
        }).RequireMember();

        g.MapGet("/movements", async (AppDb db, CurrentUser me) =>
        {
            var userId = me.Require();
            var list = await db.CouponMovements.Where(m => m.UserId == userId).OrderByDescending(m => m.Date).ToListAsync();
            return Ok.Data(list.Select(m => new { m.Id, m.Title, date = ServiceClock.Utc(m.Date), m.Kind, m.Value }));
        }).RequireMember();
    }

    /// <summary>Kullanılmamış, süresi geçmemiş tutar kuponlarının toplamı.</summary>
    public static decimal Balance(IEnumerable<Coupon> items)
    {
        var now = ServiceClock.UtcNow;
        return items.Where(c => !c.Used && c.Kind == "amount" && (c.ExpiresAt is null || c.ExpiresAt > now)).Sum(c => c.Value);
    }

    public static async Task<decimal> BalanceAsync(AppDb db, string userId) =>
        Balance(await db.Coupons.Where(c => c.UserId == userId && !c.Used && c.Kind == "amount").ToListAsync());

    /// <summary>Bakiyeden tutar düşer: en eski kupondan başlar, kısmi kullanımda kupon değeri azalır.</summary>
    public static async Task ConsumeAsync(AppDb db, string userId, decimal amount, string title)
    {
        var now = ServiceClock.UtcNow;
        var coupons = await db.Coupons.Where(c => c.UserId == userId && !c.Used && c.Kind == "amount").OrderBy(c => c.CreatedAt).ToListAsync();
        var left = amount;
        foreach (var c in coupons.Where(c => c.ExpiresAt is null || c.ExpiresAt > now))
        {
            if (left <= 0) break;
            var take = Math.Min(c.Value, left);
            c.Value -= take;
            left -= take;
            if (c.Value <= 0) { c.Used = true; c.UsedAt = now; }
        }
        db.CouponMovements.Add(new CouponMovement { UserId = userId, Title = title, Kind = "amount", Value = -(amount - left) });
    }

    private static object Dto(Coupon c) => new
    {
        c.Id, c.Title, c.Kind, c.Value, c.Source, c.Code, expiresAt = ServiceClock.Utc(c.ExpiresAt), c.Used, usedAt = ServiceClock.Utc(c.UsedAt),
    };
}
