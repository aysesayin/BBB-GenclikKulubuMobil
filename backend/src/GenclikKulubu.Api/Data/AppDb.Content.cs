using GenclikKulubu.Api.Features.Content;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Data;

public sealed partial class AppDb
{
    public DbSet<Story> Stories => Set<Story>();
    public DbSet<StorySeen> StorySeens => Set<StorySeen>();
    public DbSet<HomeTask> HomeTasks => Set<HomeTask>();
    public DbSet<HomeBanner> HomeBanners => Set<HomeBanner>();
    public DbSet<HomeShortcut> HomeShortcuts => Set<HomeShortcut>();
    public DbSet<HomeDeal> HomeDeals => Set<HomeDeal>();
    public DbSet<HomeLeagueDefault> HomeLeagueDefaults => Set<HomeLeagueDefault>();
    public DbSet<Notification> Notifications => Set<Notification>();
    public DbSet<SupportTicket> SupportTickets => Set<SupportTicket>();
    public DbSet<FaqItem> FaqItems => Set<FaqItem>();
    public DbSet<Survey> Surveys => Set<Survey>();
    public DbSet<SurveyAnswer> SurveyAnswers => Set<SurveyAnswer>();
    public DbSet<Idea> Ideas => Set<Idea>();
    public DbSet<SearchEntry> SearchEntries => Set<SearchEntry>();
    public DbSet<PopularSearch> PopularSearches => Set<PopularSearch>();
}
