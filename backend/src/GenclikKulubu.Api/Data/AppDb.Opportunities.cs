using GenclikKulubu.Api.Features.Opportunities;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Data;

public sealed partial class AppDb
{
    public DbSet<OpportunityCategory> OpportunityCategories => Set<OpportunityCategory>();
    public DbSet<Opportunity> Opportunities => Set<Opportunity>();
    public DbSet<OpportunityCode> OpportunityCodes => Set<OpportunityCode>();
    public DbSet<OpportunityClaim> OpportunityClaims => Set<OpportunityClaim>();
    public DbSet<OpportunityFavorite> OpportunityFavorites => Set<OpportunityFavorite>();
    public DbSet<OpportunityRating> OpportunityRatings => Set<OpportunityRating>();
}
