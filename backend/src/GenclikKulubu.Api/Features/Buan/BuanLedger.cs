using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using GenclikKulubu.Api.Features.Auth;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Buan;

/// <summary>
/// Tüm BUAN hareketleri buradan geçer (sunucu tarafı tek yetkili). Kaydetmez; çağıran SaveChanges yapar.
/// Aynı (userId, refId) için ikinci kredi/debit yok sayılır (çift ödül koruması).
/// </summary>
public sealed class BuanLedger(AppDb db)
{
    public async Task<Wallet> OpenWallet(string userId)
    {
        var w = db.Wallets.Local.FirstOrDefault(x => x.UserId == userId) ?? await db.Wallets.FindAsync(userId);
        if (w is null) { w = new Wallet { UserId = userId }; db.Wallets.Add(w); }
        return w;
    }

    /// <param name="reason">İşlem başlığı; mobilde "title" olarak görünür ("Bir Adım At", "QR check-in · Aşık Veysel GM").</param>
    /// <param name="refId">Tekrar koruması anahtarı (örn. "steps:2026-10-16", "opp-claim:abc"). null → korumasız.</param>
    /// <param name="kind">earn | bonus (earn seri gününü işaretler).</param>
    public async Task<int> Credit(string userId, int amount, string reason, string? refId = null, string kind = "earn")
    {
        if (amount <= 0) throw ApiException.Validation("Tutar pozitif olmalı");
        var w = await OpenWallet(userId);
        if (refId is not null && await Exists(userId, refId)) return w.Balance;
        w.Balance += amount;
        w.LifetimeEarned += amount;
        db.BuanTransactions.Add(new BuanTransaction { UserId = userId, Title = reason, Amount = amount, Kind = kind, RefId = refId });
        if (kind == "earn") await MarkStreak(userId);
        return w.Balance;
    }

    public async Task<int> Debit(string userId, int amount, string reason, string? refId = null)
    {
        if (amount <= 0) throw ApiException.Validation("Tutar pozitif olmalı");
        var w = await OpenWallet(userId);
        if (refId is not null && await Exists(userId, refId)) return w.Balance;
        if (w.Balance < amount) throw ApiException.Conflict("Yetersiz BUAN bakiyesi");
        w.Balance -= amount;
        db.BuanTransactions.Add(new BuanTransaction { UserId = userId, Title = reason, Amount = -amount, Kind = "spend", RefId = refId });
        return w.Balance;
    }

    private async Task<bool> Exists(string userId, string refId) =>
        db.BuanTransactions.Local.Any(t => t.UserId == userId && t.RefId == refId) ||
        await db.BuanTransactions.AnyAsync(t => t.UserId == userId && t.RefId == refId);

    /// <summary>Bugün (TR) en az bir görev tamamlandı → seri günü; seri bonus gününe ulaşınca bonus.</summary>
    private async Task MarkStreak(string userId)
    {
        var today = Tr.Today;
        if (db.StreakDays.Local.Any(s => s.UserId == userId && s.Date == today) || await db.StreakDays.AnyAsync(s => s.UserId == userId && s.Date == today)) return;
        db.StreakDays.Add(new StreakDay { UserId = userId, Date = today });
        var days = await StreakLength(userId, today);
        var bonusDay = await Rule("streak.bonusDay", 10);
        var bonusAmount = await Rule("streak.bonusAmount", 500);
        if (days == bonusDay && bonusAmount > 0)
            await Credit(userId, bonusAmount, $"{bonusDay} gün seri bonusu", $"streak:{today:yyyy-MM-dd}", "bonus");
    }

    public async Task<int> StreakLength(string userId, DateOnly today)
    {
        var dates = (await db.StreakDays.Where(s => s.UserId == userId && s.Date >= today.AddDays(-400)).Select(s => s.Date).ToListAsync())
            .Concat(db.StreakDays.Local.Where(s => s.UserId == userId).Select(s => s.Date)).ToHashSet();
        var d = dates.Contains(today) ? today : today.AddDays(-1);
        var n = 0;
        while (dates.Contains(d)) { n++; d = d.AddDays(-1); }
        return n;
    }

    public async Task<int> Rule(string key, int fallback)
    {
        var r = await db.BuanRules.FindAsync(key);
        return r is not null && int.TryParse(r.Value, out var v) ? v : fallback;
    }

    public async Task<string> RuleText(string key, string fallback) => (await db.BuanRules.FindAsync(key))?.Value ?? fallback;
}

/// <summary>Diğer modüller için DI'siz giriş noktası (fırsat kullanımı, etkinlik check-in, puanlama). Kaydeder.</summary>
public static class BuanApi
{
    /// <summary>Puan yükler ve kaydeder; aynı (userId, refId) ikinci kez yüklenmez. Yeni bakiyeyi döner.</summary>
    public static async Task<int> Credit(AppDb db, string userId, int amount, string reason, string? refId)
    {
        var balance = await new BuanLedger(db).Credit(userId, amount, reason, refId);
        await db.SaveChangesAsync();
        return balance;
    }

    public static async Task<int> Debit(AppDb db, string userId, int amount, string reason, string? refId)
    {
        var balance = await new BuanLedger(db).Debit(userId, amount, reason, refId);
        await db.SaveChangesAsync();
        return balance;
    }
}

/// <summary>Kayıtta tetiklenen işler: cüzdan aç, hoş geldin bonusu, davet kaydı. MapBuanEndpoints statik ctor'u tetikler.</summary>
public static class BuanHooks
{
    static BuanHooks()
    {
        RegisterHooks.All.Add(async (db, user, bonus) =>
        {
            var ledger = new BuanLedger(db);
            await ledger.OpenWallet(user.Id);
            if (bonus > 0) await ledger.Credit(user.Id, bonus, "Hoş geldin bonusu", $"bonus:welcome:{user.Id}", "bonus");
            if (user.ReferredBy is { } inviter && !await db.Invitees.AnyAsync(i => i.InviteeUserId == user.Id))
                db.Invitees.Add(new Invitee
                {
                    InviterUserId = inviter, InviteeUserId = user.Id, Status = "pending",
                    Name = Tr.MaskName(user.FirstName, user.LastName), Initials = user.Initials,
                });
        });
    }

    public static void Touch() { }
}

/// <summary>Türkiye saati (UTC+3, yaz saati yok). Gün/hafta sınırları buna göre; JSON'da UTC döner.</summary>
public static class Tr
{
    public static readonly TimeSpan Offset = TimeSpan.FromHours(3);
    public static DateTime NowLocal => DateTime.UtcNow + Offset;
    public static DateOnly Today => DateOnly.FromDateTime(NowLocal);
    public static DateOnly ToLocalDate(DateTime utc) => DateOnly.FromDateTime(utc + Offset);
    public static DateTime StartOfDayUtc(DateOnly d) => DateTime.SpecifyKind(d.ToDateTime(TimeOnly.MinValue) - Offset, DateTimeKind.Utc);
    public static DateTime EndOfDayUtc(DateOnly d) => DateTime.SpecifyKind(d.ToDateTime(new TimeOnly(23, 59)) - Offset, DateTimeKind.Utc);
    public static DateOnly WeekStart(DateOnly d) => d.AddDays(-(((int)d.DayOfWeek + 6) % 7));
    public static DateOnly MonthStart(DateOnly d) => new(d.Year, d.Month, 1);
    public static DateTime NextMidnightUtc() => StartOfDayUtc(Today.AddDays(1));
    public static DateTime NextMondayUtc() => StartOfDayUtc(WeekStart(Today).AddDays(7));
    /// <summary>"Ayşe Su" → "Ayşe S."</summary>
    public static string MaskName(string first, string last) => string.IsNullOrEmpty(last) ? first : $"{first} {char.ToUpperInvariant(last[0])}.";
}

/// <summary>Idempotency-Key: aynı kullanıcı + anahtar → ilk yanıtın kopyası (24 saat).</summary>
public static class BuanIdem
{
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    public static async Task<IResult> Run(AppDb db, HttpRequest req, string userId, Func<Task<(object data, string message)>> work)
    {
        var key = req.Headers["Idempotency-Key"].FirstOrDefault();
        if (string.IsNullOrWhiteSpace(key)) { var (d, m) = await work(); return Ok.Data(d, message: m); }
        var cutoff = DateTime.UtcNow.AddHours(-24);
        var prev = await db.BuanIdempotency.FirstOrDefaultAsync(r => r.UserId == userId && r.Key == key && r.CreatedAt > cutoff);
        if (prev is not null) return Ok.Data(JsonNode.Parse(prev.DataJson), message: prev.Message);
        var (data, message) = await work();
        db.BuanIdempotency.Add(new BuanIdempotencyRecord { UserId = userId, Key = key, DataJson = JsonSerializer.Serialize(data, Json), Message = message });
        await db.SaveChangesAsync();
        return Ok.Data(data, message: message);
    }
}

/// <summary>QR check-in dönen kodu: "{placeId}.{window}.{hmac16}" — window = unix saniye / 30; ±1 pencere kabul.</summary>
public static class CheckInTokens
{
    public const int WindowSeconds = 30;

    public static long CurrentWindow() => DateTimeOffset.UtcNow.ToUnixTimeSeconds() / WindowSeconds;

    public static string Create(string placeId, string secret, long? window = null)
    {
        var w = window ?? CurrentWindow();
        return $"{placeId}.{w}.{Sign(placeId, secret, w)}";
    }

    public static (string placeId, bool valid) Parse(string token, Func<string, string?> secretOf)
    {
        var parts = token.Split('.');
        if (parts.Length != 3 || !long.TryParse(parts[1], out var w)) return ("", false);
        var secret = secretOf(parts[0]);
        if (secret is null) return (parts[0], false);
        var now = CurrentWindow();
        var ok = Math.Abs(now - w) <= 1 && CryptographicOperations.FixedTimeEquals(Encoding.ASCII.GetBytes(Sign(parts[0], secret, w)), Encoding.ASCII.GetBytes(parts[2]));
        return (parts[0], ok);
    }

    private static string Sign(string placeId, string secret, long window) =>
        Convert.ToHexString(HMACSHA256.HashData(Encoding.UTF8.GetBytes(secret), Encoding.UTF8.GetBytes($"{placeId}:{window}")))[..16];
}
