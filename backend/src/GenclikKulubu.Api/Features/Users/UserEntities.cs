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

/// <summary>Kullanıcının kayıtlı çocuğu (Çocuk İşlemleri).</summary>
public sealed class Child
{
    public string Id { get; set; } = $"chd-{Guid.NewGuid():N}"[..12];
    public string UserId { get; set; } = "";
    public string FirstName { get; set; } = "";
    public string LastName { get; set; } = "";
    public string TcknMasked { get; set; } = "";
    public DateOnly BirthDate { get; set; }
}

public sealed class UserConfig : IEntityTypeConfiguration<User>, IEntityTypeConfiguration<Child>
{
    public void Configure(EntityTypeBuilder<User> b)
    {
        b.HasIndex(u => u.TcknHash).IsUnique();
        b.HasIndex(u => u.Phone);
        b.HasIndex(u => u.ReferralCode);
        b.Property(u => u.AcceptedConsents).AsJson();
    }

    public void Configure(EntityTypeBuilder<Child> b) => b.HasIndex(c => c.UserId);
}
