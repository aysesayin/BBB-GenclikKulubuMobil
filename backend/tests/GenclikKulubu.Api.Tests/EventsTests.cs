using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Nodes;

namespace GenclikKulubu.Api.Tests;

public class EventsTests : IClassFixture<ApiFactory>
{
    private readonly ApiFactory _f;
    public EventsTests(ApiFactory f) => _f = f;

    private static async Task<JsonNode> Json(HttpResponseMessage res) => (await res.Content.ReadFromJsonAsync<JsonNode>())!;

    [Fact]
    public async Task Events_list_filters_by_date_window()
    {
        var res = await _f.CreateClient().GetAsync("/api/v1/events?from=2026-10-17&to=2026-10-17");
        res.EnsureSuccessStatusCode();
        var json = await Json(res);
        var items = json["data"]!["items"]!.AsArray();
        Assert.Single(items);
        Assert.Equal("evt-zumba", items[0]!["id"]!.GetValue<string>());
        Assert.NotEmpty(json["data"]!["categories"]!.AsArray());
        Assert.Equal(1, json["meta"]!["total"]!.GetValue<int>());

        var window = await Json(await _f.CreateClient().GetAsync("/api/v1/events?from=2026-10-17&to=2026-10-30&cat=kariyer"));
        Assert.Single(window["data"]!["items"]!.AsArray());
    }

    [Fact]
    public async Task Event_detail_has_quota_and_attendees()
    {
        var json = await Json(await _f.CreateClient().GetAsync("/api/v1/events/evt-genclik-kampi"));
        Assert.Equal("6 ayda 1 katılım.", json["data"]!["quota"]!["title"]!.GetValue<string>());
        Assert.Equal(5, json["data"]!["attendees"]!.AsArray().Count);
        Assert.Equal("none", json["data"]!["applicationStatus"]!.GetValue<string>());
        Assert.Equal(HttpStatusCode.NotFound, (await _f.CreateClient().GetAsync("/api/v1/events/yok")).StatusCode);
    }

    [Fact]
    public async Task Apply_requires_member()
    {
        var res = await _f.CreateClient().PostAsync("/api/v1/events/evt-zumba/apply", null);
        Assert.Equal(HttpStatusCode.Unauthorized, res.StatusCode);
    }

    [Fact]
    public async Task Apply_quota_used_is_409()
    {
        var c = await Demo.LoggedInAsync(_f);
        var res = await c.PostAsync("/api/v1/events/evt-genclik-kampi/apply", null);
        Assert.Equal(HttpStatusCode.Conflict, res.StatusCode);
        var json = await Json(res);
        Assert.False(json["success"]!.GetValue<bool>());
        Assert.Contains("Mayıs 2026", json["message"]!.GetValue<string>());
        // Detayda hak kapalı görünür.
        var detail = await Json(await c.GetAsync("/api/v1/events/evt-genclik-kampi"));
        Assert.False(detail["data"]!["quota"]!["eligible"]!.GetValue<bool>());
    }

    [Fact]
    public async Task Apply_full_event_with_waitlist_is_waitlisted_and_idempotent()
    {
        var c = await Demo.LoggedInAsync(_f);
        c.DefaultRequestHeaders.Add("Idempotency-Key", "test-arduino-1");
        var res = await c.PostAsync("/api/v1/events/evt-arduino-robot/apply", null);
        res.EnsureSuccessStatusCode();
        var json = await Json(res);
        Assert.Equal("waitlisted", json["data"]!["status"]!.GetValue<string>());

        var again = await Json(await c.PostAsync("/api/v1/events/evt-arduino-robot/apply", null));
        Assert.Equal("waitlisted", again["data"]!["status"]!.GetValue<string>());

        var detail = await Json(await c.GetAsync("/api/v1/events/evt-arduino-robot"));
        Assert.Equal("waitlisted", detail["data"]!["applicationStatus"]!.GetValue<string>());
    }

    [Fact]
    public async Task Apply_open_event_increments_attendees()
    {
        var c = await Demo.LoggedInAsync(_f);
        var before = (await Json(await c.GetAsync("/api/v1/events/evt-kariyer-cv")))["data"]!["attendeeCount"]!.GetValue<int>();
        var json = await Json(await c.PostAsync("/api/v1/events/evt-kariyer-cv/apply", null));
        Assert.Equal("applied", json["data"]!["status"]!.GetValue<string>());
        Assert.Equal(before + 1, json["data"]!["attendeeCount"]!.GetValue<int>());
        Assert.Equal(HttpStatusCode.Conflict, (await c.PostAsync("/api/v1/events/evt-kariyer-cv/apply", null)).StatusCode);
    }

    [Fact]
    public async Task Map_pins_filter_by_layer_bbox_and_category()
    {
        var c = _f.CreateClient();
        var all = await Json(await c.GetAsync("/api/v1/map/pins?layer=places"));
        Assert.True(all["data"]!["pins"]!.AsArray().Count >= 15);
        Assert.NotEmpty(all["data"]!["categories"]!.AsArray());

        // Yalnız Aşık Veysel GM (40.2108, 29.0398) kutuda.
        var box = await Json(await c.GetAsync("/api/v1/map/pins?layer=places&bbox=29.03,40.20,29.05,40.22"));
        var pins = box["data"]!["pins"]!.AsArray();
        Assert.Single(pins);
        Assert.Equal("pin-asik-veysel", pins[0]!["id"]!.GetValue<string>());

        var opp = await Json(await c.GetAsync("/api/v1/map/pins?layer=opportunities&cat=spor"));
        Assert.All(opp["data"]!["pins"]!.AsArray(), p => Assert.Equal("spor", p!["categoryId"]!.GetValue<string>()));
        Assert.Equal(2, opp["data"]!["pins"]!.AsArray().Count);
    }

    [Fact]
    public async Task Places_detail_nearby_and_facilities()
    {
        var c = _f.CreateClient();
        var detail = await Json(await c.GetAsync("/api/v1/places/plc-millet-gsm"));
        Assert.Equal(3, detail["data"]!["actions"]!.AsArray().Count);
        Assert.Equal("facility", detail["data"]!["kind"]!.GetValue<string>());

        var nearby = await Json(await c.GetAsync("/api/v1/places/nearby?lat=40.2108&lng=29.0398&limit=3"));
        var items = nearby["data"]!["items"]!.AsArray();
        Assert.Equal(3, items.Count);
        Assert.Equal("plc-asik-veysel-gm", items[0]!["id"]!.GetValue<string>());
        Assert.Equal(0, items[0]!["distanceMeters"]!.GetValue<int>());

        var fac = await Json(await c.GetAsync("/api/v1/facilities"));
        Assert.All(fac["data"]!["items"]!.AsArray(), p => Assert.NotNull(p!["name"]));
        Assert.True(fac["data"]!["items"]!.AsArray().Count >= 10);
    }
}
