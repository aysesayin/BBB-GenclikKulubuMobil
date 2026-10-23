using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using GenclikKulubu.Api.Features.Auth;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Users;

/// <summary>
/// /users/me/* — profil, istatistik, iletişim, tercihler, avatar, KVKK silme, dijital kart.
/// Çocuk/indirim/ilgi alanı uçları <see cref="UserProfileEndpoints"/> içinde. Şekiller `assets/mock/users.me*.json` ile birebir.
/// </summary>
public static class UserEndpoints
{
    public static void MapUserEndpoints(this RouteGroupBuilder api)
    {
        var g = api.MapGroup("/users/me").WithTags("Users");

        g.MapGet("", async (AppDb db, CurrentUser me, IServiceProvider sp) =>
        {
            var u = await db.Users.FindAsync(me.Require()) ?? throw ApiException.Unauthorized();
            var lvl = await SnapshotUserStatsProvider.Resolve(sp, db).LevelAsync(u.Id);
            return Ok.Data(new
            {
                u.Id, u.FirstName, u.LastName, u.TcknMasked, u.MemberNo, lvl.Level, lvl.LevelName,
                PhoneMasked = Crypto.MaskPhone(u.Phone), EmailMasked = Crypto.MaskEmail(u.Email),
                u.AvatarUrl, u.PasswordChangedAt, lvl.BuanBalance, lvl.Streak,
            });
        }).RequireMember();

        g.MapGet("/stats", async (AppDb db, CurrentUser me, IServiceProvider sp) =>
        {
            var s = await SnapshotUserStatsProvider.Resolve(sp, db).StatsAsync(me.Require());
            return Ok.Data(new { s.TotalBuanEarned, s.EventsAttended, s.OpportunitiesUsed, s.DistrictRank, s.BadgeCount, s.FeaturedBadges, s.PendingPayments, s.OpenSurveys });
        }).RequireMember();

        // ── İletişim ─────────────────────────────────────────────────────────────
        g.MapPut("/contact", async (ContactUpdateRequest req, AppDb db, CurrentUser me, IConfiguration cfg) =>
        {
            var u = await db.Users.FindAsync(me.Require()) ?? throw ApiException.Unauthorized();
            var type = req.Type ?? (req.Email is not null ? "email" : "phone");
            var value = (req.Value ?? req.Phone ?? req.Email ?? "").Trim();
            if (type == "phone")
            {
                value = AuthEndpoints.NormalizePhone(value);
                if (value.Length != 11) throw ApiException.Validation("Telefon numarası 11 haneli olmalı", new FieldError("value", "invalid"));
                if (await db.Users.AnyAsync(x => x.Phone == value && x.Id != u.Id)) throw ApiException.Conflict("Bu telefon başka bir üyeye kayıtlı");
            }
            else if (type == "email")
            {
                value = value.ToLowerInvariant();
                if (!value.Contains('@') || value.Length < 5) throw ApiException.Validation("E-posta geçersiz", new FieldError("value", "invalid"));
                if (await db.Users.AnyAsync(x => x.Email == value && x.Id != u.Id)) throw ApiException.Conflict("Bu e-posta başka bir üyeye kayıtlı");
            }
            else throw ApiException.Validation("type phone|email olmalı", new FieldError("type", "invalid"));

            // Doğrulanmış OTP jetonu geldiyse (auth/otp/verify) değişiklik hemen uygulanır.
            if (req.OtpToken is { Length: > 0 } tok && await db.OtpChallenges.AnyAsync(c => c.VerificationToken == tok && c.Used))
            {
                Apply(u, type, value);
                await db.SaveChangesAsync();
                return Ok.Data(new { challengeId = "", maskedTarget = Mask(type, value), expiresIn = 0, codeLength = 6 }, message: "İletişim bilgisi güncellendi");
            }

            // TODO(varsayım): SMS/e-posta sağlayıcısı yok; kod Demo:OtpCode. Doğrulama: POST /users/me/contact/verify {challengeId, code}.
            var ch = new ContactChange { UserId = u.Id, Type = type, Value = value, Code = cfg["Demo:OtpCode"] ?? Crypto.Code(6), ExpiresAt = DateTime.UtcNow.AddSeconds(120) };
            db.ContactChanges.Add(ch);
            await db.SaveChangesAsync();
            return Ok.Data(new { challengeId = ch.Id, maskedTarget = Mask(type, value), expiresIn = 120, codeLength = 6 }, message: "Doğrulama kodu gönderildi.");
        }).RequireMember();

        g.MapPost("/contact/verify", async (ContactVerifyRequest req, AppDb db, CurrentUser me) =>
        {
            var u = await db.Users.FindAsync(me.Require()) ?? throw ApiException.Unauthorized();
            var ch = await db.ContactChanges.FirstOrDefaultAsync(c => c.Id == req.ChallengeId && c.UserId == u.Id && !c.Applied);
            if (ch is null || ch.ExpiresAt < DateTime.UtcNow || ch.Code != req.Code)
                throw ApiException.Validation("Kod hatalı", new FieldError("code", "invalid"));
            Apply(u, ch.Type, ch.Value);
            ch.Applied = true;
            await db.SaveChangesAsync();
            return Ok.Empty("İletişim bilgisi güncellendi");
        }).RequireMember();

        // ── Tercihler ────────────────────────────────────────────────────────────
        g.MapGet("/preferences", async (AppDb db, CurrentUser me) =>
        {
            var p = await UserService.PreferencesAsync(db, me.Require());
            return Ok.Data(new PreferencesDto(p.Opportunities, p.Events, p.StreakReminder, p.Announcements, p.Achievements, p.Language));
        }).RequireMember();

        g.MapPut("/preferences", async (PreferencesDto req, AppDb db, CurrentUser me) =>
        {
            var p = await UserService.PreferencesAsync(db, me.Require());
            (p.Opportunities, p.Events, p.StreakReminder, p.Announcements, p.Achievements) = (req.Opportunities, req.Events, req.StreakReminder, req.Announcements, req.Achievements);
            p.Language = req.Language is "tr" or "en" ? req.Language : "tr";
            await db.SaveChangesAsync();
            return Ok.Empty();
        }).RequireMember();

        // ── Avatar ───────────────────────────────────────────────────────────────
        g.MapPost("/avatar", async (IFormFile? file, AppDb db, CurrentUser me) =>
        {
            var u = await db.Users.FindAsync(me.Require()) ?? throw ApiException.Unauthorized();
            var doc = await UserService.ReadUploadAsync(file, u.Id, "avatar");
            if (!doc.ContentType.StartsWith("image/")) throw ApiException.Validation("Yalnız görsel yüklenebilir", new FieldError("file", "invalid"));
            db.UserDocuments.RemoveRange(db.UserDocuments.Where(d => d.UserId == u.Id && d.Kind == "avatar"));
            db.UserDocuments.Add(doc);
            u.AvatarUrl = $"/api/v1/users/me/avatar?v={doc.Id}"; // TODO(varsayım): nesne depolama yok; görsel tablodan servis edilir.
            await db.SaveChangesAsync();
            return Ok.Data(new { avatarUrl = u.AvatarUrl }, message: "Profil fotoğrafı güncellendi");
        }).RequireMember().DisableAntiforgery();

        g.MapGet("/avatar", async (AppDb db, CurrentUser me) =>
        {
            var doc = await db.UserDocuments.FirstOrDefaultAsync(d => d.UserId == me.Require() && d.Kind == "avatar") ?? throw ApiException.NotFound("Fotoğraf");
            return Results.File(doc.Bytes, doc.ContentType);
        }).RequireMember();

        // ── KVKK silme ───────────────────────────────────────────────────────────
        g.MapPost("/delete-request", async (DeleteRequestBody? body, AppDb db, CurrentUser me) =>
        {
            var u = await db.Users.FindAsync(me.Require()) ?? throw ApiException.Unauthorized();
            var existing = await db.DeleteRequests.FirstOrDefaultAsync(d => d.UserId == u.Id && d.Status == "received");
            if (existing is not null) return Ok.Data(Receipt(existing), message: "Silme talebin zaten kayıtlı.");
            var now = DateTime.UtcNow;
            var r = new DeleteRequest
            {
                UserId = u.Id, Reason = body?.Reason, RequestNo = $"KVKK-{now:yyyy}-{Crypto.Code(6)}",
                ProcessUntil = DateOnly.FromDateTime(now.AddDays(30)), EmailSent = !string.IsNullOrEmpty(u.Email), // TODO(varsayım): e-posta gönderimi yok
            };
            u.DeleteRequestedAt = now;
            db.DeleteRequests.Add(r);
            await db.SaveChangesAsync();
            return Ok.Data(Receipt(r), message: "Silme talebin alındı.");
        }).RequireMember();

        // ── Dijital kart ─────────────────────────────────────────────────────────
        g.MapGet("/card", async (AppDb db, CurrentUser me, IServiceProvider sp) =>
        {
            var u = await db.Users.FindAsync(me.Require()) ?? throw ApiException.Unauthorized();
            var lvl = await SnapshotUserStatsProvider.Resolve(sp, db).LevelAsync(u.Id);
            return Ok.Data(new { u.FirstName, u.LastName, u.MemberNo, lvl.Level, lvl.LevelName, MaskedTckn = u.TcknMasked });
        }).RequireMember();

        g.MapGet("/card/token", (CurrentUser me, IConfiguration cfg) =>
        {
            var id = me.Require();
            var secret = UserService.Secret(cfg);
            return Ok.Data(new
            {
                token = UserService.RotatingToken(id, DateTime.UtcNow, secret),
                pin = UserService.DailyPin(id, UserService.Today, secret),
                ttlSeconds = UserService.CardTokenTtlSeconds,
            });
        }).RequireMember();

        api.MapUserProfileEndpoints();
    }

    private static void Apply(User u, string type, string value)
    {
        if (type == "phone") u.Phone = value; else u.Email = value;
    }

    private static string Mask(string type, string value) => type == "phone" ? Crypto.MaskPhone(value) : Crypto.MaskEmail(value);

    private static object Receipt(DeleteRequest r) =>
        new { requestId = r.Id, requestNo = r.RequestNo, status = r.Status, deadline = r.ProcessUntil, processUntil = r.ProcessUntil, emailSent = r.EmailSent };
}
