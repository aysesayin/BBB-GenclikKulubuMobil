using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Nodes;

namespace GenclikKulubu.Api.Tests;

public class ContentTests : IClassFixture<ApiFactory>
{
    private readonly ApiFactory _f;
    public ContentTests(ApiFactory f) => _f = f;

    private static async Task<JsonNode> Json(HttpResponseMessage res) => (await res.Content.ReadFromJsonAsync<JsonNode>())!;

    [Fact]
    public async Task Home_for_guest_has_no_user_block()
    {
        var res = await _f.CreateClient().GetAsync("/api/v1/home");
        res.EnsureSuccessStatusCode();
        var json = await Json(res);
        var data = json["data"]!;
        Assert.Null(data["user"]);
        Assert.Null(data["wallet"]);
        Assert.Equal(0, data["unreadCount"]!.GetValue<int>());
        Assert.DoesNotContain("tasks", data["blocks"]!.AsArray().Select(b => b!.GetValue<string>()));
        Assert.Equal(5, data["stories"]!.AsArray().Count);
        Assert.Equal(4, data["banners"]!.AsArray().Count);
        Assert.Equal("buan", data["banners"]![0]!["tone"]!.GetValue<string>());
        Assert.Equal(8, data["shortcuts"]!.AsArray().Count);
        Assert.Equal(2, data["events"]!.AsArray().Count);
        Assert.Equal("plc-asik-veysel-gm", data["nearby"]!["placeId"]!.GetValue<string>());
    }

    [Fact]
    public async Task Home_for_member_has_user_wallet_and_league()
    {
        var c = await Demo.LoggedInAsync(_f);
        var data = (await Json(await c.GetAsync("/api/v1/home")))["data"]!;
        Assert.Equal("Ayşe", data["user"]!["firstName"]!.GetValue<string>());
        Assert.Equal(12450, data["wallet"]!["balance"]!.GetValue<int>());
        Assert.True(data["league"]!["nearPromotion"]!.GetValue<bool>());
        Assert.Contains("stories", data["blocks"]!.AsArray().Select(b => b!.GetValue<string>()));
        Assert.Equal(3, data["tasks"]!.AsArray().Count);
        Assert.True(data["unreadCount"]!.GetValue<int>() >= 0);
    }

    [Fact]
    public async Task Stories_detail_and_seen()
    {
        var c = await Demo.LoggedInAsync(_f);
        var story = await Json(await c.GetAsync("/api/v1/stories/sto-genclik-kampi"));
        Assert.Equal(3, story["data"]!["slides"]!.AsArray().Count);
        (await c.PostAsync("/api/v1/stories/sto-genclik-kampi/seen", null)).EnsureSuccessStatusCode();
        var list = await Json(await c.GetAsync("/api/v1/stories"));
        var item = list["data"]!["items"]!.AsArray().First(s => s!["id"]!.GetValue<string>() == "sto-genclik-kampi");
        Assert.True(item!["seen"]!.GetValue<bool>());
        Assert.Equal(HttpStatusCode.NotFound, (await c.GetAsync("/api/v1/stories/yok")).StatusCode);
    }

    [Fact]
    public async Task Search_returns_grouped_results()
    {
        var c = _f.CreateClient();
        var json = await Json(await c.GetAsync("/api/v1/search?q=teleferik"));
        var items = json["data"]!["items"]!.AsArray();
        Assert.NotEmpty(items);
        var types = items.Select(i => i!["type"]!.GetValue<string>()).ToList();
        Assert.Contains("opportunity", types);
        // Gruplar sıralı: fırsat/ödül → etkinlik → yer.
        int Rank(string t) => t is "opportunity" or "reward" ? 0 : t == "event" ? 1 : 2;
        Assert.Equal(types.Select(Rank), types.Select(Rank).OrderBy(r => r));

        var events = await Json(await c.GetAsync("/api/v1/search?q=zumba&types=event"));
        Assert.All(events["data"]!["items"]!.AsArray(), i => Assert.Equal("event", i!["type"]!.GetValue<string>()));
        Assert.Single(events["data"]!["items"]!.AsArray());

        var popular = await Json(await c.GetAsync("/api/v1/search/popular"));
        Assert.Equal(10, popular["data"]!.AsArray().Count);
    }

    [Fact]
    public async Task Notifications_read_all_clears_unread()
    {
        Assert.Equal(HttpStatusCode.Unauthorized, (await _f.CreateClient().GetAsync("/api/v1/notifications")).StatusCode);
        var c = await Demo.LoggedInAsync(_f);
        var before = (await Json(await c.GetAsync("/api/v1/notifications")))["data"]!["items"]!.AsArray();
        Assert.Equal(7, before.Count);
        Assert.Equal(3, before.Count(n => n!["unread"]!.GetValue<bool>()));

        var earn = (await Json(await c.GetAsync("/api/v1/notifications?cat=earn")))["data"]!["items"]!.AsArray();
        Assert.Equal(3, earn.Count);

        (await c.PostAsync("/api/v1/notifications/read-all", null)).EnsureSuccessStatusCode();
        var after = (await Json(await c.GetAsync("/api/v1/notifications")))["data"]!["items"]!.AsArray();
        Assert.DoesNotContain(after, n => n!["unread"]!.GetValue<bool>());
        Assert.Equal(0, (await Json(await c.GetAsync("/api/v1/home")))["data"]!["unreadCount"]!.GetValue<int>());
    }

    [Fact]
    public async Task Support_tickets_and_faq()
    {
        var c = await Demo.LoggedInAsync(_f);
        var faq = await Json(await c.GetAsync("/api/v1/support/faq"));
        Assert.Equal(3, faq["data"]!["items"]!.AsArray().Count);

        var created = await c.PostAsJsonAsync("/api/v1/support/tickets", new { type = "oneri", topic = "Gece çalışma salonu", message = "Sınav haftası 02:00'ye kadar açık olsun." });
        created.EnsureSuccessStatusCode();
        var json = await Json(created);
        Assert.Equal("received", json["data"]!["status"]!.GetValue<string>());
        Assert.Equal("oneri", json["data"]!["type"]!.GetValue<string>());

        var list = await Json(await c.GetAsync("/api/v1/support/tickets"));
        Assert.Equal(3, list["data"]!["items"]!.AsArray().Count);

        var bad = await c.PostAsJsonAsync("/api/v1/support/tickets", new { type = "oneri", topic = "", message = "" });
        Assert.Equal((HttpStatusCode)422, bad.StatusCode);
    }
}
