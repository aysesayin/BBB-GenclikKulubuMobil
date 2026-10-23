using System.Globalization;
using System.Text.Json;
using System.Text.Json.Nodes;
using GenclikKulubu.Api.Data;
using GenclikKulubu.Api.Features.App;

namespace GenclikKulubu.Api.Features.Content;

/// <summary>home.json, stories._.json, search*.json, notifications.json, support.*.json → içerik tabloları (demo üye: usr-demo).</summary>
public sealed class ContentSeeder : IDomainSeeder
{
    public Task SeedAsync(AppDb db, MockReader mock)
    {
        var home = mock.Data("home.json") as JsonObject;
        SeedHome(db, home);
        SeedStories(db, mock, home);
        SeedSearch(db, mock);
        SeedNotifications(db, mock);
        SeedSupport(db, mock);
        return Task.CompletedTask;
    }

    private static void SeedHome(AppDb db, JsonObject? home)
    {
        var blocks = home?["blocks"]?.AsArray().Select(b => b!.GetValue<string>()) ?? HomeService.DefaultBlocks.Split(',');
        db.AppSettings.AddRange(
            new AppSetting { Key = HomeService.BlocksKey, Value = string.Join(',', blocks) },
            new AppSetting { Key = "home.demo.balance", Value = (home?["wallet"]?["balance"]?.GetValue<int>() ?? 0).ToString() },
            new AppSetting { Key = "home.demo.streak", Value = (home?["wallet"]?["streak"]?.GetValue<int>() ?? 0).ToString() });

        var i = 0;
        foreach (var t in Arr(home, "tasks"))
            db.HomeTasks.Add(new HomeTask { Id = S(t, "id"), Title = S(t, "title"), Subtitle = S(t, "subtitle"), Points = I(t, "points") ?? 0, Progress = t["progress"]?.GetValue<double>() ?? 0, Icon = S(t, "icon", "sparkle"), Accent = S(t, "accent", "teal"), Link = Link(t) ?? new(), Order = i++ });
        i = 0;
        foreach (var b in Arr(home, "banners"))
            db.HomeBanners.Add(new HomeBanner { Id = S(b, "id"), Kicker = S(b, "kicker"), Title = S(b, "title"), CtaLabel = N(b, "ctaLabel"), Tone = S(b, "tone", "buan"), Link = Link(b) ?? new(), Order = i++ });
        i = 0;
        foreach (var s in Arr(home, "shortcuts"))
            db.HomeShortcuts.Add(new HomeShortcut { Id = S(s, "id"), Label = S(s, "label"), Icon = S(s, "icon"), Tone = I(s, "tone") ?? 1, Link = Link(s) ?? new(), Order = i++ });
        i = 0;
        foreach (var d in Arr(home, "deals"))
            db.HomeDeals.Add(new HomeDeal { Id = S(d, "id"), Brand = S(d, "brand"), Logo = S(d, "logo"), Badge = S(d, "badge"), Title = S(d, "title"), DaysLeft = I(d, "daysLeft") ?? 0, Tone = I(d, "tone") ?? 3, Order = i++ });

        if (home?["league"] is JsonObject l)
            db.HomeLeagueDefaults.Add(new HomeLeagueDefault
            {
                Tier = S(l, "tier"), Rank = I(l, "rank") ?? 0, Progress = l["progress"]?.GetValue<double>() ?? 0,
                PointsToPromotion = I(l, "pointsToPromotion") ?? 0, SeasonEndsAt = DateTime.UtcNow.AddSeconds(I(l, "secondsLeft") ?? 0),
            });
    }

    private static void SeedStories(AppDb db, MockReader mock, JsonObject? home)
    {
        var detail = mock.Data("stories._.json") as JsonObject;
        var detailId = S(detail, "id");
        var slides = detail?["slides"]?.Deserialize<List<StorySlide>>(MockReader.Json) ?? [];
        var i = 0;
        foreach (var s in Arr(home, "stories"))
        {
            var id = S(s, "id");
            db.Stories.Add(new Story
            {
                Id = id, Label = S(s, "label"), Icon = S(s, "icon", "megaphone"), Tone = I(s, "tone") ?? 1, Order = i++,
                Author = S(detail, "author", "Gençlik Kulübü"), AuthorInitials = S(detail, "authorInitials", "GK"),
                PublishedAt = Dt(detail, "publishedAt") ?? DateTime.UtcNow,
                // TODO(varsayım): yalnız bir hikâyenin segmentleri mock'ta var; diğerleri etiketten tek segment alır (panelden doldurulur).
                Slides = id == detailId ? slides : [new StorySlide { Id = $"sld-{id}", Tag = S(s, "label"), Title = S(s, "label"), Body = "", Theme = "teal" }],
            });
            if (s["seen"]?.GetValue<bool>() == true) db.StorySeens.Add(new StorySeen { UserId = "usr-demo", StoryId = id });
        }
    }

    private static void SeedSearch(AppDb db, MockReader mock)
    {
        var i = 0;
        foreach (var r in mock.Items("search.json"))
        {
            var type = S(r, "type");
            if (type is not ("opportunity" or "reward")) continue; // etkinlik ve yerler canlı tablolardan aranır
            db.SearchEntries.Add(new SearchEntry { Id = S(r, "id"), Type = type, Title = S(r, "title"), Subtitle = S(r, "subtitle"), Keywords = type == "reward" ? "buan pazar ödül" : "fırsat indirim", Order = i++ });
        }
        i = 0;
        foreach (var term in (mock.Data("search.popular.json") as JsonArray)?.Select(t => t!.GetValue<string>()) ?? [])
            db.PopularSearches.Add(new PopularSearch { Term = term, Order = i++ });
    }

    private static void SeedNotifications(AppDb db, MockReader mock)
    {
        foreach (var n in mock.Items("notifications.json"))
            db.Notifications.Add(new Notification
            {
                Id = S(n, "id"), UserId = "usr-demo", Category = S(n, "category", "announcement"), Title = S(n, "title"), Body = S(n, "body"),
                CreatedAt = Dt(n, "createdAt") ?? DateTime.UtcNow, Unread = n["unread"]?.GetValue<bool>() ?? false,
                Icon = S(n, "icon", "megaphone"), Tone = I(n, "tone") ?? 4, Link = Link(n),
            });
    }

    private static void SeedSupport(AppDb db, MockReader mock)
    {
        foreach (var t in mock.Items("support.tickets.json"))
            db.SupportTickets.Add(new SupportTicket
            {
                Id = S(t, "id"), Number = S(t, "number"), UserId = "usr-demo", Subject = S(t, "subject"), Type = S(t, "type", "talep"),
                CreatedAt = DateTimeOffset.Parse(S(t, "createdAt"), CultureInfo.InvariantCulture), Status = S(t, "status", "received"), Message = S(t, "subject"),
            });
        var i = 0;
        foreach (var f in mock.Items("support.faq.json"))
            db.FaqItems.Add(new FaqItem { Id = S(f, "id"), Question = S(f, "question"), Answer = S(f, "answer"), Order = i++ });
    }

    private static IEnumerable<JsonObject> Arr(JsonObject? o, string key) => o?[key]?.AsArray().OfType<JsonObject>() ?? [];
    private static AppLink? Link(JsonObject o) => o["link"] is JsonObject l ? new AppLink { Type = S(l, "type"), Id = N(l, "id") } : null;
    private static string S(JsonObject? o, string key, string def = "") => o?[key]?.GetValue<string>() ?? def;
    private static string? N(JsonObject? o, string key) => o?[key]?.GetValue<string>();
    private static int? I(JsonObject? o, string key) => o?[key] is JsonValue v ? v.GetValue<int>() : null;
    private static DateTime? Dt(JsonObject? o, string key) =>
        o?[key]?.GetValue<string>() is { } s ? DateTime.Parse(s, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind) : null;
}
