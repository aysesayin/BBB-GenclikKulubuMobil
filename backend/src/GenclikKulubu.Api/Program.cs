using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using GenclikKulubu.Api.Features.App;
using GenclikKulubu.Api.Features.Auth;
using GenclikKulubu.Api.Features.Buan;
using GenclikKulubu.Api.Features.Content;
using GenclikKulubu.Api.Features.Events;
using GenclikKulubu.Api.Features.Integration;
using GenclikKulubu.Api.Features.Opportunities;
using GenclikKulubu.Api.Features.Services;
using GenclikKulubu.Api.Features.Users;
using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);

// Veritabanı: geliştirmede SQLite dosyası, üretimde SQL Server (ConnectionStrings:Default + Database:Provider).
var provider = builder.Configuration["Database:Provider"] ?? "sqlite";
var cs = builder.Configuration.GetConnectionString("Default") ?? "Data Source=genclik.db";
builder.Services.AddDbContext<AppDb>(o =>
{
    if (provider.Equals("sqlserver", StringComparison.OrdinalIgnoreCase)) o.UseSqlServer(cs);
    else o.UseSqlite(cs);
});

builder.Services.AddJwtAuth(builder.Configuration);
builder.Services.AddScoped<CurrentUser>();
builder.Services.AddHttpContextAccessor();
builder.Services.AddSingleton<MockSeeder>();
// Domain seeder'ları: her modül kendi IDomainSeeder'ını buraya ekler (sıra önemli: önce kullanıcı).
builder.Services.AddSingleton<IDomainSeeder, AuthSeeder>();
builder.Services.AddSingleton<IDomainSeeder, UsersSeeder>();
builder.Services.AddSingleton<IDomainSeeder, AppSeeder>();
builder.Services.AddSingleton<IDomainSeeder, BuanSeeder>();
builder.Services.AddScoped<BuanLedger>();
builder.Services.AddSingleton<IDomainSeeder, EventsSeeder>();
builder.Services.AddSingleton<IDomainSeeder, ContentSeeder>();
builder.Services.AddSingleton<IDomainSeeder, OpportunitiesSeeder>();
builder.Services.AddSingleton<IDomainSeeder, ServicesSeeder>();
builder.Services.AddHostedService<CartHoldExpiryService>();
// Modüller arası kancalar (BUAN ↔ fırsat/ana sayfa/profil/sepet). Seeder'lardan sonra.
builder.Services.AddModuleWiring();
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(o => o.SwaggerDoc("v1", new() { Title = "Gençlik Kulübü API", Version = "v1" }));
builder.Services.AddCors(o => o.AddDefaultPolicy(p => p.AllowAnyOrigin().AllowAnyHeader().AllowAnyMethod()));
builder.Services.ConfigureHttpJsonOptions(o => o.SerializerOptions.PropertyNamingPolicy = System.Text.Json.JsonNamingPolicy.CamelCase);

var app = builder.Build();

using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<AppDb>();
    await db.Database.MigrateAsync();
    // Mobil uygulamanın mock sözleşmeleriyle aynı demo veriyi yükler (yalnız boş veritabanına).
    await scope.ServiceProvider.GetRequiredService<MockSeeder>().SeedIfEmptyAsync(db);
}

app.UseCors();
app.UseMiddleware<EnvelopeExceptionMiddleware>();
app.UseSwagger();
app.UseSwaggerUI();
app.UseAuthentication();
app.UseAuthorization();

var api = app.MapGroup("/api/v1");
api.MapAppEndpoints();
api.MapAuthEndpoints();
api.MapUserEndpoints();
api.MapContentEndpoints();
api.MapOpportunityEndpoints();
api.MapBuanEndpoints();
api.MapEventEndpoints();
api.MapServiceEndpoints();

app.MapGet("/", () => Results.Redirect("/swagger"));
app.Run();

public partial class Program;
