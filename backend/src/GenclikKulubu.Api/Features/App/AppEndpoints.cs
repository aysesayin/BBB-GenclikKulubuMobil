using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace GenclikKulubu.Api.Features.App;

/// <summary>/app/config, /app/legal, /devices/token — uzaktan yapılandırma ve yasal metinler (panelden yönetilir).</summary>
public static class AppEndpoints
{
    public static void MapAppEndpoints(this RouteGroupBuilder api)
    {
        var g = api.MapGroup("/app").WithTags("App");

        g.MapGet("/config", async (AppDb db) =>
        {
            var s = await db.AppSettings.ToDictionaryAsync(x => x.Key, x => x.Value);
            string Get(string k, string d) => s.GetValueOrDefault(k, d);
            return Ok.Data(new
            {
                minVersion = Get("minVersion", "1.0.0"),
                maintenance = Get("maintenance", "false") == "true",
                maintenanceMessage = s.GetValueOrDefault("maintenanceMessage"),
                features = new { dailySpin = Get("feature.dailySpin", "true") == "true", games = Get("feature.games", "true") == "true", photoReport = Get("feature.photoReport", "true") == "true", walletPass = Get("feature.walletPass", "false") == "true" },
                welcomeBonus = int.Parse(Get("welcomeBonus", "500")),
                onboardingBonus = int.Parse(Get("onboardingBonus", "100")),
                mascotName = Get("mascotName", "Buancık"),
            });
        });

        g.MapGet("/legal", async (AppDb db) =>
            Ok.Data(await db.LegalTexts.Select(t => new { t.Key, t.Title, t.Version }).ToListAsync()));

        g.MapGet("/legal/{key}", async (string key, AppDb db) =>
        {
            var t = await db.LegalTexts.FindAsync(key) ?? await db.LegalTexts.FindAsync("kvkk") ?? throw ApiException.NotFound("Metin");
            return Ok.Data(new { t.Key, t.Version, t.Title, t.Body });
        });

        api.MapPost("/devices/token", (DeviceTokenRequest req) => Ok.Empty()).WithTags("App"); // TODO(varsayım): FCM yok
    }
}

public sealed record DeviceTokenRequest(string Token, string Platform);

public sealed class AppSetting { public string Key { get; set; } = ""; public string Value { get; set; } = ""; }
public sealed class LegalText { public string Key { get; set; } = ""; public string Version { get; set; } = ""; public string Title { get; set; } = ""; public string Body { get; set; } = ""; }

public sealed class AppConfig : IEntityTypeConfiguration<AppSetting>, IEntityTypeConfiguration<LegalText>
{
    public void Configure(EntityTypeBuilder<AppSetting> b) => b.HasKey(x => x.Key);
    public void Configure(EntityTypeBuilder<LegalText> b) => b.HasKey(x => x.Key);
}

public sealed class AppSeeder : IDomainSeeder
{
    public Task SeedAsync(AppDb db, MockReader mock)
    {
        var c = mock.Data("app.config.json");
        db.AppSettings.AddRange(
            new() { Key = "minVersion", Value = c?["minVersion"]?.GetValue<string>() ?? "1.0.0" },
            new() { Key = "maintenance", Value = "false" },
            new() { Key = "welcomeBonus", Value = (c?["welcomeBonus"]?.GetValue<int>() ?? 500).ToString() },
            new() { Key = "onboardingBonus", Value = (c?["onboardingBonus"]?.GetValue<int>() ?? 100).ToString() },
            new() { Key = "mascotName", Value = c?["mascotName"]?.GetValue<string>() ?? "Buancık" });
        var l = mock.Data("app.legal._.json");
        var body = l?["body"]?.GetValue<string>() ?? "";
        foreach (var (key, title) in new[] { ("terms", "Kayıt Şartları"), ("privacy", "Gizlilik Sözleşmesi"), ("kvkk", "KVKK Aydınlatma Metni"), ("health", "Sağlık Beyanı"), ("explicit-consent", "Açık Rıza Metni") })
            db.LegalTexts.Add(new LegalText { Key = key, Version = l?["version"]?.GetValue<string>() ?? "2026.10", Title = title, Body = body });
        return Task.CompletedTask;
    }
}
