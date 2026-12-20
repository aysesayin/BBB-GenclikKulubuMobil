import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/network/dio_client.dart';
import '../models/games/game.dart';
import '../models/games/game_settings.dart';
import '../models/games/quiz_tour.dart';
import '../models/games/tour_reward.dart';

/// F · Oyunlar uç noktaları (mock/referans backend). Canlıda [LiveGamesService] cihaz içi katalog + BU'AN görevi.
class GamesService {
  GamesService(this._client);

  final DioClient _client;

  Future<ApiResult<List<Game>>> games() => _client.get(ApiEndpoints.games, parse: (d) => Json.list(d, Game.fromJson), cacheKey: 'games');

  Future<ApiResult<Tournament?>> tournament() =>
      _client.get(ApiEndpoints.gameTournament, parse: (d) => d == null ? null : Tournament.fromJson(Json.map(d)), cacheKey: 'games.tournament');

  /// Oyun yalnız özetini bildirir; BUAN sunucuda hesaplanır.
  Future<ApiResult<GameScoreResult>> finish(String gameId, GameFinish f) => _client.post(
    ApiEndpoints.submitGameScore(gameId),
    parse: (d) => GameScoreResult.fromJson(Json.map(d)),
    body: {
      'moves': f.moves,
      'durationMs': f.durationMs,
      'sessionId': f.sessionId,
      'score': f.score,
      'success': f.success,
      if (f.summary != null) 'summary': f.summary,
    },
    headers: {'Idempotency-Key': f.sessionId},
  );

  /// Günün Turu puan kuralları (günlük ve haftalık bonus). Mock backend'de görev yok: ağsız, sabit [mockTourRules]
  /// (demo ve önizleme için).
  Future<ApiResult<TourRewardRules>> tourRules() async => const Success(mockTourRules);

  /// Mock tur kuralları: günlük 15, haftalık bonus 95 BU'AN; ikisinin de hakkı duruyor.
  static const mockTourRules = TourRewardRules(daily: TourRewardRule(amount: 15), weekly: TourRewardRule(amount: 95));

  /// Hak edilen tur puanını iste: [key] dönemin `Idempotency-Key`'i (günlük `tour-<gün>`, haftalık `tour-week-<pazartesi>`),
  /// [summary] ör. "Günün Turu · 3/3". Mock: ağsız, kuralın tutarı kazanılır.
  Future<ApiResult<GameScoreResult>> claimTour(TourRewardKind kind, {required String key, String? summary}) async =>
      Success(GameScoreResult(awarded: mockTourRules.of(kind)?.amount ?? 0));

  /// Panelin oyun ayarları (aç/kapat, "doğru" eşiği). Mock backend'de panel yok: ağsız, her oyun açık, eşikler
  /// varsayılan ([GameSettings.none]).
  Future<ApiResult<GameSettings>> gameSettings() async => const Success(GameSettings.none);

  /// "Nerede Bu?" turları (`GET /games/{id}/rounds`).
  Future<ApiResult<List<WhereRound>>> whereRounds() =>
      _client.get('${ApiEndpoints.games}/${GameIds.whereIsIt}/rounds', parse: (d) => Json.list(d, WhereRound.fromJson));

  /// Bursa Yapbozu fotoğrafları: mock backend'de ayrı uç yok, görselli "Nerede Bu?" turları kullanılır (yoksa boş →
  /// oyun uygulamadaki çizimle oynanır).
  Future<ApiResult<List<PuzzlePhoto>>> puzzlePhotos() async => (await whereRounds()).map(
    (rounds) => [
      for (final r in rounds)
        if (r.imageUrl case final url? when url.isNotEmpty) PuzzlePhoto(id: r.id, title: r.title, imageUrl: url),
    ],
  );

  /// Bilgi yarışması turu ([count] soru, [language] `tr`/`en`). Mock backend'de tur yok: oyun uygulamadaki bankayla
  /// cihazda oynanır, bu uç çağrılmaz.
  Future<ApiResult<QuizTour>> startQuizTour({required int count, required String language}) async => const Failure(UnavailableException());

  /// Turdaki şıkkı denetler. Mock backend'de tur yok.
  Future<ApiResult<QuizCheck>> checkQuizAnswer({required String tourId, required String questionId, required String optionId}) async =>
      const Failure(UnavailableException());
}
