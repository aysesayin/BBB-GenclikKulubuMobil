import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/base/base_view.dart';
import '../../../core/di/locator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/games/game.dart';
import '../../../data/repositories/daily_tour_store.dart';
import '../../../data/repositories/games_repository.dart';
import '../../../l10n/l10n.dart';
import '../games_routes.dart';
import '../view_model/games_view_model.dart';
import '../widgets/daily_tour_card.dart';
import '../widgets/game_cards.dart';

/// Kayıtlıysa Günün Turu (DI'sız testlerde yok: sayfa turusuz liste gösterir).
DailyTourController? _tourOrNull() => sl.isRegistered<DailyTourController>() ? sl<DailyTourController>() : null;

/// F1 · Oyunlar — Keşfet sekmesi içinde (alt navigasyon görünür). Üstte Günün Turu, altında "Diğer oyunlar"
/// (turda olmayanlar, Hafıza Kartları dahil), en altta haftalık turnuva.
class GamesView extends StatelessWidget {
  const GamesView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => GamesViewModel(sl<GamesRepository>(), tour: _tourOrNull())..load(),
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
    _tour?.addListener(_onTour);
  }

  @override
  void dispose() {
    _tour?.removeListener(_onTour);
    super.dispose();
  }

  void _onTour() {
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
    switch (game.kind) {
      case GameKind.memory:
        // Tek ekranı var: katalogdaki kimliği ne olursa olsun Hafıza Kartları sayfası açılır.
        _stale = true;
        unawaited(context.push<void>(GameRoutes.memory, extra: game));
      case GameKind.other:
        return;
      default:
        final route = GameRoutes.of(game.id);
        if (route == null) return;
        _stale = true;
        unawaited(context.push<void>(route, extra: game));
    }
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
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l.gameTourLocked(DailyTourCard.nameOf(l, first)))));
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

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<GamesViewModel>();
    final bottom = AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom;
    final header = AppBackHeader(title: l.gameTitle, titleSize: 28);
    return Scaffold(
      body: Stack(
        children: [
          ViewStateBuilder<GamesHub>(
            state: vm.state,
            onRetry: vm.load,
            skeleton: (_) => Shimmer(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 64, 20, bottom),
                children: const [
                  SkeletonBox(height: 300, radius: AppRadii.card),
                  SizedBox(height: 24),
                  SkeletonBox(height: 96, radius: AppRadii.lg),
                  SizedBox(height: 10),
                  SkeletonBox(height: 96, radius: AppRadii.lg),
                ],
              ),
            ),
            empty: (_) => Column(
              children: [
                header,
                Expanded(child: EmptyState(title: l.gameEmptyTitle, message: l.gameEmptyBody)),
                SizedBox(height: bottom),
              ],
            ),
            builder: (context, hub, {required offline}) {
              final t = hub.tournament;
              final tour = _tour?.today;
              _maybeCelebrate(tour);
              // Uygulamada oynanamayan oyun (ekranı yok) listede çizilmez ("Yakında" yok). Turdakiler yalnız turda.
              final others = [
                for (final g in hub.games)
                  if (_Body.playable(g) && !(tour?.contains(g.id) ?? false)) g,
              ];
              return ListView(
                padding: EdgeInsets.only(bottom: bottom + 24),
                children: [
                  header,
                  if (offline) const OfflineBanner(),
                  if (tour != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      child: DailyTourCard(
                        tour: tour,
                        onOpen: _openById,
                        onLocked: (i) => _showLocked(tour, i),
                        onShare: () => unawaited(_share(tour)),
                      ),
                    ),
                  if (others.isNotEmpty && tour != null)
                    SectionHeader(title: l.gameOtherGames, padding: const EdgeInsets.fromLTRB(20, 24, 20, 0)),
                  for (var i = 0; i < others.length; i++)
                    Padding(
                      padding: EdgeInsets.fromLTRB(20, i == 0 ? (tour == null ? 18 : 10) : 10, 20, 0),
                      child: GameCard(
                        game: others[i],
                        tile: gameTileOf(p, others[i].kind),
                        playedToday: _tour?.playedToday(others[i].id) ?? false,
                        onTap: () => unawaited(_open(others[i])),
                      ),
                    ),
                  if (t != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                      child: TournamentCard(tournament: t, onTap: () => _openById(t.gameId)),
                    ),
                ],
              );
            },
          ),
          Positioned.fill(child: IgnorePointer(child: CelebrationOverlay(play: _celebrate))),
        ],
      ),
    );
  }
}
