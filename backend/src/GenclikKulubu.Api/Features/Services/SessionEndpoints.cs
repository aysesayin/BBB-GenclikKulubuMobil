using System.Globalization;
using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using GenclikKulubu.Api.Features.Users;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Services;

/// <summary>/services/items/{id}/sessions (haftalık ızgara, canlı kontenjan) ve /waitlist.</summary>
public static class SessionEndpoints
{
    public static void MapSessionEndpoints(this RouteGroupBuilder api)
    {
        var g = api.MapGroup("/services/items").WithTags("Services");

        g.MapGet("/{itemId}/sessions", async (string itemId, string? from, string? to, AppDb db, CurrentUser me) =>
        {
            var item = await db.ServiceItems.FindAsync(itemId) ?? throw ApiException.NotFound("Hizmet");
            var today = ServiceClock.Today;
            var start = ParseDate(from) ?? today.AddDays(-(((int)today.DayOfWeek + 6) % 7)); // haftanın pazartesisi
            var end = ParseDate(to) ?? start.AddDays(6);
            if (end < start) throw ApiException.Validation("Tarih aralığı geçersiz", new FieldError("to", "invalid"));
            if (end.DayNumber - start.DayNumber > 62) end = start.AddDays(62);

            var s0 = start.ToDateTime(TimeOnly.MinValue);
            var s1 = end.AddDays(1).ToDateTime(TimeOnly.MinValue);
            var sessions = await db.ServiceSessions.Where(s => s.ItemId == itemId && s.Start >= s0 && s.Start < s1).OrderBy(s => s.Start).ToListAsync();
            var dayStatus = await db.SessionDays.Where(d => d.Date >= start && d.Date <= end).ToDictionaryAsync(d => d.Date, d => d.Status);
            var holds = await SessionCatalog.ActiveHoldsAsync(db, sessions.Select(s => s.Id));

            var days = Enumerable.Range(0, end.DayNumber - start.DayNumber + 1).Select(start.AddDays)
                .Select(d => new SessionDayDto(d, dayStatus.GetValueOrDefault(d, "open"), d == today)).ToList();
            var slots = sessions.Select(s => SessionCatalog.Slot(s, dayStatus, holds)).ToList();

            // Giriş yapan üye: yaş/cinsiyet ve katılımcı listesi (kendisi + çocukları).
            User? user = me.Id is null ? null : await db.Users.FindAsync(me.Id);
            var participants = user is null ? [] : await SessionCatalog.ParticipantsAsync(db, user);
            var self = participants.FirstOrDefault(p => p.Relation == "self");

            return Ok.Data(new
            {
                itemId = item.Id, title = item.SessionTitle, facilityName = item.FacilityName, holdMinutes = item.HoldMinutes,
                viewerAge = self?.Age, viewerGender = self?.Gender ?? "unknown",
                rules = new { requiresSwimConfirmation = item.RequiresSwimConfirmation, ageRules = SessionCatalog.PoolAgeRules, minAge = item.MinAge, maxAge = item.MaxAge },
                participants, days, slots,
            });
        }).OptionalMember();

        g.MapPost("/{itemId}/waitlist", async (string itemId, WaitlistRequest req, AppDb db, CurrentUser me) =>
        {
            var userId = me.Require();
            var session = await db.ServiceSessions.FirstOrDefaultAsync(s => s.Id == req.SessionId && s.ItemId == itemId) ?? throw ApiException.NotFound("Seans");
            var (status, _) = await SessionCatalog.LiveStatusAsync(db, session);
            if (status != "full") throw ApiException.Conflict("Bu seansta yer var; bekleme listesi yalnız dolu seanslar için");

            var entries = await db.WaitlistEntries.Where(w => w.SessionId == session.Id).OrderBy(w => w.Id).ToListAsync();
            var mine = entries.FindIndex(w => w.UserId == userId);
            if (mine >= 0) return Ok.Data(new { position = mine + 1 }, message: "Zaten bekleme listesindesin.");
            db.WaitlistEntries.Add(new WaitlistEntry { UserId = userId, SessionId = session.Id });
            await db.SaveChangesAsync();
            return Ok.Data(new { position = entries.Count + 1 }, message: "Bekleme listesine eklendin.");
        }).RequireMember();
    }

    private static DateOnly? ParseDate(string? s) =>
        DateOnly.TryParseExact(s, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d) ? d : null;
}

/// <summary>Kontenjan ve seans durumu hesapları (tek yer: sessions, hold, waitlist, sports-branches hepsi bunu kullanır).</summary>
public static class SessionCatalog
{
    // TODO(varsayım): havuz yaş kuralları panel ayarı olacak; şimdilik services.pools.json ile aynı sabitler.
    public static readonly object PoolAgeRules = new { minAge = 6, guardianUntil = 15, permissionUntil = 17 };
    public const int PoolMinAge = 6;

    public static async Task<Dictionary<string, int>> ActiveHoldsAsync(AppDb db, IEnumerable<string> sessionIds)
    {
        var ids = sessionIds.ToList();
        var now = ServiceClock.UtcNow;
        return await db.CartHolds.Where(h => ids.Contains(h.SessionId) && h.ExpiresAt > now)
            .GroupBy(h => h.SessionId).Select(x => new { x.Key, N = x.Count() }).ToDictionaryAsync(x => x.Key, x => x.N);
    }

    public static SessionSlotDto Slot(ServiceSession s, IReadOnlyDictionary<DateOnly, string> dayStatus, IReadOnlyDictionary<string, int> holds)
    {
        var booked = s.Booked + holds.GetValueOrDefault(s.Id);
        return new SessionSlotDto(s.Id, s.Start, s.End, s.Label, s.Gender, s.Price, s.ListPrice, s.LateJoinRate, s.Capacity, booked,
            Status(s, dayStatus.GetValueOrDefault(DateOnly.FromDateTime(s.Start), "open"), booked));
    }

    public static string Status(ServiceSession s, string dayStatus, int booked)
    {
        if (s.Status != "open") return s.Status; // cancelled | maintenance
        if (dayStatus is "holiday" or "maintenance") return dayStatus;
        if (dayStatus == "closed") return "cancelled";
        return booked >= s.Capacity ? "full" : "open";
    }

    /// <summary>Tek seansın canlı durumu ve boş yer sayısı.</summary>
    public static async Task<(string Status, int Available)> LiveStatusAsync(AppDb db, ServiceSession s)
    {
        var date = DateOnly.FromDateTime(s.Start);
        var day = await db.SessionDays.Where(d => d.Date == date).Select(d => d.Status).FirstOrDefaultAsync() ?? "open";
        var holds = await ActiveHoldsAsync(db, [s.Id]);
        var booked = s.Booked + holds.GetValueOrDefault(s.Id);
        return (Status(s, day, booked), Math.Max(0, s.Capacity - booked));
    }

    /// <summary>Kalem başına kalan yer: gelecekteki açık seansların en yüksek boş yeri.</summary>
    public static async Task<Dictionary<string, int>> LeftByItemAsync(AppDb db, IReadOnlyList<string> itemIds)
    {
        var now = ServiceClock.LocalNow;
        var sessions = await db.ServiceSessions.Where(s => itemIds.Contains(s.ItemId) && s.Start > now && s.Status == "open").ToListAsync();
        var holds = await ActiveHoldsAsync(db, sessions.Select(s => s.Id));
        return sessions.GroupBy(s => s.ItemId)
            .ToDictionary(g => g.Key, g => g.Max(s => Math.Max(0, s.Capacity - s.Booked - holds.GetValueOrDefault(s.Id))));
    }

    public static async Task<List<ParticipantDto>> ParticipantsAsync(AppDb db, User user)
    {
        var today = ServiceClock.Today;
        var list = new List<ParticipantDto>
        {
            new(user.Id, $"{user.FirstName} {user.LastName}".Trim(), user.AgeOn(today), await MemberProfileProvider.GenderOf(db, user.Id) ?? "unknown", "self"),
        };
        foreach (var c in await db.Children.Where(c => c.UserId == user.Id).OrderBy(c => c.FirstName).ToListAsync())
            list.Add(new(c.Id, c.FirstName, new User { BirthDate = c.BirthDate }.AgeOn(today), await MemberProfileProvider.GenderOf(db, c.Id) ?? "unknown", "child"));
        return list;
    }
}
