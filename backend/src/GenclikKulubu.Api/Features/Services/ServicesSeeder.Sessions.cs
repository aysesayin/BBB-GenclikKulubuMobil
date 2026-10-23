using System.Globalization;
using System.Text.Json.Nodes;
using GenclikKulubu.Api.Data;

namespace GenclikKulubu.Api.Features.Services;

public sealed partial class ServicesSeeder
{
    /// <summary>Mock seans dosyasındaki tek satır (şablon olarak başka kalemlere kopyalanır).</summary>
    private sealed record SlotTemplate(DateTime Start, DateTime End, string Label, string Gender, int Capacity, int Booked, string Status, decimal? ListPrice, int? LateJoinRate);

    /// <summary>
    /// Günlük giriş kalemleri Fethiye şablonunu (bakım / iptal / dolu seanslar dahil), kurslar Mihraplı kurs şablonunu,
    /// diğer kalemler (üyelik, branş grupları, tenis) genel şablonu kullanır. 29 Ekim seansları SessionDay tablosundan "holiday" olur.
    /// </summary>
    private static void SeedSessions(AppDb db, MockReader mock, List<ServiceItem> items, Dictionary<string, int> left)
    {
        var daily = Template(mock, "services.items.itm-fethiye-gunluk.sessions.json");
        var course = Template(mock, "services.items.itm-mihrapli-kurs.sessions.json");
        var generic = Template(mock, "services.items._.sessions.json");

        foreach (var item in items)
        {
            var isDaily = item.Title.Contains("Günlük");
            var isCourse = item.Title.Contains("Yüzme Kursu");
            var template = isDaily ? daily : isCourse ? course : generic;
            foreach (var t in template)
            {
                var id = isDaily
                    ? $"ses-{item.FacilityId[4..]}-{t.Start:yyyy-MM-dd-HH}" // ses-fethiye-2026-10-16-18 (mock ile aynı)
                    : $"ses-{item.Id}-{t.Start:yyyy-MM-dd-HH}";             // ses-itm-mihrapli-kurs-2026-10-13-17
                var s = new ServiceSession
                {
                    Id = id, ItemId = item.Id, Start = t.Start, End = t.End, Gender = t.Gender, Capacity = t.Capacity, Booked = t.Booked,
                    Status = t.Status is "maintenance" or "cancelled" ? t.Status : "open",
                    Label = isDaily || isCourse ? t.Label : item.Title,
                    Price = isCourse ? Math.Round(item.Price * 0.75m, 2) : item.Price,
                    ListPrice = isCourse ? item.Price : null, LateJoinRate = isCourse ? 25 : null,
                };
                if (item.FacilityId == "fac-spor")
                {
                    // Branş gruplarında doluluk, sports-branches.json'daki "left" ile tutarlı olsun.
                    s.Capacity = 20;
                    s.Booked = t.Status == "full" ? 20 : Math.Clamp(20 - left.GetValueOrDefault(item.Id, 10), 0, 20);
                }
                else if (item.FacilityId == "fac-tenis")
                {
                    s.Capacity = item.PriceUnit is "term" or "monthly" or "session" ? 12 : 2;
                    s.Booked = t.Status == "full" ? s.Capacity : (t.Start.Day * 7) % s.Capacity;
                }
                else if (!isDaily && !isCourse)
                {
                    s.Capacity = 20;
                    s.Booked = t.Status == "full" ? 20 : Math.Min(t.Booked, 19);
                }
                if (item.Price == 0) { s.Price = 0; s.ListPrice = null; s.LateJoinRate = null; }
                db.ServiceSessions.Add(s);
            }
        }
    }

    private static List<SlotTemplate> Template(MockReader mock, string file)
    {
        var slots = (mock.Data(file)?["slots"] as JsonArray)?.OfType<JsonObject>() ?? [];
        return slots.Select(s => new SlotTemplate(
            Local(s["start"]), Local(s["end"]), S(s, "label"), S(s, "gender", "mixed"), I(s, "capacity", 20), I(s, "booked"), S(s, "status", "open"),
            s["listPrice"] is { } lp ? lp.GetValue<decimal>() : null, s["lateJoinRate"] is { } lr ? lr.GetValue<int>() : null)).ToList();
    }

    /// <summary>"2026-10-16T18:00:00" → yerel (Unspecified) DateTime; mock ile aynı biçimde serileştirilir.</summary>
    private static DateTime Local(JsonNode? n) =>
        DateTime.ParseExact(n!.GetValue<string>(), "yyyy-MM-dd'T'HH:mm:ss", CultureInfo.InvariantCulture, DateTimeStyles.None);
}
