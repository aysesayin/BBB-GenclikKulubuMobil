import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/base/base_view.dart';
import '../../../core/base/view_state.dart';
import '../../../core/di/locator.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/storage/cache_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/games/game.dart';
import '../../../data/models/games/game_settings.dart';
import '../../../data/repositories/game_day_store.dart';
import '../../../data/repositories/games_repository.dart';
import '../../../l10n/l10n.dart';
import '../data/game_records.dart';
import '../games_routes.dart';
import '../view_model/games_view_model.dart';
import '../widgets/game_cards.dart';
import '../widgets/hub/category_filter.dart';
import '../widgets/hub/game_card_info.dart';
import '../widgets/hub/game_category.dart' show GameKindInfo;
import '../widgets/hub/game_day_card.dart';
import '../widgets/hub/game_grid.dart';
import '../widgets/hub/game_points_info.dart';
import '../widgets/hub/hub_intro.dart';
import '../widgets/hub/hub_sections.dart';
import '../widgets/hub/hub_skeleton.dart';
import '../widgets/hub/opened_games.dart';

// DI'sız testlerde yoklar: sayfa puan özetsiz / rekorsuz / "Yeni" kaydı tutmadan / oyun ayarını yazmadan çalışır.
GameDayController? _dayOrNull() => sl.isRegistered<GameDayController>() ? sl<GameDayController>() : null;
GameRecords? _recordsOrNull() => sl.isRegistered<GameRecords>() ? sl<GameRecords>() : null;
OpenedGames? _openedOrNull() => sl.isRegistered<CacheStore>() ? OpenedGames(sl<CacheStore>()) : null;
GameSettingsController? _settingsOrNull() => sl.isRegistered<GameSettingsController>() ? sl<GameSettingsController>() : null;
bool _isGuest() => sl.isRegistered<SessionController>() && sl<SessionController>().isGuest;

/// F1 · Oyunlar — Keşfet sekmesi içinde (alt navigasyon görünür). Başlık, alt başlık ve kişisel özet; günün
/// puan kartı ([GameDayCard]); altında kategori süzgeçli oyun ızgarası; en altta haftalık turnuva.
class GamesView extends StatelessWidget {
  const GamesView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => GamesViewModel(sl<GamesRepository>(), day: _dayOrNull(), settings: _settingsOrNull())..load(),
    child: const _Body(),
  );
}

class _Body extends StatefulWidget {
  const _Body();

  /// Oyunun uygulamada açılacak ekranı var mı (her oyun kendi rotasında; Hafıza'nın tek ekranı var)?
  static bool playable(Game game) => switch (game.kind) {
    GameKind.memory => true,
    GameKind.other => false,
    _ => GameRoutes.of(game.id) != null,
  };

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final GameDayController? _day = _dayOrNull();
  final GameRecords? _records = _recordsOrNull();
  final OpenedGames? _opened = _openedOrNull();

  /// Sayfa görünüyor mu (üstünde oyun ekranı yokken ve sekmesi açıkken; kapalıyken `TickerMode` kapalı).
  bool? _visible;

  /// Oyun açıldı ya da sayfa gizliyken bir oyun bitti: görünür olunca kalan hak/puan tazelenir. Oyun ekranının
  /// dönüşü beklenmez: "Sıradaki" düğmesi oyunu diğeriyle değiştirince ilk açılışın dönüşü hiç gelmez.
  bool _stale = false;

  @override
  void initState() {
    super.initState();
    _day?.addListener(_onChange);
    _records?.addListener(_onChange);
  }

  @override
  void dispose() {
    _day?.removeListener(_onChange);
    _records?.removeListener(_onChange);
    super.dispose();
  }

  /// Günün kaydı ya da rekor değişti (oyun bitti): puan kartı, oyun kartları ve özet hemen güncellenir.
  void _onChange() {
    if (_visible == false) _stale = true;
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.of(context);
    final shown = visible && _visible == false;
    _visible = visible;
    if (shown && _stale) {
      _stale = false;
      // Bağımlılık değişimi derleme sırasında gelir: yenileme bir sonraki karede başlar.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(context.read<GamesViewModel>().refreshQuietly());
      });
    }
  }

  Future<void> _open(Game game) async {
    // Hak bitince de oynanır (pratik); puan BU'AN görevinin dönem hakkıyla sınırlı. Günün Kelimesi günde bir kelime.
    if (!_Body.playable(game)) return;
    if (GameKindInfo.newKinds.contains(game.kind)) unawaited(_markOpened(game.id));
    _stale = true;
    // Hafıza'nın tek ekranı var: katalogdaki kimliği ne olursa olsun Hafıza Kartları sayfası açılır.
    final route = game.kind == GameKind.memory ? GameRoutes.memory : GameRoutes.of(game.id)!;
    unawaited(context.push<void>(route, extra: game));
  }

  /// Açılan yeni oyunun "Yeni" rozeti bir daha çıkmaz.
  Future<void> _markOpened(String gameId) async {
    final opened = _opened;
    if (opened == null || opened.contains(gameId)) return;
    await opened.add(gameId);
    if (mounted) setState(() {});
  }

  void _openById(String gameId) {
    final game = context.read<GamesViewModel>().gameById(gameId);
    if (game != null) {
      unawaited(_open(game));
      return;
    }
    // Katalogda yok (turnuvanın oyunu listeden kalktı): yolu varsa yine açılır.
    final route = GameRoutes.of(gameId);
    if (route == null) return;
    _stale = true;
    unawaited(context.push<void>(route));
  }

  Widget _card(Game game, {required bool wide, required double coverHeight}) {
    final record = _records?.of(game.id);
    final day = _day;
    final played = day?.playedToday(game.id) ?? false;
    final guest = _isGuest();
    return GameCard(
      game: game,
      wide: wide,
      coverHeight: coverHeight,
      playedToday: played,
      canEarn: day?.canEarn(game),
      earnedToday: !guest && (day?.earnedToday(game) ?? false),
      record: record,
      isNew: GameCardInfo.isNewFor(game, record: record, playedToday: played, opened: _opened?.contains(game.id) ?? false),
      onTap: () => unawaited(_open(game)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<GamesViewModel>();
    final bottom = AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom;
    final header = AppBackHeader(title: l.gameTitle, titleSize: 28);
    // Liste hiç gelmediyse de sayfa adı ve geri düğmesi kalır.
    if (vm.state case ViewError<GamesHub>(cached: null, :final error)) {
      return Scaffold(
        body: Column(
          children: [
            header,
            Expanded(child: ErrorStateView(error: error, onRetry: vm.load)),
            SizedBox(height: bottom),
          ],
        ),
      );
    }
    return Scaffold(
      body: ViewStateBuilder<GamesHub>(
        state: vm.state,
        onRetry: vm.load,
        skeleton: (_) => GameHubSkeleton(header: header, bottom: bottom),
        empty: (_) => Column(
          children: [
            header,
            Expanded(child: EmptyState(title: l.gameEmptyTitle, message: l.gameEmptyBody)),
            SizedBox(height: bottom),
          ],
        ),
        builder: (context, hub, {required offline}) => _content(hub, vm, header: header, offline: offline, bottom: bottom),
      ),
    );
  }

  Widget _content(GamesHub hub, GamesViewModel vm, {required Widget header, required bool offline, required double bottom}) {
    final l = context.l10n;
    final t = hub.tournament;
    final day = _day;
    // Uygulamada oynanamayan oyun (ekranı yok) çizilmez ("Yakında" yok).
    final sections = GameHubSections.of(hub.games, playable: _Body.playable, category: vm.category);
    final playable = hub.games.where(_Body.playable);
    final stats = GameHubStats.of(
      playable,
      playedToday: (id) => day?.playedToday(id) ?? false,
      recordOf: (id) => _records?.of(id),
      now: DateTime.now(),
    );
    final totals = day?.totalsOf(playable);
    return ListView(
      padding: EdgeInsets.only(bottom: bottom + 24),
      children: [
        header,
        if (offline) const OfflineBanner(),
        GameHubIntro(stats: stats),
        // Hiçbir oyun puan vermiyorsa (panelden kapalı) kart yok.
        if (totals != null && totals.total > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: GameDayCard(totals: totals, onSignIn: _isGuest() ? _signIn : null, onInfo: () => _showInfo(playable)),
          ),
        if (sections.games.isNotEmpty) ...[
          SectionHeader(title: l.gameHubAllGames, padding: const EdgeInsets.fromLTRB(20, 26, 20, 0)),
          if (sections.showFilter)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: GameCategoryFilter(
                categories: sections.categories,
                selected: sections.category,
                onSelect: vm.selectCategory,
                wrap: GameGrid.singleColumn(context),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: GameGrid(games: sections.games, cardOf: _card),
          ),
        ],
        if (t != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
            child: TournamentCard(tournament: t, onTap: () => _openById(t.gameId)),
          ),
      ],
    );
  }

  /// "Nasıl puan alırım?": kurallar ve oyunların panelden gelen hedefleri.
  void _showInfo(Iterable<Game> games) => unawaited(
    GamePointsInfo.show(
      context,
      games: games,
      thresholdOf: _settingsOrNull()?.thresholdOf,
      earnedToday: (g) => !_isGuest() && (_day?.earnedToday(g) ?? false),
    ),
  );

  /// Girişten sonra bu sayfaya dönülür.
  void _signIn() => AuthGate.openLogin(context);
}
