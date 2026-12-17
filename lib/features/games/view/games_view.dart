import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/base/base_view.dart';
import '../../../core/base/view_state.dart';
import '../../../core/di/locator.dart';
import '../../../core/storage/cache_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/games/game.dart';
import '../../../data/models/games/game_settings.dart';
import '../../../data/repositories/daily_tour_store.dart';
import '../../../data/repositories/games_repository.dart';
import '../../../l10n/l10n.dart';
import '../data/game_records.dart';
import '../games_routes.dart';
import '../view_model/games_view_model.dart';
import '../widgets/daily_tour_card.dart';
import '../widgets/game_cards.dart';
import '../widgets/hub/category_filter.dart';
import '../widgets/hub/game_card_info.dart';
import '../widgets/hub/game_category.dart';
import '../widgets/hub/game_grid.dart';
import '../widgets/hub/hub_intro.dart';
import '../widgets/hub/hub_sections.dart';
import '../widgets/hub/hub_skeleton.dart';
import '../widgets/hub/opened_games.dart';

// DI'sız testlerde yoklar: sayfa turusuz / rekorsuz / "Yeni" kaydı tutmadan / oyun ayarını yazmadan çalışır.
DailyTourController? _tourOrNull() => sl.isRegistered<DailyTourController>() ? sl<DailyTourController>() : null;
GameRecords? _recordsOrNull() => sl.isRegistered<GameRecords>() ? sl<GameRecords>() : null;
OpenedGames? _openedOrNull() => sl.isRegistered<CacheStore>() ? OpenedGames(sl<CacheStore>()) : null;
GameSettingsController? _settingsOrNull() => sl.isRegistered<GameSettingsController>() ? sl<GameSettingsController>() : null;

/// F1 · Oyunlar — Keşfet sekmesi içinde (alt navigasyon görünür). Başlık, alt başlık ve kişisel özet; vitrinde
/// Günün Turu; altında kategori süzgeçli oyun ızgarası (turda olmayanlar); en altta haftalık turnuva.
class GamesView extends StatelessWidget {
  const GamesView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => GamesViewModel(sl<GamesRepository>(), tour: _tourOrNull(), settings: _settingsOrNull())..load(),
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
  final DailyTourController? _tour = _tourOrNull();
  final GameRecords? _records = _recordsOrNull();
  final OpenedGames? _opened = _openedOrNull();

  /// Sayfa görünüyor mu (üstünde oyun ekranı yokken ve sekmesi açıkken; kapalıyken `TickerMode` kapalı).
  bool? _visible;

  /// Oyun açıldı ya da sayfa gizliyken bir oyun bitti: görünür olunca kalan hak/puan tazelenir. Oyun ekranının
  /// dönüşü beklenmez: "Sıradaki" düğmesi oyunu diğeriyle değiştirince ilk açılışın dönüşü hiç gelmez.
  bool _stale = false;

  /// Tamamlanan turun kutlaması (sayfada bir kez; kayıtta işaretlenir, sonraki açılışta tekrar etmez).
  bool _celebrate = false;
  bool _celebrateScheduled = false;

  @override
  void initState() {
    super.initState();
    _tour?.addListener(_onChange);
    _records?.addListener(_onChange);
  }

  @override
  void dispose() {
    _tour?.removeListener(_onChange);
    _records?.removeListener(_onChange);
    super.dispose();
  }

  /// Tur ya da rekor değişti (oyun bitti): tur kartı, kartlardaki "En iyi" / "Bugün oynandı" ve özet hemen güncellenir.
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
    final game = context.read<GamesViewModel>().gameById(gameId) ?? _tour?.gameOf(gameId);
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

  void _showLocked(DailyTour tour, int index) {
    final l = context.l10n;
    final first = tour.steps[tour.currentIndex ?? (index - 1)].gameId;
    final text = l.gameTourLocked(DailyTourCard.nameOf(l, first));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(persist: context.keepMessagesOpen, content: Text(text)));
  }

  Future<void> _share(DailyTour tour) async {
    final tourC = _tour;
    if (tourC == null) return;
    final l = context.l10n;
    final text = tourC.shareText(
      title: l.gameTourShareTitle(Fmt.dayMonth(tour.date, l.localeName)),
      gameName: (id) => DailyTourCard.nameOf(l, id),
    );
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(text: text, sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size),
    );
  }

  /// Tur tamamlandıysa ve sayfa görünüyorsa bir kez kutla.
  void _maybeCelebrate(DailyTour? tour) {
    final tourC = _tour;
    if (tourC == null || tour == null || !tour.complete || _visible == false || _celebrateScheduled) return;
    if (!tourC.shouldCelebrate) return;
    _celebrateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _celebrateScheduled = false;
      if (!mounted || _visible == false || !tourC.shouldCelebrate) return;
      setState(() => _celebrate = true);
      unawaited(tourC.markCelebrated());
    });
  }

  Widget _card(Game game, {required bool wide, required double coverHeight}) {
    final record = _records?.of(game.id);
    final played = _tour?.playedToday(game.id) ?? false;
    return GameCard(
      game: game,
      wide: wide,
      coverHeight: coverHeight,
      playedToday: played,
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
      body: Stack(
        children: [
          ViewStateBuilder<GamesHub>(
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
          Positioned.fill(child: IgnorePointer(child: CelebrationOverlay(play: _celebrate))),
        ],
      ),
    );
  }

  Widget _content(GamesHub hub, GamesViewModel vm, {required Widget header, required bool offline, required double bottom}) {
    final l = context.l10n;
    final t = hub.tournament;
    final tourC = _tour;
    final tour = tourC?.today;
    _maybeCelebrate(tour);
    // Uygulamada oynanamayan oyun (ekranı yok) çizilmez ("Yakında" yok). Turdakiler yalnız turda.
    final sections = GameHubSections.of(hub.games, playable: _Body.playable, tour: tour, category: vm.category);
    final stats = GameHubStats.of(
      hub.games.where(_Body.playable),
      playedToday: (id) => _tour?.playedToday(id) ?? false,
      recordOf: (id) => _records?.of(id),
      now: DateTime.now(),
    );
    return ListView(
      padding: EdgeInsets.only(bottom: bottom + 24),
      children: [
        header,
        if (offline) const OfflineBanner(),
        GameHubIntro(stats: stats, tour: tour),
        // Puan satırı ve hafta şeridi deponun kural/sonuçlarından; depo değişince (_onChange) yeniden çizilir.
        if (tourC != null && tour != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: DailyTourCard(
              tour: tour,
              week: tourC.week,
              rules: tourC.rules,
              claim: tourC.claim,
              onOpen: _openById,
              onLocked: (i) => _showLocked(tour, i),
              onShare: () => unawaited(_share(tour)),
            ),
          ),
        if (sections.hasOthers) ...[
          SectionHeader(
            title: tour != null ? l.gameOtherGames : l.gameHubAllGames,
            padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
          ),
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
            child: sections.games.isEmpty
                ? GameCategoryEmpty(inTour: sections.emptyBecauseTour)
                : GameGrid(games: sections.games, cardOf: _card),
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
}
