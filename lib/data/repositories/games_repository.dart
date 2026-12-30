import '../../core/network/api_result.dart';
import '../models/games/game.dart';
import '../models/games/game_settings.dart';
import '../models/games/quiz_tour.dart';
import '../services/games_service.dart';
import 'game_day_store.dart';

abstract interface class GamesRepository {
  Future<ApiResult<List<Game>>> games();

  /// Aktif turnuva yoksa `Success(null)`.
  Future<ApiResult<Tournament?>> tournament();

  /// Oyun bitti: puan sunucuda (panelde `oyun-<ad>` görevi). Hedefe ulaşılmadıysa ya da bulmaca daha önceki bir günde
  /// çözüldüyse (`repeat`) puan istenmez; misafirde istek atılmaz (`signInRequired`).
  Future<ApiResult<GameScoreResult>> finish(String gameId, GameFinish result);

  /// Panelin oyun ayarları: aç/kapat ve "doğru" eşiği. Uç yoksa [GameSettings.none]; hata [Failure] (varsa son ayar
  /// `cached`'te).
  Future<ApiResult<GameSettings>> gameSettings();

  /// "Nerede Bu?" turları (canlıda koordinatlı, görselli tesisler).
  Future<ApiResult<List<WhereRound>>> whereRounds();

  /// Bursa Yapbozu fotoğrafları, günün sırasıyla (ilk yüklenen kullanılır). Boş → uygulamadaki çizim.
  Future<ApiResult<List<PuzzlePhoto>>> puzzlePhotos();

  /// Puansız Bilgi Yarışması turu (canlı): sunucunun seçtiği [count] soru ([language] `tr`/`en`), doğru şıksız.
  Future<ApiResult<QuizTour>> startQuizTour({required int count, required String language});

  /// Turdaki sorunun seçilen şıkkını denetler → doğru mu, doğru şık, açıklama.
  Future<ApiResult<QuizCheck>> checkQuizAnswer({required String tourId, required String questionId, required String optionId});
}

class GamesRepositoryImpl implements GamesRepository {
  GamesRepositoryImpl(this._s, {bool Function()? isGuest, GameDayController? day}) : _isGuest = isGuest ?? (() => false), _day = day;
  final GamesService _s;
  final bool Function() _isGuest;
  final GameDayController? _day;

  @override
  Future<ApiResult<List<Game>>> games() => _s.games();
  @override
  Future<ApiResult<Tournament?>> tournament() => _s.tournament();
  @override
  Future<ApiResult<GameScoreResult>> finish(String gameId, GameFinish result) async {
    final day = _day;
    // Oyun bitti (kazansın kaybetsin, misafirde de): bugünün kaydına yazılır.
    final repeat = day != null && (await _local(() => day.markFinished(gameId, result)) ?? false);
    if (!result.success) return const Success(GameScoreResult());
    if (repeat) return const Success(GameScoreResult(repeat: true));
    if (_isGuest()) return const Success(GameScoreResult(signInRequired: true));
    final r = await _s.finish(gameId, result);
    if (r case Success(:final data) when data.awarded > 0 || data.alreadyClaimed || data.pending) {
      if (day != null) await _local(() => day.markClaimed(gameId));
    }
    return r;
  }

  /// Cihaz kaydı isteğe bağlı: yazılamazsa oyunun gönderimi takılmaz (null döner).
  static Future<T?> _local<T>(Future<T> Function() write) async {
    try {
      return await write();
    } on Object {
      return null;
    }
  }

  @override
  Future<ApiResult<GameSettings>> gameSettings() => _s.gameSettings();

  @override
  Future<ApiResult<List<WhereRound>>> whereRounds() => _s.whereRounds();

  @override
  Future<ApiResult<List<PuzzlePhoto>>> puzzlePhotos() => _s.puzzlePhotos();

  @override
  Future<ApiResult<QuizTour>> startQuizTour({required int count, required String language}) =>
      _s.startQuizTour(count: count, language: language);

  @override
  Future<ApiResult<QuizCheck>> checkQuizAnswer({required String tourId, required String questionId, required String optionId}) =>
      _s.checkQuizAnswer(tourId: tourId, questionId: questionId, optionId: optionId);
}
