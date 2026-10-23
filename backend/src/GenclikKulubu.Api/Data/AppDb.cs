using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Data;

/// <summary>
/// Tek DbContext. Her domain kendi varlıklarını `partial class AppDb` + `IEntityTypeConfiguration` ile ekler
/// (Features/&lt;Domain&gt;/&lt;Domain&gt;Entities.cs). Esnek alanlar (JSON) için <see cref="JsonColumn"/> dönüştürücüleri.
/// </summary>
public sealed partial class AppDb(DbContextOptions<AppDb> options) : DbContext(options)
{
    protected override void OnModelCreating(ModelBuilder b)
    {
        b.ApplyConfigurationsFromAssembly(typeof(AppDb).Assembly);
        base.OnModelCreating(b);
    }
}
