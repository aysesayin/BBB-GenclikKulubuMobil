using System.Globalization;
using System.Text.Json;
using System.Text.Json.Nodes;
using GenclikKulubu.Api.Data;

namespace GenclikKulubu.Api.Features.Events;

/// <summary>events*.json, places*.json, map.pins.json → Events, Places, MapPins. Kota geçmişi için demo üyeye geçmiş katılımlar eklenir.</summary>
public sealed class EventsSeeder : IDomainSeeder
{
    private static readonly string[] DetailFiles = ["events.evt-zumba.json", "events.evt-uludag-yuruyus.json", "events.evt-kariyer-cv.json", "events.evt-arduino-robot.json", "events.evt-genclik-kampi.json"];
    private static readonly string[] PlaceFiles = ["places.plc-asik-veysel-gm.json", "places.plc-fethiye-spor.json", "places.plc-millet-gsm.json", "places.plc-sehir-tiyatrosu.json"];

    public Task SeedAsync(AppDb db, MockReader mock)
    {
        SeedEvents(db, mock);
        SeedPlaces(db, mock);
        SeedMap(db, mock);
        return Task.CompletedTask;
    }

    private static void SeedEvents(AppDb db, MockReader mock)
    {
        var feed = mock.Data("events.json") as JsonObject;
        var order = 0;
        foreach (var c in feed?["categories"]?.AsArray().OfType<JsonObject>() ?? [])
            db.EventCategories.Add(new EventCategory { Id = S(c, "id"), Label = S(c, "label"), Order = order++ });

        var details = DetailFiles.Select(f => mock.Data(f) as JsonObject).OfType<JsonObject>().ToDictionary(d => S(d, "id"));
        var generic = mock.Data("events._.json") as JsonObject;
        order = 0;
        foreach (var item in mock.Items("events.json"))
        {
            var id = S(item, "id");
            var e = new Event
            {
                Id = id, Order = order++, Title = S(item, "title"), CategoryId = S(item, "categoryId"), CategoryLabel = S(item, "categoryLabel"),
                StartsAt = Dt(item, "startsAt")!.Value, EndsAt = Dt(item, "endsAt"), PlaceName = S(item, "placeName"),
                Capacity = I(item, "capacity") ?? 0, AttendeeCount = I(item, "attendeeCount") ?? 0, CheckInBuan = I(item, "checkInBuan"),
                Icon = S(item, "icon", "calendar"), Tone = S(item, "tone", "tile4"), WaitlistOpen = item["waitlistOpen"]?.GetValue<bool>() ?? false,
                Tags = item["tags"]?.AsArray().Select(t => t!.GetValue<string>()).ToList() ?? [],
                Cover = S(generic, "cover", "generic"),
            };
            if (details.TryGetValue(id, out var d))
            {
                e.CategoryLabel = S(d, "categoryLabel", e.CategoryLabel);
                e.ApplyDeadline = Dt(d, "applyDeadline"); e.PlaceNote = N(d, "placeNote"); e.PlaceId = N(d, "placeId");
                e.Lat = d["lat"]?.GetValue<double>(); e.Lng = d["lng"]?.GetValue<double>();
                e.Price = d["price"]?.GetValue<decimal>() ?? 0; e.PriceNote = N(d, "priceNote");
                e.AgeMin = I(d, "ageMin"); e.AgeMax = I(d, "ageMax"); e.AgeNote = N(d, "ageNote");
                e.Attendees = d["attendees"]?.Deserialize<List<EventAttendee>>(MockReader.Json) ?? [];
                e.Program = S(d, "program"); e.Cover = S(d, "cover", "generic");
                if (d["quota"] is JsonObject q) { e.QuotaTitle = S(q, "title"); e.QuotaMessage = S(q, "message"); }
            }
            // Kota kuralı: detay "quota" bloğu ya da "6 ayda 1 katılım" etiketi → "6 ayda 1".
            var ruleTag = e.Tags.FirstOrDefault(t => t.Contains("ayda 1", StringComparison.OrdinalIgnoreCase)) ?? e.QuotaTitle;
            if (ruleTag is not null) e.QuotaRule = ruleTag.Contains("ayda") ? ruleTag[..(ruleTag.IndexOf("ayda", StringComparison.Ordinal) + 6)].Trim() : "6 ayda 1";
            db.Events.Add(e);
        }

        // Demo üyenin kota geçmişi (geçmiş etkinlikler listede görünmez; tarih penceresi dışında):
        // Gençlik kampı Mayıs 2026 → hak Kasım 2026'da açılır (409); Doğa ve Macera Mart 2026 → hak açık.
        db.Events.AddRange(
            new Event { Id = "evt-genclik-kampi-2026-05", Title = "Gençlik Kampı · Göknükbelen (Mayıs)", CategoryId = "genclik-kampi", CategoryLabel = "Gençlik Kampı", StartsAt = new DateTime(2026, 5, 8, 9, 0, 0), EndsAt = new DateTime(2026, 5, 10, 17, 0, 0), PlaceName = "Orhaneli Göknükbelen Kampı", Capacity = 60, AttendeeCount = 60, QuotaRule = "6 ayda 1", Icon = "tent", Tone = "tile5", Order = 100 },
            new Event { Id = "evt-uludag-yuruyus-2026-03", Title = "Uludağ Kar Yürüyüşü", CategoryId = "doga-macera", CategoryLabel = "Doğa ve Macera", StartsAt = new DateTime(2026, 3, 14, 8, 30, 0), EndsAt = new DateTime(2026, 3, 14, 14, 0, 0), PlaceName = "Sarıalan, Uludağ", Capacity = 50, AttendeeCount = 50, QuotaRule = "6 ayda 1", Icon = "mountain", Tone = "tile2", Order = 101 });
        db.EventApplications.AddRange(
            new EventApplication { EventId = "evt-genclik-kampi-2026-05", UserId = "usr-demo", Status = "applied", CreatedAt = new DateTime(2026, 4, 20, 10, 0, 0, DateTimeKind.Utc) },
            new EventApplication { EventId = "evt-uludag-yuruyus-2026-03", UserId = "usr-demo", Status = "applied", CreatedAt = new DateTime(2026, 3, 1, 10, 0, 0, DateTimeKind.Utc) });
    }

    private static void SeedPlaces(AppDb db, MockReader mock)
    {
        var template = mock.Data("places._.json") as JsonObject;
        var pins = mock.Data("map.pins.json")?["pins"]?.AsArray().OfType<JsonObject>().Where(p => S(p, "layer") == "places").ToList() ?? [];
        var pinByTarget = pins.Where(p => p["targetId"] is not null).ToDictionary(p => S(p, "targetId"));
        var places = new Dictionary<string, Place>();
        var order = 0;

        foreach (var d in PlaceFiles.Select(f => mock.Data(f) as JsonObject).OfType<JsonObject>())
        {
            var p = FromDetail(d);
            p.Order = order++;
            places[p.Id] = p;
        }
        foreach (var n in mock.Items("places.nearby.json"))
        {
            var id = S(n, "id");
            if (!places.TryGetValue(id, out var p))
            {
                p = FromTemplate(template, id, S(n, "name"), S(n, "categoryLabel"));
                p.Order = order++;
                places[id] = p;
            }
            p.Lat = n["lat"]!.GetValue<double>(); p.Lng = n["lng"]!.GetValue<double>();
            p.Tone = S(n, "tone", p.Tone); p.Icon = S(n, "icon", p.Icon); p.DistanceMeters = I(n, "distanceMeters");
            if (p.StatusLabel == "") { p.StatusLabel = S(n, "statusLabel"); p.OpenNow = n["openNow"]?.GetValue<bool>() ?? false; }
        }
        foreach (var pin in pins)
        {
            var id = S(pin, "targetId");
            if (id == "" || places.ContainsKey(id)) continue;
            var sub = S(pin, "subtitle").Split('·').Select(s => s.Trim()).ToList();
            var p = FromTemplate(template, id, S(pin, "name"), sub.FirstOrDefault() ?? "");
            p.Order = order++; p.Lat = pin["lat"]!.GetValue<double>(); p.Lng = pin["lng"]!.GetValue<double>();
            p.District = sub.Count > 2 ? sub[1] : ""; p.StatusLabel = S(pin, "status"); p.OpenNow = !p.StatusLabel.StartsWith("Kapalı");
            p.Tone = S(pin, "tone", p.Tone); p.Icon = S(pin, "icon", p.Icon);
            places[id] = p;
        }
        foreach (var p in places.Values)
        {
            if (pinByTarget.TryGetValue(p.Id, out var pin)) p.CategoryId = S(pin, "categoryId");
            if (p.CategoryId == "") p.CategoryId = p.Name.Contains("Gençlik") ? "genclik-merkezi" : p.CategoryLabel.Contains("Spor") ? "spor" : "kultur";
            if (p.CategoryId is "genclik-merkezi" or "spor") p.Kind = "facility";
            if (p.Icon == "pin") p.Icon = p.Kind == "facility" ? "youth" : "museum";
        }
        db.Places.AddRange(places.Values);
    }

    private static Place FromDetail(JsonObject d) => new()
    {
        Id = S(d, "id"), Name = S(d, "name"), CategoryLabel = S(d, "categoryLabel"), District = S(d, "district"), Kind = S(d, "kind", "place"),
        OpenNow = d["openNow"]?.GetValue<bool>() ?? false, StatusLabel = S(d, "statusLabel"), Description = S(d, "description"), Address = N(d, "address"),
        Lat = d["lat"]?.GetValue<double>() ?? 0, Lng = d["lng"]?.GetValue<double>() ?? 0,
        Gallery = d["gallery"]?.Deserialize<List<PlaceGalleryImage>>(MockReader.Json) ?? [],
        Hours = d["hours"]?.Deserialize<List<PlaceHours>>(MockReader.Json) ?? [],
        Amenities = d["amenities"]?.Deserialize<List<string>>(MockReader.Json) ?? [],
        Actions = d["actions"]?.Deserialize<List<PlaceAction>>(MockReader.Json) ?? [],
        CheckInEnabled = d["checkInEnabled"]?.GetValue<bool>() ?? true,
    };

    /// <summary>Detay dosyası olmayan yerler: gençlik merkezleri places._.json şablonunu alır, diğerleri boş kalır (panelden doldurulur).</summary>
    private static Place FromTemplate(JsonObject? t, string id, string name, string categoryLabel)
    {
        var facility = name.Contains("Gençlik") || categoryLabel.Contains("Spor");
        var p = facility && t is not null ? FromDetail(t) : new Place();
        p.Id = id; p.Name = name; p.CategoryLabel = categoryLabel; p.Kind = facility ? "facility" : "place";
        if (!facility) p.Description = "";
        p.District = ""; p.Address = null;
        return p;
    }

    private static void SeedMap(AppDb db, MockReader mock)
    {
        var data = mock.Data("map.pins.json") as JsonObject;
        var order = 0;
        foreach (var c in data?["categories"]?.AsArray().OfType<JsonObject>() ?? [])
            db.MapCategories.Add(new MapCategory { Id = S(c, "id"), Label = S(c, "label"), Color = S(c, "color", "primary"), Order = order++ });
        order = 0;
        foreach (var p in data?["pins"]?.AsArray().OfType<JsonObject>() ?? [])
            db.MapPins.Add(new MapPin
            {
                Id = S(p, "id"), Layer = S(p, "layer", "places"), Name = S(p, "name"), Lat = p["lat"]!.GetValue<double>(), Lng = p["lng"]!.GetValue<double>(),
                CategoryId = S(p, "categoryId"), Subtitle = S(p, "subtitle"), Status = S(p, "status"), StatusTone = S(p, "statusTone", "ok"),
                Color = N(p, "color"), Tone = S(p, "tone", "tile4"), Icon = S(p, "icon", "pin"), TargetId = N(p, "targetId"), Order = order++,
            });
    }

    internal static string S(JsonObject? o, string key, string def = "") => o?[key]?.GetValue<string>() ?? def;
    internal static string? N(JsonObject? o, string key) => o?[key]?.GetValue<string>();
    internal static int? I(JsonObject? o, string key) => o?[key] is JsonValue v ? v.GetValue<int>() : null;
    internal static DateTime? Dt(JsonObject? o, string key) =>
        o?[key]?.GetValue<string>() is { } s ? DateTime.Parse(s, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind) : null;
}
