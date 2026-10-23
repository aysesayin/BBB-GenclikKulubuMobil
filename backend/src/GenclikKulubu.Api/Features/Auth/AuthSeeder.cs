using System.Text.Json.Nodes;
using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using GenclikKulubu.Api.Features.Users;

namespace GenclikKulubu.Api.Features.Auth;

/// <summary>Demo kullanıcı (usr-demo · Ayşe Su · TCKN 10000000146 · şifre "demo1234") ve İlk gün görevleri.</summary>
public sealed class AuthSeeder : IDomainSeeder
{
    public const string DemoTckn = "10000000146";
    public const string DemoPassword = "demo1234";

    public Task SeedAsync(AppDb db, MockReader mock)
    {
        var me = mock.Data("users.me.json") as JsonObject;
        db.Users.Add(new User
        {
            Id = "usr-demo",
            FirstName = me?["firstName"]?.GetValue<string>() ?? "Ayşe",
            LastName = me?["lastName"]?.GetValue<string>() ?? "Su",
            TcknHash = Crypto.Sha256(DemoTckn),
            TcknMasked = Crypto.MaskTckn(DemoTckn),
            BirthDate = new DateOnly(2004, 5, 14),
            Phone = "05320000090",
            Email = "ayse@ornek.com",
            PasswordHash = Crypto.HashPassword(DemoPassword),
            MemberNo = me?["memberNo"]?.GetValue<string>() ?? "0016 4821",
            ReferralCode = "AYSE-7K2",
            DistrictId = "nilufer",
            AcceptedConsents = ["terms", "privacy", "kvkk", "health"],
            ExplicitConsent = true,
            PasswordChangedAt = DateTime.UtcNow.AddMonths(-3),
        });

        var order = 0;
        foreach (var t in mock.Items("auth.first-day.json"))
            db.FirstDayTasks.Add(new FirstDayTask
            {
                Id = t["id"]!.GetValue<string>(), Order = order++,
                Title = t["title"]?.GetValue<string>() ?? "", Subtitle = t["subtitle"]?.GetValue<string>() ?? "",
                Reward = t["reward"]?.GetValue<int>() ?? 0, Route = t["route"]?.GetValue<string>() ?? "", Icon = t["icon"]?.GetValue<string>(),
            });
        return Task.CompletedTask;
    }
}
