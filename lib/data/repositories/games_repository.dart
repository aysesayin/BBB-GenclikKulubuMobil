import '../../core/network/api_result.dart';
import '../models/games/game.dart';
import '../services/games_service.dart';

abstract interface class GamesRepository {
  Future<ApiResult<List<Game>>> games();

  /// Aktif turnuva yoksa `Success(null)`.
  Future<ApiResult<Tournament?>> tournament();

  /// Oyun bitti: puan sunucuda. Misafirde istek atılmaz (`signInRequired`); başarısız oyunda puan istenmez.
  Future<ApiResult<GameScoreResult>> finish(String gameId, GameFinish result);

  /// "Nerede Bu?" turları (canlıda koordinatlı, görselli tesisler).
  Future<ApiResult<List<WhereRound>>> whereRounds();
}

class GamesRepositoryImpl implements GamesRepository {
  GamesRepositoryImpl(this._s, {bool Function()? isGuest}) : _isGuest = isGuest ?? (() => false);
  final GamesService _s;
  final bool Function() _isGuest;

  @override
  Future<ApiResult<List<Game>>> games() => _s.games();
  @override
  Future<ApiResult<Tournament?>> tournament() => _s.tournament();
  @override
  Future<ApiResult<GameScoreResult>> finish(String gameId, GameFinish result) async {
    if (!result.success) return const Success(GameScoreResult());
    if (_isGuest()) return const Success(GameScoreResult(signInRequired: true));
    return _s.finish(gameId, result);
  }

  @override
  Future<ApiResult<List<WhereRound>>> whereRounds() => _s.whereRounds();
}
