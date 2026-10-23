using GenclikKulubu.Api.Features.App;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Data;

public sealed partial class AppDb
{
    public DbSet<AppSetting> AppSettings => Set<AppSetting>();
    public DbSet<LegalText> LegalTexts => Set<LegalText>();
}
