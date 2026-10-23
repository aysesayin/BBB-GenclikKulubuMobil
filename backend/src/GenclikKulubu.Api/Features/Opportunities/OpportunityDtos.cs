using GenclikKulubu.Api.Data;

namespace GenclikKulubu.Api.Features.Opportunities;

/// <summary>`GET /opportunities` öğesi — alanlar assets/mock/opportunities.json ile birebir.</summary>
public class OpportunityListDto
{
    public string Id { get; set; } = "";
    public string Title { get; set; } = "";
    public string Brand { get; set; } = "";
    public string LogoText { get; set; } = "";
    public string? LogoUrl { get; set; }
    public string? ImageUrl { get; set; }
    public string CategoryId { get; set; } = "";
    public string DiscountLabel { get; set; } = "";
    public string ClaimType { get; set; } = ClaimKind.Code;
    public string LocationLabel { get; set; } = "";
    public int? DistanceMeters { get; set; }
    public DateTime EndsAt { get; set; }
    public int StockRemaining { get; set; }
    public int StockTotal { get; set; }
    public bool IsFavorite { get; set; }
    public bool IsNew { get; set; }
    public int Tone { get; set; } = 1;
    public List<string> Tags { get; set; } = [];
}

/// <summary>`GET /opportunities/{id}` — liste alanları + detay (opportunities.opp-*.json).</summary>
public sealed class OpportunityDetailDto : OpportunityListDto
{
    public string CategoryName { get; set; } = "";
    public string? BannerUrl { get; set; }
    public string Description { get; set; } = "";
    public int? MinAge { get; set; }
    public int? MaxAge { get; set; }
    public int BuanReward { get; set; }
    public List<string> Steps { get; set; } = [];
    public List<string> Conditions { get; set; } = [];
    public List<string> Validity { get; set; } = [];
    public BranchDto? Branch { get; set; }
    public bool Eligible { get; set; } = true;
    public string? IneligibleReason { get; set; }
    public bool IsClaimed { get; set; }
}

public sealed record BranchDto(string Name, string DistanceLabel, string Hours, double? Lat, double? Lng);

/// <summary>`POST /opportunities/{id}/claim` yanıtı (opportunities.*.claim.post.json).</summary>
public sealed record ClaimResultDto(string OpportunityId, string Type, string? Code, string? Qr, string? Pin, DateTime ExpiresAt,
    int BuanReward, string Brand, string LogoText, string Title);

/// <summary>`GET /opportunities/mine` öğesi (opportunities.mine.json).</summary>
public sealed record WalletItemDto(string Id, string OpportunityId, string Brand, string LogoText, string DiscountLabel, string Title, int Tone,
    string Status, DateTime? ExpiresAt, DateTime? UsedAt, int BuanEarned, ClaimResultDto? Claim);

public sealed record FavoriteRequest(bool IsFavorite);
public sealed record RatingRequest(int Stars, string? Comment);
public sealed record RatingResultDto(string OpportunityId, int BuanReward, string Label);

/// <summary>
/// Diğer modüllerin (BUAN) bağlanacağı kancalar: (db, userId, puan, açıklama). Entegratör BUAN defterini buraya bağlar;
/// kancalar çağrıldıktan sonra handler SaveChanges yapar.
/// </summary>
public static class OpportunityHooks
{
    public static readonly List<Func<AppDb, string, int, string, Task>> OnClaimed = [];
    public static readonly List<Func<AppDb, string, int, string, Task>> OnRated = [];
}
