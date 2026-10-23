using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Content;

/// <summary>/home, /stories, /search, /notifications, /support, /surveys, /ideas — şekiller mobil home/story/search/notification/support_service.dart ile birebir.</summary>
public static class ContentEndpoints
{
    private static readonly HashSet<string> SearchTypes = ["opportunity", "reward", "event", "place"];

    public static void MapContentEndpoints(this RouteGroupBuilder api)
    {
        api.MapGet("/home", async (AppDb db, CurrentUser me) => Ok.Data(await new HomeService(db).BuildAsync(me.Id)))
            .OptionalMember().WithTags("Home");

        MapStories(api.MapGroup("/stories").WithTags("Stories"));
        MapSearch(api.MapGroup("/search").WithTags("Search"));
        ContentSupportEndpoints.MapNotifications(api.MapGroup("/notifications").WithTags("Notifications"));
        ContentSupportEndpoints.MapSupport(api.MapGroup("/support").WithTags("Support"));
        ContentSupportEndpoints.MapParticipation(api);
    }

    private static void MapStories(RouteGroupBuilder g)
    {
        g.MapGet("/", async (AppDb db, CurrentUser me) =>
        {
            var seen = me.Id is null ? new HashSet<string>() : (await db.StorySeens.Where(s => s.UserId == me.Id).Select(s => s.StoryId).ToListAsync()).ToHashSet();
            var items = await db.Stories.Where(s => s.Active).OrderBy(s => s.Order).ToListAsync();
            return Ok.Data(new { items = items.Select(s => new HomeStoryDto(s.Id, s.Label, s.Icon, s.Tone, seen.Contains(s.Id))).ToList() });
        }).OptionalMember();

        g.MapGet("/{id}", async (string id, AppDb db) =>
        {
            var s = await db.Stories.FirstOrDefaultAsync(x => x.Id == id && x.Active) ?? throw ApiException.NotFound("Hikâye");
            return Ok.Data(new StoryDto(s.Id, s.Author, s.AuthorInitials, s.PublishedAt, s.Slides));
        });

        g.MapPost("/{id}/seen", async (string id, AppDb db, CurrentUser me) =>
        {
            if (!await db.Stories.AnyAsync(x => x.Id == id)) throw ApiException.NotFound("Hikâye");
            // Misafirde görüldü bilgisi yalnız cihazda tutulur.
            if (me.Id is { } uid && !await db.StorySeens.AnyAsync(s => s.UserId == uid && s.StoryId == id))
            {
                db.StorySeens.Add(new StorySeen { UserId = uid, StoryId = id });
                await db.SaveChangesAsync();
            }
            return Ok.Empty();
        }).OptionalMember();
    }

    private static void MapSearch(RouteGroupBuilder g)
    {
        // ?q=&types=opportunity,reward,event,place (boş → tümü). Sonuçlar tür grubuna göre sıralı: fırsat/ödül, etkinlik, yer.
        g.MapGet("/", async (string? q, string? types, AppDb db) =>
        {
            var wanted = string.IsNullOrWhiteSpace(types)
                ? SearchTypes
                : types.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries).Where(SearchTypes.Contains).ToHashSet();
            var items = await new HomeService(db).SearchAsync(q ?? "", wanted);
            return Ok.Data(new { items }, new PageMeta(1, Math.Max(items.Count, 1), items.Count));
        });

        g.MapGet("/popular", async (AppDb db) =>
            Ok.Data(await db.PopularSearches.OrderBy(p => p.Order).Select(p => p.Term).ToListAsync()));
    }
}
