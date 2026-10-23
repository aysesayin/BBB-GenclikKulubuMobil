using GenclikKulubu.Api.Features.Buan;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Data;

public sealed partial class AppDb
{
    public DbSet<Wallet> Wallets => Set<Wallet>();
    public DbSet<BuanTransaction> BuanTransactions => Set<BuanTransaction>();
    public DbSet<BuanRule> BuanRules => Set<BuanRule>();
    public DbSet<BuanTaskGroupDef> BuanTaskGroups => Set<BuanTaskGroupDef>();
    public DbSet<BuanTaskDef> BuanTasks => Set<BuanTaskDef>();
    public DbSet<TaskCompletion> TaskCompletions => Set<TaskCompletion>();
    public DbSet<StreakDay> StreakDays => Set<StreakDay>();
    public DbSet<RewardCategory> RewardCategories => Set<RewardCategory>();
    public DbSet<Reward> Rewards => Set<Reward>();
    public DbSet<Redemption> Redemptions => Set<Redemption>();
    public DbSet<BuanIdempotencyRecord> BuanIdempotency => Set<BuanIdempotencyRecord>();
    public DbSet<Badge> Badges => Set<Badge>();
    public DbSet<UserBadge> UserBadges => Set<UserBadge>();
    public DbSet<District> Districts => Set<District>();
    public DbSet<LeaderboardEntry> LeaderboardEntries => Set<LeaderboardEntry>();
    public DbSet<SpinSliceDef> SpinSlices => Set<SpinSliceDef>();
    public DbSet<SpinRecord> SpinRecords => Set<SpinRecord>();
    public DbSet<CheckInPlace> CheckInPlaces => Set<CheckInPlace>();
    public DbSet<CheckInRecord> CheckIns => Set<CheckInRecord>();
    public DbSet<StepDay> StepDays => Set<StepDay>();
    public DbSet<Video> Videos => Set<Video>();
    public DbSet<VideoProgress> VideoProgresses => Set<VideoProgress>();
    public DbSet<Quiz> Quizzes => Set<Quiz>();
    public DbSet<QuizQuestion> QuizQuestions => Set<QuizQuestion>();
    public DbSet<QuizAnswer> QuizAnswers => Set<QuizAnswer>();
    public DbSet<Invitee> Invitees => Set<Invitee>();
    public DbSet<Game> Games => Set<Game>();
    public DbSet<GamePlay> GamePlays => Set<GamePlay>();
    public DbSet<Tournament> Tournaments => Set<Tournament>();
    public DbSet<TournamentEntry> TournamentEntries => Set<TournamentEntry>();
    public DbSet<PhotoReportType> PhotoReportTypes => Set<PhotoReportType>();
    public DbSet<PhotoReport> PhotoReports => Set<PhotoReport>();
}
