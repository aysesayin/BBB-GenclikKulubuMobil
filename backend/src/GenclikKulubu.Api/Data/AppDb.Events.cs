using GenclikKulubu.Api.Features.Events;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Data;

public sealed partial class AppDb
{
    public DbSet<EventCategory> EventCategories => Set<EventCategory>();
    public DbSet<Event> Events => Set<Event>();
    public DbSet<EventApplication> EventApplications => Set<EventApplication>();
    public DbSet<EventIdempotencyRecord> EventIdempotencyRecords => Set<EventIdempotencyRecord>();
    public DbSet<Place> Places => Set<Place>();
    public DbSet<MapCategory> MapCategories => Set<MapCategory>();
    public DbSet<MapPin> MapPins => Set<MapPin>();
}
