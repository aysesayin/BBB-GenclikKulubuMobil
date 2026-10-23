using GenclikKulubu.Api.Features.Auth;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Data;

public sealed partial class AppDb
{
    public DbSet<OtpChallenge> OtpChallenges => Set<OtpChallenge>();
    public DbSet<FirstDayTask> FirstDayTasks => Set<FirstDayTask>();
}
