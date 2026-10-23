using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Users;

/// <summary>Users modülü yardımcıları: dijital kart jetonu/PIN, idempotency, dosya denetimi, DTO dönüşümleri.</summary>
public static class UserService
{
    public const int CardTokenTtlSeconds = 30;
    public const long MaxUploadBytes = 5 * 1024 * 1024;
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    public static DateOnly Today => DateOnly.FromDateTime(DateTime.UtcNow);

    // ── Dijital kart ──────────────────────────────────────────────────────────────

    /// <summary>Günlük 4 haneli PIN: HMAC(userId + gün). Aynı gün aynı kullanıcı → aynı PIN; ertesi gün değişir.</summary>
    public static string DailyPin(string userId, DateOnly day, string secret)
    {
        var mac = HMACSHA256.HashData(Encoding.UTF8.GetBytes(secret), Encoding.UTF8.GetBytes($"pin:{userId}:{day:yyyy-MM-dd}"));
        return (BitConverter.ToUInt32(mac, 0) % 10000).ToString("D4");
    }

    /// <summary>30 sn'lik pencereye bağlı dönen jeton: "GKC1.{userId}.{pencere}.{hmac}".</summary>
    public static string RotatingToken(string userId, DateTime nowUtc, string secret)
    {
        var window = new DateTimeOffset(nowUtc).ToUnixTimeSeconds() / CardTokenTtlSeconds;
        var mac = HMACSHA256.HashData(Encoding.UTF8.GetBytes(secret), Encoding.UTF8.GetBytes($"card:{userId}:{window}"));
        return $"GKC1.{userId}.{window}.{Convert.ToHexString(mac)[..16].ToLowerInvariant()}";
    }

    /// <summary>BUAN qr-checkin tarafı için: jeton geçerliyse (bu veya bir önceki pencere) userId döner.</summary>
    public static string? ValidateRotatingToken(string token, DateTime nowUtc, string secret)
    {
        var parts = token.Split('.');
        if (parts.Length != 4 || parts[0] != "GKC1") return null;
        var userId = parts[1];
        var current = new DateTimeOffset(nowUtc).ToUnixTimeSeconds() / CardTokenTtlSeconds;
        foreach (var w in new[] { current, current - 1 })
        {
            var mac = HMACSHA256.HashData(Encoding.UTF8.GetBytes(secret), Encoding.UTF8.GetBytes($"card:{userId}:{w}"));
            if (parts[2] == w.ToString() && parts[3] == Convert.ToHexString(mac)[..16].ToLowerInvariant()) return userId;
        }
        return null;
    }

    public static string Secret(IConfiguration cfg) => cfg["Card:Secret"] ?? cfg["Jwt:Key"] ?? "genclik-kulubu";

    // ── Idempotency (24 saat) ─────────────────────────────────────────────────────

    public static async Task<IResult?> ReplayAsync(AppDb db, HttpRequest req, string userId)
    {
        var key = req.Headers["Idempotency-Key"].FirstOrDefault();
        if (string.IsNullOrWhiteSpace(key)) return null;
        var rec = await db.UserIdempotencyRecords.FindAsync(userId + ":" + key);
        if (rec is null) return null;
        if (rec.CreatedAt < DateTime.UtcNow.AddHours(-24)) { db.UserIdempotencyRecords.Remove(rec); await db.SaveChangesAsync(); return null; }
        return Results.Content(rec.Response, "application/json");
    }

    public static async Task<IResult> StoreAsync<T>(AppDb db, HttpRequest req, string userId, T data, string message = "")
    {
        var envelope = new Envelope<T>(true, data, message, []);
        var key = req.Headers["Idempotency-Key"].FirstOrDefault();
        if (!string.IsNullOrWhiteSpace(key))
        {
            db.UserIdempotencyRecords.Add(new UserIdempotencyRecord { Key = userId + ":" + key, UserId = userId, Response = JsonSerializer.Serialize(envelope, Json) });
            await db.SaveChangesAsync();
        }
        return Ok.Data(data, message: message);
    }

    // ── Dosya ─────────────────────────────────────────────────────────────────────

    public static async Task<UserDocument> ReadUploadAsync(IFormFile? file, string userId, string kind, string? discountId = null)
    {
        if (file is null || file.Length == 0) throw ApiException.Validation("Dosya gerekli", new FieldError("file", "required"));
        if (file.Length > MaxUploadBytes) throw ApiException.Validation("Dosya en fazla 5 MB olabilir", new FieldError("file", "too_large"));
        using var ms = new MemoryStream();
        await file.CopyToAsync(ms);
        return new UserDocument
        {
            UserId = userId, Kind = kind, DiscountId = discountId, FileName = Path.GetFileName(file.FileName),
            ContentType = string.IsNullOrWhiteSpace(file.ContentType) ? "application/octet-stream" : file.ContentType,
            Size = file.Length, Bytes = ms.ToArray(),
        };
    }

    // ── DTO ───────────────────────────────────────────────────────────────────────

    public static ChildDto ToDto(this Child c, DateOnly today) =>
        new(c.Id, c.DisplayName, c.FirstName.Length > 0 ? c.FirstName[..1].ToUpperInvariant() : "", c.AgeOn(today), c.Note, c.MernisVerified);

    public static UserDiscountDto ToDto(this UserDiscount d, string typeName) =>
        new(d.Id, d.TypeId, typeName, EffectiveStatus(d), d.Rate, d.SubmittedAt, d.ValidUntil, d.RejectReason);

    /// <summary>Onaylı ama süresi geçmişse "expired"; 15 gün içinde bitiyorsa "expiring" (mobil de aynı kuralı uygular).</summary>
    private static string EffectiveStatus(UserDiscount d)
    {
        if (d.Status != "approved" || d.ValidUntil is not { } until) return d.Status;
        var left = until.DayNumber - Today.DayNumber;
        return left < 0 ? "expired" : left <= 15 ? "expiring" : d.Status;
    }

    public static async Task<UserPreferences> PreferencesAsync(AppDb db, string userId)
    {
        var p = await db.UserPreferences.FindAsync(userId);
        if (p is null) { p = new UserPreferences { UserId = userId }; db.UserPreferences.Add(p); }
        return p;
    }
}
