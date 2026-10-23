using System.Globalization;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using GenclikKulubu.Api.Data;

namespace GenclikKulubu.Api.Features.Services;

/// <summary>
/// assets/mock/services.*, cart*, applications*, coupons* → katalog, 3 haftalık seans takvimi (12 Eki – 1 Kas 2026,
/// 29 Ekim tatil), demo başvurular ve usr-demo kuponları. Seans üretimi: ServicesSeeder.Sessions.cs.
/// </summary>
public sealed partial class ServicesSeeder : IDomainSeeder
{
    public const string DemoUser = "usr-demo";

    public Task SeedAsync(AppDb db, MockReader mock)
    {
        SeedGroups(db);
        var pools = SeedPools(db, mock);
        var items = SeedPoolItems(db, mock, pools);
        var left = SeedSports(db, mock, items);
        SeedTennis(db, mock, items);
        db.SessionDays.Add(new SessionDay { Date = new DateOnly(2026, 10, 29), Status = "holiday", Note = "Cumhuriyet Bayramı" });
        SeedSessions(db, mock, items, left);
        db.ParticipantGenders.AddRange(new() { Id = DemoUser, Gender = "female" }, new() { Id = "chd-deniz", Gender = "male" }, new() { Id = "chd-ela", Gender = "female" });
        SeedApplications(db, mock);
        SeedCoupons(db, mock);
        return Task.CompletedTask;
    }

    private static void SeedGroups(AppDb db)
    {
        // TODO(varsayım): mock'ta /services/groups yok; kartlar Hizmetler sekmesindeki üç gruptan türetildi.
        db.ServiceGroups.AddRange(
            new() { Id = "pools", Order = 0, Title = "Havuzlar", Subtitle = "Günlük giriş, kurs, üyelik", Icon = "wave", Tile = 3, Route = "/services/pools" },
            new() { Id = "sports", Order = 1, Title = "Spor Okulları", Subtitle = "12 branş · dönemlik", Icon = "ball", Tile = 6, Route = "/services/sports" },
            new() { Id = "tennis", Order = 2, Title = "Tenis", Subtitle = "Kort, ders, kurs", Icon = "tennis", Tile = 5, Route = "/services/tennis" });
    }

    private static List<Pool> SeedPools(AppDb db, MockReader mock)
    {
        var pools = mock.Items("services.pools.json").Select((p, i) => new Pool
        {
            Id = S(p, "id"), Order = i, Name = S(p, "name"), District = S(p, "district"), TypeLabel = S(p, "typeLabel"), Tile = I(p, "tile", 3),
        }).ToList();
        db.Pools.AddRange(pools);
        return pools;
    }

    private static List<ServiceItem> SeedPoolItems(AppDb db, MockReader mock, List<Pool> pools)
    {
        var items = new List<ServiceItem>();
        foreach (var pool in pools)
        {
            var file = $"services.facilities.{pool.Id}.items.json";
            var rows = mock.Items(file).ToList();
            var generic = rows.Count == 0;
            if (generic) rows = mock.Items("services.facilities._.items.json").ToList();
            var order = 0;
            foreach (var r in rows)
            {
                var id = S(r, "id");
                // Genel şablon id'leri (itm-kapali-*) Gürsu'da aynen (applications.json referansı), diğerlerinde tesis adıyla.
                if (generic && pool.Id != "fac-gursu") id = id.Replace("itm-kapali-", $"itm-{pool.Id[4..]}-");
                var tags = r["tags"]?.AsArray().Select(t => t!.GetValue<string>()).ToList() ?? [];
                var (min, max) = AgeRange(tags);
                var title = S(r, "title");
                items.Add(new ServiceItem
                {
                    Id = id, FacilityId = pool.Id, FacilityName = $"{pool.Name} Havuzu", Order = order++, Title = title,
                    SessionTitle = title.Contains("Kurs") ? $"{title} · Güz 2026" : title, Tags = tags, Price = D(r, "price"),
                    PriceUnit = S(r, "priceUnit", "session"), Tile = I(r, "tile", 3), Icon = S(r, "icon", "wave"),
                    RequiresSwimConfirmation = tags.Any(t => t.Contains("Yüzme bilme")), MinAge = min, MaxAge = max,
                });
            }
        }
        db.ServiceItems.AddRange(items);
        return items;
    }

    /// <summary>Branş × dönem × yaş grubu kalemleri. Dönüş: itemId → mock'taki kalan yer (seans doluluğu buna göre üretilir).</summary>
    private static Dictionary<string, int> SeedSports(AppDb db, MockReader mock, List<ServiceItem> items)
    {
        var data = mock.Data("services.sports-branches.json") as JsonObject;
        var left = new Dictionary<string, int>();
        if (data is null) return left;
        var terms = (data["terms"] as JsonArray)?.OfType<JsonObject>().Select((t, i) => new SportTerm { Id = S(t, "id"), Order = i, Label = S(t, "label") }).ToList() ?? [];
        var ages = (data["ageGroups"] as JsonArray)?.OfType<JsonObject>().Select((a, i) =>
        {
            var (min, max) = AgeRange([S(a, "label")]);
            return new AgeGroup { Id = S(a, "id"), Order = i, Label = S(a, "label"), MinAge = min, MaxAge = max };
        }).ToList() ?? [];
        db.SportTerms.AddRange(terms);
        db.AgeGroups.AddRange(ages);

        var bi = 0;
        foreach (var b in (data["branches"] as JsonArray)?.OfType<JsonObject>() ?? [])
        {
            var branch = new SportBranch
            {
                Id = S(b, "id"), Order = bi++, Name = S(b, "name"), Icon = S(b, "icon", "ball"), Tile = I(b, "tile", 3),
                Offers = (b["offers"] as JsonArray)?.OfType<JsonObject>().Select(o => new BranchOffer
                {
                    TermId = S(o, "termId"), AgeGroupId = S(o, "ageGroupId"), ItemId = S(o, "itemId"), Left = I(o, "left"),
                }).ToList() ?? [],
            };
            db.SportBranches.Add(branch);
            foreach (var o in branch.Offers)
            {
                left.TryAdd(o.ItemId, o.Left);
                if (items.Any(i => i.Id == o.ItemId)) continue;
                var age = ages.FirstOrDefault(a => a.Id == o.AgeGroupId);
                var term = terms.FirstOrDefault(t => t.Id == o.TermId);
                items.Add(new ServiceItem
                {
                    Id = o.ItemId, FacilityId = "fac-spor", FacilityName = "Bursa Büyükşehir Spor", Order = items.Count,
                    Title = $"{branch.Name} · {age?.Label}", SessionTitle = $"{branch.Name} · {term?.Label}", Tags = [age?.Label ?? "", "Dönemlik"],
                    Price = 600, PriceUnit = "term", Tile = branch.Tile, Icon = branch.Icon, MinAge = age?.MinAge, MaxAge = age?.MaxAge, // TODO(varsayım): branş ücreti
                });
                db.ServiceItems.Add(items[^1]);
            }
        }
        return left;
    }

    private static void SeedTennis(AppDb db, MockReader mock, List<ServiceItem> items)
    {
        var i = 0;
        foreach (var t in mock.Items("services.tennis-products.json"))
        {
            var groups = t["ageGroupIds"]?.AsArray().Select(x => x!.GetValue<string>()).ToList() ?? [];
            var p = new TennisProduct { Id = S(t, "id"), Order = i++, ItemId = S(t, "itemId"), Name = S(t, "name"), Subtitle = S(t, "subtitle"), Tile = I(t, "tile", 5), AgeGroupIds = groups };
            db.TennisProducts.Add(p);
            var ranges = groups.Select(g => AgeRange([g.Replace("age-", "").Replace("-", "–") + (g == "age-yetiskin" ? "" : " yaş")])).ToList();
            // TODO(varsayım): tenis ücretleri ve kontenjanları panelden gelecek.
            var (price, unit) = p.Id switch
            {
                "tns-ozel-ders" => (400m, "hourly"), "tns-yetiskin-kursu" => (1200m, "term"), "tns-takim-altyapi" => (600m, "monthly"),
                "tns-pickleball" => (100m, "session"), "tns-kort-kirasi" => (300m, "hourly"), _ => (150m, "hourly"),
            };
            items.Add(new ServiceItem
            {
                Id = p.ItemId, FacilityId = "fac-tenis", FacilityName = "Tenis Kortları", Order = items.Count, Title = p.Name, SessionTitle = $"{p.Name} · {p.Subtitle}",
                Tags = [p.Subtitle], Price = price, PriceUnit = unit, Tile = p.Tile, Icon = "tennis",
                MinAge = ranges.Count == 0 ? null : ranges.Min(r => r.Min ?? 0), MaxAge = ranges.Count == 0 || ranges.Any(r => r.Max is null) ? null : ranges.Max(r => r.Max),
            });
            db.ServiceItems.Add(items[^1]);
        }
    }

    private static void SeedApplications(AppDb db, MockReader mock)
    {
        var i = 0;
        foreach (var a in mock.Items("applications.json"))
        {
            var id = S(a, "id");
            var app = new ServiceApplication
            {
                Id = id, UserId = DemoUser, Title = S(a, "title"), Subtitle = S(a, "subtitle"), Status = S(a, "status", "approved"),
                Paid = a["paid"]?.GetValue<bool>() ?? false, EarnedBuan = a["earnedBuan"]?.GetValue<int>(),
                CouponAmount = a["couponAmount"] is { } ca ? ca.GetValue<decimal>() : null, MedicalMakeUp = a["medicalMakeUp"]?.GetValue<bool>() ?? false,
                QuotaNote = a["quotaNote"]?.GetValue<string>(), Note = a["note"]?.GetValue<string>(),
                TicketQr = a["ticket"]?["qrToken"]?.GetValue<string>(), TicketCode = a["ticket"]?["code"]?.GetValue<string>(),
                CanCancel = a["canCancel"]?.GetValue<bool>() ?? true, CancelKind = S(a, "cancelKind", "cancel"), SourceType = S(a, "sourceType", "service"),
                SourceId = S(a, "sourceId"), Tile = I(a, "tile", 3), Icon = S(a, "icon", "wave"), CreatedAt = DateTime.UtcNow.AddHours(-i++),
            };
            // Seans bağları (kontenjan / iptal kuralı için). TODO(varsayım): ödeme bekleyen demo başvurunun son günü mock'ta geçmiş; +1 gün verildi.
            switch (id)
            {
                case "apl-fethiye-gunluk": (app.SessionId, app.StartAt, app.Price) = ("ses-fethiye-2026-10-16-18", new DateTime(2026, 10, 16, 18, 0, 0), 100); break;
                case "apl-mihrapli-kurs": (app.SessionId, app.StartAt, app.Price, app.PaymentDueAt) = ("ses-itm-mihrapli-kurs-2026-10-13-17", new DateTime(2026, 10, 13, 17, 0, 0), 675, DateTime.UtcNow.AddDays(1)); break;
                case "apl-gursu": (app.StartAt, app.Price) = (new DateTime(2026, 8, 28, 14, 0, 0), 90); break;
            }
            db.ServiceApplications.Add(app);
        }
    }

    private static void SeedCoupons(AppDb db, MockReader mock)
    {
        foreach (var c in mock.Items("coupons.json"))
            db.Coupons.Add(new Coupon
            {
                Id = S(c, "id"), UserId = DemoUser, Title = S(c, "title"), Kind = S(c, "kind", "amount"), Value = D(c, "value"), Source = S(c, "source"),
                Code = c["code"]?.GetValue<string>(), ExpiresAt = Dt(c["expiresAt"]), Used = c["used"]?.GetValue<bool>() ?? false, UsedAt = Dt(c["usedAt"]),
                CreatedAt = Dt(c["expiresAt"])?.AddMonths(-3) ?? DateTime.UtcNow,
            });
        foreach (var m in mock.Items("coupons.movements.json"))
            db.CouponMovements.Add(new CouponMovement { Id = S(m, "id"), UserId = DemoUser, Title = S(m, "title"), Date = Dt(m["date"]) ?? DateTime.UtcNow, Kind = S(m, "kind", "amount"), Value = D(m, "value") });
        // Kodla eklenebilen kampanya kuponları. TODO(varsayım): GENC15 dışındakiler demo amaçlı.
        db.CouponTemplates.AddRange(
            new() { Code = "GENC15", Title = "Gençlik kampı kuponu", Kind = "percent", Value = 15, ExpiresAt = new DateTime(2026, 11, 30, 20, 59, 0, DateTimeKind.Utc) },
            new() { Code = "HOSGELDIN50", Title = "Hoş geldin kuponu", Kind = "amount", Value = 50, ExpiresAt = new DateTime(2027, 6, 30, 20, 59, 0, DateTimeKind.Utc) },
            new() { Code = "BURSA10", Title = "Bursa Gençlik kuponu", Kind = "percent", Value = 10 });
    }

    // JSON yardımcıları
    private static string S(JsonObject o, string k, string d = "") => o[k]?.GetValue<string>() ?? d;
    private static int I(JsonObject o, string k, int d = 0) => o[k] is { } v ? v.GetValue<int>() : d;
    private static decimal D(JsonObject o, string k) => o[k] is { } v ? v.GetValue<decimal>() : 0m;
    private static DateTime? Dt(JsonNode? n) => n is null ? null : DateTimeOffset.Parse(n.GetValue<string>(), CultureInfo.InvariantCulture).UtcDateTime;

    /// <summary>"6–15 yaş" → (6, 15); "Yetişkin" → (18, null).</summary>
    private static (int? Min, int? Max) AgeRange(IEnumerable<string> tags)
    {
        foreach (var t in tags)
        {
            var m = Regex.Match(t, @"(\d+)\s*[–-]\s*(\d+)\s*yaş");
            if (m.Success) return (int.Parse(m.Groups[1].Value), int.Parse(m.Groups[2].Value));
            if (t.Contains("Yetişkin", StringComparison.OrdinalIgnoreCase) || t == "yetiskin") return (18, null);
        }
        return (null, null);
    }
}
