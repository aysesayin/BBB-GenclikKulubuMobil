using GenclikKulubu.Api.Features.Users;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Data;

public sealed partial class AppDb
{
    public DbSet<User> Users => Set<User>();
    public DbSet<Child> Children => Set<Child>();
    public DbSet<UserPreferences> UserPreferences => Set<UserPreferences>();
    public DbSet<DiscountType> DiscountTypes => Set<DiscountType>();
    public DbSet<UserDiscount> UserDiscounts => Set<UserDiscount>();
    public DbSet<UserDocument> UserDocuments => Set<UserDocument>();
    public DbSet<Interest> Interests => Set<Interest>();
    public DbSet<UserInterest> UserInterests => Set<UserInterest>();
    public DbSet<DeleteRequest> DeleteRequests => Set<DeleteRequest>();
    public DbSet<ContactChange> ContactChanges => Set<ContactChange>();
    public DbSet<UserIdempotencyRecord> UserIdempotencyRecords => Set<UserIdempotencyRecord>();
    public DbSet<UserStatsSnapshot> UserStatsSnapshots => Set<UserStatsSnapshot>();
}
