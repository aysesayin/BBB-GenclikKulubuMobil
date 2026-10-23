using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Nodes;
using GenclikKulubu.Api.Data;
using GenclikKulubu.Api.Features.Services;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace GenclikKulubu.Api.Tests;

/// <summary>Hizmetler: katalog, seans kontenjanı, sepet rezervi (409/403/süre), ödeme (idempotent), başvuru iptali → kupon.</summary>
public class ServicesTests : IClassFixture<ApiFactory>
{
    private const string Range = "?from=2026-10-12&to=2026-11-01";
    private readonly ApiFactory _f;
    public ServicesTests(ApiFactory f) => _f = f;

    [Fact]
    public async Task Pools_and_items_are_public()
    {
        var pools = await Get(_f.CreateClient(), "/api/v1/services/pools");
        Assert.Equal(4, pools["items"]!.AsArray().Count);
        Assert.Equal(6, pools["ageRules"]!["minAge"]!.GetValue<int>());
        var items = await Get(_f.CreateClient(), "/api/v1/services/facilities/fac-fethiye/items");
        Assert.Contains(items.AsArray(), i => i!["id"]!.GetValue<string>() == "itm-fethiye-gunluk");
        var sports = await Get(_f.CreateClient(), "/api/v1/services/sports-branches");
        Assert.Equal(12, sports["branches"]!.AsArray().Count);
        var tennis = await Get(_f.CreateClient(), "/api/v1/services/tennis-products");
        Assert.Equal(8, tennis.AsArray().Count);
    }

    [Fact]
    public async Task Sessions_guest_has_no_viewer_and_holiday_is_flagged()
    {
        var week = await Get(_f.CreateClient(), "/api/v1/services/items/itm-fethiye-gunluk/sessions" + Range);
        Assert.Null(week["viewerAge"]?.GetValue<int?>());
        Assert.Equal("unknown", week["viewerGender"]!.GetValue<string>());
        Assert.Empty(week["participants"]!.AsArray());
        Assert.Equal("holiday", week["days"]!.AsArray().First(d => d!["date"]!.GetValue<string>() == "2026-10-29")!["status"]!.GetValue<string>());
        var slots = week["slots"]!.AsArray();
        Assert.Equal(126, slots.Count);
        Assert.Contains(slots, s => s!["status"]!.GetValue<string>() == "holiday");
        Assert.Contains(slots, s => s!["status"]!.GetValue<string>() == "maintenance");
        Assert.Contains(slots, s => s!["status"]!.GetValue<string>() == "full");
        Assert.True(week["rules"]!["requiresSwimConfirmation"]!.GetValue<bool>());
    }

    [Fact]
    public async Task Hold_counts_in_capacity_and_full_session_is_409()
    {
        var c = await Demo.LoggedInAsync(_f);
        var week = await Get(c, "/api/v1/services/items/itm-fethiye-gunluk/sessions" + Range);
        Assert.Equal(22, week["viewerAge"]!.GetValue<int>());
        Assert.Equal("female", week["viewerGender"]!.GetValue<string>());
        var slot = OpenSlot(week, "mixed");
        var before = slot["booked"]!.GetValue<int>();

        var hold = await c.PostAsJsonAsync("/api/v1/cart/hold", new { itemId = "itm-fethiye-gunluk", sessionId = slot["id"]!.GetValue<string>(), participantId = "usr-demo", swimConfirmed = true });
        var body = await hold.Content.ReadFromJsonAsync<JsonNode>();
        Assert.True(hold.IsSuccessStatusCode, body!.ToJsonString());
        Assert.StartsWith("crt-", body["data"]!["cartItemId"]!.GetValue<string>());
        Assert.EndsWith("Z", body["data"]!["expiresAt"]!.GetValue<string>());

        var after = await Get(c, "/api/v1/services/items/itm-fethiye-gunluk/sessions" + Range);
        var same = after["slots"]!.AsArray().First(s => s!["id"]!.GetValue<string>() == slot["id"]!.GetValue<string>())!;
        Assert.Equal(before + 1, same["booked"]!.GetValue<int>());

        var full = week["slots"]!.AsArray().First(s => s!["status"]!.GetValue<string>() == "full" && s["start"]!.GetValue<DateTime>() > DateTime.Now)!;
        var res = await c.PostAsJsonAsync("/api/v1/cart/hold", new { sessionId = full["id"]!.GetValue<string>(), swimConfirmed = true });
        Assert.Equal(HttpStatusCode.Conflict, res.StatusCode);

        (await c.DeleteAsync("/api/v1/cart")).EnsureSuccessStatusCode();
    }

    [Fact]
    public async Task Hold_rules_gender_and_swim_are_403()
    {
        var c = await Demo.LoggedInAsync(_f);
        var week = await Get(c, "/api/v1/services/items/itm-fethiye-gunluk/sessions" + Range);
        var male = OpenSlot(week, "male");
        var res = await c.PostAsJsonAsync("/api/v1/cart/hold", new { sessionId = male["id"]!.GetValue<string>(), swimConfirmed = true });
        Assert.Equal(HttpStatusCode.Forbidden, res.StatusCode);
        var female = OpenSlot(week, "female");
        res = await c.PostAsJsonAsync("/api/v1/cart/hold", new { sessionId = female["id"]!.GetValue<string>(), swimConfirmed = false });
        Assert.Equal(HttpStatusCode.Forbidden, res.StatusCode);
        // Kurs 6–15 yaş: 22 yaşındaki üye kendisi için alamaz.
        var kurs = await Get(c, "/api/v1/services/items/itm-mihrapli-kurs/sessions" + Range);
        res = await c.PostAsJsonAsync("/api/v1/cart/hold", new { sessionId = OpenSlot(kurs, "mixed")["id"]!.GetValue<string>() });
        Assert.Equal(HttpStatusCode.Forbidden, res.StatusCode);
    }

    [Fact]
    public async Task Expired_hold_releases_capacity()
    {
        var c = await Demo.LoggedInAsync(_f);
        var week = await Get(c, "/api/v1/services/items/itm-mihrapli-gunluk/sessions" + Range);
        var slot = OpenSlot(week, "mixed");
        var before = slot["booked"]!.GetValue<int>();
        var hold = await (await c.PostAsJsonAsync("/api/v1/cart/hold", new { sessionId = slot["id"]!.GetValue<string>(), swimConfirmed = true })).Content.ReadFromJsonAsync<JsonNode>();
        var holdId = hold!["data"]!["cartItemId"]!.GetValue<string>();
        Assert.Single((await Get(c, "/api/v1/cart"))["items"]!.AsArray());

        // Rezerv süresini geriye al, temizlik servisini bir kez çalıştır.
        using (var scope = _f.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AppDb>();
            await db.CartHolds.Where(h => h.Id == holdId).ExecuteUpdateAsync(s => s.SetProperty(h => h.ExpiresAt, DateTime.UtcNow.AddSeconds(-1)));
        }
        var svc = _f.Services.GetServices<Microsoft.Extensions.Hosting.IHostedService>().OfType<CartHoldExpiryService>().Single();
        Assert.True(await svc.RunOnce() >= 1);

        var cart = await Get(c, "/api/v1/cart");
        Assert.Empty(cart["items"]!.AsArray());
        Assert.Null(cart["expiresAt"]?.GetValue<string>());
        var after = await Get(c, "/api/v1/services/items/itm-mihrapli-gunluk/sessions" + Range);
        Assert.Equal(before, after["slots"]!.AsArray().First(s => s!["id"]!.GetValue<string>() == slot["id"]!.GetValue<string>())!["booked"]!.GetValue<int>());
    }

    [Fact]
    public async Task Checkout_is_idempotent_then_pay_and_cancel_refunds_coupon()
    {
        var c = await Demo.LoggedInAsync(_f);
        var week = await Get(c, "/api/v1/services/items/itm-kapali-gunluk/sessions" + Range);
        var slot = OpenSlot(week, "female");
        (await c.PostAsJsonAsync("/api/v1/cart/hold", new { sessionId = slot["id"]!.GetValue<string>(), swimConfirmed = true })).EnsureSuccessStatusCode();
        var balanceBefore = (await Get(c, "/api/v1/coupons"))["balance"]!.GetValue<decimal>();

        var key = Guid.NewGuid().ToString("N");
        using var req1 = new HttpRequestMessage(HttpMethod.Post, "/api/v1/cart/checkout") { Content = JsonContent.Create(new { discountId = (string?)null, useCoupon = false }) };
        req1.Headers.Add("Idempotency-Key", key);
        var r1 = await (await c.SendAsync(req1)).Content.ReadFromJsonAsync<JsonNode>();
        Assert.True(r1!["success"]!.GetValue<bool>(), r1.ToJsonString());
        var orderId = r1["data"]!["orderId"]!.GetValue<string>();
        Assert.Equal("pending3ds", r1["data"]!["status"]!.GetValue<string>());
        Assert.Contains($"/api/v1/cart/pay/{orderId}", r1["data"]!["paymentUrl"]!.GetValue<string>());
        Assert.Equal(80m, r1["data"]!["total"]!.GetValue<decimal>());

        using var req2 = new HttpRequestMessage(HttpMethod.Post, "/api/v1/cart/checkout") { Content = JsonContent.Create(new { discountId = (string?)null, useCoupon = false }) };
        req2.Headers.Add("Idempotency-Key", key);
        var r2 = await (await c.SendAsync(req2)).Content.ReadFromJsonAsync<JsonNode>();
        Assert.Equal(orderId, r2!["data"]!["orderId"]!.GetValue<string>());
        Assert.Empty((await Get(c, "/api/v1/cart"))["items"]!.AsArray());

        var page = await _f.CreateClient().GetAsync($"/api/v1/cart/pay/{orderId}");
        Assert.Equal("text/html", page.Content.Headers.ContentType!.MediaType);
        Assert.Contains("Ödemeyi tamamla", await page.Content.ReadAsStringAsync());
        (await _f.CreateClient().PostAsync($"/api/v1/cart/pay/{orderId}/confirm", null)).EnsureSuccessStatusCode();

        var active = await Get(c, "/api/v1/applications?status=active");
        var app = active.AsArray().First(a => a!["sourceId"]!.GetValue<string>() == "itm-kapali-gunluk" && a["status"]!.GetValue<string>() == "approved")!;
        Assert.True(app["paid"]!.GetValue<bool>());
        Assert.NotNull(app["ticket"]!["qrToken"]);
        var past = await Get(c, "/api/v1/applications?status=past");
        Assert.DoesNotContain(past.AsArray(), a => a!["status"]!.GetValue<string>() == "approved");

        var cancel = await (await c.PostAsync($"/api/v1/applications/{app["id"]!.GetValue<string>()}/cancel", null)).Content.ReadFromJsonAsync<JsonNode>();
        Assert.Equal("cancelled", cancel!["data"]!["status"]!.GetValue<string>());
        Assert.Equal(80m, cancel["data"]!["couponAmount"]!.GetValue<decimal>());
        Assert.Equal(balanceBefore + 80m, (await Get(c, "/api/v1/coupons"))["balance"]!.GetValue<decimal>());
        Assert.Contains((await Get(c, "/api/v1/coupons/movements")).AsArray(), m => m!["value"]!.GetValue<decimal>() == 80m);
    }

    [Fact]
    public async Task Coupon_redeem_once_and_member_endpoints_need_token()
    {
        Assert.Equal(HttpStatusCode.Unauthorized, (await _f.CreateClient().GetAsync("/api/v1/cart")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _f.CreateClient().GetAsync("/api/v1/coupons")).StatusCode);
        var c = await Demo.LoggedInAsync(_f);
        var ok = await c.PostAsJsonAsync("/api/v1/coupons", new { code = "bursa10" });
        Assert.True(ok.IsSuccessStatusCode, await ok.Content.ReadAsStringAsync());
        Assert.Equal(HttpStatusCode.Conflict, (await c.PostAsJsonAsync("/api/v1/coupons", new { code = "BURSA10" })).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await c.PostAsJsonAsync("/api/v1/coupons", new { code = "GENC15" })).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await c.PostAsJsonAsync("/api/v1/coupons", new { code = "YOK" })).StatusCode);
        var wallet = await Get(c, "/api/v1/coupons");
        Assert.Contains(wallet["items"]!.AsArray(), i => i!["code"]?.GetValue<string>() == "BURSA10");
    }

    [Fact]
    public async Task Waitlist_only_for_full_sessions()
    {
        var c = await Demo.LoggedInAsync(_f);
        var week = await Get(c, "/api/v1/services/items/itm-fethiye-gunluk/sessions" + Range);
        var full = week["slots"]!.AsArray().First(s => s!["status"]!.GetValue<string>() == "full")!["id"]!.GetValue<string>();
        var res = await (await c.PostAsJsonAsync("/api/v1/services/items/itm-fethiye-gunluk/waitlist", new { sessionId = full })).Content.ReadFromJsonAsync<JsonNode>();
        Assert.Equal(1, res!["data"]!["position"]!.GetValue<int>());
        var open = OpenSlot(week, "mixed")["id"]!.GetValue<string>();
        Assert.Equal(HttpStatusCode.Conflict, (await c.PostAsJsonAsync("/api/v1/services/items/itm-fethiye-gunluk/waitlist", new { sessionId = open })).StatusCode);
    }

    private static JsonNode OpenSlot(JsonNode week, string gender) =>
        week["slots"]!.AsArray().First(s => s!["status"]!.GetValue<string>() == "open" && s["gender"]!.GetValue<string>() == gender
            && s["start"]!.GetValue<DateTime>() > DateTime.Now.AddHours(1))!;

    private static async Task<JsonNode> Get(HttpClient c, string url)
    {
        var res = await c.GetAsync(url);
        var body = await res.Content.ReadAsStringAsync();
        Assert.True(res.IsSuccessStatusCode, $"{url} → {(int)res.StatusCode}: {body}");
        return JsonNode.Parse(body)!["data"]!;
    }
}
