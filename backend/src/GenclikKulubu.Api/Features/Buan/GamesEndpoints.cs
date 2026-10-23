using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Buan;

public sealed record GameScoreRequest(int Moves, int DurationMs, string? SessionId);

/// <summary>/games, /games/tournament/current, /games/{id}/score — oyun yalnız ham ilerlemeyi bildirir; BUAN sunucuda.</summary>
public static class GamesEndpoints
{
    public static void MapGamesEndpoints(this RouteGroupBuilder api)
    {
        var g = api.MapGroup("/games").WithTags("Games");

        g.MapGet("", async (AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            var from = Tr.StartOfDayUtc(Tr.Today);
            var today = await db.GamePlays.Where(p => p.UserId == uid && p.CreatedAt >= from).GroupBy(p => p.GameId).Select(x => new { GameId = x.Key, Count = x.Count() }).ToDictionaryAsync(x => x.GameId, x => x.Count);
            var games = await db.Games.OrderBy(x => x.Order).ToListAsync();
            return Ok.Data(games.Select(x => new { x.Id, x.Title, x.Description, x.Kind, x.Reward, x.PlaysPerDay, playsLeft = PlaysLeft(x, today.GetValueOrDefault(x.Id)) }));
        }).RequireMember();

        g.MapGet("/tournament/current", async (AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            var t = await db.Tournaments.Where(x => x.EndsAt > DateTime.UtcNow).OrderBy(x => x.EndsAt).FirstOrDefaultAsync();
            if (t is null) return Ok.Data<object?>(null);
            var entry = await db.TournamentEntries.FirstOrDefaultAsync(e => e.TournamentId == t.Id && e.UserId == uid);
            return Ok.Data<object?>(new { t.Id, t.Title, t.GameId, t.TotalPrize, t.WinnerCount, t.EndsAt, rank = entry?.Rank, t.Participants });
        }).RequireMember();

        // Idempotency-Key = sessionId. Günlük hak bitince oyun kaydedilir ama ödül verilmez.
        g.MapPost("/{id}/score", async (string id, GameScoreRequest req, AppDb db, CurrentUser me, BuanLedger ledger, HttpRequest http) =>
        {
            var uid = me.Require();
            var game = await db.Games.FindAsync(id) ?? throw ApiException.NotFound("Oyun");
            if (req.Moves <= 0 || req.DurationMs < 1000) throw ApiException.Validation("Geçersiz oyun sonucu", new FieldError("moves", "invalid"));
            var session = req.SessionId ?? http.Headers["Idempotency-Key"].FirstOrDefault() ?? Guid.NewGuid().ToString("N");
            return await BuanIdem.Run(db, http, uid, async () =>
            {
                var prev = await db.GamePlays.FirstOrDefaultAsync(p => p.UserId == uid && p.GameId == id && p.SessionId == session);
                if (prev is not null) return (new { awarded = prev.Awarded, rank = await Rank(db, uid, id) }, "");
                var from = Tr.StartOfDayUtc(Tr.Today);
                var playedToday = await db.GamePlays.CountAsync(p => p.UserId == uid && p.GameId == id && p.CreatedAt >= from);
                var awarded = PlaysLeft(game, playedToday) > 0 ? game.Reward : 0;
                if (awarded > 0) await ledger.Credit(uid, awarded, game.Title, $"game:{id}:{session}");
                db.GamePlays.Add(new GamePlay { UserId = uid, GameId = id, SessionId = session, Moves = req.Moves, DurationMs = req.DurationMs, Awarded = awarded });
                // Turnuva puanı: hız/hamle temelli basit skor. TODO(varsayım): sıralama panel/zamanlanmış iş ile güncellenir.
                var t = await db.Tournaments.FirstOrDefaultAsync(x => x.GameId == id && x.EndsAt > DateTime.UtcNow);
                if (t is not null)
                {
                    var e = await db.TournamentEntries.FirstOrDefaultAsync(x => x.TournamentId == t.Id && x.UserId == uid);
                    if (e is null) { e = new TournamentEntry { TournamentId = t.Id, UserId = uid }; db.TournamentEntries.Add(e); t.Participants++; }
                    e.Score += Math.Max(1, 100000 / Math.Max(1, req.DurationMs / 1000) / Math.Max(1, req.Moves));
                }
                await db.SaveChangesAsync();
                return (new { awarded, rank = await Rank(db, uid, id) }, "");
            });
        }).RequireMember();
    }

    /// <summary>PlaysPerDay null → sınırsız oynanır, ödül günde 1 kez (TODO(varsayım)).</summary>
    private static int PlaysLeft(Game g, int playedToday) => Math.Max(0, (g.PlaysPerDay ?? 1) - playedToday);

    private static async Task<int?> Rank(AppDb db, string uid, string gameId)
    {
        var t = await db.Tournaments.FirstOrDefaultAsync(x => x.GameId == gameId && x.EndsAt > DateTime.UtcNow);
        if (t is null) return null;
        return (await db.TournamentEntries.FirstOrDefaultAsync(e => e.TournamentId == t.Id && e.UserId == uid))?.Rank;
    }
}
