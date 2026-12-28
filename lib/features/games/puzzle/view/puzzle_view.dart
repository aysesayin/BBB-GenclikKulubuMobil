import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/day_key.dart' show dayLabelOf;
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../../../data/repositories/daily_tour_store.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart' show GameRewardX, GameTextX;
import '../../widgets/tour_next_button.dart';
import '../data/puzzle_scenes.dart';
import '../view_model/puzzle_view_model.dart';
import '../widgets/puzzle_board.dart';
import '../widgets/puzzle_controls.dart';
import '../widgets/puzzle_hud.dart' show puzzleLimitText;
import '../widgets/puzzle_motion.dart';
import '../widgets/puzzle_picture.dart';
import '../widgets/puzzle_playing.dart';

/// Bursa Yapbozu — oyun çerçevesinde ([GameScaffold]). Üstte ilerleme şeridi (yerindeki parça, hamle, süre), ortada
/// tepsideki kare yapboz, altta örnek resim ve "Göz at"; çözülünce aralıklar kapanır, resim bir an bütün görünür, sonra
/// [GameResultPanel]: hamle ve süre, büyük resim, yerin adı, Günün Turu'nda sıradaki oyun, paylaşım, puan satırı ve
/// yeni bulmacaya kalan süre. İlk açılışta "Nasıl oynanır?" ([GameIntro]).
///
/// "Doğru" şartı (en çok saniye, 0 = yok) panelden: [GameSettingsController] (kayıtlı değilse varsayılan). Oyun bugünün
/// turundaysa şeritte "Tur için 5 dk içinde bitir"; süre dolsa da yapboz biter, sonuçta resim kutlanır ve altında nazik
/// not. Süre yalnız ekran açıkken işler (arka planda, "?" açıkken durur).
class PuzzleView extends StatelessWidget {
  const PuzzleView({super.key, this.game, this.repository, this.store});

  final Game? game;

  /// Testler için (verilmezse servis bulucudan).
  final GamesRepository? repository;
  final CacheStore? store;

  /// "Göz at" basılıyken tahtanın üstünde beliren tam resim (testler saydamlığına bakar).
  @visibleForTesting
  static const peekKey = PuzzleBoard.peekKey;

  @override
  Widget build(BuildContext context) {
    final s = store ?? sl<CacheStore>();
    return ChangeNotifierProvider(
      create: (c) => PuzzleViewModel(
        repository ?? sl<GamesRepository>(),
        s,
        size: Provider.of<UiPrefsController?>(c, listen: false)?.easyMode ?? false ? PuzzleViewModel.easySize : PuzzleViewModel.normalSize,
        threshold: sl.isRegistered<GameSettingsController>() ? sl<GameSettingsController>().thresholdOf(GameIds.puzzle) : null,
      )..loadPhoto(),
      child: _Body(game: game, store: s),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body({this.game, required this.store});

  final Game? game;
  final CacheStore store;

  @override
  State<_Body> createState() => _BodyState();
}

/// Gün denetimi ve süre (uygulama arka plana geçince süre durur, dönünce yeni gün ya da kaldığı yerden), ilk açılış
/// tanıtımı ve "Göz at" durumu. Bu oturumda çözülen günde sonuç, tahtadaki bütün resim gösterildikten sonra gelir
/// ("Hareketi azalt"ta hemen).
class _BodyState extends State<_Body> {
  AppLifecycleListener? _lifecycle;

  /// Çözüm gösterisi biten gün.
  String? _revealedDay;

  /// Kazanma titreşimi verilen gün (bitiş anında bir kez; biten güne yeniden girişte verilmez).
  String? _wonDay;
  late final PuzzleViewModel _vm = context.read<PuzzleViewModel>();
  bool _peek = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _vm.resumeClock, onInactive: _vm.pauseClock, onHide: _vm.pauseClock);
    _vm.addListener(_onVm);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final l = context.l10n;
      unawaited(GameIntro.maybeShowOnce(context, gameId: GameIds.puzzle, title: _title(l), steps: _steps(l), store: widget.store));
    });
  }

  @override
  void dispose() {
    _vm.removeListener(_onVm);
    _lifecycle?.dispose();
    super.dispose();
  }

  void _onVm() {
    if (!_vm.finishedNow || _wonDay == _vm.day) return;
    _wonDay = _vm.day;
    GameFeedback.win();
  }

  String _title(AppLocalizations l) => widget.game?.localTitle(l) ?? l.gameNamePuzzle;

  /// Oyun bugünün Günün Turu'nda mı (tur DI'da yoksa — testlerde — değil).
  static bool get _inTour => sl.isRegistered<DailyTourController>() && sl<DailyTourController>().today?.stepOf(GameIds.puzzle) != null;

  /// "?": kurallar okunurken süre durur.
  Future<void> _help(String title, AppLocalizations l) async {
    _vm.pauseClock();
    await GameIntro.show(context, title: title, steps: _steps(l));
    if (mounted) _vm.resumeClock();
  }

  List<GameIntroStep> _steps(AppLocalizations l) => [
    GameIntroStep(icon: GameIcons.puzzle, text: l.gamePuzzleIntro1),
    GameIntroStep(icon: puzzleSwapIcon, text: l.gamePuzzleIntro2),
    GameIntroStep(icon: AppIcons.check, text: l.gamePuzzleIntro3),
    GameIntroStep(icon: puzzleEyeIcon, text: l.gamePuzzleIntro4),
  ];

  void _setPeek(bool on) {
    if (_peek != on && mounted) setState(() => _peek = on);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<PuzzleViewModel>();
    final reduce = MediaQuery.disableAnimationsOf(context);
    final title = _title(l);
    final showResult = vm.finished && (!vm.finishedNow || reduce || _revealedDay == vm.day);
    final canPeek = !vm.loadingPhoto && !vm.photoError && !vm.solved;
    return GameScaffold(
      title: title,
      subtitle: dayLabelOf(vm.day, l.localeName),
      onHelp: () => unawaited(_help(title, l)),
      overlay: IgnorePointer(child: CelebrationOverlay(play: vm.finishedNow && showResult, haptic: false)),
      scrollable: showResult,
      padding: showResult ? null : const EdgeInsets.fromLTRB(AppSpacing.screenH, 6, AppSpacing.screenH, 16),
      // Çözüm gösterisinde kaybolur ama yerini korur: tahta büyüyüp kaymasın.
      bottomBar: showResult
          ? null
          : AnimatedOpacity(
              opacity: vm.solved ? 0 : 1,
              duration: reduce ? Duration.zero : PuzzleMotion.peek,
              child: IgnorePointer(
                ignoring: vm.solved,
                child: PuzzleBottomBar(vm: vm, canPeek: canPeek, peeking: _peek && canPeek, onPeek: _setPeek),
              ),
            ),
      body: showResult
          ? _result(context, vm)
          : PuzzlePlaying(
              key: const ValueKey('play'),
              vm: vm,
              reward: widget.game?.earnableReward ?? 0,
              inTour: _inTour,
              peek: _peek && canPeek,
              onRevealed: () {
                if (mounted) setState(() => _revealedDay = vm.day);
              },
            ),
    );
  }

  Widget _result(BuildContext context, PuzzleViewModel vm) {
    final l = context.l10n;
    final place = vm.photo?.title ?? switch (vm.scene) {
      PuzzleScene.mountain => l.gamePuzzleSceneMountain,
      PuzzleScene.city => l.gamePuzzleSceneCity,
    };
    final time = Duration(milliseconds: vm.durationMs);
    final limit = puzzleLimitText(l, vm.threshold);
    final spent = GameStat.formatSeconds(time.inSeconds);
    return GameResultPanel(
      key: const ValueKey('result'),
      success: true,
      headline: l.gameFrameWon,
      caption: l.gamePuzzlePlace(place),
      badgeIcon: GameIcons.puzzle,
      stats: [
        GameStat(label: l.gameFrameStatMoves, value: Fmt.number(vm.moves), countTo: vm.moves),
        GameStat.time(label: l.gameFrameStatTime, value: time),
      ],
      preview: _SolvedPicture(vm: vm, place: place),
      // Süre şartı tutmadı: resim yine kutlanır, altında nazik not (turda değilse turdan söz etmez).
      note: vm.success
          ? null
          : GameThresholdNote(text: _inTour ? l.gamePuzzleThresholdTour(limit, spent) : l.gamePuzzleThresholdPlain(limit, spent)),
      next: const TourNextButton(gameId: GameIds.puzzle),
      shareText: l.gamePuzzleShareText(dayLabelOf(vm.day, l.localeName), vm.moves, Fmt.mmss(time)),
      game: widget.game,
      result: vm.result,
      submitting: vm.submitting,
      submitFailed: vm.submitFailed,
      onRetry: vm.retrySubmit,
      nextAt: vm.nextPuzzleAt,
      now: vm.now,
      onNextDay: vm.checkDay,
    );
  }
}

/// Sonuçta tamamlanmış resim: geniş, yeşil çerçeveli, yumuşak gölgeli; sol üstte "Tamamlandı" rozeti (süs; başlık
/// zaten söylüyor). Ekran okuyucu resmi yerin adıyla okur.
class _SolvedPicture extends StatelessWidget {
  const _SolvedPicture({required this.vm, required this.place});

  final PuzzleViewModel vm;
  final String place;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return LayoutBuilder(
      builder: (context, c) {
        final side = math.min(c.maxWidth, 320.0);
        const radius = PuzzleMotion.boardRadius + PuzzleMotion.trayPadding;
        return Center(
          child: Container(
            width: side,
            height: side,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              boxShadow: p.cardShadow,
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: p.success, width: 2),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Semantics(image: true, label: place, child: PuzzlePicture(photo: vm.photo, scene: vm.scene, side: side)),
                  PositionedDirectional(
                    start: 10,
                    top: 10,
                    child: ExcludeSemantics(
                      child: Container(
                        padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 12, 4),
                        decoration: BoxDecoration(
                          color: p.successSoft,
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                          border: Border.all(color: p.success),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppIcon(AppIcons.check, size: 14, color: p.successText, strokeWidth: 3),
                            const SizedBox(width: 4),
                            Text(
                              l.gamePuzzleSolvedBadge,
                              style: AppTypography.body(12, weight: FontWeight.w900, color: p.successText),
                              textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
