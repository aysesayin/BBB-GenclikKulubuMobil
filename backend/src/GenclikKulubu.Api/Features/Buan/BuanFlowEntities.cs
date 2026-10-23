using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace GenclikKulubu.Api.Features.Buan;

// İzle Kazan, Cevapla Kazan, Davet, Oyunlar ve Çek Kazan varlıkları (BuanEntities.cs devamı).

public sealed class Video
{
    public string Id { get; set; } = "";
    public string YoutubeId { get; set; } = "";
    public string Title { get; set; } = "";
    public string Source { get; set; } = "";
    public int DurationSec { get; set; }
    public int Reward { get; set; }
    public DateTime AvailableAt { get; set; }
    public int Order { get; set; }
}
public sealed class VideoProgress
{
    public int Id { get; set; }
    public string UserId { get; set; } = "";
    public string VideoId { get; set; } = "";
    public int WatchedSec { get; set; }
    public bool Completed { get; set; }
    public DateTime? CompletedAt { get; set; }
    public int Awarded { get; set; }
}

public sealed class Quiz
{
    public string Id { get; set; } = "";
    public string Title { get; set; } = "";
    public int Reward { get; set; }
    public int TimeLimitSec { get; set; } = 15;
    public int WeeklyLimit { get; set; } = 2;
    public bool Active { get; set; } = true;
}
public sealed class QuizOptionDef { public string Id { get; set; } = ""; public string Label { get; set; } = ""; }
public sealed class QuizQuestion
{
    public string Id { get; set; } = "";
    public string QuizId { get; set; } = "";
    public string Text { get; set; } = "";
    public string? ImageUrl { get; set; }
    public List<QuizOptionDef> Options { get; set; } = [];
    public string CorrectOptionId { get; set; } = "";
    public string? Explanation { get; set; }
    public int Order { get; set; }
}
public sealed class QuizAnswer
{
    public int Id { get; set; }
    public string UserId { get; set; } = "";
    public string QuizId { get; set; } = "";
    public string QuestionId { get; set; } = "";
    public string? OptionId { get; set; }
    public bool Correct { get; set; }
    public int Awarded { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

public sealed class Invitee
{
    public string Id { get; set; } = $"inv-{Guid.NewGuid():N}"[..12];
    public string InviterUserId { get; set; } = "";
    public string? InviteeUserId { get; set; }
    public string Name { get; set; } = "";
    public string Initials { get; set; } = "";
    /// <summary>rewarded | pending | notRegistered</summary>
    public string Status { get; set; } = "pending";
    public int Reward { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? RewardedAt { get; set; }
}

public sealed class Game
{
    public string Id { get; set; } = "";
    public string Title { get; set; } = "";
    public string Description { get; set; } = "";
    public string Kind { get; set; } = "other";
    public int Reward { get; set; }
    public int? PlaysPerDay { get; set; }
    public int Order { get; set; }
}
public sealed class GamePlay
{
    public int Id { get; set; }
    public string UserId { get; set; } = "";
    public string GameId { get; set; } = "";
    public string SessionId { get; set; } = "";
    public int Moves { get; set; }
    public int DurationMs { get; set; }
    public int Awarded { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}
public sealed class Tournament
{
    public string Id { get; set; } = "";
    public string Title { get; set; } = "";
    public string GameId { get; set; } = "";
    public int TotalPrize { get; set; }
    public int WinnerCount { get; set; } = 10;
    public DateTime EndsAt { get; set; }
    public int Participants { get; set; }
}
public sealed class TournamentEntry { public int Id { get; set; } public string TournamentId { get; set; } = ""; public string UserId { get; set; } = ""; public int Score { get; set; } public int? Rank { get; set; } }

public sealed class ReportCategoryDef { public string Id { get; set; } = ""; public string Label { get; set; } = ""; }
public sealed class PhotoReportType
{
    public string Id { get; set; } = "";
    public string Label { get; set; } = "";
    public int Reward { get; set; }
    public bool RequiresPhoto { get; set; } = true;
    public List<ReportCategoryDef> Categories { get; set; } = [];
    public int Order { get; set; }
}
public sealed class PhotoReport
{
    public string Id { get; set; } = $"rep-{Guid.NewGuid():N}"[..12];
    public string UserId { get; set; } = "";
    public string TypeId { get; set; } = "";
    public string TypeLabel { get; set; } = "";
    public string? CategoryId { get; set; }
    public string Title { get; set; } = "";
    public string Note { get; set; } = "";
    public double? Lat { get; set; }
    public double? Lng { get; set; }
    public string? PhotoPath { get; set; }
    /// <summary>pending | approved | rejected</summary>
    public string Status { get; set; } = "pending";
    public string? StatusNote { get; set; }
    public int Reward { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

public sealed class BuanFlowConfig :
    IEntityTypeConfiguration<VideoProgress>, IEntityTypeConfiguration<QuizQuestion>, IEntityTypeConfiguration<QuizAnswer>,
    IEntityTypeConfiguration<Invitee>, IEntityTypeConfiguration<GamePlay>, IEntityTypeConfiguration<TournamentEntry>,
    IEntityTypeConfiguration<PhotoReportType>, IEntityTypeConfiguration<PhotoReport>
{
    public void Configure(EntityTypeBuilder<VideoProgress> b) => b.HasIndex(x => new { x.UserId, x.VideoId }).IsUnique();
    public void Configure(EntityTypeBuilder<QuizQuestion> b) => b.Property(x => x.Options).AsJson();
    public void Configure(EntityTypeBuilder<QuizAnswer> b) => b.HasIndex(x => new { x.UserId, x.QuizId, x.QuestionId }).IsUnique();
    public void Configure(EntityTypeBuilder<Invitee> b) => b.HasIndex(x => x.InviterUserId);
    public void Configure(EntityTypeBuilder<GamePlay> b) => b.HasIndex(x => new { x.UserId, x.GameId, x.CreatedAt });
    public void Configure(EntityTypeBuilder<TournamentEntry> b) => b.HasIndex(x => new { x.TournamentId, x.UserId }).IsUnique();
    public void Configure(EntityTypeBuilder<PhotoReportType> b) => b.Property(x => x.Categories).AsJson();
    public void Configure(EntityTypeBuilder<PhotoReport> b) => b.HasIndex(x => new { x.UserId, x.CreatedAt });
}
