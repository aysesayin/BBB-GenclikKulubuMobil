using System.Net.Http.Json;
using GenclikKulubu.Api.Data;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;

namespace GenclikKulubu.Api.Tests;

/// <summary>Her test sınıfı için taze SQLite in-memory veritabanı + demo seed (assets/mock'tan).</summary>
public sealed class ApiFactory : WebApplicationFactory<Program>
{
    private readonly SqliteConnection _conn = new("Data Source=:memory:");

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        _conn.Open();
        builder.UseEnvironment("Development");
        builder.ConfigureServices(services =>
        {
            services.RemoveAll<DbContextOptions<AppDb>>();
            services.AddDbContext<AppDb>(o => o.UseSqlite(_conn));
        });
    }

    protected override void Dispose(bool disposing)
    {
        base.Dispose(disposing);
        _conn.Dispose();
    }
}

public static class Demo
{
    public const string Tckn = "10000000146";
    public const string Password = "demo1234";

    public static async Task<HttpClient> LoggedInAsync(ApiFactory f)
    {
        var c = f.CreateClient();
        var res = await c.PostAsJsonAsync("/api/v1/auth/login", new { method = "tckn", identifier = Tckn, password = Password });
        var json = await res.Content.ReadFromJsonAsync<System.Text.Json.Nodes.JsonNode>();
        c.DefaultRequestHeaders.Authorization = new("Bearer", json!["data"]!["accessToken"]!.GetValue<string>());
        return c;
    }
}
