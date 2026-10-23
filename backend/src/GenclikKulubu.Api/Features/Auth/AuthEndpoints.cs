using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using GenclikKulubu.Api.Features.Users;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Auth;

/// <summary>/auth/* — giriş, kayıt, OTP, MERNİS, şifre. İstek/yanıt şekilleri mobil `auth_service.dart` ile birebir.</summary>
public static class AuthEndpoints
{
    public static void MapAuthEndpoints(this RouteGroupBuilder api)
    {
        var g = api.MapGroup("/auth").WithTags("Auth");

        g.MapPost("/login", async (LoginRequest req, AppDb db, TokenService tokens) =>
        {
            var id = req.Identifier.Trim();
            var user = req.Method switch
            {
                "tckn" => await db.Users.FirstOrDefaultAsync(u => u.TcknHash == Crypto.Sha256(Crypto.Digits(id))),
                "phone" => await db.Users.FirstOrDefaultAsync(u => u.Phone == NormalizePhone(id)),
                "email" => await db.Users.FirstOrDefaultAsync(u => u.Email == id.ToLowerInvariant()),
                _ => null,
            };
            if (user is null || !Crypto.VerifyPassword(req.Password, user.PasswordHash))
                throw new ApiException(401, "Bilgiler hatalı");
            return Ok.Data(Session(user, tokens));
        });

        g.MapPost("/biometric", async (BiometricRequest req, AppDb db, TokenService tokens) =>
        {
            // TODO(varsayım): cihaz anahtarı kaydı yok; demo cihaz → demo kullanıcı.
            var user = await db.Users.FirstOrDefaultAsync(u => u.Id == "usr-demo") ?? throw ApiException.Unauthorized();
            return Ok.Data(Session(user, tokens));
        });

        g.MapPost("/otp/send", async (OtpSendRequest req, AppDb db, IConfiguration cfg) =>
        {
            var phone = NormalizePhone(req.Phone);
            if (phone.Length != 11) throw ApiException.Validation("Telefon numarası 11 haneli olmalı", new FieldError("phone", "invalid"));
            // TODO(varsayım): SMS sağlayıcısı yok; kod demo sabit (Demo:OtpCode) ve veritabanına yazılır.
            var code = cfg["Demo:OtpCode"] ?? Crypto.Code(6);
            db.OtpChallenges.Add(new OtpChallenge { Phone = phone, Code = code, Purpose = req.Purpose ?? "register", ExpiresAt = DateTime.UtcNow.AddMinutes(5) });
            await db.SaveChangesAsync();
            return Ok.Data(new { expiresIn = 300 });
        });
        g.MapPost("/otp/resend", async (OtpSendRequest req, AppDb db, IConfiguration cfg) =>
        {
            var phone = NormalizePhone(req.Phone);
            var code = cfg["Demo:OtpCode"] ?? Crypto.Code(6);
            db.OtpChallenges.Add(new OtpChallenge { Phone = phone, Code = code, Purpose = req.Purpose ?? "register", ExpiresAt = DateTime.UtcNow.AddMinutes(5) });
            await db.SaveChangesAsync();
            return Ok.Data(new { expiresIn = 300 });
        });

        g.MapPost("/otp/verify", async (OtpVerifyRequest req, AppDb db) =>
        {
            var phone = NormalizePhone(req.Phone);
            var ch = await db.OtpChallenges.Where(c => c.Phone == phone && !c.Used).OrderByDescending(c => c.ExpiresAt).FirstOrDefaultAsync();
            if (ch is null || ch.ExpiresAt < DateTime.UtcNow || ch.Code != req.Code)
                throw ApiException.Validation("Kod hatalı", new FieldError("code", "invalid"));
            ch.Used = true;
            ch.VerificationToken = Guid.NewGuid().ToString("N");
            await db.SaveChangesAsync();
            return Ok.Data(new { verificationToken = ch.VerificationToken });
        });

        g.MapPost("/mernis/verify", (MernisRequest req) =>
        {
            // TODO(varsayım): MERNİS/KPS entegrasyonu yok; algoritma kontrolü yeterli sayılır.
            var ok = Tckn.IsValid(Crypto.Digits(req.Tckn));
            return Ok.Data(new { verified = ok, message = ok ? null : "Kimlik bilgileri doğrulanamadı" });
        });

        g.MapPost("/register", async (RegisterRequest req, AppDb db, TokenService tokens, IConfiguration cfg) =>
        {
            var tckn = Crypto.Digits(req.Tckn);
            if (!Tckn.IsValid(tckn)) throw ApiException.Validation("T.C. Kimlik No geçersiz", new FieldError("tckn", "invalid"));
            var phone = NormalizePhone(req.Phone);
            var otp = await db.OtpChallenges.FirstOrDefaultAsync(c => c.Phone == phone && c.VerificationToken == req.OtpToken);
            if (otp is null) throw ApiException.Validation("Telefon doğrulaması gerekli", new FieldError("otpToken", "invalid"));
            if (await db.Users.AnyAsync(u => u.TcknHash == Crypto.Sha256(tckn))) throw ApiException.Conflict("Bu kimlik numarasıyla zaten üyelik var");
            var required = new[] { "terms", "privacy", "kvkk", "health" };
            if (required.Any(r => !req.AcceptedConsents.Contains(r))) throw ApiException.Validation("Zorunlu sözleşmeler onaylanmalı", new FieldError("acceptedConsents", "required"));

            var birth = DateOnly.Parse(req.BirthDate);
            var age = new User { BirthDate = birth }.AgeOn(DateOnly.FromDateTime(DateTime.UtcNow));
            if (age < 15) throw ApiException.Forbidden("Üyelik için en az 15 yaşında olmalısın");

            var tempPassword = cfg["Demo:OtpCode"] ?? Crypto.Code(6); // TODO(varsayım): SMS ile geçici şifre
            var user = new User
            {
                TcknHash = Crypto.Sha256(tckn), TcknMasked = Crypto.MaskTckn(tckn), BirthDate = birth, Phone = phone,
                Email = req.Email?.ToLowerInvariant(), EmergencyName = req.EmergencyContact?.Name, EmergencyPhone = req.EmergencyContact?.Phone,
                PasswordHash = Crypto.HashPassword(tempPassword), MemberNo = $"{Random.Shared.Next(1000, 9999)} {Random.Shared.Next(1000, 9999)}",
                ReferralCode = $"GK-{Crypto.Code(4)}", ExplicitConsent = req.ExplicitConsent, AcceptedConsents = req.AcceptedConsents,
                FirstName = "Yeni", LastName = "Üye", // TODO(varsayım): ad-soyad MERNİS'ten gelir
            };
            if (req.ReferralCode is { } rc)
                user.ReferredBy = (await db.Users.FirstOrDefaultAsync(u => u.ReferralCode == rc))?.Id;
            db.Users.Add(user);
            await db.SaveChangesAsync();

            var welcome = cfg.GetValue<int>("Demo:WelcomeBonus");
            var onboarding = req.OnboardingBonusClaimed ? cfg.GetValue<int>("Demo:OnboardingBonus") : 0;
            await db.Database.ExecuteSqlRawAsync("SELECT 1"); // BUAN cüzdanı BUAN modülünde açılır (RegisterHooks).
            foreach (var hook in RegisterHooks.All) await hook(db, user, welcome + onboarding);
            await db.SaveChangesAsync();

            return Ok.Data(new
            {
                accessToken = tokens.Access(user.Id), refreshToken = tokens.Refresh(user.Id),
                user = new { user.Id, user.FirstName, user.LastName, user.AvatarUrl },
                welcome = new { memberNo = user.MemberNo, levelName = "Sv 1 · Çaylak", checkInCode = Crypto.Code(4), qrToken = $"BBBGK:{user.Id}:{Guid.NewGuid():N}", welcomeBonus = welcome, onboardingBonus = onboarding, inviteReward = 2000 },
            });
        });

        g.MapPost("/parent-consent", (ParentConsentRequest req) =>
            Ok.Empty("Veli onay bağlantısı SMS ile gönderildi")); // TODO(varsayım): SMS yok

        g.MapPost("/refresh", async (RefreshRequest req, AppDb db, TokenService tokens) =>
        {
            var id = tokens.UserIdFromRefresh(req.RefreshToken) ?? throw ApiException.Unauthorized();
            var user = await db.Users.FindAsync(id) ?? throw ApiException.Unauthorized();
            return Ok.Data(new { accessToken = tokens.Access(user.Id, user.Role), refreshToken = tokens.Refresh(user.Id) });
        });

        g.MapPost("/password/forgot", (ForgotRequest req) => Ok.Empty("Şifre sıfırlama kodu gönderildi")); // TODO(varsayım): SMS

        g.MapPost("/password/change", async (ChangePasswordRequest req, AppDb db, CurrentUser me) =>
        {
            var user = await db.Users.FindAsync(me.Require()) ?? throw ApiException.Unauthorized();
            if (!Crypto.VerifyPassword(req.CurrentPassword, user.PasswordHash)) throw ApiException.Validation("Mevcut şifre hatalı", new FieldError("currentPassword", "invalid"));
            user.PasswordHash = Crypto.HashPassword(req.NewPassword);
            user.PasswordChangedAt = DateTime.UtcNow;
            await db.SaveChangesAsync();
            return Ok.Empty("Şifre güncellendi");
        }).RequireMember();

        g.MapPost("/logout", () => Ok.Empty()).RequireMember(); // TODO(varsayım): refresh token kara listesi yok

        g.MapGet("/first-day", async (AppDb db) =>
            Ok.Data(await db.FirstDayTasks.OrderBy(t => t.Order).Select(t => new { t.Id, t.Title, t.Subtitle, t.Reward, t.Route, t.Icon }).ToListAsync()))
            .RequireMember();
    }

    private static object Session(User u, TokenService t) => new
    {
        accessToken = t.Access(u.Id, u.Role), refreshToken = t.Refresh(u.Id),
        user = new { u.Id, u.FirstName, u.LastName, u.AvatarUrl },
    };

    public static string NormalizePhone(string raw)
    {
        var d = Crypto.Digits(raw);
        if (d.StartsWith("90") && d.Length == 12) d = d[2..];
        return d.Length == 10 ? "0" + d : d;
    }
}

/// <summary>Diğer modüller kayıtta tetiklenecek işleri (cüzdan açma, davet ödülü) buraya ekler.</summary>
public static class RegisterHooks
{
    public static readonly List<Func<AppDb, User, int, Task>> All = [];
}

public static class Tckn
{
    public static bool IsValid(string s)
    {
        if (s.Length != 11 || s[0] == '0' || !s.All(char.IsDigit)) return false;
        var d = s.Select(c => c - '0').ToArray();
        var odd = d[0] + d[2] + d[4] + d[6] + d[8];
        var even = d[1] + d[3] + d[5] + d[7];
        if (((odd * 7 - even) % 10 + 10) % 10 != d[9]) return false;
        return d.Take(10).Sum() % 10 == d[10];
    }
}

public sealed record LoginRequest(string Method, string Identifier, string Password);
public sealed record BiometricRequest(string? DeviceId);
public sealed record OtpSendRequest(string Phone, string? Purpose);
public sealed record OtpVerifyRequest(string Phone, string Code);
public sealed record MernisRequest(string Tckn, string BirthDate);
public sealed record EmergencyContactDto(string Name, string Phone);
public sealed record RegisterRequest(string Tckn, string BirthDate, string Phone, string? Email, EmergencyContactDto? EmergencyContact,
    string OtpToken, List<string> AcceptedConsents, bool ExplicitConsent, string? ReferralCode, bool OnboardingBonusClaimed);
public sealed record ParentConsentRequest(string Tckn, string BirthDate, string ParentPhone);
public sealed record RefreshRequest(string RefreshToken);
public sealed record ForgotRequest(string Method, string Identifier);
public sealed record ChangePasswordRequest(string CurrentPassword, string NewPassword);

public sealed class OtpChallenge
{
    public int Id { get; set; }
    public string Phone { get; set; } = "";
    public string Code { get; set; } = "";
    public string Purpose { get; set; } = "register";
    public DateTime ExpiresAt { get; set; }
    public bool Used { get; set; }
    public string? VerificationToken { get; set; }
}

public sealed class FirstDayTask
{
    public string Id { get; set; } = "";
    public int Order { get; set; }
    public string Title { get; set; } = "";
    public string Subtitle { get; set; } = "";
    public int Reward { get; set; }
    public string Route { get; set; } = "";
    public string? Icon { get; set; }
}
