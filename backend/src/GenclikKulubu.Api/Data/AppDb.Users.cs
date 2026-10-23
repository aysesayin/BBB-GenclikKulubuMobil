using GenclikKulubu.Api.Features.Users;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Data;

public sealed partial class AppDb
{
    public DbSet<User> Users => Set<User>();
    public DbSet<Child> Children => Set<Child>();
}
