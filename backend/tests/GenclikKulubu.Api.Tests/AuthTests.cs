using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Nodes;

namespace GenclikKulubu.Api.Tests;

public class AuthTests : IClassFixture<ApiFactory>
{
    private readonly ApiFactory _f;
    public AuthTests(ApiFactory f) => _f = f;

    [Fact]
    public async Task Config_is_public()
    {
        var res = await _f.CreateClient().GetAsync("/api/v1/app/config");
        res.EnsureSuccessStatusCode();
        var json = await res.Content.ReadFromJsonAsync<JsonNode>();
        Assert.True(json!["success"]!.GetValue<bool>());
        Assert.Equal(500, json["data"]!["welcomeBonus"]!.GetValue<int>());
    }

    [Fact]
    public async Task Login_wrong_password_is_401_envelope()
    {
        var res = await _f.CreateClient().PostAsJsonAsync("/api/v1/auth/login", new { method = "tckn", identifier = Demo.Tckn, password = "yanlis123" });
        Assert.Equal(HttpStatusCode.Unauthorized, res.StatusCode);
        var json = await res.Content.ReadFromJsonAsync<JsonNode>();
        Assert.False(json!["success"]!.GetValue<bool>());
    }

    [Fact]
    public async Task Member_endpoint_requires_token()
    {
        var res = await _f.CreateClient().GetAsync("/api/v1/auth/first-day");
        Assert.Equal(HttpStatusCode.Unauthorized, res.StatusCode);
        var ok = await (await Demo.LoggedInAsync(_f)).GetAsync("/api/v1/auth/first-day");
        ok.EnsureSuccessStatusCode();
    }

    [Fact]
    public async Task Otp_then_register_creates_member()
    {
        var c = _f.CreateClient();
        (await c.PostAsJsonAsync("/api/v1/auth/otp/send", new { phone = "05551112233", purpose = "register" })).EnsureSuccessStatusCode();
        var v = await (await c.PostAsJsonAsync("/api/v1/auth/otp/verify", new { phone = "05551112233", code = "481926" })).Content.ReadFromJsonAsync<JsonNode>();
        var token = v!["data"]!["verificationToken"]!.GetValue<string>();
        var reg = await c.PostAsJsonAsync("/api/v1/auth/register", new
        {
            tckn = "11111111110", // algoritmaya uyan başka bir numara
            birthDate = "2005-03-02", phone = "05551112233", otpToken = token,
            acceptedConsents = new[] { "terms", "privacy", "kvkk", "health" }, explicitConsent = false, onboardingBonusClaimed = true,
        });
        var body = await reg.Content.ReadAsStringAsync();
        Assert.True(reg.IsSuccessStatusCode, body);
        var json = JsonNode.Parse(body)!;
        Assert.Equal(600, json["data"]!["welcome"]!["welcomeBonus"]!.GetValue<int>() + json["data"]!["welcome"]!["onboardingBonus"]!.GetValue<int>());
    }
}
