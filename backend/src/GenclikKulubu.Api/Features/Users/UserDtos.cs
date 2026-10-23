namespace GenclikKulubu.Api.Features.Users;

/// <summary>PUT /users/me/contact — mobil `{type:"phone"|"email", value}` gönderir; `{phone}`/`{email}` + `otpToken` da kabul edilir.</summary>
public sealed record ContactUpdateRequest(string? Type, string? Value, string? Phone, string? Email, string? OtpToken);

/// <summary>POST /users/me/contact/verify — iletişim değişikliğini OTP koduyla uygular.</summary>
public sealed record ContactVerifyRequest(string ChallengeId, string Code);

/// <summary>GET/PUT /users/me/preferences gövdesi (users.me.preferences.json).</summary>
public sealed record PreferencesDto(bool Opportunities = true, bool Events = true, bool StreakReminder = true, bool Announcements = false,
    bool Achievements = true, string Language = "tr");

/// <summary>POST /users/me/children — TCKN yalnız bu istekte gelir; saklanmaz (özet tutulur).</summary>
public sealed record AddChildRequest(string Tckn, string BirthDate, bool GuardianDeclaration = false);

public sealed record ChildDto(string Id, string DisplayName, string Initial, int Age, string Note, bool MernisVerified);

public sealed record DiscountTypeDto(string Id, string Name, string RequiredDocument);

public sealed record CreateDiscountRequest(string TypeId);

public sealed record UserDiscountDto(string Id, string TypeId, string TypeName, string Status, int Rate, DateTime SubmittedAt, DateOnly? ValidUntil, string? RejectReason);

public sealed record DeleteRequestBody(string? Reason);

public sealed record InterestIdsRequest(List<string> Ids);
