using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Buan;

public sealed record TaskCompleteRequest(bool? Declared);
public sealed record GeoDto(double Lat, double Lng);
public sealed record QrCheckInRequest(string RotatingToken, GeoDto? Geo);
public sealed record StepsRequest(string? Date, int Steps);

/// <summary>/buan/tasks, /tasks/{id}/complete, /daily-spin, /qr-checkin, /steps</summary>
public static class BuanTaskEndpoints
{
    public static void MapBuanTaskEndpoints(this RouteGroupBuilder g)
    {
        g.MapGet("/tasks", async (AppDb db, CurrentUser me, BuanLedger ledger) =>
        {
            var uid = me.Require();
            var user = await db.Users.FindAsync(uid) ?? throw ApiException.Unauthorized();
            var age = user.AgeOn(Tr.Today);
            var defs = await db.BuanTasks.OrderBy(t => t.Order).ToListAsync();
            var groups = await db.BuanTaskGroups.OrderBy(x => x.Order).ToListAsync();
            var completions = await db.TaskCompletions.Where(c => c.UserId == uid).ToListAsync();
            var ctx = await UserProgress(db, ledger, uid);
            return Ok.Data(new
            {
                groups = groups.Select(gr => new
                {
                    gr.Id, gr.Title, gr.Note,
                    tasks = defs.Where(t => t.GroupId == gr.Id).Select(t => TaskView(t, age, completions.Where(c => c.TaskId == t.Id).ToList(), ctx)),
                }),
            });
        }).RequireMember();

        // Beyan/başvuru görevleri (takip, gönüllü, BİKO, fikir): panel onayına düşer. Diğer tipler kendi akışından tamamlanır.
        g.MapPost("/tasks/{id}/complete", async (string id, TaskCompleteRequest? req, AppDb db, CurrentUser me, HttpRequest http) =>
        {
            var uid = me.Require();
            var def = await db.BuanTasks.FindAsync(id) ?? throw ApiException.NotFound("Görev");
            var user = await db.Users.FindAsync(uid) ?? throw ApiException.Unauthorized();
            if (def.MinAge is { } min && user.AgeOn(Tr.Today) < min) throw ApiException.Forbidden($"Bu görev {min} yaş ve üzeri için");
            if (!def.NeedsApproval) throw ApiException.Conflict("Bu görev kendi akışından tamamlanır");
            return await BuanIdem.Run(db, http, uid, async () =>
            {
                var mine = await db.TaskCompletions.Where(c => c.UserId == uid && c.TaskId == id).ToListAsync();
                if (mine.Any(c => c.Status == "pending")) return (new { status = "pending", awarded = (int?)null }, "Beyanın zaten inceleniyor.");
                var (status, _) = Status(def, mine);
                if (status is "done" or "locked") throw ApiException.Conflict(status == "done" ? "Bu görevi zaten tamamladın" : "Bu görev için bekleme süresi dolmadı");
                db.TaskCompletions.Add(new TaskCompletion { UserId = uid, TaskId = id, Status = "pending", Declared = req?.Declared ?? true });
                await db.SaveChangesAsync();
                return (new { status = "pending", awarded = (int?)null }, "Beyanın alındı; panel onayından sonra BUAN yüklenecek.");
            });
        }).RequireMember();

        g.MapGet("/daily-spin", async (AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            var last = await db.SpinRecords.Where(s => s.UserId == uid).OrderByDescending(s => s.Date).FirstOrDefaultAsync();
            var spunToday = last?.Date == Tr.Today;
            return Ok.Data(new
            {
                available = !spunToday,
                nextSpinAt = spunToday ? Tr.NextMidnightUtc() : (DateTime?)null,
                lastAmount = last?.Amount,
                slices = await db.SpinSlices.OrderBy(s => s.Index).Select(s => new { s.Id, s.Amount }).ToListAsync(),
            });
        }).RequireMember();

        // Dilimi sunucu seçer (ağırlıklı rastgele); günde 1 → 409.
        g.MapPost("/daily-spin", async (AppDb db, CurrentUser me, BuanLedger ledger, HttpRequest http) =>
        {
            var uid = me.Require();
            return await BuanIdem.Run(db, http, uid, async () =>
            {
                var today = Tr.Today;
                if (await db.SpinRecords.AnyAsync(s => s.UserId == uid && s.Date == today)) throw ApiException.Conflict("Bugün çarkı zaten çevirdin");
                var slices = await db.SpinSlices.OrderBy(s => s.Index).ToListAsync();
                if (slices.Count == 0) throw ApiException.NotFound("Çark");
                var pick = Random.Shared.Next(slices.Sum(s => s.Weight));
                var chosen = slices.First(s => (pick -= s.Weight) < 0);
                var balance = await ledger.Credit(uid, chosen.Amount, "Günlük Şans", $"spin:{today:yyyy-MM-dd}");
                db.SpinRecords.Add(new SpinRecord { UserId = uid, Date = today, SliceIndex = chosen.Index, Amount = chosen.Amount });
                await db.SaveChangesAsync();
                return (new { sliceIndex = chosen.Index, chosen.Amount, balance, nextSpinAt = Tr.NextMidnightUtc() }, "");
            });
        }).RequireMember();

        // Dönen QR: HMAC(placeId, 30 sn pencere). Her yerde günde 1 check-in.
        g.MapPost("/qr-checkin", async (QrCheckInRequest req, AppDb db, CurrentUser me, BuanLedger ledger, HttpRequest http) =>
        {
            var uid = me.Require();
            return await BuanIdem.Run(db, http, uid, async () =>
            {
                var places = await db.CheckInPlaces.ToDictionaryAsync(p => p.Id);
                var (placeId, valid) = CheckInTokens.Parse(req.RotatingToken ?? "", id => places.GetValueOrDefault(id)?.Secret);
                if (!valid) throw ApiException.Validation("QR kodu geçersiz ya da süresi dolmuş", new FieldError("rotatingToken", "invalid"));
                var place = places[placeId];
                var today = Tr.Today;
                if (await db.CheckIns.AnyAsync(c => c.UserId == uid && c.PlaceId == placeId && c.Date == today)) throw ApiException.Conflict("Bugün bu noktada zaten check-in yaptın");
                db.CheckIns.Add(new CheckInRecord { UserId = uid, PlaceId = placeId, Date = today });
                await ledger.Credit(uid, place.Buan, $"QR check-in · {place.ShortName}", $"checkin:{placeId}:{today:yyyy-MM-dd}");
                await db.SaveChangesAsync();
                var visited = await db.CheckIns.Where(c => c.UserId == uid).Select(c => c.PlaceId).Distinct().ToListAsync();
                var centers = visited.Count(id => places.TryGetValue(id, out var p) && p.Kind == "center");
                var target = await ledger.Rule("badge.centersTarget", 10);
                var hint = centers < target ? $"“Gençlik Merkezi Fatihi” rozetine {target - centers} merkez kaldı." : null;
                return (new { placeId, placeName = place.Name, headline = $"{place.Name}’ne check-in yaptın!", buan = place.Buan, badgeHint = hint }, "Check-in tamam");
            });
        }).RequireMember();

        g.MapGet("/steps", async (AppDb db, CurrentUser me, BuanLedger ledger) => Ok.Data(await StepsView(db, ledger, me.Require(), Tr.Today, 0))).RequireMember();

        // Adım bildirimi: günlük üst sınır uygulanır; hedefe ulaşınca gün başına 1 ödül.
        g.MapPost("/steps", async (StepsRequest req, AppDb db, CurrentUser me, BuanLedger ledger) =>
        {
            var uid = me.Require();
            var date = req.Date is { } d && DateOnly.TryParse(d, out var p) ? p : Tr.Today;
            if (date > Tr.Today || date < Tr.Today.AddDays(-7)) throw ApiException.Validation("Tarih son 7 gün içinde olmalı", new FieldError("date", "invalid"));
            if (req.Steps < 0) throw ApiException.Validation("Adım sayısı geçersiz", new FieldError("steps", "invalid"));
            var cap = await ledger.Rule("steps.dailyCap", 30000);
            var goal = await ledger.Rule("steps.goal", 8000);
            var def = await db.BuanTasks.FirstOrDefaultAsync(t => t.Type == "steps");
            var row = await db.StepDays.FirstOrDefaultAsync(s => s.UserId == uid && s.Date == date);
            if (row is null) { row = new StepDay { UserId = uid, Date = date }; db.StepDays.Add(row); }
            row.Steps = Math.Min(cap, Math.Max(row.Steps, req.Steps));
            var awarded = 0;
            if (!row.Claimed && row.Steps >= goal && def is not null)
            {
                await ledger.Credit(uid, def.Points, def.Title, $"steps:{date:yyyy-MM-dd}");
                row.Claimed = true; awarded = def.Points;
            }
            await db.SaveChangesAsync();
            return Ok.Data(await StepsView(db, ledger, uid, date, awarded));
        }).RequireMember();
    }

    private static async Task<object> StepsView(AppDb db, BuanLedger ledger, string uid, DateOnly date, int awarded)
    {
        var def = await db.BuanTasks.FirstOrDefaultAsync(t => t.Type == "steps");
        var from = date.AddDays(-6);
        var days = await db.StepDays.Where(s => s.UserId == uid && s.Date >= from && s.Date <= date).OrderBy(s => s.Date).ToListAsync();
        var today = days.FirstOrDefault(s => s.Date == date);
        return new
        {
            date = date.ToString("yyyy-MM-dd"), goal = await ledger.Rule("steps.goal", 8000), reward = def?.Points ?? 750,
            steps = today?.Steps ?? 0, claimed = today?.Claimed ?? false, weeklyTargetDays = await ledger.Rule("steps.weeklyTargetDays", 6), awarded,
            week = days.Where(s => s.Date < date).Select(s => new { date = s.Date.ToString("yyyy-MM-dd"), s.Steps }),
        };
    }

    /// <summary>Görev başına kullanıcı ilerlemesi (adım, quiz, video) — liste görünümü için.</summary>
    public sealed record ProgressCtx(int StepsToday, int StepsGoal, int QuizUsed, int QuizLimit, double VideoRatio);

    private static async Task<ProgressCtx> UserProgress(AppDb db, BuanLedger ledger, string uid)
    {
        var today = Tr.Today;
        var weekFrom = Tr.StartOfDayUtc(Tr.WeekStart(today));
        var steps = await db.StepDays.Where(s => s.UserId == uid && s.Date == today).Select(s => s.Steps).FirstOrDefaultAsync();
        var quizUsed = await db.QuizAnswers.Where(a => a.UserId == uid && a.CreatedAt >= weekFrom).Select(a => a.QuizId).Distinct().CountAsync();
        var quizLimit = await db.Quizzes.Where(q => q.Active).Select(q => q.WeeklyLimit).FirstOrDefaultAsync();
        var vp = await (from p in db.VideoProgresses join v in db.Videos on p.VideoId equals v.Id where p.UserId == uid && !p.Completed select new { p.WatchedSec, v.DurationSec }).FirstOrDefaultAsync();
        return new(steps, await ledger.Rule("steps.goal", 8000), quizUsed, quizLimit == 0 ? 2 : quizLimit, vp is null || vp.DurationSec == 0 ? 0 : vp.WatchedSec / (double)vp.DurationSec);
    }

    /// <summary>available | pending | done | locked(age|limit) — tanım + kullanıcının tamamlamaları.</summary>
    public static (string status, DateTime? availableAt) Status(BuanTaskDef def, List<TaskCompletion> mine)
    {
        if (mine.Any(c => c.Status == "pending")) return ("pending", null);
        var approved = mine.Where(c => c.Status == "approved").OrderByDescending(c => c.CreatedAt).ToList();
        if (def.LimitPerPeriod == 0 || approved.Count == 0) return ("available", null);
        if (def.PeriodDays == 0) return approved.Count >= def.LimitPerPeriod ? ("done", null) : ("available", null);
        var windowStart = DateTime.UtcNow.AddDays(-def.PeriodDays);
        if (def.PeriodDays == 7) windowStart = Tr.StartOfDayUtc(Tr.WeekStart(Tr.Today));
        else if (def.PeriodDays == 1) windowStart = Tr.StartOfDayUtc(Tr.Today);
        var inWindow = approved.Where(c => c.CreatedAt >= windowStart).ToList();
        if (inWindow.Count < def.LimitPerPeriod) return ("available", null);
        var availableAt = def.PeriodDays switch
        {
            1 => Tr.NextMidnightUtc(), 7 => Tr.NextMondayUtc(),
            _ => Tr.StartOfDayUtc(Tr.ToLocalDate(inWindow.Min(c => c.CreatedAt)).AddDays(def.PeriodDays)),
        };
        return ("locked", availableAt);
    }

    private static object TaskView(BuanTaskDef t, int age, List<TaskCompletion> mine, ProgressCtx ctx)
    {
        string status; string? lockKind = null; string? lockLabel = null; DateTime? availableAt = null;
        if (t.MinAge is { } min && age < min) { status = "locked"; lockKind = "age"; lockLabel = $"{min} yaş ve üzeri"; }
        else if (t.MaxAge is { } max && age > max) { status = "locked"; lockKind = "age"; lockLabel = $"{max} yaş ve altı"; }
        else { (status, availableAt) = Status(t, mine); if (status == "locked") lockKind = "limit"; }
        double? progress = t.Type switch
        {
            "steps" => Math.Round(Math.Min(1, ctx.StepsToday / (double)ctx.StepsGoal), 2),
            "quiz" => Math.Round(Math.Min(1, ctx.QuizUsed / (double)ctx.QuizLimit), 2),
            "watch" when ctx.VideoRatio > 0 => Math.Round(ctx.VideoRatio, 2),
            _ => null,
        };
        var subtitle = t.Type == "steps" ? $"{ctx.StepsGoal:N0} adım hedefi · {ctx.StepsToday:N0} adım".Replace(',', '.') : t.Subtitle;
        return new
        {
            t.Id, t.Type, t.Title, subtitle, t.Points, t.PointsMax, status, @lock = lockKind ?? "none", lockLabel, availableAt,
            t.MinAge, t.MaxAge, progress, t.Tile, t.Frequency, t.Rules, t.Steps,
        };
    }
}
