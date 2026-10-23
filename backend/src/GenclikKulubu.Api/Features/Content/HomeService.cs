using System.Globalization;
using GenclikKulubu.Api.Data;
using GenclikKulubu.Api.Features.Events;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Content;

/// <summary>/home bloklarını ve aramayı birleştirir. Üye verisi kancalardan (ContentHooks), yoksa seed'den.</summary>
public sealed class HomeService(AppDb db)
{
    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");
    public const string BlocksKey = "home.blocks";
    public const string DefaultBlocks = "stories,tasks,banners,shortcuts,deals,events,nearby,league";

    public async Task<HomeFeedDto> BuildAsync(string? userId)
    {
        var settings = await db.AppSettings.Where(s => s.Key.StartsWith("home.")).ToDictionaryAsync(s => s.Key, s => s.Value);
        var blocks = settings.GetValueOrDefault(BlocksKey, DefaultBlocks).Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries).ToList();

        HomeUserDto? user = null; HomeWalletDto? wallet = null; HomeLeagueDto? league = null; List<HomeTaskDto>? tasks = null; var unread = 0;
        var seen = new HashSet<string>();
        if (userId is not null && await db.Users.FindAsync(userId) is { } u)
        {
            user = new HomeUserDto(u.FirstName, u.LastName);
            wallet = ContentHooks.BalanceProvider is { } bp ? await bp(db, userId) : null;
            wallet ??= new HomeWalletDto(int.Parse(settings.GetValueOrDefault("home.demo.balance", "0")), int.Parse(settings.GetValueOrDefault("home.demo.streak", "0")));
            league = ContentHooks.LeagueProvider is { } lp ? await lp(db, userId) : null;
            league ??= await DefaultLeagueAsync();
            tasks = ContentHooks.TasksProvider is { } tp ? await tp(db, userId) : null;
            unread = await db.Notifications.CountAsync(n => n.UserId == userId && n.Unread);
            seen = (await db.StorySeens.Where(s => s.UserId == userId).Select(s => s.StoryId).ToListAsync()).ToHashSet();
        }
        else
        {
            // Misafir: üye blokları gösterilmez.
            blocks.RemoveAll(b => b is "tasks" or "league");
        }
        tasks ??= await db.HomeTasks.OrderBy(t => t.Order).Select(t => new HomeTaskDto(t.Id, t.Title, t.Subtitle, t.Points, t.Progress, t.Icon, t.Accent, t.Link)).ToListAsync();

        var stories = await db.Stories.Where(s => s.Active).OrderBy(s => s.Order).ToListAsync();
        var banners = await db.HomeBanners.Where(b => b.Active).OrderBy(b => b.Order).Select(b => new HomeBannerDto(b.Id, b.Kicker, b.Title, b.CtaLabel, b.Tone, b.Link)).ToListAsync();
        var shortcuts = await db.HomeShortcuts.OrderBy(s => s.Order).Select(s => new HomeShortcutDto(s.Id, s.Label, s.Icon, s.Tone, s.Link)).ToListAsync();
        var deals = ContentHooks.DealsProvider is { } dp ? await dp(db, userId) : null;
        deals ??= (await db.HomeDeals.OrderBy(d => d.Order).ToListAsync())
            .Select(d => new HomeDealDto(d.Id, d.Brand, d.Logo, d.Badge, d.Title, d.EndsAt is { } e ? Math.Max(0, (int)Math.Ceiling((e - DateTime.UtcNow).TotalDays)) : d.DaysLeft, d.Tone)).ToList();

        return new HomeFeedDto(user, wallet, unread, blocks,
            stories.Select(s => new HomeStoryDto(s.Id, s.Label, s.Icon, s.Tone, seen.Contains(s.Id))).ToList(),
            tasks, banners, shortcuts, deals, await UpcomingEventsAsync(2), await NearbyAsync(), league);
    }

    /// <summary>Önümüzdeki 2 etkinlik; hiç yoksa (demo verisi geçmişte kaldıysa) en son 2.</summary>
    private async Task<List<HomeEventDto>> UpcomingEventsAsync(int take)
    {
        var now = DateTime.Now; // etkinlik saatleri duvar saati (Kind=Unspecified)
        var items = await db.Events.Where(e => e.Published && e.StartsAt >= now && e.Order < 100).OrderBy(e => e.StartsAt).Take(take).ToListAsync();
        if (items.Count == 0) items = (await db.Events.Where(e => e.Published && e.Order < 100).OrderByDescending(e => e.StartsAt).Take(take).ToListAsync()).OrderBy(e => e.StartsAt).ToList();
        return items.Select(e => new HomeEventDto(e.Id, e.Title, e.StartsAt, ShortPlace(e.PlaceName), e.Capacity, e.AttendeeCount, ToneIndex(e.Tone))).ToList();
    }

    private async Task<HomeNearbyDto?> NearbyAsync()
    {
        // TODO(varsayım): /home konum almaz; demo mesafeleri (seed) kullanılır. moreCount = 3 km içindeki diğer yerler.
        var places = await db.Places.Where(p => p.DistanceMeters != null).OrderBy(p => p.DistanceMeters).ToListAsync();
        if (places.Count == 0) return null;
        var first = places[0];
        return new HomeNearbyDto(first.Id, ShortPlace(first.Name), first.DistanceMeters ?? 0, places.Count(p => p.Id != first.Id && p.DistanceMeters <= 3000));
    }

    private async Task<HomeLeagueDto?> DefaultLeagueAsync()
    {
        var l = await db.HomeLeagueDefaults.FindAsync("default");
        if (l is null) return null;
        var seconds = (int)Math.Max(0, (l.SeasonEndsAt - DateTime.UtcNow).TotalSeconds);
        return new HomeLeagueDto(l.Tier, l.Rank, seconds, l.Progress, l.PointsToPromotion, l.PointsToPromotion <= ContentHooks.NearPromotionThreshold);
    }

    public async Task<List<SearchResultDto>> SearchAsync(string q, HashSet<string> types)
    {
        var needle = q.Trim().ToLower(Tr);
        if (needle.Length == 0) return [];
        bool Has(params string?[] fields) => fields.Any(f => f is not null && f.ToLower(Tr).Contains(needle));
        var results = new List<(int Rank, SearchResultDto Dto)>();

        if (types.Contains("opportunity") || types.Contains("reward"))
        {
            var live = ContentHooks.SearchProvider is { } sp ? await sp(db, q) : null;
            if (live is not null) results.AddRange(live.Where(r => types.Contains(r.Type)).Select(r => (0, r)));
            else
                results.AddRange((await db.SearchEntries.Where(e => e.Type == "opportunity" || e.Type == "reward").OrderBy(e => e.Order).ToListAsync())
                    .Where(e => types.Contains(e.Type) && Has(e.Title, e.Subtitle, e.Keywords))
                    .Select(e => (0, new SearchResultDto(e.Id, e.Type, e.Title, e.Subtitle))));
        }
        if (types.Contains("event"))
            results.AddRange((await db.Events.Where(e => e.Published && e.Order < 100).OrderBy(e => e.StartsAt).ToListAsync())
                .Where(e => Has(e.Title, e.PlaceName, e.CategoryLabel, string.Join(' ', e.Tags)))
                .Select(e => (1, new SearchResultDto(e.Id, "event", e.Title, $"{e.StartsAt.ToString("d MMM", Tr)} · {ShortPlace(e.PlaceName)}"))));
        if (types.Contains("place"))
            results.AddRange((await db.Places.OrderBy(p => p.Order).ToListAsync())
                .Where(p => Has(p.Name, p.CategoryLabel, p.District, string.Join(' ', p.Amenities)))
                .Select(p => (2, new SearchResultDto(p.Id, "place", p.Name, string.Join(" · ", new[] { p.District, Distance(p.DistanceMeters), p.CategoryLabel }.Where(s => s != ""))))));

        return results.OrderBy(r => r.Rank).Select(r => r.Dto).ToList();
    }

    private static string Distance(int? m) => m is null ? "" : m < 1000 ? $"{m} m" : $"{(m.Value / 1000.0).ToString("0.#", Tr)} km";
    private static string ShortPlace(string name) => name.Replace("Gençlik Spor Merkezi", "GSM").Replace("Gençlik Merkezi", "GM").Split(',')[0].Trim();
    private static int ToneIndex(string tone) => tone.StartsWith("tile") && int.TryParse(tone[4..], out var i) ? i : 2;
}
