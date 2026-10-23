using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace GenclikKulubu.Api.Features.Users;

/// <summary>Vitrindeki rozet (users.me.stats.json → featuredBadges).</summary>
public sealed class FeaturedBadge
{
    public string Id { get; set; } = "";
    public string Name { get; set; } = "";
    public string Icon { get; set; } = "star";
    public int Tone { get; set; } = 1;
}

/// <summary>Seviye/bakiye/seri özeti (GET /users/me, /users/me/card).</summary>
public sealed record UserLevelInfo(int Level, string LevelName, int BuanBalance, int Streak);

/// <summary>Profil sayaçları (GET /users/me/stats).</summary>
public sealed record UserStatsInfo(int TotalBuanEarned, int EventsAttended, int OpportunitiesUsed, int DistrictRank, int BadgeCount,
    IReadOnlyList<FeaturedBadge> FeaturedBadges, int PendingPayments, int OpenSurveys);

/// <summary>
/// Seviye, BUAN bakiyesi, seri ve profil sayaçlarının kaynağı. Varsayılan uygulama seed'den gelen
/// <see cref="UserStatsSnapshot"/> tablosunu okur; BUAN/Etkinlik modülleri gerçek hesaplamayı
/// `builder.Services.AddScoped&lt;IUserStatsProvider, …&gt;()` ile kaydederek devreye alır (DI'da son kayıt kazanır).
/// </summary>
public interface IUserStatsProvider
{
    Task<UserLevelInfo> LevelAsync(string userId, CancellationToken ct = default);
    Task<UserStatsInfo> StatsAsync(string userId, CancellationToken ct = default);
}

/// <summary>Demo/seed değerleri; gerçek sağlayıcı kaydedilene kadar kullanılır.</summary>
public sealed class SnapshotUserStatsProvider(AppDb db) : IUserStatsProvider
{
    public async Task<UserLevelInfo> LevelAsync(string userId, CancellationToken ct = default)
    {
        var s = await db.UserStatsSnapshots.AsNoTracking().FirstOrDefaultAsync(x => x.UserId == userId, ct);
        return s is null ? new UserLevelInfo(1, "Çaylak", 0, 0) : new UserLevelInfo(s.Level, s.LevelName, s.BuanBalance, s.Streak);
    }

    public async Task<UserStatsInfo> StatsAsync(string userId, CancellationToken ct = default)
    {
        var s = await db.UserStatsSnapshots.AsNoTracking().FirstOrDefaultAsync(x => x.UserId == userId, ct);
        return s is null
            ? new UserStatsInfo(0, 0, 0, 0, 0, [], 0, 0)
            : new UserStatsInfo(s.TotalBuanEarned, s.EventsAttended, s.OpportunitiesUsed, s.DistrictRank, s.BadgeCount, s.FeaturedBadges, s.PendingPayments, s.OpenSurveys);
    }

    /// <summary>DI'da kayıtlı sağlayıcı varsa onu, yoksa seed anlık görüntüsünü kullanır.</summary>
    public static IUserStatsProvider Resolve(IServiceProvider sp, AppDb db) => sp.GetService<IUserStatsProvider>() ?? new SnapshotUserStatsProvider(db);
}

/// <summary>Seed'den gelen seviye/puan/sayaç anlık görüntüsü (kodda sabit tutulmaz; tabloda).</summary>
public sealed class UserStatsSnapshot
{
    public string UserId { get; set; } = "";
    public int Level { get; set; } = 1;
    public string LevelName { get; set; } = "Çaylak";
    public int BuanBalance { get; set; }
    public int Streak { get; set; }
    public int TotalBuanEarned { get; set; }
    public int EventsAttended { get; set; }
    public int OpportunitiesUsed { get; set; }
    public int DistrictRank { get; set; }
    public int BadgeCount { get; set; }
    public List<FeaturedBadge> FeaturedBadges { get; set; } = [];
    public int PendingPayments { get; set; }
    public int OpenSurveys { get; set; }
}

public sealed class UserStatsSnapshotConfig : IEntityTypeConfiguration<UserStatsSnapshot>
{
    public void Configure(EntityTypeBuilder<UserStatsSnapshot> b)
    {
        b.HasKey(s => s.UserId);
        b.Property(s => s.FeaturedBadges).AsJson();
    }
}
