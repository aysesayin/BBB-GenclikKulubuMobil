using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Data;

/// <summary>
/// Mobil uygulamanın assets/mock/*.json sözleşmelerini okuyup boş veritabanını demo veriyle doldurur.
/// Böylece MOCK=false ile çalışan uygulama, mock modla birebir aynı içeriği görür.
/// Mock klasörü: ../../assets/mock (depo içi) ya da Seed:MockDir ayarı.
/// Her domain kendi tablolarını <see cref="IDomainSeeder"/> ile doldurur.
/// </summary>
public sealed class MockSeeder(IConfiguration cfg, IEnumerable<IDomainSeeder> seeders, ILogger<MockSeeder> log)
{
    public string MockDir { get; } = ResolveDir(cfg["Seed:MockDir"]);

    public async Task SeedIfEmptyAsync(AppDb db)
    {
        if (await db.Users.AnyAsync()) return;
        if (!Directory.Exists(MockDir))
        {
            log.LogWarning("Mock klasörü yok ({Dir}); demo veri yüklenmedi", MockDir);
            return;
        }
        var reader = new MockReader(MockDir);
        foreach (var s in seeders) await s.SeedAsync(db, reader);
        await db.SaveChangesAsync();
        log.LogInformation("Demo veri yüklendi ({Dir})", MockDir);
    }

    private static string ResolveDir(string? configured)
    {
        if (configured is not null) return Path.GetFullPath(configured);
        var dir = AppContext.BaseDirectory;
        for (var i = 0; i < 8 && dir is not null; i++)
        {
            var candidate = Path.Combine(dir, "assets", "mock");
            if (Directory.Exists(candidate)) return candidate;
            dir = Path.GetDirectoryName(dir);
        }
        return Path.GetFullPath("assets/mock");
    }
}

public interface IDomainSeeder
{
    Task SeedAsync(AppDb db, MockReader mock);
}

/// <summary>`buan.wallet.json` → zarfın `data` düğümü. Dosya yoksa null.</summary>
public sealed class MockReader(string dir)
{
    public JsonNode? Data(string file)
    {
        var path = Path.Combine(dir, file);
        if (!File.Exists(path)) return null;
        var root = JsonNode.Parse(File.ReadAllText(path));
        return root?["data"];
    }

    /// <summary>`data` bir dizi ya da `{items:[…]}` ise öğeleri döner.</summary>
    public IEnumerable<JsonObject> Items(string file)
    {
        var data = Data(file);
        var arr = data as JsonArray ?? data?["items"] as JsonArray;
        return arr?.OfType<JsonObject>() ?? [];
    }

    public T? As<T>(string file) where T : class
    {
        var data = Data(file);
        return data is null ? null : data.Deserialize<T>(Json);
    }

    public static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);
}
