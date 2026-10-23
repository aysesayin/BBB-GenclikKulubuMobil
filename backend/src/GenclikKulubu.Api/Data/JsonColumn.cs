using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.ChangeTracking;
using Microsoft.EntityFrameworkCore.Storage.ValueConversion;

namespace GenclikKulubu.Api.Data;

/// <summary>Liste/sözlük alanlarını tek JSON sütununda saklar (SQLite ve SQL Server'da aynı çalışır).</summary>
public static class JsonColumn
{
    private static readonly JsonSerializerOptions Opt = new(JsonSerializerDefaults.Web);

    public static PropertyBuilderExt<T> AsJson<T>(this Microsoft.EntityFrameworkCore.Metadata.Builders.PropertyBuilder<T> p) where T : class, new()
    {
        p.HasConversion(
            new ValueConverter<T, string>(v => JsonSerializer.Serialize(v, Opt), s => JsonSerializer.Deserialize<T>(s, Opt) ?? new T()),
            new ValueComparer<T>(
                (a, b) => JsonSerializer.Serialize(a, Opt) == JsonSerializer.Serialize(b, Opt),
                v => JsonSerializer.Serialize(v, Opt).GetHashCode(),
                v => JsonSerializer.Deserialize<T>(JsonSerializer.Serialize(v, Opt), Opt)!));
        return new PropertyBuilderExt<T>();
    }

    public readonly struct PropertyBuilderExt<T>;
}
