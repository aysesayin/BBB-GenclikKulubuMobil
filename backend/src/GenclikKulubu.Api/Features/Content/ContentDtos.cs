using GenclikKulubu.Api.Data;

namespace GenclikKulubu.Api.Features.Content;

public sealed record HomeUserDto(string FirstName, string LastName);
public sealed record HomeWalletDto(int Balance, int Streak);
public sealed record HomeStoryDto(string Id, string Label, string Icon, int Tone, bool Seen);
public sealed record HomeTaskDto(string Id, string Title, string Subtitle, int Points, double Progress, string Icon, string Accent, AppLink Link);
public sealed record HomeBannerDto(string Id, string Kicker, string Title, string? CtaLabel, string Tone, AppLink Link);
public sealed record HomeShortcutDto(string Id, string Label, string Icon, int Tone, AppLink Link);
public sealed record HomeDealDto(string Id, string Brand, string Logo, string Badge, string Title, int DaysLeft, int Tone);
public sealed record HomeEventDto(string Id, string Title, DateTime StartsAt, string Place, int Capacity, int Filled, int Tone);
public sealed record HomeNearbyDto(string PlaceId, string Label, int DistanceMeters, int MoreCount);
public sealed record HomeLeagueDto(string Tier, int Rank, int SecondsLeft, double Progress, int PointsToPromotion, bool NearPromotion);

public sealed record HomeFeedDto(
    HomeUserDto? User, HomeWalletDto? Wallet, int UnreadCount, List<string> Blocks, List<HomeStoryDto> Stories, List<HomeTaskDto> Tasks,
    List<HomeBannerDto> Banners, List<HomeShortcutDto> Shortcuts, List<HomeDealDto> Deals, List<HomeEventDto> Events, HomeNearbyDto? Nearby, HomeLeagueDto? League);

public sealed record StoryDto(string Id, string Author, string AuthorInitials, DateTime PublishedAt, List<StorySlide> Slides);

public sealed record SearchResultDto(string Id, string Type, string Title, string Subtitle);

public sealed record NotificationDto(string Id, string Category, string Title, string Body, DateTime CreatedAt, bool Unread, string Icon, int Tone, AppLink? Link)
{
    public static NotificationDto From(Notification n) => new(n.Id, n.Category, n.Title, n.Body, n.CreatedAt, n.Unread, n.Icon, n.Tone, n.Link);
}

public sealed record SupportTicketDto(string Id, string Number, string Subject, string Type, DateTimeOffset CreatedAt, string Status)
{
    public static SupportTicketDto From(SupportTicket t) => new(t.Id, t.Number, t.Subject, t.Type, t.CreatedAt, t.Status);
}

public sealed record SupportTicketRequest(string? Type, string? Topic, string? Message);
public sealed record FaqItemDto(string Id, string Question, string Answer);
public sealed record SurveyDto(string Id, string Title, string Description, List<SurveyQuestion> Questions, int Reward, DateTime? EndsAt);
public sealed record SurveyAnswerRequest(List<SurveyAnswerItem>? Answers);
public sealed record SurveyAnswerItem(string QuestionId, string? Value, List<string>? Values);
public sealed record IdeaRequest(string? Title, string? Body, string? Category);

/// <summary>
/// Diğer modüllerin /home'a veri sağladığı kancalar (entegratör Program.cs dışında, kendi modülünde atar).
/// Atanmazsa seed'deki demo değerler döner.
/// </summary>
public static class ContentHooks
{
    /// <summary>BUAN cüzdanı: (db, userId) → { balance, streak }.</summary>
    public static Func<AppDb, string, Task<HomeWalletDto?>>? BalanceProvider { get; set; }

    /// <summary>Haftalık lig: (db, userId) → lig kartı (nearPromotion sunucuda hesaplanır).</summary>
    public static Func<AppDb, string, Task<HomeLeagueDto?>>? LeagueProvider { get; set; }

    /// <summary>Bugünün görevleri gerçek ilerlemeyle: (db, userId) → görevler.</summary>
    public static Func<AppDb, string, Task<List<HomeTaskDto>?>>? TasksProvider { get; set; }

    /// <summary>Sana özel fırsatlar: (db, userId?) → kart özetleri (Opportunities modülü).</summary>
    public static Func<AppDb, string?, Task<List<HomeDealDto>?>>? DealsProvider { get; set; }

    /// <summary>Arama: fırsat/ödül canlı sonuçları: (db, q) → sonuçlar (Opportunities/BUAN modülleri). Yoksa SearchEntry dizini kullanılır.</summary>
    public static Func<AppDb, string, Task<List<SearchResultDto>?>>? SearchProvider { get; set; }

    /// <summary>Yükselmeye yakın eşiği (BUAN). TODO(varsayım): 1000.</summary>
    public static int NearPromotionThreshold { get; set; } = 1000;
}
