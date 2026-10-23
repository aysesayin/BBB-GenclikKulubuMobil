using GenclikKulubu.Api.Features.Services;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Data;

public sealed partial class AppDb
{
    public DbSet<ServiceGroup> ServiceGroups => Set<ServiceGroup>();
    public DbSet<Pool> Pools => Set<Pool>();
    public DbSet<ServiceItem> ServiceItems => Set<ServiceItem>();
    public DbSet<ServiceSession> ServiceSessions => Set<ServiceSession>();
    public DbSet<SessionDay> SessionDays => Set<SessionDay>();
    public DbSet<SportTerm> SportTerms => Set<SportTerm>();
    public DbSet<AgeGroup> AgeGroups => Set<AgeGroup>();
    public DbSet<SportBranch> SportBranches => Set<SportBranch>();
    public DbSet<TennisProduct> TennisProducts => Set<TennisProduct>();
    public DbSet<ParticipantGender> ParticipantGenders => Set<ParticipantGender>();
    public DbSet<CartHold> CartHolds => Set<CartHold>();
    public DbSet<WaitlistEntry> WaitlistEntries => Set<WaitlistEntry>();
    public DbSet<ServiceOrder> ServiceOrders => Set<ServiceOrder>();
    public DbSet<ServiceApplication> ServiceApplications => Set<ServiceApplication>();
    public DbSet<Coupon> Coupons => Set<Coupon>();
    public DbSet<CouponTemplate> CouponTemplates => Set<CouponTemplate>();
    public DbSet<CouponMovement> CouponMovements => Set<CouponMovement>();
    public DbSet<ServiceIdempotency> ServiceIdempotencies => Set<ServiceIdempotency>();
}
