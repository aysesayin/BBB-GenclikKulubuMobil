import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/games/game.dart';
import '../../../data/repositories/games_repository.dart';

/// Oyun merkezi verisi: oyunlar + (varsa) haftalık turnuva.
class GamesHub {
  const GamesHub({required this.games, this.tournament});
  final List<Game> games;
  final Tournament? tournament;
}

/// F1 · Oyunlar. Turnuva alınamazsa liste yine gösterilir.
class GamesViewModel extends LoadableViewModel<GamesHub> {
  GamesViewModel(this._repo);

  final GamesRepository _repo;

  @override
  Object? get memoKey => '';

  @override
  Future<ApiResult<GamesHub>> fetch() async {
    final gamesF = _repo.games();
    final tournamentF = _repo.tournament();
    final games = await gamesF;
    final tournament = (await tournamentF).dataOrNull;
    return switch (games) {
      Success(:final data, :final fromCache) => Success(
        GamesHub(games: data, tournament: tournament),
        fromCache: fromCache,
      ),
      Failure(:final error, :final cached) => Failure(
        error,
        cached: cached == null ? null : GamesHub(games: cached, tournament: tournament),
      ),
    };
  }

  @override
  bool isEmpty(GamesHub data) => data.games.isEmpty && data.tournament == null;

  /// Oyundan dönünce kalan hak ve puan tazelenir: iskelet yanıp sönmez, yenileme başarısızsa eldeki liste kalır.
  /// Liste hiç yüklenmediyse normal yükleme.
  Future<void> refreshQuietly() async {
    if (state.dataOrNull == null) return load();
    final result = await fetch();
    if (isDisposed) return;
    if (result case Success(:final data, :final fromCache)) {
      state = isEmpty(data) ? const ViewEmpty() : ViewSuccess(data, fromCache: fromCache);
    }
  }

  Game? gameById(String id) {
    for (final g in state.dataOrPrevious?.games ?? const <Game>[]) {
      if (g.id == id) return g;
    }
    return null;
  }
}
