using System.Text.Json;
using System.Text.Json.Nodes;
using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;

namespace GenclikKulubu.Api.Features.Users;

/// <summary>
/// usr-demo için tercihler, çocuklar, indirimler, indirim türleri, ilgi alanları ve seviye/sayaç anlık görüntüsü
/// (assets/mock: users.me*.json, discount-types.json, interests.json). AuthSeeder'dan sonra çalışır.
/// </summary>
public sealed class UsersSeeder : IDomainSeeder
{
    public const string DemoUserId = "usr-demo";

    public Task SeedAsync(AppDb db, MockReader mock)
    {
        var today = UserService.Today;

        // Seviye / bakiye / seri / profil sayaçları — BUAN modülü gerçek sağlayıcıyı kaydedene kadar buradan okunur.
        var me = mock.Data("users.me.json") as JsonObject;
        var st = mock.Data("users.me.stats.json") as JsonObject;
        db.UserStatsSnapshots.Add(new UserStatsSnapshot
        {
            UserId = DemoUserId,
            Level = me?["level"]?.GetValue<int>() ?? 1, LevelName = me?["levelName"]?.GetValue<string>() ?? "Çaylak",
            BuanBalance = me?["buanBalance"]?.GetValue<int>() ?? 0, Streak = me?["streak"]?.GetValue<int>() ?? 0,
            TotalBuanEarned = st?["totalBuanEarned"]?.GetValue<int>() ?? 0, EventsAttended = st?["eventsAttended"]?.GetValue<int>() ?? 0,
            OpportunitiesUsed = st?["opportunitiesUsed"]?.GetValue<int>() ?? 0, DistrictRank = st?["districtRank"]?.GetValue<int>() ?? 0,
            BadgeCount = st?["badgeCount"]?.GetValue<int>() ?? 0,
            FeaturedBadges = st?["featuredBadges"]?.Deserialize<List<FeaturedBadge>>(MockReader.Json) ?? [],
            PendingPayments = st?["pendingPayments"]?.GetValue<int>() ?? 0, OpenSurveys = st?["openSurveys"]?.GetValue<int>() ?? 0,
        });

        var p = mock.Data("users.me.preferences.json") as JsonObject;
        db.UserPreferences.Add(new UserPreferences
        {
            UserId = DemoUserId,
            Opportunities = p?["opportunities"]?.GetValue<bool>() ?? true, Events = p?["events"]?.GetValue<bool>() ?? true,
            StreakReminder = p?["streakReminder"]?.GetValue<bool>() ?? true, Announcements = p?["announcements"]?.GetValue<bool>() ?? false,
            Achievements = p?["achievements"]?.GetValue<bool>() ?? true, Language = p?["language"]?.GetValue<string>() ?? "tr",
        });

        // Çocuklar: mock yalnız kısaltılmış ad ("Deniz S. E.") ve yaş verir; doğum tarihi yaştan türetilir.
        foreach (var c in mock.Items("users.me.children.json"))
        {
            var id = c["id"]!.GetValue<string>();
            var display = c["displayName"]?.GetValue<string>() ?? "";
            var parts = display.Split(' ', 2, StringSplitOptions.RemoveEmptyEntries);
            var age = c["age"]?.GetValue<int>() ?? 0;
            db.Children.Add(new Child
            {
                Id = id, UserId = DemoUserId, FirstName = parts.ElementAtOrDefault(0) ?? "", LastName = parts.ElementAtOrDefault(1) ?? "",
                TcknHash = Crypto.Sha256("seed:" + id), TcknMasked = "***********",
                BirthDate = today.AddYears(-age).AddMonths(-1), Note = c["note"]?.GetValue<string>() ?? "",
                MernisVerified = c["mernisVerified"]?.GetValue<bool>() ?? true, CreatedAt = DateTime.UtcNow.AddDays(-age),
            });
        }

        var order = 0;
        foreach (var t in mock.Items("discount-types.json"))
            db.DiscountTypes.Add(new DiscountType
            {
                Id = t["id"]!.GetValue<string>(), Name = t["name"]?.GetValue<string>() ?? "", RequiredDocument = t["requiredDocument"]?.GetValue<string>() ?? "",
                Rate = DefaultRate(t["id"]!.GetValue<string>()), Order = order++,
            });

        foreach (var d in mock.Items("users.me.discounts.json"))
            db.UserDiscounts.Add(new UserDiscount
            {
                Id = d["id"]!.GetValue<string>(), UserId = DemoUserId, TypeId = d["typeId"]?.GetValue<string>() ?? "",
                Status = d["status"]?.GetValue<string>() ?? "pending", Rate = d["rate"]?.GetValue<int>() ?? 0,
                SubmittedAt = d["submittedAt"] is { } s ? DateTime.Parse(s.GetValue<string>(), null, System.Globalization.DateTimeStyles.AdjustToUniversal) : DateTime.UtcNow,
                ValidUntil = d["validUntil"] is { } v ? DateOnly.Parse(v.GetValue<string>()) : null,
                RejectReason = d["rejectReason"]?.GetValue<string>(),
            });

        order = 0;
        foreach (var i in mock.Items("interests.json"))
            db.Interests.Add(new Interest
            {
                Id = i["id"]!.GetValue<string>(), Label = i["label"]?.GetValue<string>() ?? "",
                Icon = i["icon"]?.GetValue<string>() ?? "sparkle", Tile = i["tile"]?.GetValue<int>() ?? 1, Order = order++,
            });

        var mine = mock.Data("users.me.interests.json")?["ids"] as JsonArray;
        foreach (var id in mine?.Select(x => x!.GetValue<string>()).Distinct() ?? [])
            db.UserInterests.Add(new UserInterest { UserId = DemoUserId, InterestId = id });

        return Task.CompletedTask;
    }

    // TODO(varsayım): indirim oranları mock'ta yalnız başvuru satırında var (öğrenci 50, kardeş 20); diğerleri tahmini, panelden düzenlenir.
    private static int DefaultRate(string typeId) => typeId switch
    {
        "ogrenci" => 50, "kardes" => 20, "personel" => 30, "sehit-gazi" => 100, "engelli" => 100, "yoksulluk" => 100, _ => 0,
    };
}
