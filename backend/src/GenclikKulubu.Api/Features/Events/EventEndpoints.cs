using System.Globalization;
using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Events;

/// <summary>/events, /places, /map/pins, /facilities — şekiller mobil event/place/map_service.dart ile birebir.</summary>
public static class EventEndpoints
{
    public static void MapEventEndpoints(this RouteGroupBuilder api)
    {
        MapEvents(api.MapGroup("/events").WithTags("Events"));
        MapPlaces(api.MapGroup("/places").WithTags("Places"));

        api.MapGet("/facilities", async (string? cat, AppDb db) =>
        {
            var q = db.Places.Where(p => p.Kind == "facility");
            if (!string.IsNullOrWhiteSpace(cat)) q = q.Where(p => p.CategoryId == cat);
            var items = await q.OrderBy(p => p.Order).ThenBy(p => p.Name).ToListAsync();
            return Ok.Data(new { items = items.Select(p => PlaceSummaryDto.From(p)).ToList() });
        }).WithTags("Places");

        api.MapGet("/map/pins", async (string? layer, string? bbox, string? cat, AppDb db) =>
        {
            layer = string.IsNullOrWhiteSpace(layer) ? "places" : layer;
            if (layer is not ("places" or "events" or "opportunities"))
                throw ApiException.Validation("layer: places | events | opportunities", new FieldError("layer", "invalid"));
            var box = Geo.ParseBbox(bbox);
            var q = db.MapPins.Where(p => p.Layer == layer);
            if (!string.IsNullOrWhiteSpace(cat)) q = q.Where(p => p.CategoryId == cat);
            if (box is { } b) q = q.Where(p => p.Lng >= b.MinLng && p.Lng <= b.MaxLng && p.Lat >= b.MinLat && p.Lat <= b.MaxLat);
            var pins = await q.OrderBy(p => p.Order).ToListAsync();
            var cats = await db.MapCategories.OrderBy(c => c.Order).Select(c => new MapCategoryDto(c.Id, c.Label, c.Color)).ToListAsync();
            return Ok.Data(new MapPinsDto(cats, pins.Select(MapPinDto.From).ToList()));
        }).WithTags("Map");
    }

    private static void MapEvents(RouteGroupBuilder g)
    {
        // ?from=&to= (yyyy-MM-dd, uygulama 14 günlük pencere yollar) | ?date= (tek gün) | ?cat= | ?page=&pageSize=
        g.MapGet("/", async (string? from, string? to, string? date, string? cat, [AsParameters] Paging paging, AppDb db) =>
        {
            var q = db.Events.Where(e => e.Published);
            if (!string.IsNullOrWhiteSpace(cat)) q = q.Where(e => e.CategoryId == cat);
            if (ParseDay(date, "date") is { } d)
            {
                var (s, e1) = (d.ToDateTime(TimeOnly.MinValue), d.AddDays(1).ToDateTime(TimeOnly.MinValue));
                q = q.Where(e => e.StartsAt < e1 && (e.EndsAt ?? e.StartsAt) >= s);
            }
            else
            {
                if (ParseDay(from, "from") is { } f) { var s = f.ToDateTime(TimeOnly.MinValue); q = q.Where(e => (e.EndsAt ?? e.StartsAt) >= s); }
                if (ParseDay(to, "to") is { } t) { var e1 = t.AddDays(1).ToDateTime(TimeOnly.MinValue); q = q.Where(e => e.StartsAt < e1); }
            }
            var total = await q.CountAsync();
            var items = await q.OrderBy(e => e.StartsAt).ThenBy(e => e.Order).Skip(paging.Skip).Take(paging.Take).ToListAsync();
            var cats = await db.EventCategories.OrderBy(c => c.Order).Select(c => new EventCategoryDto(c.Id, c.Label)).ToListAsync();
            return Ok.Data(new EventFeedDto(cats, items.Select(EventItemDto.From).ToList()), paging.Meta(total));
        });

        g.MapGet("/{id}", async (string id, AppDb db, IConfiguration cfg, CurrentUser me) =>
            Ok.Data(await new EventService(db, cfg).DetailAsync(id, me.Id))).OptionalMember();

        g.MapPost("/{id}/apply", async (string id, HttpRequest req, AppDb db, IConfiguration cfg, CurrentUser me) =>
        {
            var key = req.Headers["Idempotency-Key"].FirstOrDefault();
            return Ok.Data(await new EventService(db, cfg).ApplyAsync(id, me.Require(), key));
        }).RequireMember();
    }

    private static void MapPlaces(RouteGroupBuilder g)
    {
        g.MapGet("/", async (string? cat, string? kind, [AsParameters] Paging paging, AppDb db) =>
        {
            var q = db.Places.AsQueryable();
            if (!string.IsNullOrWhiteSpace(cat)) q = q.Where(p => p.CategoryId == cat);
            if (!string.IsNullOrWhiteSpace(kind)) q = q.Where(p => p.Kind == kind);
            var total = await q.CountAsync();
            var items = await q.OrderBy(p => p.Order).ThenBy(p => p.Name).Skip(paging.Skip).Take(paging.Take).ToListAsync();
            return Ok.Data(new { items = items.Select(p => PlaceSummaryDto.From(p)).ToList() }, paging.Meta(total));
        });

        g.MapGet("/nearby", async (double? lat, double? lng, int? limit, AppDb db) =>
        {
            var all = await db.Places.OrderBy(p => p.Order).ToListAsync();
            var take = Math.Clamp(limit ?? 8, 1, 50);
            // Konum verilmezse demo mesafeleri (seed) kullanılır.
            var ranked = lat is { } la && lng is { } ln
                ? all.Select(p => (p, d: (int?)Geo.DistanceMeters(la, ln, p.Lat, p.Lng))).OrderBy(x => x.d).ThenBy(x => x.p.Name)
                : all.Select(p => (p, d: p.DistanceMeters)).OrderBy(x => x.d ?? int.MaxValue).ThenBy(x => x.p.Name);
            return Ok.Data(new { items = ranked.Take(take).Select(x => PlaceSummaryDto.From(x.p, x.d)).ToList() });
        });

        g.MapGet("/{id}", async (string id, AppDb db) =>
        {
            var p = await db.Places.FindAsync(id) ?? throw ApiException.NotFound("Yer");
            // TODO(varsayım): yer favorisi için uç yok; favorite her zaman false.
            return Ok.Data(new PlaceDetailDto(p.Id, p.Name, p.CategoryLabel, p.District, p.Kind, p.OpenNow, p.StatusLabel, p.Description, p.Address,
                p.Lat, p.Lng, p.Gallery, p.Hours, p.Amenities, p.Actions, p.CheckInEnabled, false));
        });
    }

    private static DateOnly? ParseDay(string? s, string field)
    {
        if (string.IsNullOrWhiteSpace(s)) return null;
        if (DateOnly.TryParse(s, CultureInfo.InvariantCulture, out var d)) return d;
        if (DateTime.TryParse(s, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out var dt)) return DateOnly.FromDateTime(dt);
        throw ApiException.Validation($"{field} biçimi yyyy-MM-dd olmalı", new FieldError(field, "invalid"));
    }
}
