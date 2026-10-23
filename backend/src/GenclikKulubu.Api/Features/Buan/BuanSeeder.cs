using System.Text.Json.Nodes;
using GenclikKulubu.Api.Data;

namespace GenclikKulubu.Api.Features.Buan;

/// <summary>assets/mock/buan.*.json, games*.json, photo-reports*.json → tablolar. Demo kullanıcı: usr-demo.</summary>
public sealed class BuanSeeder : IDomainSeeder
{
    public const string Demo = "usr-demo";
    public const string DemoPlaceId = "plc-asik-veysel-gm";
    public const string DemoPlaceSecret = "dev-place-secret-asik-veysel";

    private static string S(JsonNode? n, string k, string d = "") => n?[k]?.GetValue<string>() ?? d;
    private static int I(JsonNode? n, string k, int d = 0) => n?[k]?.GetValue<int>() ?? d;
    private static int? In(JsonNode? n, string k) => n?[k] is { } v ? v.GetValue<int>() : null;
    private static bool B(JsonNode? n, string k, bool d = false) => n?[k]?.GetValue<bool>() ?? d;
    private static List<string> L(JsonNode? n, string k) => n?[k] is JsonArray a ? a.Select(x => x!.GetValue<string>()).ToList() : [];
    /// <summary>Mock'taki saat dilimsiz tarihler TR yerel saatidir.</summary>
    private static DateTime D(JsonNode? n, string k, DateTime? d = null)
    {
        var s = n?[k]?.GetValue<string>();
        if (s is null) return d ?? DateTime.UtcNow;
        var dto = DateTimeOffset.TryParse(s, null, System.Globalization.DateTimeStyles.AssumeUniversal, out var p) ? p : DateTimeOffset.UtcNow;
        return s.Contains('+') || s.EndsWith('Z') ? dto.UtcDateTime : DateTime.SpecifyKind(dto.DateTime - Tr.Offset, DateTimeKind.Utc);
    }

    public Task SeedAsync(AppDb db, MockReader mock)
    {
        var today = Tr.Today;
        var weekStart = Tr.WeekStart(today);
        db.BuanRules.AddRange(new[]
        {
            ("streak.bonusDay", "10"), ("streak.bonusAmount", "500"),
            ("referral.inviterReward", "2000"), ("referral.inviteeReward", "500"), ("referral.weeklyLimit", "1"),
            ("referral.linkBase", "https://genclik.bursa.bel.tr/davet/"),
            ("steps.goal", "8000"), ("steps.weeklyTargetDays", "6"), ("steps.dailyCap", "30000"),
            ("league.tierName", "Gümüş"), ("league.promoteTo", "Altın"), ("league.relegateTo", "Bronz"),
            ("league.promoteCount", "10"), ("league.relegateCount", "3"),
            ("levels", "Çaylak:0,Gezgin:5000,Kâşif:12000,Efsane:32000,Bursa Elçisi:60000"),
            ("video.cooldownDays", "2"), ("badge.centersTarget", "10"),
        }.Select(x => new BuanRule { Key = x.Item1, Value = x.Item2 }));

        var w = mock.Data("buan.wallet.json");
        db.Wallets.Add(new Wallet { UserId = Demo, Balance = I(w, "balance", 12450), Pending = I(w, "pending", 2000), LifetimeEarned = 24450 });
        foreach (var t in mock.Items("buan.transactions.json"))
        {
            var amt = I(t, "amount");
            db.BuanTransactions.Add(new BuanTransaction { Id = S(t, "id"), UserId = Demo, Title = S(t, "title"), Amount = amt, Kind = amt < 0 ? "spend" : "earn", CreatedAt = D(t, "createdAt") });
        }
        for (var i = 6; i >= 0; i--) db.StreakDays.Add(new StreakDay { UserId = Demo, Date = today.AddDays(-i) });

        SeedTasks(db, mock);
        SeedMarket(db, mock);
        SeedSocial(db, mock, weekStart);
        SeedTaskFlows(db, mock, today);
        SeedGamesAndReports(db, mock, today);
        return Task.CompletedTask;
    }

    private static void SeedTasks(AppDb db, MockReader mock)
    {
        var go = 0;
        foreach (var g in (mock.Data("buan.tasks.json")?["groups"] as JsonArray)?.OfType<JsonObject>() ?? [])
        {
            db.BuanTaskGroups.Add(new BuanTaskGroupDef { Id = S(g, "id"), Title = S(g, "title"), Note = S(g, "note"), Order = go++ });
            var to = 0;
            foreach (var t in (g["tasks"] as JsonArray)?.OfType<JsonObject>() ?? [])
            {
                var freq = t["frequency"]?.GetValue<string>();
                var (period, limit) = freq switch
                {
                    "Günde 1" => (1, 1), "2 günde 1" => (2, 1), "Haftada 2" => (7, 2), "Haftada 1" => (7, 1),
                    "1 kez" => (0, 1), "12 haftada 1" => (84, 1), _ => (0, 0),
                };
                var type = S(t, "type");
                db.BuanTasks.Add(new BuanTaskDef
                {
                    Id = S(t, "id"), GroupId = S(g, "id"), Type = type, Title = S(t, "title"), Subtitle = S(t, "subtitle"),
                    Points = I(t, "points"), PointsMax = In(t, "pointsMax"), Tile = In(t, "tile"), Frequency = freq,
                    PeriodDays = period, LimitPerPeriod = limit, MinAge = In(t, "minAge"), MaxAge = In(t, "maxAge"),
                    Rules = L(t, "rules"), Steps = L(t, "steps"), Order = to++,
                    NeedsApproval = type is "follow" or "volunteer" or "biko" or "idea" or "invite",
                });
                // Demo kullanıcının mock'taki durumu: pending / done / locked(limit)
                switch (S(t, "status"))
                {
                    case "pending": db.TaskCompletions.Add(new TaskCompletion { UserId = Demo, TaskId = S(t, "id"), Status = "pending", Declared = true, CreatedAt = DateTime.UtcNow.AddDays(-2) }); break;
                    case "done": db.TaskCompletions.Add(new TaskCompletion { UserId = Demo, TaskId = S(t, "id"), Status = "approved", Awarded = I(t, "points"), CreatedAt = DateTime.UtcNow.AddDays(-20), ApprovedAt = DateTime.UtcNow.AddDays(-18) }); break;
                    case "locked":
                        var at = D(t, "availableAt").AddDays(-period);
                        db.TaskCompletions.Add(new TaskCompletion { UserId = Demo, TaskId = S(t, "id"), Status = "approved", Awarded = I(t, "points"), CreatedAt = at, ApprovedAt = at });
                        break;
                }
            }
        }
    }

    private static void SeedMarket(AppDb db, MockReader mock)
    {
        var m = mock.Data("buan.rewards.json");
        var co = 0;
        foreach (var c in (m?["categories"] as JsonArray)?.OfType<JsonObject>() ?? [])
            db.RewardCategories.Add(new RewardCategory { Id = S(c, "id"), Label = S(c, "label"), Order = co++ });
        var ro = 0;
        foreach (var r in (m?["items"] as JsonArray)?.OfType<JsonObject>() ?? [])
        {
            var id = S(r, "id");
            var days = r["rules"]?.AsArray().Select(x => x!.GetValue<string>()).Select(x => System.Text.RegularExpressions.Regex.Match(x, @"(\d+) gün")).FirstOrDefault(x => x.Success);
            db.Rewards.Add(new Reward
            {
                Id = id, CategoryId = S(r, "categoryId"), Title = S(r, "title"), Description = S(r, "description"), Price = I(r, "price"),
                Tile = I(r, "tile", 1), Icon = S(r, "icon", "gift"), Rules = L(r, "rules"), RedeemInfo = r["redeemInfo"]?.GetValue<string>(),
                Stock = In(r, "stock"), PerPersonLimit = In(r, "perPersonLimit"), PerPersonPeriod = S(r, "perPersonPeriod", "total"),
                FirstN = In(r, "firstN"), FirstNLeft = In(r, "firstNLeft"), Tag = r["tag"]?.GetValue<string>(), Featured = B(r, "featured"),
                LimitNote = r["limitNote"]?.GetValue<string>(), CodePrefix = id == "rwd-teleferik" ? "TLF" : "BUAN",
                ValidDays = days is { Success: true } ? int.Parse(days.Groups[1].Value) : 30, Order = ro++,
            });
        }
    }

    private static void SeedSocial(AppDb db, MockReader mock, DateOnly weekStart)
    {
        var lb = mock.Data("buan.leaderboard.json");
        var doo = 0;
        foreach (var d in (lb?["districts"] as JsonArray)?.OfType<JsonObject>() ?? [])
            db.Districts.Add(new District { Id = S(d, "id"), Name = S(d, "name"), Order = doo++ });
        foreach (var e in (lb?["entries"] as JsonArray)?.OfType<JsonObject>() ?? [])
            db.LeaderboardEntries.Add(new LeaderboardEntry { WeekStart = weekStart, UserId = S(e, "userId"), Name = S(e, "name"), Initials = S(e, "initials"), Points = I(e, "points"), IsFriend = B(e, "isFriend"), DistrictId = e["districtId"]?.GetValue<string>() });
        var extra = new[] { ("usr-016", "Yusuf K.", "YK", 2740, "dst-yildirim"), ("usr-017", "Melis A.", "MA", 2610, "dst-nilufer"), ("usr-018", "Berk T.", "BT", 2480, "dst-gemlik"), ("usr-019", "Derya S.", "DS", 2300, "dst-mudanya"), ("usr-020", "Umut E.", "UE", 2150, "dst-inegol") };
        foreach (var (id, name, ini, pts, dst) in extra)
            db.LeaderboardEntries.Add(new LeaderboardEntry { WeekStart = weekStart, UserId = id, Name = name, Initials = ini, Points = pts, DistrictId = dst });

        var bo = 0;
        foreach (var b in mock.Items("buan.badges.json"))
        {
            var id = S(b, "id");
            db.Badges.Add(new Badge { Id = id, Title = S(b, "title"), Icon = S(b, "icon", "star"), Tile = I(b, "tile", 1), Description = S(b, "description"), Condition = S(b, "condition"), Order = bo++ });
            if (B(b, "earned")) db.UserBadges.Add(new UserBadge { UserId = Demo, BadgeId = id, EarnedAt = b["earnedAt"] is null ? DateTime.UtcNow.AddDays(-30) : D(b, "earnedAt") });
            else if (S(b, "condition").Contains('/') || S(b, "condition").Contains("kaldı")) db.UserBadges.Add(new UserBadge { UserId = Demo, BadgeId = id, Progress = S(b, "condition") });
        }

        var rf = mock.Data("buan.referral.json");
        var rewardedAt = Tr.StartOfDayUtc(weekStart).AddHours(10);
        foreach (var i in (rf?["invitees"] as JsonArray)?.OfType<JsonObject>() ?? [])
            db.Invitees.Add(new Invitee { Id = S(i, "id"), InviterUserId = Demo, Name = S(i, "name"), Initials = S(i, "initials"), Status = S(i, "status", "pending"), Reward = I(i, "reward"), RewardedAt = S(i, "status") == "rewarded" ? rewardedAt : null, CreatedAt = rewardedAt.AddDays(-3) });
    }

    private static void SeedTaskFlows(AppDb db, MockReader mock, DateOnly today)
    {
        var idx = 0;
        foreach (var s in (mock.Data("buan.daily-spin.json")?["slices"] as JsonArray)?.OfType<JsonObject>() ?? [])
        {
            var amt = I(s, "amount");
            db.SpinSlices.Add(new SpinSliceDef { Id = S(s, "id"), Index = idx++, Amount = amt, Weight = amt switch { <= 10 => 30, <= 25 => 25, <= 50 => 20, <= 75 => 12, <= 100 => 8, _ => 5 } });
        }

        db.CheckInPlaces.AddRange(
            new CheckInPlace { Id = DemoPlaceId, Name = "Aşık Veysel Gençlik Merkezi", ShortName = "Aşık Veysel GM", Kind = "center", Secret = DemoPlaceSecret, Buan = 300 },
            new CheckInPlace { Id = "plc-nilufer-gm", Name = "Nilüfer Gençlik Merkezi", ShortName = "Nilüfer GM", Kind = "center", Secret = "dev-place-secret-nilufer", Buan = 300 },
            new CheckInPlace { Id = "plc-kiraathane-tophane", Name = "Tophane Millet Kıraathanesi", ShortName = "Tophane Kıraathane", Kind = "library", Secret = "dev-place-secret-tophane", Buan = 200 });

        var st = mock.Data("buan.steps.json");
        var week = (st?["week"] as JsonArray)?.OfType<JsonObject>().Select(x => I(x, "steps")).ToList() ?? [];
        for (var i = 0; i < week.Count; i++)
            db.StepDays.Add(new StepDay { UserId = Demo, Date = today.AddDays(i - week.Count), Steps = week[i], Claimed = week[i] >= 8000 });
        db.StepDays.Add(new StepDay { UserId = Demo, Date = today, Steps = I(st, "steps", 6240), Claimed = false });

        var v = mock.Data("buan.videos.current.json");
        db.Videos.Add(new Video { Id = S(v, "id"), YoutubeId = S(v, "youtubeId"), Title = S(v, "title"), Source = S(v, "source"), DurationSec = I(v, "durationSec", 120), Reward = I(v, "reward", 1000), AvailableAt = DateTime.UtcNow.AddDays(-1), Order = 0 });
        var uo = 1;
        foreach (var u in (v?["upNext"] as JsonArray)?.OfType<JsonObject>() ?? [])
            db.Videos.Add(new Video { Id = S(u, "id"), YoutubeId = "aqz-KE-bpKQ", Title = S(u, "title"), Source = "Belediye videosu", DurationSec = 120, Reward = 1000, AvailableAt = Tr.NextMidnightUtc().AddDays(1).AddHours(10), Order = uo++ });

        var q = mock.Data("buan.quizzes.active.json");
        db.Quizzes.Add(new Quiz { Id = S(q, "id"), Title = S(q, "title"), Reward = I(q, "reward", 100), TimeLimitSec = I(q, "timeLimitSec", 15), WeeklyLimit = I(q, "weeklyLimit", 2), Active = true });
        var correct = new Dictionary<string, string> { ["q1"] = "c", ["q2"] = "c", ["q3"] = "c", ["q4"] = "c", ["q5"] = "c" };
        var qo = 0;
        foreach (var qq in (q?["questions"] as JsonArray)?.OfType<JsonObject>() ?? [])
            db.QuizQuestions.Add(new QuizQuestion
            {
                Id = S(qq, "id"), QuizId = S(q, "id"), Text = S(qq, "text"), Order = qo++, CorrectOptionId = correct.GetValueOrDefault(S(qq, "id"), "c"),
                Options = (qq["options"] as JsonArray)?.OfType<JsonObject>().Select(o => new QuizOptionDef { Id = S(o, "id"), Label = S(o, "label") }).ToList() ?? [],
            });
    }

    private static void SeedGamesAndReports(AppDb db, MockReader mock, DateOnly today)
    {
        var go = 0;
        foreach (var g in mock.Items("games.json"))
        {
            db.Games.Add(new Game { Id = S(g, "id"), Title = S(g, "title"), Description = S(g, "description"), Kind = S(g, "kind", "other"), Reward = I(g, "reward"), PlaysPerDay = In(g, "playsPerDay"), Order = go++ });
            var used = (In(g, "playsPerDay") ?? 0) - I(g, "playsLeft");
            for (var i = 0; i < used; i++)
                db.GamePlays.Add(new GamePlay { UserId = Demo, GameId = S(g, "id"), SessionId = $"seed-{S(g, "id")}-{i}", Moves = 10, DurationMs = 60000, Awarded = I(g, "reward"), CreatedAt = Tr.StartOfDayUtc(today).AddHours(8 + i) });
        }
        var t = mock.Data("games.tournament.current.json");
        db.Tournaments.Add(new Tournament { Id = S(t, "id"), Title = S(t, "title"), GameId = S(t, "gameId"), TotalPrize = I(t, "totalPrize"), WinnerCount = I(t, "winnerCount", 10), EndsAt = Tr.EndOfDayUtc(Tr.WeekStart(today).AddDays(6)), Participants = I(t, "participants") });
        db.TournamentEntries.Add(new TournamentEntry { TournamentId = S(t, "id"), UserId = Demo, Score = 1240, Rank = In(t, "rank") });

        var po = 0;
        foreach (var p in mock.Items("photo-reports.types.json"))
            db.PhotoReportTypes.Add(new PhotoReportType
            {
                Id = S(p, "id"), Label = S(p, "label"), Reward = I(p, "reward"), RequiresPhoto = B(p, "requiresPhoto", true), Order = po++,
                Categories = (p["categories"] as JsonArray)?.OfType<JsonObject>().Select(c => new ReportCategoryDef { Id = S(c, "id"), Label = S(c, "label") }).ToList() ?? [],
            });
        foreach (var r in mock.Items("photo-reports.mine.json"))
            db.PhotoReports.Add(new PhotoReport
            {
                Id = S(r, "id"), UserId = Demo, TypeLabel = S(r, "typeLabel"), TypeId = S(r, "typeLabel") == "Sorun" ? "issue" : "beauty", Title = S(r, "title"),
                Status = S(r, "status", "pending"), StatusNote = r["statusNote"]?.GetValue<string>(), Reward = I(r, "reward"), CreatedAt = D(r, "createdAt"),
            });
    }
}
