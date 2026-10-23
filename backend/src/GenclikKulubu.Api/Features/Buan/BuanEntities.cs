using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace GenclikKulubu.Api.Features.Buan;

/// <summary>Kullanıcı cüzdanı. Bakiye yalnız <see cref="BuanLedger"/> üzerinden değişir.</summary>
public sealed class Wallet
{
    public string UserId { get; set; } = "";
    public int Balance { get; set; }
    public int Pending { get; set; }
    /// <summary>Seviye için ömür boyu kazanılan toplam (harcamalar düşmez).</summary>
    public int LifetimeEarned { get; set; }
}

public sealed class BuanTransaction
{
    public string Id { get; set; } = $"txn-{Guid.NewGuid():N}"[..16];
    public string UserId { get; set; } = "";
    public string Title { get; set; } = "";
    public int Amount { get; set; }
    /// <summary>earn | spend | bonus (akış ayrımı; streak sayımı earn için).</summary>
    public string Kind { get; set; } = "earn";
    public string? RefId { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>Panelden yönetilen anahtar/değer kuralları (streak bonusu, davet ödülü, adım hedefi, lig adları…).</summary>
public sealed class BuanRule { public string Key { get; set; } = ""; public string Value { get; set; } = ""; }

public sealed class BuanTaskGroupDef { public string Id { get; set; } = ""; public string Title { get; set; } = ""; public string Note { get; set; } = ""; public int Order { get; set; } }

/// <summary>Görev tanımı (buan.tasks.json). PeriodDays 0 = ömür boyu; LimitPerPeriod 0 = referans başına sınırsız.</summary>
public sealed class BuanTaskDef
{
    public string Id { get; set; } = "";
    public string GroupId { get; set; } = "";
    public string Type { get; set; } = "";
    public string Title { get; set; } = "";
    public string Subtitle { get; set; } = "";
    public int Points { get; set; }
    public int? PointsMax { get; set; }
    public int? Tile { get; set; }
    public string? Frequency { get; set; }
    public int PeriodDays { get; set; }
    public int LimitPerPeriod { get; set; } = 1;
    public int? MinAge { get; set; }
    public int? MaxAge { get; set; }
    public List<string> Rules { get; set; } = [];
    public List<string> Steps { get; set; } = [];
    public int Order { get; set; }
    /// <summary>Beyan/başvuru görevleri: tamamlanma panel onayı bekler.</summary>
    public bool NeedsApproval { get; set; }
}

public sealed class TaskCompletion
{
    public string Id { get; set; } = $"tcp-{Guid.NewGuid():N}"[..16];
    public string UserId { get; set; } = "";
    public string TaskId { get; set; } = "";
    /// <summary>pending | approved | rejected</summary>
    public string Status { get; set; } = "pending";
    public int? Awarded { get; set; }
    public string? RefId { get; set; }
    public bool Declared { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? ApprovedAt { get; set; }
}

public sealed class StreakDay { public int Id { get; set; } public string UserId { get; set; } = ""; public DateOnly Date { get; set; } }

public sealed class RewardCategory { public string Id { get; set; } = ""; public string Label { get; set; } = ""; public int Order { get; set; } }

public sealed class Reward
{
    public string Id { get; set; } = "";
    public string CategoryId { get; set; } = "";
    public string Title { get; set; } = "";
    public string Description { get; set; } = "";
    public int Price { get; set; }
    public int Tile { get; set; } = 1;
    public string Icon { get; set; } = "gift";
    public List<string> Rules { get; set; } = [];
    public string? RedeemInfo { get; set; }
    public int? Stock { get; set; }
    public int? PerPersonLimit { get; set; }
    /// <summary>total | day | week | month</summary>
    public string PerPersonPeriod { get; set; } = "total";
    public int? FirstN { get; set; }
    public int? FirstNLeft { get; set; }
    public string? Tag { get; set; }
    public bool Featured { get; set; }
    public string? LimitNote { get; set; }
    public string CodePrefix { get; set; } = "BUAN";
    public int ValidDays { get; set; } = 30;
    public int Order { get; set; }
}

public sealed class Redemption
{
    public string Id { get; set; } = $"rdm-{Guid.NewGuid():N}"[..16];
    public string UserId { get; set; } = "";
    public string RewardId { get; set; } = "";
    public string Code { get; set; } = "";
    public DateTime ExpiresAt { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>Idempotency-Key kayıtları (24 saat). Anahtar kullanıcıya özeldir.</summary>
public sealed class BuanIdempotencyRecord
{
    public int Id { get; set; }
    public string UserId { get; set; } = "";
    public string Key { get; set; } = "";
    public string DataJson { get; set; } = "";
    public string Message { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

public sealed class Badge
{
    public string Id { get; set; } = "";
    public string Title { get; set; } = "";
    public string Icon { get; set; } = "star";
    public int Tile { get; set; } = 1;
    public string Description { get; set; } = "";
    public string Condition { get; set; } = "";
    public int Order { get; set; }
}

public sealed class UserBadge
{
    public int Id { get; set; }
    public string UserId { get; set; } = "";
    public string BadgeId { get; set; } = "";
    public DateTime? EarnedAt { get; set; }
    /// <summary>Kazanılmadıysa ilerleme notu ("7 / 10 merkez").</summary>
    public string? Progress { get; set; }
}

public sealed class District { public string Id { get; set; } = ""; public string Name { get; set; } = ""; public int Order { get; set; } }

/// <summary>Haftalık lig satırı. İsimler maskeli ("Ad S.") düz metin; UserId gerçek üyeye işaret edebilir.</summary>
public sealed class LeaderboardEntry
{
    public int Id { get; set; }
    public DateOnly WeekStart { get; set; }
    public string UserId { get; set; } = "";
    public string Name { get; set; } = "";
    public string Initials { get; set; } = "";
    public int Points { get; set; }
    public bool IsFriend { get; set; }
    public string? DistrictId { get; set; }
}

public sealed class SpinSliceDef { public string Id { get; set; } = ""; public int Index { get; set; } public int Amount { get; set; } public int Weight { get; set; } = 1; }
public sealed class SpinRecord { public int Id { get; set; } public string UserId { get; set; } = ""; public DateOnly Date { get; set; } public int SliceIndex { get; set; } public int Amount { get; set; } }

/// <summary>QR check-in noktası; dönen QR kodu HMAC(Secret, placeId:window30s).</summary>
public sealed class CheckInPlace
{
    public string Id { get; set; } = "";
    public string Name { get; set; } = "";
    public string ShortName { get; set; } = "";
    public string Kind { get; set; } = "center";
    public string Secret { get; set; } = "";
    public int Buan { get; set; }
}
public sealed class CheckInRecord { public int Id { get; set; } public string UserId { get; set; } = ""; public string PlaceId { get; set; } = ""; public DateOnly Date { get; set; } public DateTime CreatedAt { get; set; } = DateTime.UtcNow; }

public sealed class StepDay { public int Id { get; set; } public string UserId { get; set; } = ""; public DateOnly Date { get; set; } public int Steps { get; set; } public bool Claimed { get; set; } }

public sealed class BuanConfig :
    IEntityTypeConfiguration<Wallet>, IEntityTypeConfiguration<BuanTransaction>, IEntityTypeConfiguration<BuanRule>,
    IEntityTypeConfiguration<BuanTaskDef>, IEntityTypeConfiguration<TaskCompletion>, IEntityTypeConfiguration<StreakDay>,
    IEntityTypeConfiguration<Reward>, IEntityTypeConfiguration<Redemption>, IEntityTypeConfiguration<BuanIdempotencyRecord>,
    IEntityTypeConfiguration<UserBadge>, IEntityTypeConfiguration<LeaderboardEntry>, IEntityTypeConfiguration<SpinRecord>,
    IEntityTypeConfiguration<CheckInRecord>, IEntityTypeConfiguration<StepDay>
{
    public void Configure(EntityTypeBuilder<Wallet> b) => b.HasKey(x => x.UserId);
    public void Configure(EntityTypeBuilder<BuanTransaction> b) { b.HasIndex(x => new { x.UserId, x.CreatedAt }); b.HasIndex(x => new { x.UserId, x.RefId }); }
    public void Configure(EntityTypeBuilder<BuanRule> b) => b.HasKey(x => x.Key);
    public void Configure(EntityTypeBuilder<BuanTaskDef> b) { b.Property(x => x.Rules).AsJson(); b.Property(x => x.Steps).AsJson(); }
    public void Configure(EntityTypeBuilder<TaskCompletion> b) => b.HasIndex(x => new { x.UserId, x.TaskId });
    public void Configure(EntityTypeBuilder<StreakDay> b) => b.HasIndex(x => new { x.UserId, x.Date }).IsUnique();
    public void Configure(EntityTypeBuilder<Reward> b) => b.Property(x => x.Rules).AsJson();
    public void Configure(EntityTypeBuilder<Redemption> b) => b.HasIndex(x => new { x.UserId, x.RewardId });
    public void Configure(EntityTypeBuilder<BuanIdempotencyRecord> b) => b.HasIndex(x => new { x.UserId, x.Key }).IsUnique();
    public void Configure(EntityTypeBuilder<UserBadge> b) => b.HasIndex(x => new { x.UserId, x.BadgeId }).IsUnique();
    public void Configure(EntityTypeBuilder<LeaderboardEntry> b) => b.HasIndex(x => new { x.WeekStart, x.UserId });
    public void Configure(EntityTypeBuilder<SpinRecord> b) => b.HasIndex(x => new { x.UserId, x.Date }).IsUnique();
    public void Configure(EntityTypeBuilder<CheckInRecord> b) => b.HasIndex(x => new { x.UserId, x.PlaceId, x.Date }).IsUnique();
    public void Configure(EntityTypeBuilder<StepDay> b) => b.HasIndex(x => new { x.UserId, x.Date }).IsUnique();
}
