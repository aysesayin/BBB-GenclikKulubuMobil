using System.Text.Json.Nodes;
using GenclikKulubu.Api.Data;

namespace GenclikKulubu.Api.Features.Opportunities;

/// <summary>
/// assets/mock/opportunities*.json → kategoriler, 6 fırsat (detay + claim.post'tan kısa başlık ve ilk kod), fırsat başına 20 kod,
/// usr-demo için cüzdan (opportunities.mine.json) ve favori. Ek: yalnız 15–17 yaş için bir fırsat (yaş kuralı testi).
/// </summary>
public sealed class OpportunitiesSeeder : IDomainSeeder
{
    public const string DemoUser = "usr-demo";
    public const string TeenOnlyId = "opp-lise-tiyatro";
    private const int CodesPerOpportunity = 20;

    public Task SeedAsync(AppDb db, MockReader mock)
    {
        foreach (var c in mock.Items("opportunities.categories.json"))
            db.OpportunityCategories.Add(new OpportunityCategory
            {
                Id = S(c, "id"), Label = S(c, "label"), Icon = S(c, "icon", "grid"), Tone = I(c, "tone") ?? 6, UsageRank = I(c, "usageRank") ?? 0,
            });

        var codes = new Dictionary<string, List<OpportunityCode>>();
        var order = 0;
        foreach (var item in mock.Items("opportunities.json"))
        {
            var id = S(item, "id");
            var detail = mock.Data($"opportunities.{id}.json") as JsonObject ?? item;
            var claimMock = mock.Data($"opportunities.{id}.claim.post.json") as JsonObject;
            var o = FromMock(detail, order++);
            o.ShortTitle = ShortTitle(claimMock, o.Title);
            db.Opportunities.Add(o);
            codes[id] = MakeCodes(o, FirstCode(claimMock, o.ClaimType));
            if (B(item, "isFavorite")) db.OpportunityFavorites.Add(new OpportunityFavorite { UserId = DemoUser, OpportunityId = id });
        }

        var teen = TeenOnly(order++);
        db.Opportunities.Add(teen);
        codes[teen.Id] = MakeCodes(teen, null);
        foreach (var list in codes.Values) db.OpportunityCodes.AddRange(list);

        SeedWallet(db, mock, codes);
        return Task.CompletedTask;
    }

    private static Opportunity FromMock(JsonObject d, int order)
    {
        var branch = d["branch"] as JsonObject;
        return new Opportunity
        {
            Id = S(d, "id"), Title = S(d, "title"), Brand = S(d, "brand"), LogoText = S(d, "logoText"), LogoUrl = N(d, "logoUrl"), ImageUrl = N(d, "imageUrl"),
            BannerUrl = N(d, "bannerUrl"), CategoryId = S(d, "categoryId"), DiscountLabel = S(d, "discountLabel"), ClaimType = S(d, "claimType", ClaimKind.Code),
            Description = S(d, "description"), Steps = L(d, "steps"), Conditions = L(d, "conditions"), Validity = L(d, "validity"),
            ValidFrom = DateTime.UtcNow.AddDays(-30), ValidTo = Utc(S(d, "endsAt")), MinAge = I(d, "minAge"), MaxAge = I(d, "maxAge"),
            StockTotal = I(d, "stockTotal") ?? 0, StockLeft = I(d, "stockRemaining") ?? 0, LocationLabel = S(d, "locationLabel"), DistanceMeters = I(d, "distanceMeters"),
            IsNew = B(d, "isNew"), Tone = I(d, "tone") ?? 1, SortOrder = order, BuanReward = I(d, "buanReward") ?? 100, RatingReward = 100,
            Branches = branch is null ? [] : [new OpportunityBranch
            {
                Name = S(branch, "name"), DistanceLabel = S(branch, "distanceLabel"), Hours = S(branch, "hours"),
                Lat = branch["lat"]?.GetValue<double>(), Lng = branch["lng"]?.GetValue<double>(),
            }],
        };
    }

    /// <summary>Yaş kuralı için: yalnız 15–17 yaş üyelere açık fırsat (demo kullanıcı 22 yaşında → uygun değil).</summary>
    private static Opportunity TeenOnly(int order) => new()
    {
        Id = TeenOnlyId, Title = "Lise öğrencilerine gençlik tiyatrosu bileti", ShortTitle = "Gençlik tiyatrosu", Brand = "[Gençlik Tiyatrosu]", LogoText = "GT",
        CategoryId = "cat-eglence", DiscountLabel = "%50", ClaimType = ClaimKind.Qr, LocationLabel = "1,8 km", DistanceMeters = 1800,
        Steps = ["“Fırsatı Yakala”ya dokun", "Gişede QR’ı okut ya da 4 haneli kodu söyle", "İndirimini al, +100 BUAN kazan"],
        Conditions = ["Yalnız 15–17 yaş arası üyeler için.", "Bir kullanıcı bu fırsattan 1 kez yararlanabilir."],
        Validity = ["31 Aralık 2026, 23:59’a kadar.", "Kod alındıktan sonra 48 saat içinde kullanılmalı."],
        ValidFrom = DateTime.UtcNow.AddDays(-7), ValidTo = Utc("2026-12-31T23:59:00+03:00"), MinAge = 15, MaxAge = 17, StockTotal = 50, StockLeft = 50,
        IsNew = true, Tone = 5, SortOrder = order, BuanReward = 100, RatingReward = 100, Tags = ["lise"],
        Branches = [new OpportunityBranch { Name = "[Gençlik Tiyatrosu] Sahnesi", DistanceLabel = "1,8 km", Hours = "Salı–Pazar 19:00", Lat = 40.19, Lng = 29.05 }],
    };

    /// <summary>Kod havuzu: ilk kod mock'taki değer, kalanlar türetilir (code: sayaç; qr: 4, pnr: 6 karakter).</summary>
    private static List<OpportunityCode> MakeCodes(Opportunity o, string? first)
    {
        var list = new List<OpportunityCode>();
        for (var i = 0; i < CodesPerOpportunity; i++)
        {
            var code = o.ClaimType switch
            {
                ClaimKind.Code => i == 0 && first is not null ? first : $"{first ?? o.LogoText.ToUpperInvariant() + "-" + o.DiscountLabel.Trim('%')}-{i + 1:00}",
                ClaimKind.Pnr => i == 0 && first is not null ? first : OpportunityService.Alnum(6),
                _ => i == 0 && first is not null ? first : OpportunityService.Alnum(4),
            };
            list.Add(new OpportunityCode { OpportunityId = o.Id, Code = code });
        }
        return list;
    }

    private static string? FirstCode(JsonObject? claim, string type) => claim is null ? null : type switch
    {
        ClaimKind.Code => N(claim, "code"),
        ClaimKind.Pnr => N(claim, "pin"),
        _ => N(claim, "qr")?.Split('-').LastOrDefault(),
    };

    private static string ShortTitle(JsonObject? claim, string fallback)
    {
        var t = N(claim, "title");
        if (t is null) return fallback;
        var i = t.LastIndexOf(" · ", StringComparison.Ordinal);
        return i > 0 ? t[..i] : t;
    }

    /// <summary>opportunities.mine.json → usr-demo cüzdanı; listede olmayan fırsatlar (opp-sinema) pasif kayıt olarak eklenir.</summary>
    private static void SeedWallet(AppDb db, MockReader mock, Dictionary<string, List<OpportunityCode>> codes)
    {
        foreach (var w in mock.Items("opportunities.mine.json"))
        {
            var oppId = S(w, "opportunityId");
            if (!codes.ContainsKey(oppId))
                db.Opportunities.Add(new Opportunity
                {
                    Id = oppId, Title = S(w, "title"), ShortTitle = S(w, "title"), Brand = S(w, "brand"), LogoText = S(w, "logoText"), DiscountLabel = S(w, "discountLabel"),
                    CategoryId = "cat-eglence", ClaimType = ClaimKind.Qr, Tone = I(w, "tone") ?? 1, IsActive = false, SortOrder = 999,
                    ValidFrom = DateTime.UtcNow.AddMonths(-3), ValidTo = Utc(S(w, "expiresAt", "2026-09-28T23:59:00+03:00")), BuanReward = 100, RatingReward = 100,
                });

            var status = S(w, "status", ClaimState.Active);
            var cm = w["claim"] as JsonObject;
            var usedAt = N(w, "usedAt") is { } u ? Utc(u) : (DateTime?)null;
            var expiresAt = N(w, "expiresAt") is { } e ? Utc(e) : (usedAt ?? DateTime.UtcNow).AddHours(48);
            var claim = new OpportunityClaim
            {
                Id = S(w, "id"), UserId = DemoUser, OpportunityId = oppId, Status = status, UsedAt = usedAt, ExpiresAt = expiresAt,
                BuanEarned = I(w, "buanEarned") ?? 0, BuanReward = I(cm, "buanReward") ?? 100,
                ClaimedAt = (usedAt ?? expiresAt).AddDays(-2), Type = S(cm, "type", ClaimKind.Qr),
                Code = N(cm, "code"), Qr = N(cm, "qr"), Pin = N(cm, "pin"),
            };
            if (claim.Type == ClaimKind.Pnr) claim.Pnr = claim.Pin;

            // Mock'taki kod havuzdan geliyorsa o kodu demo kullanıcıya atanmış işaretle.
            var key = claim.Type switch { ClaimKind.Code => claim.Code, ClaimKind.Pnr => claim.Pin, _ => claim.Qr?.Split('-').LastOrDefault() };
            if (key is not null && codes.TryGetValue(oppId, out var pool) && pool.FirstOrDefault(c => c.Code == key && c.AssignedUserId is null) is { } hit)
            {
                hit.AssignedUserId = DemoUser; hit.AssignedAt = claim.ClaimedAt;
                claim.CodeId = null; // Id seed sırasında henüz yok; havuz ilişkisi AssignedUserId ile izlenir.
            }
            db.OpportunityClaims.Add(claim);
        }
    }

    private static DateTime Utc(string iso) => DateTimeOffset.Parse(iso, System.Globalization.CultureInfo.InvariantCulture).UtcDateTime;
    private static string S(JsonObject? o, string k, string d = "") => o?[k]?.GetValue<string>() ?? d;
    private static string? N(JsonObject? o, string k) => o?[k]?.GetValue<string>();
    private static int? I(JsonObject? o, string k) => o?[k]?.GetValue<int>();
    private static bool B(JsonObject? o, string k) => o?[k]?.GetValue<bool>() ?? false;
    private static List<string> L(JsonObject o, string k) => (o[k] as JsonArray)?.Select(x => x?.GetValue<string>() ?? "").ToList() ?? [];
}
