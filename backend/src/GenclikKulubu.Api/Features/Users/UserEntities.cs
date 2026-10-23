using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace GenclikKulubu.Api.Features.Users;

/// <summary>Üye. TCKN yalnız SHA-256 özetiyle saklanır (KVKK); maskeli gösterim ayrıca tutulur.</summary>
public sealed class User
{
    public string Id { get; set; } = $"usr-{Guid.NewGuid():N}"[..12];
    public string FirstName { get; set; } = "";
    public string LastName { get; set; } = "";
    public string TcknHash { get; set; } = "";
    public string TcknMasked { get; set; } = "";
    public DateOnly BirthDate { get; set; }
    public string Phone { get; set; } = "";
    public string? Email { get; set; }
    public string? EmergencyName { get; set; }
    public string? EmergencyPhone { get; set; }
    public string PasswordHash { get; set; } = "";
    public string MemberNo { get; set; } = "";
    public string? AvatarUrl { get; set; }
    public string? DistrictId { get; set; }
    public string? SchoolId { get; set; }
    public string? ReferralCode { get; set; }
    public string? ReferredBy { get; set; }
    public bool ExplicitConsent { get; set; }
    public List<string> AcceptedConsents { get; set; } = [];
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime PasswordChangedAt { get; set; } = DateTime.UtcNow;
    public DateTime? DeleteRequestedAt { get; set; }
    public string Role { get; set; } = "member";

    public string Initials => $"{FirstName.FirstOrDefault()}{LastName.FirstOrDefault()}".ToUpperInvariant();
    public int AgeOn(DateOnly today) => today.Year - BirthDate.Year - (today < BirthDate.AddYears(today.Year - BirthDate.Year) ? 1 : 0);
}

/// <summary>Kullanıcının kayıtlı çocuğu (Çocuk İşlemleri). TCKN yalnız özet olarak saklanır.</summary>
public sealed class Child
{
    public string Id { get; set; } = $"chd-{Guid.NewGuid():N}"[..12];
    public string UserId { get; set; } = "";
    public string FirstName { get; set; } = "";
    public string LastName { get; set; } = "";
    public string TcknHash { get; set; } = "";
    public string TcknMasked { get; set; } = "";
    public DateOnly BirthDate { get; set; }
    public string Note { get; set; } = "";
    public bool MernisVerified { get; set; } = true;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

    public int AgeOn(DateOnly today) => today.Year - BirthDate.Year - (today < BirthDate.AddYears(today.Year - BirthDate.Year) ? 1 : 0);

    /// <summary>KVKK: "Deniz S. E." — ad + soyad(lar)ın baş harfleri.</summary>
    public string DisplayName
    {
        get
        {
            var initials = LastName.Split(' ', StringSplitOptions.RemoveEmptyEntries).Select(p => p[..1].ToUpperInvariant() + ".");
            return $"{FirstName} {string.Join(" ", initials)}".Trim();
        }
    }
}

/// <summary>Bildirim tercihleri ve dil (GET/PUT /users/me/preferences).</summary>
public sealed class UserPreferences
{
    public string UserId { get; set; } = "";
    public bool Opportunities { get; set; } = true;
    public bool Events { get; set; } = true;
    public bool StreakReminder { get; set; } = true;
    public bool Announcements { get; set; }
    public bool Achievements { get; set; } = true;
    public string Language { get; set; } = "tr";
}

/// <summary>İndirim türü (panelden yönetilir): personel, şehit/gazi yakını, engelli, öğrenci, kardeş, yoksulluk.</summary>
public sealed class DiscountType
{
    public string Id { get; set; } = "";
    public string Name { get; set; } = "";
    public string RequiredDocument { get; set; } = "";
    public int Rate { get; set; }
    public int Order { get; set; }
}

/// <summary>Üyenin indirim başvurusu. Durum: pending | approved | rejected | expired.</summary>
public sealed class UserDiscount
{
    public string Id { get; set; } = $"dsc-{Guid.NewGuid():N}"[..12];
    public string UserId { get; set; } = "";
    public string TypeId { get; set; } = "";
    public string Status { get; set; } = "pending";
    public int Rate { get; set; }
    public DateTime SubmittedAt { get; set; } = DateTime.UtcNow;
    public DateOnly? ValidUntil { get; set; }
    public string? RejectReason { get; set; }
    public string? DocumentId { get; set; }
}

/// <summary>Yüklenen dosya (indirim belgesi, avatar). Baytlar tabloda; en fazla 5 MB.</summary>
public sealed class UserDocument
{
    public string Id { get; set; } = $"doc-{Guid.NewGuid():N}"[..12];
    public string UserId { get; set; } = "";
    public string Kind { get; set; } = "discount";
    public string? DiscountId { get; set; }
    public string FileName { get; set; } = "";
    public string ContentType { get; set; } = "application/octet-stream";
    public long Size { get; set; }
    public byte[] Bytes { get; set; } = [];
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>İlgi alanı seçeneği (panelden yönetilir).</summary>
public sealed class Interest
{
    public string Id { get; set; } = "";
    public string Label { get; set; } = "";
    public string Icon { get; set; } = "sparkle";
    public int Tile { get; set; } = 1;
    public int Order { get; set; }
}

public sealed class UserInterest
{
    public string UserId { get; set; } = "";
    public string InterestId { get; set; } = "";
}

/// <summary>KVKK hesap silme talebi (30 günlük yasal süreç).</summary>
public sealed class DeleteRequest
{
    public string Id { get; set; } = $"del-{Guid.NewGuid():N}"[..12];
    public string UserId { get; set; } = "";
    public string RequestNo { get; set; } = "";
    public string Status { get; set; } = "received";
    public string? Reason { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateOnly ProcessUntil { get; set; }
    public bool EmailSent { get; set; }
}

/// <summary>Telefon/e-posta değişikliği; OTP doğrulanınca uygulanır.</summary>
public sealed class ContactChange
{
    public string Id { get; set; } = $"chl-{Guid.NewGuid():N}"[..12];
    public string UserId { get; set; } = "";
    public string Type { get; set; } = "phone";
    public string Value { get; set; } = "";
    public string Code { get; set; } = "";
    public DateTime ExpiresAt { get; set; }
    public bool Applied { get; set; }
}

/// <summary>Idempotency-Key kayıtları (24 saat): aynı anahtar → aynı yanıt.</summary>
public sealed class UserIdempotencyRecord
{
    public string Key { get; set; } = "";
    public string UserId { get; set; } = "";
    public string Response { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

public sealed class UserConfig : IEntityTypeConfiguration<User>, IEntityTypeConfiguration<Child>, IEntityTypeConfiguration<UserPreferences>,
    IEntityTypeConfiguration<UserDiscount>, IEntityTypeConfiguration<UserDocument>, IEntityTypeConfiguration<UserInterest>,
    IEntityTypeConfiguration<DeleteRequest>, IEntityTypeConfiguration<ContactChange>, IEntityTypeConfiguration<UserIdempotencyRecord>
{
    public void Configure(EntityTypeBuilder<User> b)
    {
        b.HasIndex(u => u.TcknHash).IsUnique();
        b.HasIndex(u => u.Phone);
        b.HasIndex(u => u.ReferralCode);
        b.Property(u => u.AcceptedConsents).AsJson();
    }

    public void Configure(EntityTypeBuilder<Child> b) { b.HasIndex(c => c.UserId); b.HasIndex(c => c.TcknHash); }
    public void Configure(EntityTypeBuilder<UserPreferences> b) => b.HasKey(p => p.UserId);
    public void Configure(EntityTypeBuilder<UserDiscount> b) => b.HasIndex(d => d.UserId);
    public void Configure(EntityTypeBuilder<UserDocument> b) => b.HasIndex(d => d.UserId);
    public void Configure(EntityTypeBuilder<UserInterest> b) => b.HasKey(i => new { i.UserId, i.InterestId });
    public void Configure(EntityTypeBuilder<DeleteRequest> b) => b.HasIndex(d => d.UserId);
    public void Configure(EntityTypeBuilder<ContactChange> b) => b.HasIndex(c => c.UserId);
    public void Configure(EntityTypeBuilder<UserIdempotencyRecord> b) => b.HasKey(r => r.Key);
}
