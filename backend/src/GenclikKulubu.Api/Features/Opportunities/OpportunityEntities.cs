using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace GenclikKulubu.Api.Features.Opportunities;

/// <summary>Kategori karosu; usageRank küçükten büyüğe (en çok kullanılan önce).</summary>
public sealed class OpportunityCategory
{
    public string Id { get; set; } = "";
    public string Label { get; set; } = "";
    public string Icon { get; set; } = "grid";
    public int Tone { get; set; } = 6;
    public int UsageRank { get; set; }
}

/// <summary>Fırsat şubesi (JSON sütunu).</summary>
public sealed class OpportunityBranch
{
    public string Name { get; set; } = "";
    public string DistanceLabel { get; set; } = "";
    public string Hours { get; set; } = "";
    public double? Lat { get; set; }
    public double? Lng { get; set; }
}

/// <summary>Fırsat (panelden yönetilir). ClaimType: code | qr | pnr. Ödüller tabloda, kodda sabit değil.</summary>
public sealed class Opportunity
{
    public string Id { get; set; } = $"opp-{Guid.NewGuid():N}"[..12];
    public string Title { get; set; } = "";
    /// <summary>Cüzdan/kod ekranındaki kısa başlık ("Tırmanma duvarı").</summary>
    public string ShortTitle { get; set; } = "";
    public string Brand { get; set; } = "";
    public string LogoText { get; set; } = "";
    public string? LogoUrl { get; set; }
    public string? ImageUrl { get; set; }
    public string? BannerUrl { get; set; }
    public string CategoryId { get; set; } = "";
    public string DiscountLabel { get; set; } = "";
    public string ClaimType { get; set; } = ClaimKind.Code;
    public string Description { get; set; } = "";
    public List<string> Steps { get; set; } = [];
    public List<string> Conditions { get; set; } = [];
    public List<string> Validity { get; set; } = [];
    public DateTime ValidFrom { get; set; } = DateTime.UtcNow;
    public DateTime ValidTo { get; set; }
    public int? MinAge { get; set; }
    public int? MaxAge { get; set; }
    public int StockTotal { get; set; }
    public int StockLeft { get; set; }
    public List<OpportunityBranch> Branches { get; set; } = [];
    /// <summary>Şube yoksa gösterilen metin: "Tüm şehir", "Online".</summary>
    public string LocationLabel { get; set; } = "";
    /// <summary>Konum verilmediğinde kullanılan tahmini mesafe (demo).</summary>
    public int? DistanceMeters { get; set; }
    public bool IsNew { get; set; }
    public bool IsActive { get; set; } = true;
    public List<string> Tags { get; set; } = [];
    public int Tone { get; set; } = 1;
    /// <summary>Liste sırası (panelden; küçük önce).</summary>
    public int SortOrder { get; set; }
    /// <summary>Yakalama ödülü (BUAN) ve değerlendirme ödülü; seed 100.</summary>
    public int BuanReward { get; set; }
    public int RatingReward { get; set; }
    /// <summary>Kod alındıktan sonra kullanım süresi (saat).</summary>
    public int CodeTtlHours { get; set; } = 48;

    public OpportunityBranch? FirstBranch => Branches.FirstOrDefault();
}

public static class ClaimKind
{
    public const string Code = "code";
    public const string Qr = "qr";
    public const string Pnr = "pnr";
}

/// <summary>Partnerden önceden yüklenen kod havuzu; her kod bir kullanıcıya atanır.</summary>
public sealed class OpportunityCode
{
    public int Id { get; set; }
    public string OpportunityId { get; set; } = "";
    public string Code { get; set; } = "";
    public string? AssignedUserId { get; set; }
    public DateTime? AssignedAt { get; set; }
}

public static class ClaimState
{
    public const string Active = "active";
    public const string Used = "used";
    public const string Expired = "expired";
}

/// <summary>Kullanıcının yakaladığı fırsat (cüzdan öğesi). Idempotency-Key aynı → aynı kayıt (24 saat).</summary>
public sealed class OpportunityClaim
{
    public string Id { get; set; } = $"clm-{Guid.NewGuid():N}"[..12];
    public string UserId { get; set; } = "";
    public string OpportunityId { get; set; } = "";
    public int? CodeId { get; set; }
    public string Type { get; set; } = ClaimKind.Code;
    public string? Code { get; set; }
    public string? Pin { get; set; }
    public string? Qr { get; set; }
    public string? Pnr { get; set; }
    public string Status { get; set; } = ClaimState.Active;
    public DateTime ClaimedAt { get; set; } = DateTime.UtcNow;
    public DateTime? UsedAt { get; set; }
    public DateTime ExpiresAt { get; set; }
    public string? IdempotencyKey { get; set; }
    public int BuanReward { get; set; }
    public int BuanEarned { get; set; }

    /// <summary>Süresi dolmuş aktif kodlar okunurken "expired" sayılır.</summary>
    public string EffectiveStatus(DateTime now) => Status == ClaimState.Active && ExpiresAt < now ? ClaimState.Expired : Status;
}

public sealed class OpportunityFavorite
{
    public string UserId { get; set; } = "";
    public string OpportunityId { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>"Fırsat Kullan Kazan" değerlendirmesi; her claim için bir kez.</summary>
public sealed class OpportunityRating
{
    public int Id { get; set; }
    public string UserId { get; set; } = "";
    public string OpportunityId { get; set; } = "";
    public string ClaimId { get; set; } = "";
    public int Stars { get; set; }
    public string? Comment { get; set; }
    public int BuanReward { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

public sealed class OpportunityConfig :
    IEntityTypeConfiguration<OpportunityCategory>, IEntityTypeConfiguration<Opportunity>, IEntityTypeConfiguration<OpportunityCode>,
    IEntityTypeConfiguration<OpportunityClaim>, IEntityTypeConfiguration<OpportunityFavorite>, IEntityTypeConfiguration<OpportunityRating>
{
    public void Configure(EntityTypeBuilder<OpportunityCategory> b) => b.HasIndex(c => c.UsageRank);

    public void Configure(EntityTypeBuilder<Opportunity> b)
    {
        b.HasIndex(o => o.CategoryId);
        b.HasIndex(o => o.ValidTo);
        b.Property(o => o.Steps).AsJson();
        b.Property(o => o.Conditions).AsJson();
        b.Property(o => o.Validity).AsJson();
        b.Property(o => o.Branches).AsJson();
        b.Property(o => o.Tags).AsJson();
    }

    public void Configure(EntityTypeBuilder<OpportunityCode> b)
    {
        b.HasIndex(c => new { c.OpportunityId, c.Code }).IsUnique();
        b.HasIndex(c => new { c.OpportunityId, c.AssignedUserId });
    }

    public void Configure(EntityTypeBuilder<OpportunityClaim> b)
    {
        b.HasIndex(c => new { c.UserId, c.OpportunityId });
        b.HasIndex(c => new { c.UserId, c.IdempotencyKey });
    }

    public void Configure(EntityTypeBuilder<OpportunityFavorite> b) => b.HasKey(f => new { f.UserId, f.OpportunityId });

    public void Configure(EntityTypeBuilder<OpportunityRating> b) => b.HasIndex(r => r.ClaimId).IsUnique();
}
