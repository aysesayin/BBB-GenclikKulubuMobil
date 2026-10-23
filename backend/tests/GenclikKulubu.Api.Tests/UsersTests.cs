using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Nodes;

namespace GenclikKulubu.Api.Tests;

public class UsersTests : IClassFixture<ApiFactory>
{
    private readonly ApiFactory _f;
    public UsersTests(ApiFactory f) => _f = f;

    [Fact]
    public async Task Me_requires_token()
    {
        var res = await _f.CreateClient().GetAsync("/api/v1/users/me");
        Assert.Equal(HttpStatusCode.Unauthorized, res.StatusCode);
        var json = await res.Content.ReadFromJsonAsync<JsonNode>();
        Assert.False(json!["success"]!.GetValue<bool>());
    }

    [Fact]
    public async Task Me_returns_masked_profile_with_level_and_balance()
    {
        var c = await Demo.LoggedInAsync(_f);
        var json = await (await c.GetAsync("/api/v1/users/me")).Content.ReadFromJsonAsync<JsonNode>();
        var d = json!["data"]!;
        Assert.Equal("usr-demo", d["id"]!.GetValue<string>());
        Assert.Equal("1000*****46", d["tcknMasked"]!.GetValue<string>());
        Assert.Equal("0532 *** ** 90", d["phoneMasked"]!.GetValue<string>());
        Assert.Matches(@"^[a-z]\*\*\*[a-z]@ornek\.com$", d["emailMasked"]!.GetValue<string>()); // iletişim testi e-postayı değiştirebilir
        Assert.Equal("0016 4821", d["memberNo"]!.GetValue<string>());
        Assert.Equal(3, d["level"]!.GetValue<int>());
        Assert.Equal(12450, d["buanBalance"]!.GetValue<int>());
        Assert.Equal(7, d["streak"]!.GetValue<int>());
    }

    [Fact]
    public async Task Stats_has_featured_badges_and_menu_counters()
    {
        var c = await Demo.LoggedInAsync(_f);
        var d = (await (await c.GetAsync("/api/v1/users/me/stats")).Content.ReadFromJsonAsync<JsonNode>())!["data"]!;
        Assert.Equal(14, d["districtRank"]!.GetValue<int>());
        Assert.Equal(3, d["featuredBadges"]!.AsArray().Count);
        Assert.Equal(1, d["pendingPayments"]!.GetValue<int>());
        Assert.Equal(2, d["openSurveys"]!.GetValue<int>());
    }

    [Fact]
    public async Task Children_list_and_invalid_tckn_is_422()
    {
        var c = await Demo.LoggedInAsync(_f);
        var list = (await (await c.GetAsync("/api/v1/users/me/children")).Content.ReadFromJsonAsync<JsonNode>())!["data"]!["items"]!.AsArray();
        Assert.True(list.Count >= 2); // Child_add testi aynı fixture'a üçüncü çocuğu ekleyebilir
        var deniz = list.Single(x => x!["id"]!.GetValue<string>() == "chd-deniz")!;
        Assert.Equal("Deniz S. E.", deniz["displayName"]!.GetValue<string>());
        Assert.Equal(9, deniz["age"]!.GetValue<int>());

        var res = await c.PostAsJsonAsync("/api/v1/users/me/children", new { tckn = "12345678901", birthDate = "2018-01-01", guardianDeclaration = true });
        Assert.Equal((HttpStatusCode)422, res.StatusCode);
        var json = await res.Content.ReadFromJsonAsync<JsonNode>();
        Assert.False(json!["success"]!.GetValue<bool>());
        Assert.Equal("tckn", json["errors"]![0]!["field"]!.GetValue<string>());
    }

    [Fact]
    public async Task Child_add_then_duplicate_is_409()
    {
        var c = await Demo.LoggedInAsync(_f);
        var body = new { tckn = "11111111110", birthDate = "2019-06-01", guardianDeclaration = true };
        var ok = await c.PostAsJsonAsync("/api/v1/users/me/children", body);
        Assert.True(ok.IsSuccessStatusCode, await ok.Content.ReadAsStringAsync());
        var d = (await ok.Content.ReadFromJsonAsync<JsonNode>())!["data"]!;
        Assert.StartsWith("chd-", d["id"]!.GetValue<string>());
        Assert.Equal(7, d["age"]!.GetValue<int>());
        var dup = await c.PostAsJsonAsync("/api/v1/users/me/children", body);
        Assert.Equal(HttpStatusCode.Conflict, dup.StatusCode);
    }

    [Fact]
    public async Task Card_token_ttl_is_30_and_pin_is_4_digits()
    {
        var c = await Demo.LoggedInAsync(_f);
        var card = (await (await c.GetAsync("/api/v1/users/me/card")).Content.ReadFromJsonAsync<JsonNode>())!["data"]!;
        Assert.Equal("1000*****46", card["maskedTckn"]!.GetValue<string>());
        Assert.Equal("Kâşif", card["levelName"]!.GetValue<string>());

        var t1 = (await (await c.GetAsync("/api/v1/users/me/card/token")).Content.ReadFromJsonAsync<JsonNode>())!["data"]!;
        var t2 = (await (await c.GetAsync("/api/v1/users/me/card/token")).Content.ReadFromJsonAsync<JsonNode>())!["data"]!;
        Assert.Equal(30, t1["ttlSeconds"]!.GetValue<int>());
        Assert.Matches("^[0-9]{4}$", t1["pin"]!.GetValue<string>());
        Assert.Equal(t1["pin"]!.GetValue<string>(), t2["pin"]!.GetValue<string>());
        Assert.StartsWith("GKC1.usr-demo.", t1["token"]!.GetValue<string>());
    }

    [Fact]
    public async Task Delete_request_process_until_is_30_days()
    {
        var c = await Demo.LoggedInAsync(_f);
        var res = await c.PostAsJsonAsync("/api/v1/users/me/delete-request", new { reason = "test" });
        Assert.True(res.IsSuccessStatusCode, await res.Content.ReadAsStringAsync());
        var d = (await res.Content.ReadFromJsonAsync<JsonNode>())!["data"]!;
        Assert.StartsWith("KVKK-", d["requestNo"]!.GetValue<string>());
        Assert.Equal("received", d["status"]!.GetValue<string>());
        var until = DateOnly.Parse(d["processUntil"]!.GetValue<string>());
        var diff = until.DayNumber - DateOnly.FromDateTime(DateTime.UtcNow).DayNumber;
        Assert.InRange(diff, 29, 31);
    }

    [Fact]
    public async Task Discounts_create_is_idempotent_and_duplicate_type_is_409()
    {
        var c = await Demo.LoggedInAsync(_f);
        var types = (await (await c.GetAsync("/api/v1/discount-types")).Content.ReadFromJsonAsync<JsonNode>())!["data"]!["items"]!.AsArray();
        Assert.Equal(6, types.Count);

        var dup = await c.PostAsJsonAsync("/api/v1/users/me/discounts", new { typeId = "ogrenci" }); // seed'de onaylı
        Assert.Equal(HttpStatusCode.Conflict, dup.StatusCode);

        var req = new HttpRequestMessage(HttpMethod.Post, "/api/v1/users/me/discounts") { Content = JsonContent.Create(new { typeId = "engelli" }) };
        req.Headers.Add("Idempotency-Key", "k-engelli-1");
        var first = (await (await c.SendAsync(req)).Content.ReadFromJsonAsync<JsonNode>())!["data"]!;
        var req2 = new HttpRequestMessage(HttpMethod.Post, "/api/v1/users/me/discounts") { Content = JsonContent.Create(new { typeId = "engelli" }) };
        req2.Headers.Add("Idempotency-Key", "k-engelli-1");
        var res2 = await c.SendAsync(req2);
        Assert.True(res2.IsSuccessStatusCode);
        var second = (await res2.Content.ReadFromJsonAsync<JsonNode>())!["data"]!;
        Assert.Equal(first["id"]!.GetValue<string>(), second["id"]!.GetValue<string>());

        var upload = new MultipartFormDataContent { { new ByteArrayContent([1, 2, 3]), "file", "rapor.pdf" } };
        var doc = await c.PostAsync($"/api/v1/users/me/discounts/{first["id"]!.GetValue<string>()}/document", upload);
        Assert.True(doc.IsSuccessStatusCode, await doc.Content.ReadAsStringAsync());
        Assert.Equal("uploaded", (await doc.Content.ReadFromJsonAsync<JsonNode>())!["data"]!["status"]!.GetValue<string>());
    }

    [Fact]
    public async Task Interests_round_trip_and_unknown_id_is_422()
    {
        var c = await Demo.LoggedInAsync(_f);
        var options = (await (await _f.CreateClient().GetAsync("/api/v1/interests")).Content.ReadFromJsonAsync<JsonNode>())!["data"]!["items"]!.AsArray();
        Assert.Equal(10, options.Count);
        var mine = (await (await c.GetAsync("/api/v1/users/me/interests")).Content.ReadFromJsonAsync<JsonNode>())!["data"]!["ids"]!.AsArray();
        Assert.Equal(3, mine.Count);

        (await c.PutAsJsonAsync("/api/v1/users/me/interests", new { ids = new[] { "int-spor", "int-oyun" } })).EnsureSuccessStatusCode();
        var after = (await (await c.GetAsync("/api/v1/users/me/interests")).Content.ReadFromJsonAsync<JsonNode>())!["data"]!["ids"]!.AsArray();
        Assert.Equal(new[] { "int-spor", "int-oyun" }, after.Select(x => x!.GetValue<string>()).ToArray());

        var bad = await c.PutAsJsonAsync("/api/v1/users/me/interests", new { ids = new[] { "int-yok" } });
        Assert.Equal((HttpStatusCode)422, bad.StatusCode);
    }

    [Fact]
    public async Task Preferences_put_then_get()
    {
        var c = await Demo.LoggedInAsync(_f);
        (await c.PutAsJsonAsync("/api/v1/users/me/preferences", new { opportunities = false, events = true, streakReminder = false, announcements = true, achievements = true, language = "tr" })).EnsureSuccessStatusCode();
        var d = (await (await c.GetAsync("/api/v1/users/me/preferences")).Content.ReadFromJsonAsync<JsonNode>())!["data"]!;
        Assert.False(d["opportunities"]!.GetValue<bool>());
        Assert.True(d["announcements"]!.GetValue<bool>());
    }

    [Fact]
    public async Task Contact_update_returns_challenge_and_verify_applies()
    {
        var c = await Demo.LoggedInAsync(_f);
        var res = await c.PutAsJsonAsync("/api/v1/users/me/contact", new { type = "email", value = "yeni@ornek.com" });
        Assert.True(res.IsSuccessStatusCode, await res.Content.ReadAsStringAsync());
        var d = (await res.Content.ReadFromJsonAsync<JsonNode>())!["data"]!;
        Assert.Equal(120, d["expiresIn"]!.GetValue<int>());
        var ch = d["challengeId"]!.GetValue<string>();
        (await c.PostAsJsonAsync("/api/v1/users/me/contact/verify", new { challengeId = ch, code = "481926" })).EnsureSuccessStatusCode();
        var me = (await (await c.GetAsync("/api/v1/users/me")).Content.ReadFromJsonAsync<JsonNode>())!["data"]!;
        Assert.Equal("y***i@ornek.com", me["emailMasked"]!.GetValue<string>());
    }
}
