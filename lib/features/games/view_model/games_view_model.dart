import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/games/game.dart';
import '../../../data/models/games/game_settings.dart';
import '../../../data/repositories/game_day_store.dart';
import '../../../data/repositories/games_repository.dart';
import '../widgets/hub/game_category.dart';

/// Oyun merkezi verisi: oyunlar + (varsa) haftalık turnuva. Bugün alınan puanlar [GameDayController]'da (cihazda).
class GamesHub {
  const GamesHub({required this.games, this.tournament});
  final List<Game> games;
  final Tournament? tournament;
}

/// F1 · Oyunlar. Turnuva alınamazsa liste yine gösterilir. Gelen katalog [GameDayController]'a verilir (oyun sonundaki
/// "Sıradaki" düğmesi oradan seçer). Panelin oyun ayarları da burada alınır: [GameSettingsController]'a yazılır (oyun
/// ekranları hedefi oradan okur), panelden kapatılan oyun listeden çıkar. Kategori süzgecinin seçimi de burada (sayfa açıkken kalır).
class GamesViewModel extends LoadableViewModel<GamesHub> {
  GamesViewModel(this._repo, {GameDayController? day, GameSettingsController? settings}) : _day = day, _settings = settings;

  final GamesRepository _repo;
  final GameDayController? _day;
  final GameSettingsController? _settings;

  @override
  Object? get memoKey => '';

  GameCategory? _category;

  /// Süzgeçte seçili kategori (null = Tümü).
  GameCategory? get category => _category;

  void selectCategory(GameCategory? category) {
    if (category == _category) return;
    _category = category;
    notify();
  }

  @override
  Future<ApiResult<GamesHub>> fetch() async {
    final gamesF = _repo.games();
    final tournamentF = _repo.tournament();
    final settingsF = _gameSettings();
    final fetched = await settingsF;
    final games = await gamesF;
    final tournamentResult = (await tournamentF).dataOrNull;
    // Ayar gelmezse eldeki ayar kalır (controller yoksa — testlerde — her oyun açık).
    if (fetched != null) _settings?.settings = fetched;
    final settings = _settings?.settings ?? fetched ?? GameSettings.none;
    // Panelden kapatılan oyun listede görünmez; turnuvası da gizlenir.
    List<Game> open(List<Game> list) => [
      for (final g in list)
        if (settings.enabledOf(g.id)) g,
    ];
    final tournament = tournamentResult != null && settings.enabledOf(tournamentResult.gameId) ? tournamentResult : null;
    final catalog = switch (games) {
      Success(:final data) => open(data),
      Failure(:final cached) => cached == null ? null : open(cached),
    };
    if (catalog != null) await _day?.load(catalog);
    return switch (games) {
      Success(:final fromCache) => Success(GamesHub(games: catalog!, tournament: tournament), fromCache: fromCache),
      Failure(:final error) => Failure(error, cached: catalog == null ? null : GamesHub(games: catalog, tournament: tournament)),
    };
  }

  /// Oyun ayarları isteğe bağlı: hata ya da istisnada null (eldeki ayar kalır); hata önbellekteki son ayarı taşıyorsa o.
  Future<GameSettings?> _gameSettings() async {
    try {
      return switch (await _repo.gameSettings()) {
        Success(:final data) => data,
        Failure(:final cached) => cached,
      };
    } on Object {
      return null;
    }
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
