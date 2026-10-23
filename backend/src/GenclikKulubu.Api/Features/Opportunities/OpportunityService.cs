using System.Globalization;
using System.Security.Cryptography;
using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using GenclikKulubu.Api.Features.Users;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Opportunities;

/// <summary>Fırsat iş kuralları: eşleme, mesafe, yaş uygunluğu, yakalama (kod atama, stok, idempotency), değerlendirme.</summary>
public static class OpportunityService
{
    public const string RatingLabel = "Fırsat Kullan Kazan";
    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");
    private const string Alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

    public static string Alnum(int n) => new(Enumerable.Range(0, n).Select(_ => Alphabet[RandomNumberGenerator.GetInt32(Alphabet.Length)]).ToArray());

    // ---- Eşleme -------------------------------------------------------------------------------------------------

    public static OpportunityListDto ToListDto(Opportunity o, bool isFavorite, double? lat, double? lng) => Fill(new OpportunityListDto(), o, isFavorite, lat, lng);

    private static T Fill<T>(T d, Opportunity o, bool isFavorite, double? lat, double? lng) where T : OpportunityListDto
    {
        var meters = DistanceMeters(o, lat, lng);
        d.Id = o.Id; d.Title = o.Title; d.Brand = o.Brand; d.LogoText = o.LogoText; d.LogoUrl = o.LogoUrl; d.ImageUrl = o.ImageUrl;
        d.CategoryId = o.CategoryId; d.DiscountLabel = o.DiscountLabel; d.ClaimType = o.ClaimType;
        d.DistanceMeters = meters;
        d.LocationLabel = meters is { } m && (lat is not null) ? DistanceLabel(m) : o.LocationLabel;
        d.EndsAt = o.ValidTo; d.StockRemaining = o.StockLeft; d.StockTotal = o.StockTotal;
        d.IsFavorite = isFavorite; d.IsNew = o.IsNew; d.Tone = o.Tone; d.Tags = o.Tags;
        return d;
    }

    public static OpportunityDetailDto ToDetailDto(Opportunity o, string categoryName, bool isFavorite, bool isClaimed, User? me, double? lat, double? lng)
    {
        var d = Fill(new OpportunityDetailDto(), o, isFavorite, lat, lng);
        d.CategoryName = categoryName; d.BannerUrl = o.BannerUrl; d.Description = o.Description;
        d.MinAge = o.MinAge; d.MaxAge = o.MaxAge; d.BuanReward = o.BuanReward;
        d.Steps = o.Steps; d.Conditions = o.Conditions; d.Validity = o.Validity;
        d.Branch = o.FirstBranch is { } b ? new BranchDto(b.Name, b.DistanceLabel, b.Hours, b.Lat, b.Lng) : null;
        d.IneligibleReason = me is null ? null : IneligibleReason(o, me);
        d.Eligible = d.IneligibleReason is null;
        d.IsClaimed = isClaimed;
        return d;
    }

    public static ClaimResultDto ToClaimResult(OpportunityClaim c, Opportunity o) =>
        new(o.Id, c.Type, c.Code, c.Qr, c.Pin, c.ExpiresAt, c.BuanReward, o.Brand, o.LogoText, $"{o.ShortTitle} · {o.DiscountLabel}");

    public static WalletItemDto ToWalletItem(OpportunityClaim c, Opportunity o, DateTime now)
    {
        var status = c.EffectiveStatus(now);
        return new(c.Id, o.Id, o.Brand, o.LogoText, o.DiscountLabel, o.ShortTitle, o.Tone, status,
            status == ClaimState.Used ? null : c.ExpiresAt, c.UsedAt, c.BuanEarned,
            status == ClaimState.Active ? ToClaimResult(c, o) : null);
    }

    // ---- Mesafe ---------------------------------------------------------------------------------------------------

    /// <summary>Konum verilmişse ilk şubeye kuş uçuşu mesafe; verilmemişse seed'deki tahmini değer.</summary>
    public static int? DistanceMeters(Opportunity o, double? lat, double? lng)
    {
        if (lat is null || lng is null) return o.DistanceMeters;
        var b = o.Branches.FirstOrDefault(x => x.Lat is not null && x.Lng is not null);
        return b is null ? o.DistanceMeters : (int)Math.Round(Haversine(lat.Value, lng.Value, b.Lat!.Value, b.Lng!.Value));
    }

    public static string DistanceLabel(int meters) =>
        meters < 1000 ? $"{meters} m" : $"{(meters / 1000.0).ToString("0.0", Tr)} km";

    private static double Haversine(double lat1, double lng1, double lat2, double lng2)
    {
        const double r = 6_371_000;
        double Rad(double d) => d * Math.PI / 180;
        var dLat = Rad(lat2 - lat1); var dLng = Rad(lng2 - lng1);
        var a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2) + Math.Cos(Rad(lat1)) * Math.Cos(Rad(lat2)) * Math.Sin(dLng / 2) * Math.Sin(dLng / 2);
        return 2 * r * Math.Asin(Math.Sqrt(a));
    }

    // ---- Uygunluk -------------------------------------------------------------------------------------------------

    /// <summary>Yaş kuralı sunucuda: uygun değilse gerekçe metni, uygunsa null.</summary>
    public static string? IneligibleReason(Opportunity o, User me)
    {
        if (o.MinAge is null && o.MaxAge is null) return null;
        var age = me.AgeOn(DateOnly.FromDateTime(DateTime.UtcNow));
        if ((o.MinAge is null || age >= o.MinAge) && (o.MaxAge is null || age <= o.MaxAge)) return null;
        return (o.MinAge, o.MaxAge) switch
        {
            ({ } min, { } max) => $"Bu fırsat {min}–{max} yaş arası üyeler için.",
            ({ } min, null) => $"Bu fırsat {min} yaş ve üzeri üyeler için.",
            _ => $"Bu fırsat {o.MaxAge} yaş ve altı üyeler için.",
        };
    }

    // ---- Yakalama -------------------------------------------------------------------------------------------------

    /// <summary>
    /// Kurallar: aynı Idempotency-Key (24 saat) → aynı sonuç; kullanıcı başına bir kez (409); yaş (403); süre/stok (409).
    /// Kod: havuzdan sıradaki boş kod atanır; qr/pnr için havuz boşsa üretilir. Stok düşer, BUAN kancaları çağrılır.
    /// </summary>
    public static async Task<ClaimResultDto> ClaimAsync(AppDb db, Opportunity o, User me, string? idempotencyKey)
    {
        var now = DateTime.UtcNow;
        if (!string.IsNullOrWhiteSpace(idempotencyKey))
        {
            var since = now.AddHours(-24);
            var replay = await db.OpportunityClaims.FirstOrDefaultAsync(c => c.UserId == me.Id && c.IdempotencyKey == idempotencyKey && c.ClaimedAt >= since);
            if (replay is not null) return ToClaimResult(replay, o);
        }
        if (await db.OpportunityClaims.AnyAsync(c => c.UserId == me.Id && c.OpportunityId == o.Id))
            throw ApiException.Conflict("Bu fırsatı zaten yakaladın; bir kullanıcı bir kez yararlanabilir");
        if (!o.IsActive || o.ValidTo < now || o.ValidFrom > now) throw ApiException.Conflict("Bu fırsat şu anda geçerli değil");
        if (IneligibleReason(o, me) is { } reason) throw ApiException.Forbidden(reason);
        if (o.StockLeft <= 0) throw ApiException.Conflict("Bu fırsatın stoğu tükendi");

        // TODO(varsayım): eşzamanlı yakalamada stok/kod yarışı için satır kilidi yok (SQLite tek yazar; SQL Server'da transaction önerilir).
        var pool = await db.OpportunityCodes.Where(c => c.OpportunityId == o.Id && c.AssignedUserId == null).OrderBy(c => c.Id).FirstOrDefaultAsync();
        if (pool is null && o.ClaimType == ClaimKind.Code) throw ApiException.Conflict("Bu fırsat için kod kalmadı");
        if (pool is not null) { pool.AssignedUserId = me.Id; pool.AssignedAt = now; }

        var claim = new OpportunityClaim
        {
            UserId = me.Id, OpportunityId = o.Id, CodeId = pool?.Id, Type = o.ClaimType, ClaimedAt = now,
            ExpiresAt = Min(now.AddHours(o.CodeTtlHours), o.ValidTo), IdempotencyKey = idempotencyKey, BuanReward = o.BuanReward,
        };
        switch (o.ClaimType)
        {
            case ClaimKind.Pnr:
                claim.Pnr = claim.Pin = pool?.Code ?? Alnum(6);
                claim.Qr = $"GK-PNR-{claim.Pin}";
                break;
            case ClaimKind.Qr:
                claim.Pin = Crypto.Code(4);
                claim.Qr = $"GK-CLM-{o.LogoText.ToUpperInvariant()}-{claim.Pin}-{pool?.Code ?? Alnum(4)}";
                break;
            default:
                claim.Code = pool!.Code;
                break;
        }
        o.StockLeft--;
        db.OpportunityClaims.Add(claim);
        await db.SaveChangesAsync();

        foreach (var hook in OpportunityHooks.OnClaimed) await hook(db, me.Id, o.BuanReward, $"Fırsat yakalandı: {o.Brand}");
        await db.SaveChangesAsync();
        return ToClaimResult(claim, o);
    }

    // ---- Değerlendirme --------------------------------------------------------------------------------------------

    /// <summary>Yakalanmış fırsat gerekir (403); her claim bir kez puanlanır (409); ödül tablodan (RatingReward).</summary>
    public static async Task<RatingResultDto> RateAsync(AppDb db, Opportunity o, string userId, RatingRequest req)
    {
        if (req.Stars is < 1 or > 5) throw ApiException.Validation("Puan 1–5 arası olmalı", new FieldError("stars", "range"));
        var claim = await db.OpportunityClaims.Where(c => c.UserId == userId && c.OpportunityId == o.Id).OrderByDescending(c => c.ClaimedAt).FirstOrDefaultAsync()
                    ?? throw ApiException.Forbidden("Değerlendirmek için önce fırsatı yakalamalısın");
        if (await db.OpportunityRatings.AnyAsync(r => r.ClaimId == claim.Id)) throw ApiException.Conflict("Bu fırsatı zaten değerlendirdin");

        db.OpportunityRatings.Add(new OpportunityRating
        {
            UserId = userId, OpportunityId = o.Id, ClaimId = claim.Id, Stars = req.Stars,
            Comment = string.IsNullOrWhiteSpace(req.Comment) ? null : req.Comment.Trim(), BuanReward = o.RatingReward,
        });
        await db.SaveChangesAsync();
        foreach (var hook in OpportunityHooks.OnRated) await hook(db, userId, o.RatingReward, $"{RatingLabel}: {o.Brand}");
        await db.SaveChangesAsync();
        return new RatingResultDto(o.Id, o.RatingReward, RatingLabel);
    }

    private static DateTime Min(DateTime a, DateTime b) => a < b ? a : b;
}
