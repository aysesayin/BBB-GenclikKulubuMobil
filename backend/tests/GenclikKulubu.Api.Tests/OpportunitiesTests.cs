using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Nodes;

namespace GenclikKulubu.Api.Tests;

public class OpportunitiesTests : IClassFixture<ApiFactory>
{
    private const string Base = "/api/v1/opportunities";
    private readonly ApiFactory _f;
    public OpportunitiesTests(ApiFactory f) => _f = f;

    private static async Task<JsonNode> Json(HttpResponseMessage res)
    {
        var body = await res.Content.ReadAsStringAsync();
        return JsonNode.Parse(body) ?? throw new Xunit.Sdk.XunitException("Boş yanıt: " + body);
    }

    [Fact]
    public async Task List_pages_and_filters_by_category()
    {
        var c = _f.CreateClient();
        var all = await Json(await c.GetAsync($"{Base}?page=1&pageSize=50"));
        Assert.True(all["success"]!.GetValue<bool>());
        var total = all["meta"]!["total"]!.GetValue<int>();
        Assert.Equal(total, all["data"]!["items"]!.AsArray().Count);
        Assert.True(total >= 5, $"seed'de en az 5 aktif fırsat beklenir, {total} geldi");

        var p1 = await Json(await c.GetAsync($"{Base}?page=1&pageSize=2"));
        Assert.Equal(2, p1["data"]!["items"]!.AsArray().Count);
        Assert.Equal(2, p1["meta"]!["pageSize"]!.GetValue<int>());
        Assert.Equal(total, p1["meta"]!["total"]!.GetValue<int>());
        var p2 = await Json(await c.GetAsync($"{Base}?page=2&pageSize=2"));
        Assert.NotEqual(p1["data"]!["items"]![0]!["id"]!.GetValue<string>(), p2["data"]!["items"]![0]!["id"]!.GetValue<string>());

        var cat = await Json(await c.GetAsync($"{Base}?cat=cat-eglence&page=1&pageSize=50"));
        var items = cat["data"]!["items"]!.AsArray();
        Assert.NotEmpty(items);
        Assert.All(items, i => Assert.Equal("cat-eglence", i!["categoryId"]!.GetValue<string>()));
        Assert.True(items.Count < total);
    }

    [Fact]
    public async Task Categories_sorted_by_usage_rank_and_nearby_sorted_by_distance()
    {
        var c = _f.CreateClient();
        var cats = (await Json(await c.GetAsync($"{Base}/categories")))["data"]!.AsArray();
        Assert.Equal("cat-ulasim", cats[0]!["id"]!.GetValue<string>());
        var ranks = cats.Select(x => x!["usageRank"]!.GetValue<int>()).ToList();
        Assert.Equal(ranks.OrderBy(r => r), ranks);

        // Kitap Durağı Görükle (40.2262, 28.873) yakınından sor: ilk sonuç o olmalı, mesafe hesaplanmış.
        var near = (await Json(await c.GetAsync($"{Base}?filter=nearby&lat=40.2262&lng=28.873&pageSize=50")))["data"]!["items"]!.AsArray();
        Assert.Equal("opp-kitapduragi", near[0]!["id"]!.GetValue<string>());
        Assert.True(near[0]!["distanceMeters"]!.GetValue<int>() < 100);
        var fresh = (await Json(await c.GetAsync($"{Base}?filter=new&pageSize=50")))["data"]!["items"]!.AsArray();
        Assert.All(fresh, i => Assert.True(i!["isNew"]!.GetValue<bool>()));
    }

    [Fact]
    public async Task Detail_eligibility_follows_member_age()
    {
        var c = await Demo.LoggedInAsync(_f);
        // Demo üye 2004 doğumlu (22 yaş): 18–30 kuralı → uygun.
        var dil = (await Json(await c.GetAsync($"{Base}/opp-dilokulu")))["data"]!;
        Assert.True(dil["eligible"]!.GetValue<bool>());
        Assert.Null(dil["ineligibleReason"]?.GetValue<string>());
        Assert.Equal("Eğitim", dil["categoryName"]!.GetValue<string>());
        Assert.Equal(18, dil["minAge"]!.GetValue<int>());

        // Yalnız 15–17 yaş için seed'lenen fırsat → uygun değil, gerekçe dolu, yakalama 403.
        var teen = (await Json(await c.GetAsync($"{Base}/opp-lise-tiyatro")))["data"]!;
        Assert.False(teen["eligible"]!.GetValue<bool>());
        Assert.Contains("15–17", teen["ineligibleReason"]!.GetValue<string>());
        var claim = await c.PostAsync($"{Base}/opp-lise-tiyatro/claim", null);
        Assert.Equal(HttpStatusCode.Forbidden, claim.StatusCode);

        // Misafir detay görebilir; bilinmeyen id 404.
        (await _f.CreateClient().GetAsync($"{Base}/opp-extrempark")).EnsureSuccessStatusCode();
        Assert.Equal(HttpStatusCode.NotFound, (await _f.CreateClient().GetAsync($"{Base}/opp-yok")).StatusCode);
    }

    [Fact]
    public async Task Claim_is_idempotent_then_conflicts_and_shows_in_wallet()
    {
        var c = await Demo.LoggedInAsync(_f);
        var before = (await Json(await c.GetAsync($"{Base}/opp-dilokulu")))["data"]!["stockRemaining"]!.GetValue<int>();

        var req1 = new HttpRequestMessage(HttpMethod.Post, $"{Base}/opp-dilokulu/claim");
        req1.Headers.Add("Idempotency-Key", "idem-test-1");
        var r1 = await Json(await c.SendAsync(req1));
        Assert.True(r1["success"]!.GetValue<bool>(), r1.ToJsonString());
        var d1 = r1["data"]!;
        Assert.Equal("code", d1["type"]!.GetValue<string>());
        Assert.Equal("DIL-B1-15OFF", d1["code"]!.GetValue<string>());
        Assert.Equal(100, d1["buanReward"]!.GetValue<int>());
        Assert.Equal("İngilizce B1 · %15", d1["title"]!.GetValue<string>());
        Assert.NotNull(d1["expiresAt"]);

        var req2 = new HttpRequestMessage(HttpMethod.Post, $"{Base}/opp-dilokulu/claim");
        req2.Headers.Add("Idempotency-Key", "idem-test-1");
        var r2 = await Json(await c.SendAsync(req2));
        Assert.Equal(d1["code"]!.GetValue<string>(), r2["data"]!["code"]!.GetValue<string>());

        var req3 = new HttpRequestMessage(HttpMethod.Post, $"{Base}/opp-dilokulu/claim");
        req3.Headers.Add("Idempotency-Key", "idem-test-2");
        Assert.Equal(HttpStatusCode.Conflict, (await c.SendAsync(req3)).StatusCode);

        var after = (await Json(await c.GetAsync($"{Base}/opp-dilokulu")))["data"]!;
        Assert.Equal(before - 1, after["stockRemaining"]!.GetValue<int>());
        Assert.True(after["isClaimed"]!.GetValue<bool>());

        var mine = (await Json(await c.GetAsync($"{Base}/mine")))["data"]!["items"]!.AsArray();
        var item = mine.Single(i => i!["opportunityId"]!.GetValue<string>() == "opp-dilokulu")!;
        Assert.Equal("active", item["status"]!.GetValue<string>());
        Assert.Equal(d1["code"]!.GetValue<string>(), item["claim"]!["code"]!.GetValue<string>());
        // Seed cüzdanı (opportunities.mine.json) da gelir; ?status= filtreler.
        Assert.Contains(mine, i => i!["id"]!.GetValue<string>() == "clm-1001");
        var used = (await Json(await c.GetAsync($"{Base}/mine?status=used")))["data"]!["items"]!.AsArray();
        Assert.NotEmpty(used);
        Assert.All(used, i => Assert.Equal("used", i!["status"]!.GetValue<string>()));

        // Değerlendirme: bir kez 200 (+100 BUAN), ikincisi 409.
        var rate = await Json(await c.PostAsJsonAsync($"{Base}/opp-dilokulu/rating", new { stars = 5, comment = "Harika" }));
        Assert.Equal(100, rate["data"]!["buanReward"]!.GetValue<int>());
        Assert.Equal(HttpStatusCode.Conflict, (await c.PostAsJsonAsync($"{Base}/opp-dilokulu/rating", new { stars = 4 })).StatusCode);
    }

    [Fact]
    public async Task Favorite_toggles_and_favs_filter_reflects_it()
    {
        var c = await Demo.LoggedInAsync(_f);
        (await c.PostAsJsonAsync($"{Base}/opp-kafe/favorite", new { isFavorite = true })).EnsureSuccessStatusCode();
        var detail = (await Json(await c.GetAsync($"{Base}/opp-kafe")))["data"]!;
        Assert.True(detail["isFavorite"]!.GetValue<bool>());
        var favs = (await Json(await c.GetAsync($"{Base}?filter=favs&pageSize=50")))["data"]!["items"]!.AsArray();
        Assert.Contains(favs, i => i!["id"]!.GetValue<string>() == "opp-kafe");
        Assert.Contains(favs, i => i!["id"]!.GetValue<string>() == "opp-burulas"); // seed favorisi

        (await c.PostAsJsonAsync($"{Base}/opp-kafe/favorite", new { isFavorite = false })).EnsureSuccessStatusCode();
        favs = (await Json(await c.GetAsync($"{Base}?filter=favs&pageSize=50")))["data"]!["items"]!.AsArray();
        Assert.DoesNotContain(favs, i => i!["id"]!.GetValue<string>() == "opp-kafe");
    }

    [Fact]
    public async Task Member_endpoints_require_token()
    {
        var c = _f.CreateClient();
        Assert.Equal(HttpStatusCode.Unauthorized, (await c.GetAsync($"{Base}/mine")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await c.PostAsync($"{Base}/opp-kafe/claim", null)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await c.PostAsJsonAsync($"{Base}/opp-kafe/favorite", new { isFavorite = true })).StatusCode);
    }
}
