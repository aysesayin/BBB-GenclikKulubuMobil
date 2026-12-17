import '../../core/network/api_result.dart';
import '../models/games/bursa_question.dart';
import '../models/games/game.dart';
import '../services/games_service.dart';
import 'daily_tour_store.dart';

abstract interface class GamesRepository {
  Future<ApiResult<List<Game>>> games();

  /// Aktif turnuva yoksa `Success(null)`.
  Future<ApiResult<Tournament?>> tournament();

  /// Oyun bitti: puan sunucuda. Misafirde istek atılmaz (`signInRequired`); başarısız oyunda puan istenmez.
  Future<ApiResult<GameScoreResult>> finish(String gameId, GameFinish result);

  /// "Nerede Bu?" turları (canlıda koordinatlı, görselli tesisler).
  Future<ApiResult<List<WhereRound>>> whereRounds();

  /// Bursa Yapbozu fotoğrafları, günün sırasıyla (ilk yüklenen kullanılır). Boş → uygulamadaki çizim.
  Future<ApiResult<List<PuzzlePhoto>>> puzzlePhotos();

  /// Bilgi yarışması için rastgele [count] soru ([language] `tr`/`en`); boş ya da hata → uygulamadaki banka.
  Future<ApiResult<List<BursaQuestion>>> quizQuestions({required int count, required String language});
}

class GamesRepositoryImpl implements GamesRepository {
  GamesRepositoryImpl(this._s, {bool Function()? isGuest, DailyTourController? tour}) : _isGuest = isGuest ?? (() => false), _tour = tour;
  final GamesService _s;
  final bool Function() _isGuest;
  final DailyTourController? _tour;

  @override
  Future<ApiResult<List<Game>>> games() => _s.games();
  @override
  Future<ApiResult<Tournament?>> tournament() => _s.tournament();
  @override
  Future<ApiResult<GameScoreResult>> finish(String gameId, GameFinish result) async {
    // Oyunu bitirmek (kazansın kaybetsin, misafirde de) Günün Turu'nda adımı bitirir. Tur yazılamasa da sonuç gönderilir.
    try {
      await _tour?.markFinished(gameId, result);
    } on Object {
      // Tur isteğe bağlı: cihaz kaydı başarısızsa oyunun gönderimi takılmasın.
    }
    if (!result.success) return const Success(GameScoreResult());
    if (_isGuest()) return const Success(GameScoreResult(signInRequired: true));
    return _s.finish(gameId, result);
  }

  @override
  Future<ApiResult<List<WhereRound>>> whereRounds() => _s.whereRounds();

  @override
  Future<ApiResult<List<PuzzlePhoto>>> puzzlePhotos() => _s.puzzlePhotos();

  @override
  Future<ApiResult<List<BursaQuestion>>> quizQuestions({required int count, required String language}) => _s.quizQuestions(count: count, language: language);
}
