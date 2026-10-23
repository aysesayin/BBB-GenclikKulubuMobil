using System.Globalization;
using System.Text.Json;
using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Events;

/// <summary>Başvuru iş kuralları (yaş, kategori kotası, kontenjan, bekleme listesi) ve Idempotency-Key. Tüm kararlar sunucuda.</summary>
public sealed class EventService(AppDb db, IConfiguration cfg)
{
    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

    public async Task<EventDetailDto> DetailAsync(string id, string? userId)
    {
        var e = await db.Events.FirstOrDefaultAsync(x => x.Id == id && x.Published) ?? throw ApiException.NotFound("Etkinlik");
        var status = "none";
        EventQuotaDto? quota = null;
        if (userId is not null)
        {
            var app = await db.EventApplications.FirstOrDefaultAsync(a => a.EventId == id && a.UserId == userId && a.Status != "cancelled");
            status = app?.Status ?? "none";
        }
        if (e.QuotaMonths is { } months)
        {
            var used = userId is null ? null : await LastQuotaUseAsync(e, userId, months);
            quota = new EventQuotaDto(e.QuotaTitle ?? $"{months} ayda 1 katılım.", e.QuotaMessage ?? "", used is null);
        }
        return new EventDetailDto(e.Id, e.Title, e.CategoryId, e.CategoryLabel, e.StartsAt, e.EndsAt, e.ApplyDeadline, e.PlaceName, e.PlaceNote,
            e.PlaceId, e.Lat, e.Lng, e.Price, e.PriceNote, e.AgeMin, e.AgeMax, e.AgeNote, e.Capacity, e.AttendeeCount, e.Attendees, e.CheckInBuan,
            quota, e.Program, e.CoverUrl, e.Cover, e.Icon, e.Tone, e.WaitlistOpen, status);
    }

    public async Task<EventApplyResultDto> ApplyAsync(string eventId, string userId, string? idempotencyKey)
    {
        if (!string.IsNullOrWhiteSpace(idempotencyKey))
        {
            var prev = await db.EventIdempotencyRecords.FindAsync(idempotencyKey);
            if (prev is not null && prev.UserId == userId && prev.CreatedAt > DateTime.UtcNow.AddHours(-24))
                return JsonSerializer.Deserialize<EventApplyResultDto>(prev.ResponseJson, MockReader.Json)!;
        }

        var e = await db.Events.FirstOrDefaultAsync(x => x.Id == eventId && x.Published) ?? throw ApiException.NotFound("Etkinlik");
        var user = await db.Users.FindAsync(userId) ?? throw ApiException.Unauthorized();
        var today = DateOnly.FromDateTime(DateTime.UtcNow);

        if (await db.EventApplications.AnyAsync(a => a.EventId == eventId && a.UserId == userId && a.Status != "cancelled"))
            throw ApiException.Conflict("Bu etkinliğe zaten başvurdun");

        // TODO(varsayım): demo verisindeki tarihler sabit olduğundan son başvuru / geçmiş tarih kontrolü varsayılan kapalı (Events:EnforceDeadlines=true ile açılır).
        if (cfg.GetValue<bool>("Events:EnforceDeadlines") && e.ApplyDeadline is { } deadline && deadline < DateTime.UtcNow)
            throw ApiException.Conflict("Bu etkinliğin başvuru süresi doldu");

        var age = user.AgeOn(today);
        if ((e.AgeMin is { } min && age < min) || (e.AgeMax is { } max && age > max))
            throw ApiException.Forbidden($"Bu etkinlik {e.AgeMin ?? 0}–{e.AgeMax ?? 99} yaş aralığı için");

        if (e.QuotaMonths is { } months && await LastQuotaUseAsync(e, userId, months) is { } used)
        {
            var next = used.StartsAt.AddMonths(months);
            throw ApiException.Conflict($"{e.CategoryLabel} hakkını {MonthYear(used.StartsAt)}’{YearSuffix(used.StartsAt)} kullandın. " +
                                        $"Bir sonraki hakkın {MonthYear(next)}’{YearSuffix(next)} açılıyor.");
        }

        EventApplyResultDto result;
        if (e.IsFull)
        {
            if (!e.WaitlistOpen) throw ApiException.Conflict("Kontenjan doldu");
            db.EventApplications.Add(new EventApplication { EventId = e.Id, UserId = userId, Status = "waitlisted" });
            result = new("waitlisted", "Bekleme listesine eklendin. Yer açılırsa haber vereceğiz.", e.AttendeeCount);
        }
        else
        {
            e.AttendeeCount++;
            db.EventApplications.Add(new EventApplication { EventId = e.Id, UserId = userId, Status = "applied" });
            result = new("applied", "Başvurun alındı. Etkinlikten 1 gün önce hatırlatacağız.", e.AttendeeCount);
        }

        if (!string.IsNullOrWhiteSpace(idempotencyKey))
            db.EventIdempotencyRecords.Add(new EventIdempotencyRecord { Key = idempotencyKey, UserId = userId, EventId = e.Id, ResponseJson = JsonSerializer.Serialize(result, MockReader.Json) });
        await db.SaveChangesAsync();
        return result;
    }

    /// <summary>Aynı kategoride, son N ay içinde katıldığı (applied) etkinlik; yoksa null → hak açık.</summary>
    private async Task<Event?> LastQuotaUseAsync(Event e, string userId, int months)
    {
        var since = DateTime.UtcNow.AddMonths(-months);
        return await db.EventApplications
            .Where(a => a.UserId == userId && a.Status == "applied" && a.EventId != e.Id)
            .Join(db.Events, a => a.EventId, x => x.Id, (a, x) => x)
            .Where(x => x.CategoryId == e.CategoryId && x.StartsAt >= since)
            .OrderByDescending(x => x.StartsAt)
            .FirstOrDefaultAsync();
    }

    private static string MonthYear(DateTime d) => d.ToString("MMMM yyyy", Tr);

    /// <summary>Bulunma eki yılın okunuşuna göre: 2026 "altı" → ’da, 2027 "yedi" → ’de, 2025 "beş" → ’te.</summary>
    private static string YearSuffix(DateTime d) => (d.Year % 10) switch { 0 or 6 or 9 => "da", 1 or 2 or 7 or 8 => "de", _ => "te" };
}

/// <summary>Küresel mesafe (metre).</summary>
public static class Geo
{
    public static int DistanceMeters(double lat1, double lng1, double lat2, double lng2)
    {
        const double r = 6371000;
        double Rad(double v) => v * Math.PI / 180;
        var dLat = Rad(lat2 - lat1);
        var dLng = Rad(lng2 - lng1);
        var a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2) + Math.Cos(Rad(lat1)) * Math.Cos(Rad(lat2)) * Math.Sin(dLng / 2) * Math.Sin(dLng / 2);
        return (int)Math.Round(r * 2 * Math.Atan2(Math.Sqrt(a), Math.Sqrt(1 - a)));
    }

    /// <summary>?bbox=minLng,minLat,maxLng,maxLat</summary>
    public static (double MinLng, double MinLat, double MaxLng, double MaxLat)? ParseBbox(string? bbox)
    {
        if (string.IsNullOrWhiteSpace(bbox)) return null;
        var p = bbox.Split(',');
        if (p.Length != 4) throw ApiException.Validation("bbox biçimi: minLng,minLat,maxLng,maxLat", new FieldError("bbox", "invalid"));
        var v = new double[4];
        for (var i = 0; i < 4; i++)
            if (!double.TryParse(p[i], NumberStyles.Float, CultureInfo.InvariantCulture, out v[i]))
                throw ApiException.Validation("bbox sayısal olmalı", new FieldError("bbox", "invalid"));
        return (v[0], v[1], v[2], v[3]);
    }
}
