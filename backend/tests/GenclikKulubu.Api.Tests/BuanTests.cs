using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using GenclikKulubu.Api.Features.Buan;

namespace GenclikKulubu.Api.Tests;

public class BuanTests : IClassFixture<ApiFactory>
{
    private readonly ApiFactory _f;
    public BuanTests(ApiFactory f) => _f = f;

    private static async Task<JsonNode> Json(HttpResponseMessage res) => (await res.Content.ReadFromJsonAsync<JsonNode>())!;

    [Fact]
    public async Task Wallet_requires_token_and_returns_demo_balance()
    {
        var anon = await _f.CreateClient().GetAsync("/api/v1/buan/wallet");
        Assert.Equal(HttpStatusCode.Unauthorized, anon.StatusCode);
        var res = await (await Demo.LoggedInAsync(_f)).GetAsync("/api/v1/buan/wallet");
        res.EnsureSuccessStatusCode();
        var json = await Json(res);
        Assert.True(json["data"]!["balance"]!.GetValue<int>() >= 12450 - 8000);
        Assert.Equal(2000, json["data"]!["pending"]!.GetValue<int>());
    }

    [Fact]
    public async Task Level_and_tasks_have_mock_shape()
    {
        var c = await Demo.LoggedInAsync(_f);
        var level = await Json(await c.GetAsync("/api/v1/buan/level"));
        Assert.Equal("Kâşif", level["data"]!["name"]!.GetValue<string>());
        var tasks = await Json(await c.GetAsync("/api/v1/buan/tasks"));
        var groups = tasks["data"]!["groups"]!.AsArray();
        Assert.Equal(4, groups.Count);
        var all = groups.SelectMany(g => g!["tasks"]!.AsArray()).ToList();
        Assert.Equal("pending", all.First(t => t!["id"]!.GetValue<string>() == "tsk-invite")!["status"]!.GetValue<string>());
        Assert.Equal("done", all.First(t => t!["id"]!.GetValue<string>() == "tsk-biko-staj")!["status"]!.GetValue<string>());
        Assert.Equal("limit", all.First(t => t!["id"]!.GetValue<string>() == "tsk-follow")!["lock"]!.GetValue<string>());
    }

    [Fact]
    public async Task Redeem_insufficient_balance_is_409()
    {
        var c = await Demo.LoggedInAsync(_f);
        c.DefaultRequestHeaders.Add("Idempotency-Key", "kapadokya-1");
        var res = await c.PostAsync("/api/v1/buan/rewards/rwd-kapadokya/redeem", null);
        Assert.Equal(HttpStatusCode.Conflict, res.StatusCode);
        Assert.Contains("Yetersiz", (await Json(res))["message"]!.GetValue<string>());
    }

    [Fact]
    public async Task Redeem_is_idempotent_and_debits_once()
    {
        var c = await Demo.LoggedInAsync(_f);
        var before = (await Json(await c.GetAsync("/api/v1/buan/wallet")))["data"]!["balance"]!.GetValue<int>();
        c.DefaultRequestHeaders.Add("Idempotency-Key", "teleferik-once");
        var first = await Json(await c.PostAsync("/api/v1/buan/rewards/rwd-teleferik/redeem", null));
        var second = await Json(await c.PostAsync("/api/v1/buan/rewards/rwd-teleferik/redeem", null));
        var code = first["data"]!["code"]!.GetValue<string>();
        Assert.StartsWith("TLF-", code);
        Assert.Equal(code, second["data"]!["code"]!.GetValue<string>());
        Assert.Equal(before - 8000, first["data"]!["balance"]!.GetValue<int>());
        c.DefaultRequestHeaders.Remove("Idempotency-Key");
        var after = (await Json(await c.GetAsync("/api/v1/buan/wallet")))["data"]!["balance"]!.GetValue<int>();
        Assert.Equal(before - 8000, after);
    }

    [Fact]
    public async Task Daily_spin_second_time_is_409()
    {
        var c = await Demo.LoggedInAsync(_f);
        var status = await Json(await c.GetAsync("/api/v1/buan/daily-spin"));
        Assert.Equal(8, status["data"]!["slices"]!.AsArray().Count);
        var first = await c.PostAsync("/api/v1/buan/daily-spin", null);
        Assert.True(first.IsSuccessStatusCode, await first.Content.ReadAsStringAsync());
        var amount = (await Json(first))["data"]!["amount"]!.GetValue<int>();
        Assert.Contains(amount, new[] { 10, 25, 50, 75, 100, 200 });
        var second = await c.PostAsync("/api/v1/buan/daily-spin", null);
        Assert.Equal(HttpStatusCode.Conflict, second.StatusCode);
        var again = await Json(await c.GetAsync("/api/v1/buan/daily-spin"));
        Assert.False(again["data"]!["available"]!.GetValue<bool>());
    }

    [Fact]
    public async Task Task_complete_goes_to_pending_and_other_types_are_rejected()
    {
        var c = await Demo.LoggedInAsync(_f);
        var res = await c.PostAsJsonAsync("/api/v1/buan/tasks/tsk-volunteer/complete", new { declared = true });
        res.EnsureSuccessStatusCode();
        var json = await Json(res);
        Assert.Equal("pending", json["data"]!["status"]!.GetValue<string>());
        Assert.Null(json["data"]!["awarded"]);
        var steps = await c.PostAsJsonAsync("/api/v1/buan/tasks/tsk-steps/complete", new { declared = true });
        Assert.Equal(HttpStatusCode.Conflict, steps.StatusCode);
        var age = await c.PostAsJsonAsync("/api/v1/buan/tasks/tsk-biko-is/complete", new { declared = true });
        Assert.True(age.IsSuccessStatusCode); // demo 22 yaşında → yaş kilidi yok
    }

    [Fact]
    public async Task Leaderboard_masks_names_and_marks_me()
    {
        var c = await Demo.LoggedInAsync(_f);
        var json = await Json(await c.GetAsync("/api/v1/buan/leaderboard?scope=global"));
        var entries = json["data"]!["entries"]!.AsArray();
        Assert.True(entries.Count >= 20);
        Assert.All(entries, e => Assert.Matches(new Regex(@"^\S+ \S\.$"), e!["name"]!.GetValue<string>()));
        var me = entries.Single(e => e!["isMe"]!.GetValue<bool>());
        Assert.Equal("usr-demo", me!["userId"]!.GetValue<string>());
        Assert.Equal(me["rank"]!.GetValue<int>(), json["data"]!["me"]!["rank"]!.GetValue<int>());
        Assert.Equal("Gümüş", json["data"]!["tierName"]!.GetValue<string>());
        var friends = await Json(await c.GetAsync("/api/v1/buan/leaderboard?scope=friends"));
        Assert.All(friends["data"]!["entries"]!.AsArray(), e => Assert.True(e!["isFriend"]!.GetValue<bool>() || e["isMe"]!.GetValue<bool>()));
    }

    [Fact]
    public async Task Quiz_answer_awards_once()
    {
        var c = await Demo.LoggedInAsync(_f);
        var quiz = await Json(await c.GetAsync("/api/v1/buan/quizzes/active"));
        var id = quiz["data"]!["id"]!.GetValue<string>();
        var first = await Json(await c.PostAsJsonAsync($"/api/v1/buan/quizzes/{id}/answers", new { questionId = "q5", optionId = "c", elapsedMs = 4000 }));
        Assert.True(first["data"]!["correct"]!.GetValue<bool>());
        Assert.Equal(100, first["data"]!["awarded"]!.GetValue<int>());
        var second = await Json(await c.PostAsJsonAsync($"/api/v1/buan/quizzes/{id}/answers", new { questionId = "q5", optionId = "c", elapsedMs = 4000 }));
        Assert.Equal(0, second["data"]!["awarded"]!.GetValue<int>());
        Assert.Equal("c", second["data"]!["correctOptionId"]!.GetValue<string>());
    }

    [Fact]
    public async Task Qr_checkin_validates_rotating_token_and_once_per_day()
    {
        var c = await Demo.LoggedInAsync(_f);
        var bad = await c.PostAsJsonAsync("/api/v1/buan/qr-checkin", new { rotatingToken = "plc-asik-veysel-gm.1.DEADBEEF", geo = (object?)null });
        Assert.Equal(HttpStatusCode.UnprocessableEntity, bad.StatusCode);
        var token = CheckInTokens.Create(BuanSeeder.DemoPlaceId, BuanSeeder.DemoPlaceSecret);
        var ok = await c.PostAsJsonAsync("/api/v1/buan/qr-checkin", new { rotatingToken = token, geo = new { lat = 40.19, lng = 29.06 } });
        Assert.True(ok.IsSuccessStatusCode, await ok.Content.ReadAsStringAsync());
        var json = await Json(ok);
        Assert.Equal(300, json["data"]!["buan"]!.GetValue<int>());
        Assert.Equal("Aşık Veysel Gençlik Merkezi", json["data"]!["placeName"]!.GetValue<string>());
        var twice = await c.PostAsJsonAsync("/api/v1/buan/qr-checkin", new { rotatingToken = CheckInTokens.Create(BuanSeeder.DemoPlaceId, BuanSeeder.DemoPlaceSecret), geo = (object?)null });
        Assert.Equal(HttpStatusCode.Conflict, twice.StatusCode);
    }

    [Fact]
    public async Task Steps_goal_awards_once_and_games_list()
    {
        var c = await Demo.LoggedInAsync(_f);
        var day = DateOnly.FromDateTime(DateTime.UtcNow.AddHours(3)).AddDays(-1).ToString("yyyy-MM-dd");
        var first = await Json(await c.PostAsJsonAsync("/api/v1/buan/steps", new { date = day, steps = 8200 }));
        Assert.Equal(750, first["data"]!["awarded"]!.GetValue<int>());
        var second = await Json(await c.PostAsJsonAsync("/api/v1/buan/steps", new { date = day, steps = 9000 }));
        Assert.Equal(0, second["data"]!["awarded"]!.GetValue<int>());
        Assert.True(second["data"]!["claimed"]!.GetValue<bool>());

        var games = await Json(await c.GetAsync("/api/v1/games"));
        Assert.Equal(3, games["data"]!.AsArray().Count);
        var score = await Json(await c.PostAsJsonAsync("/api/v1/games/game-hafiza/score", new { moves = 24, durationMs = 42000, sessionId = "s-1" }));
        Assert.Equal(80, score["data"]!["awarded"]!.GetValue<int>());
        var types = await Json(await c.GetAsync("/api/v1/photo-reports/types"));
        Assert.Equal(3, types["data"]!.AsArray().Count);
        var mine = await Json(await c.GetAsync("/api/v1/photo-reports/mine"));
        Assert.Equal(3, mine["data"]!.AsArray().Count);
    }
}
