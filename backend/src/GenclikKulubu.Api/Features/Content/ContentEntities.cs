using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace GenclikKulubu.Api.Features.Content;

/// <summary>Panelden yönetilen içerik bağlantısı: { type, id? }.</summary>
public sealed class AppLink { public string Type { get; set; } = ""; public string? Id { get; set; } }

/// <summary>Hikâye (Keşfet üst şeridi) + segmentleri.</summary>
public sealed class Story
{
    public string Id { get; set; } = "";
    public string Label { get; set; } = "";
    public string Icon { get; set; } = "megaphone";
    public int Tone { get; set; } = 1;
    public string Author { get; set; } = "";
    public string AuthorInitials { get; set; } = "";
    public DateTime PublishedAt { get; set; }
    public List<StorySlide> Slides { get; set; } = [];
    public bool Active { get; set; } = true;
    public int Order { get; set; }
}

public sealed class StorySlide
{
    public string Id { get; set; } = "";
    public string Tag { get; set; } = "";
    public string Title { get; set; } = "";
    public string Body { get; set; } = "";
    public string? CtaLabel { get; set; }
    public AppLink? Link { get; set; }
    public string Theme { get; set; } = "teal";
}

public sealed class StorySeen { public int Id { get; set; } public string UserId { get; set; } = ""; public string StoryId { get; set; } = ""; public DateTime SeenAt { get; set; } = DateTime.UtcNow; }

/// <summary>"Bugünün Görevleri" kartı (BUAN modülü TasksProvider kancasıyla gerçek ilerlemeyi verebilir).</summary>
public sealed class HomeTask
{
    public string Id { get; set; } = "";
    public string Title { get; set; } = "";
    public string Subtitle { get; set; } = "";
    public int Points { get; set; }
    public double Progress { get; set; }
    public string Icon { get; set; } = "sparkle";
    public string Accent { get; set; } = "teal";
    public AppLink Link { get; set; } = new();
    public int Order { get; set; }
}

public sealed class HomeBanner
{
    public string Id { get; set; } = "";
    public string Kicker { get; set; } = "";
    public string Title { get; set; } = "";
    public string? CtaLabel { get; set; }
    /// <summary>buan · spin · event · opportunity</summary>
    public string Tone { get; set; } = "buan";
    public AppLink Link { get; set; } = new();
    public bool Active { get; set; } = true;
    public int Order { get; set; }
}

public sealed class HomeShortcut
{
    public string Id { get; set; } = "";
    public string Label { get; set; } = "";
    public string Icon { get; set; } = "";
    public int Tone { get; set; } = 1;
    public AppLink Link { get; set; } = new();
    public int Order { get; set; }
}

/// <summary>"Sana Özel Fırsatlar" özeti (fırsat tabloları Opportunities modülünde; burada yalnız kart özeti).</summary>
public sealed class HomeDeal
{
    public string Id { get; set; } = "";
    public string Brand { get; set; } = "";
    public string Logo { get; set; } = "";
    public string Badge { get; set; } = "";
    public string Title { get; set; } = "";
    public DateTime? EndsAt { get; set; }
    public int DaysLeft { get; set; }
    public int Tone { get; set; } = 3;
    public int Order { get; set; }
}

/// <summary>Haftalık lig kartı varsayılanı (BUAN modülü LeagueProvider ile gerçek değeri verir).</summary>
public sealed class HomeLeagueDefault
{
    public string Id { get; set; } = "default";
    public string Tier { get; set; } = "";
    public int Rank { get; set; }
    public DateTime SeasonEndsAt { get; set; }
    public double Progress { get; set; }
    public int PointsToPromotion { get; set; }
}

public sealed class Notification
{
    public string Id { get; set; } = $"ntf-{Guid.NewGuid():N}"[..16];
    public string UserId { get; set; } = "";
    /// <summary>earn · opportunity · event · reservation · announcement</summary>
    public string Category { get; set; } = "announcement";
    public string Title { get; set; } = "";
    public string Body { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public bool Unread { get; set; } = true;
    public string Icon { get; set; } = "megaphone";
    public int Tone { get; set; } = 4;
    public AppLink? Link { get; set; }
}

public sealed class SupportTicket
{
    public string Id { get; set; } = "";
    public string UserId { get; set; } = "";
    public string Number { get; set; } = "";
    public string Subject { get; set; } = "";
    /// <summary>oneri · sikayet · talep</summary>
    public string Type { get; set; } = "talep";
    public string Message { get; set; } = "";
    public string? AttachmentName { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    /// <summary>received · inReview · answered · closed</summary>
    public string Status { get; set; } = "received";
}

public sealed class FaqItem { public string Id { get; set; } = ""; public string Question { get; set; } = ""; public string Answer { get; set; } = ""; public int Order { get; set; } }

public sealed class Survey
{
    public string Id { get; set; } = "";
    public string Title { get; set; } = "";
    public string Description { get; set; } = "";
    public List<SurveyQuestion> Questions { get; set; } = [];
    public int Reward { get; set; }
    public bool Active { get; set; } = true;
    public DateTime? EndsAt { get; set; }
}

public sealed class SurveyQuestion { public string Id { get; set; } = ""; public string Text { get; set; } = ""; public List<string> Options { get; set; } = []; }
public sealed class SurveyAnswer { public int Id { get; set; } public string SurveyId { get; set; } = ""; public string UserId { get; set; } = ""; public string AnswersJson { get; set; } = "[]"; public DateTime CreatedAt { get; set; } = DateTime.UtcNow; }
public sealed class Idea { public string Id { get; set; } = $"idea-{Guid.NewGuid():N}"[..17]; public string UserId { get; set; } = ""; public string Title { get; set; } = ""; public string Body { get; set; } = ""; public string? Category { get; set; } public DateTime CreatedAt { get; set; } = DateTime.UtcNow; }

/// <summary>Arama dizini: fırsat / ödül özetleri (tabloları başka modülde). Etkinlik ve yerler canlı tablolardan aranır.</summary>
public sealed class SearchEntry
{
    public string Id { get; set; } = "";
    /// <summary>opportunity · reward · event · place</summary>
    public string Type { get; set; } = "";
    public string Title { get; set; } = "";
    public string Subtitle { get; set; } = "";
    public string Keywords { get; set; } = "";
    public int Order { get; set; }
}

public sealed class PopularSearch { public int Id { get; set; } public string Term { get; set; } = ""; public int Order { get; set; } }

public sealed class ContentConfig :
    IEntityTypeConfiguration<Story>, IEntityTypeConfiguration<StorySeen>, IEntityTypeConfiguration<HomeTask>, IEntityTypeConfiguration<HomeBanner>,
    IEntityTypeConfiguration<HomeShortcut>, IEntityTypeConfiguration<HomeDeal>, IEntityTypeConfiguration<HomeLeagueDefault>, IEntityTypeConfiguration<Notification>,
    IEntityTypeConfiguration<SupportTicket>, IEntityTypeConfiguration<FaqItem>, IEntityTypeConfiguration<Survey>, IEntityTypeConfiguration<SurveyAnswer>,
    IEntityTypeConfiguration<Idea>, IEntityTypeConfiguration<SearchEntry>, IEntityTypeConfiguration<PopularSearch>
{
    public void Configure(EntityTypeBuilder<Story> b) { b.HasKey(x => x.Id); b.Property(x => x.Slides).AsJson(); }
    public void Configure(EntityTypeBuilder<StorySeen> b) => b.HasIndex(x => new { x.UserId, x.StoryId }).IsUnique();
    public void Configure(EntityTypeBuilder<HomeTask> b) { b.HasKey(x => x.Id); b.Property(x => x.Link).AsJson(); }
    public void Configure(EntityTypeBuilder<HomeBanner> b) { b.HasKey(x => x.Id); b.Property(x => x.Link).AsJson(); }
    public void Configure(EntityTypeBuilder<HomeShortcut> b) { b.HasKey(x => x.Id); b.Property(x => x.Link).AsJson(); }
    public void Configure(EntityTypeBuilder<HomeDeal> b) => b.HasKey(x => x.Id);
    public void Configure(EntityTypeBuilder<HomeLeagueDefault> b) => b.HasKey(x => x.Id);
    public void Configure(EntityTypeBuilder<Notification> b) { b.HasKey(x => x.Id); b.HasIndex(x => new { x.UserId, x.CreatedAt }); b.Property(x => x.Link!).AsJson(); }
    public void Configure(EntityTypeBuilder<SupportTicket> b) { b.HasKey(x => x.Id); b.HasIndex(x => x.UserId); }
    public void Configure(EntityTypeBuilder<FaqItem> b) => b.HasKey(x => x.Id);
    public void Configure(EntityTypeBuilder<Survey> b) { b.HasKey(x => x.Id); b.Property(x => x.Questions).AsJson(); }
    public void Configure(EntityTypeBuilder<SurveyAnswer> b) => b.HasIndex(x => new { x.SurveyId, x.UserId });
    public void Configure(EntityTypeBuilder<Idea> b) => b.HasKey(x => x.Id);
    public void Configure(EntityTypeBuilder<SearchEntry> b) { b.HasKey(x => new { x.Type, x.Id }); }
    public void Configure(EntityTypeBuilder<PopularSearch> b) => b.HasKey(x => x.Id);
}
