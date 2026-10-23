using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Buan;

public sealed record VideoProgressRequest(int? PositionSec, int? WatchedSec, int? Seconds);
public sealed record VideoCompleteRequest(int? WatchedSec);
public sealed record QuizAnswerRequest(string QuestionId, string? OptionId, int? ElapsedMs);

/// <summary>/buan/videos/*, /buan/quizzes/* — İzle Kazan ve Cevapla Kazan. Puan sunucuda hesaplanır.</summary>
public static class BuanQuizVideoEndpoints
{
    public static void MapBuanQuizVideoEndpoints(this RouteGroupBuilder g)
    {
        g.MapGet("/videos/current", async (AppDb db, CurrentUser me, BuanLedger ledger) =>
        {
            var uid = me.Require();
            var (video, progress, nextAt) = await Current(db, ledger, uid);
            if (video is null) throw ApiException.NotFound("Video");
            var upNext = await db.Videos.Where(v => v.Id != video.Id && v.AvailableAt > DateTime.UtcNow).OrderBy(v => v.AvailableAt).Take(3)
                .Select(v => new { v.Id, v.Title, availableAt = v.AvailableAt }).ToListAsync();
            return Ok.Data(new
            {
                video.Id, video.YoutubeId, video.Title, video.Source, video.DurationSec, video.Reward,
                watchedSec = progress?.WatchedSec ?? 0, completed = progress?.Completed ?? false, completeRatio = 0.9, nextAvailableAt = nextAt, upNext,
            });
        }).RequireMember();

        // Kalp atışı: sunucu izlenen süreyi tutar (ileri sarma sayılmaz: tek seferde en fazla 60 sn artış).
        g.MapPost("/videos/{id}/progress", async (string id, VideoProgressRequest req, AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            var video = await db.Videos.FindAsync(id) ?? throw ApiException.NotFound("Video");
            var p = await db.VideoProgresses.FirstOrDefaultAsync(x => x.UserId == uid && x.VideoId == id);
            if (p is null) { p = new VideoProgress { UserId = uid, VideoId = id }; db.VideoProgresses.Add(p); }
            var reported = req.WatchedSec ?? req.Seconds ?? req.PositionSec ?? 0;
            if (!p.Completed) p.WatchedSec = Math.Min(video.DurationSec, Math.Max(p.WatchedSec, Math.Min(reported, p.WatchedSec + 60)));
            await db.SaveChangesAsync();
            return Ok.Data(new { accepted = true });
        }).RequireMember();

        g.MapPost("/videos/{id}/complete", async (string id, VideoCompleteRequest? req, AppDb db, CurrentUser me, BuanLedger ledger, HttpRequest http) =>
        {
            var uid = me.Require();
            return await BuanIdem.Run(db, http, uid, async () =>
            {
                var video = await db.Videos.FindAsync(id) ?? throw ApiException.NotFound("Video");
                var p = await db.VideoProgresses.FirstOrDefaultAsync(x => x.UserId == uid && x.VideoId == id);
                var cooldown = await ledger.Rule("video.cooldownDays", 2);
                if (p?.Completed == true) return (new { awarded = 0, balance = (await ledger.OpenWallet(uid)).Balance, nextAvailableAt = p.CompletedAt!.Value.AddDays(cooldown) }, "Bu videoyu zaten tamamladın");
                if (p is null || p.WatchedSec < video.DurationSec * 0.9) throw ApiException.Conflict("Video yeterince izlenmedi (en az %90)");
                var (_, _, nextAt) = await Current(db, ledger, uid);
                if (nextAt is { } n && n > DateTime.UtcNow) throw ApiException.Conflict("Yeni video için bekleme süresi dolmadı");
                var balance = await ledger.Credit(uid, video.Reward, "İzle Kazan", $"video:{id}");
                p.Completed = true; p.CompletedAt = DateTime.UtcNow; p.Awarded = video.Reward;
                await db.SaveChangesAsync();
                return (new { awarded = video.Reward, balance, nextAvailableAt = DateTime.UtcNow.AddDays(cooldown) }, "");
            });
        }).RequireMember();

        g.MapGet("/quizzes/active", async (AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            var quiz = await db.Quizzes.FirstOrDefaultAsync(q => q.Active);
            if (quiz is null) return Ok.Data<object?>(null);
            var (used, begun) = await WeeklyUsage(db, uid, quiz.Id);
            var remaining = Math.Max(0, quiz.WeeklyLimit - used);
            var questions = await db.QuizQuestions.Where(q => q.QuizId == quiz.Id).OrderBy(q => q.Order).ToListAsync();
            return Ok.Data<object?>(new
            {
                quiz.Id, quiz.Title, quiz.Reward, quiz.TimeLimitSec, quiz.WeeklyLimit, remainingThisWeek = remaining,
                availableAgainAt = remaining == 0 && !begun ? Tr.NextMondayUtc() : (DateTime?)null,
                questions = questions.Select(q => new { q.Id, q.Text, q.ImageUrl, options = q.Options.Select(o => new { o.Id, o.Label }) }),
            });
        }).RequireMember();

        // Her soru kullanıcı başına 1 kez ödüllendirilir; haftalık quiz sınırı aşılmışsa 409.
        g.MapPost("/quizzes/{id}/answers", async (string id, QuizAnswerRequest req, AppDb db, CurrentUser me, BuanLedger ledger) =>
        {
            var uid = me.Require();
            var quiz = await db.Quizzes.FindAsync(id) ?? throw ApiException.NotFound("Quiz");
            var q = await db.QuizQuestions.FirstOrDefaultAsync(x => x.QuizId == id && x.Id == req.QuestionId) ?? throw ApiException.NotFound("Soru");
            var prev = await db.QuizAnswers.FirstOrDefaultAsync(a => a.UserId == uid && a.QuizId == id && a.QuestionId == q.Id);
            if (prev is not null) return Ok.Data(new { correct = prev.Correct, q.CorrectOptionId, awarded = 0, q.Explanation });
            var (used, begun) = await WeeklyUsage(db, uid, id);
            if (!begun && used >= quiz.WeeklyLimit) throw ApiException.Conflict("Bu hafta quiz hakkın doldu");
            var tooSlow = req.ElapsedMs is { } ms && ms > (quiz.TimeLimitSec + 2) * 1000;
            var correct = !tooSlow && req.OptionId == q.CorrectOptionId;
            var awarded = correct ? quiz.Reward : 0;
            if (awarded > 0) await ledger.Credit(uid, awarded, "Cevapla Kazan", $"quiz:{id}:{q.Id}");
            db.QuizAnswers.Add(new QuizAnswer { UserId = uid, QuizId = id, QuestionId = q.Id, OptionId = req.OptionId, Correct = correct, Awarded = awarded });
            await db.SaveChangesAsync();
            return Ok.Data(new { correct, q.CorrectOptionId, awarded, q.Explanation });
        }).RequireMember();
    }

    /// <summary>Bu hafta cevaplanan farklı quiz sayısı ve bu quiz'e başlanıp başlanmadığı.</summary>
    private static async Task<(int used, bool begun)> WeeklyUsage(AppDb db, string uid, string quizId)
    {
        var from = Tr.StartOfDayUtc(Tr.WeekStart(Tr.Today));
        var ids = await db.QuizAnswers.Where(a => a.UserId == uid && a.CreatedAt >= from).Select(a => a.QuizId).Distinct().ToListAsync();
        return (ids.Count, ids.Contains(quizId));
    }

    /// <summary>Sıradaki video: tamamlanmamış ve yayında olan ilk video; son tamamlamadan itibaren bekleme süresi.</summary>
    private static async Task<(Video? video, VideoProgress? progress, DateTime? nextAvailableAt)> Current(AppDb db, BuanLedger ledger, string uid)
    {
        var cooldown = await ledger.Rule("video.cooldownDays", 2);
        var done = await db.VideoProgresses.Where(p => p.UserId == uid && p.Completed).ToListAsync();
        var lastDone = done.Count == 0 ? (DateTime?)null : done.Max(p => p.CompletedAt);
        var nextAt = lastDone is { } l && l.AddDays(cooldown) > DateTime.UtcNow ? l.AddDays(cooldown) : (DateTime?)null;
        var doneIds = done.Select(p => p.VideoId).ToList();
        var video = await db.Videos.Where(v => v.AvailableAt <= DateTime.UtcNow && !doneIds.Contains(v.Id)).OrderBy(v => v.Order).FirstOrDefaultAsync()
                    ?? await db.Videos.OrderByDescending(v => v.Order).FirstOrDefaultAsync();
        var progress = video is null ? null : await db.VideoProgresses.FirstOrDefaultAsync(p => p.UserId == uid && p.VideoId == video.Id);
        return (video, progress, nextAt);
    }
}
