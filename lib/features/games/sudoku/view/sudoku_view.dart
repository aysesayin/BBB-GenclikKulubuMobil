import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/day_key.dart' show dayLabelOf;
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
import '../data/sudoku_generator.dart';
import '../view_model/sudoku_view_model.dart';
import '../widgets/sudoku_board.dart';
import '../widgets/sudoku_keypad.dart';
import '../widgets/sudoku_play_area.dart';

/// Mini Sudoku — oyun çerçevesinde ([GameScaffold]). Üstte dolu kare / çakışma / süre (oyun bugünün turundaysa altında
/// "Tur için en çok 3 hata · şu an 1"), ortada ekrana sığan 6×6 ızgara, altta 1–6 tuşları, Sil ve Not. Izgara doğru
/// dolunca kutlama ve ortak sonuç paneli ([GameResultPanel]): süre, hata ve not sayısı, çözülmüş ızgara (hata eşiği
/// aşıldıysa nazik not), Günün Turu'nda sıradaki oyun, paylaşım, puan satırı ve yeni bulmacaya kalan süre. İlk açılışta
/// "Nasıl oynanır?" ([GameIntro]).
///
/// "Doğru" eşiği (en çok hatalı giriş) panelden: [GameSettingsController] (kayıtlı değilse varsayılan).
class SudokuView extends StatelessWidget {
  const SudokuView({super.key, this.game, this.repository, this.store, this.puzzleFor, this.clock});

  /// Katalogdaki oyun (derin bağlantıda null).
  final Game? game;

  /// Testler için (verilmezse servis bulucudan / günün bulmacası / gerçek saat).
  final GamesRepository? repository;
  final CacheStore? store;
  final SudokuPuzzle Function(int dayNumber)? puzzleFor;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    final s = store ?? sl<CacheStore>();
    return ChangeNotifierProvider(
      create: (_) => SudokuViewModel(
        repository ?? sl<GamesRepository>(),
        s,
        puzzleFor: puzzleFor,
        clock: clock,
        threshold: sl.isRegistered<GameSettingsController>() ? sl<GameSettingsController>().thresholdOf(GameIds.sudoku) : null,
      ),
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
/// tanıtımı ve bitiş anındaki kazanma titreşimi (biten güne yeniden girişte verilmez).
class _BodyState extends State<_Body> {
  late final SudokuViewModel _vm = context.read<SudokuViewModel>();
  AppLifecycleListener? _lifecycle;
  String? _wonDay;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _vm.resumeClock, onInactive: _vm.pauseClock, onHide: _vm.pauseClock);
    _vm.addListener(_onVm);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final l = context.l10n;
      // Tanıtım açıkken süre işlemez.
      if (!(widget.store.readBool(GameIntro.storeKey(GameIds.sudoku)) ?? false)) _vm.pauseClock();
      unawaited(
        GameIntro.maybeShowOnce(
          context,
          gameId: GameIds.sudoku,
          title: _title(l),
          steps: _steps(l),
          store: widget.store,
        ).whenComplete(_resume),
      );
    });
  }

  void _resume() {
    if (mounted) _vm.resumeClock();
  }

  /// "?": kurallar okunurken süre durur.
  Future<void> _help(String title, AppLocalizations l) async {
    _vm.pauseClock();
    await GameIntro.show(context, title: title, steps: _steps(l));
    _resume();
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

  String _title(AppLocalizations l) => widget.game?.localTitle(l) ?? l.gameNameSudoku;

  /// Oyun bugünün Günün Turu'nda mı (tur DI'da yoksa — testlerde — değil).
  static bool get _inTour => sl.isRegistered<DailyTourController>() && sl<DailyTourController>().today?.stepOf(GameIds.sudoku) != null;

  static List<GameIntroStep> _steps(AppLocalizations l) => [
    GameIntroStep(icon: GameIcons.sudoku, text: l.gameSudokuIntro1),
    GameIntroStep(icon: AppIcons.grid, text: l.gameSudokuIntro2),
    GameIntroStep(icon: SudokuIcons.pencil, text: l.gameSudokuIntro3),
  ];

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<SudokuViewModel>();
    final title = _title(l);
    final done = vm.finished;
    return GameScaffold(
      title: title,
      subtitle: dayLabelOf(vm.day, l.localeName),
      onHelp: () => unawaited(_help(title, l)),
      overlay: IgnorePointer(child: CelebrationOverlay(play: vm.finishedNow && done, haptic: false)),
      scrollable: done,
      padding: done ? null : const EdgeInsets.fromLTRB(AppSpacing.screenH, 4, AppSpacing.screenH, 16),
      body: done
          ? _Result(key: const ValueKey('result'), vm: vm, game: widget.game, inTour: _inTour)
          : SudokuPlayArea(key: const ValueKey('play'), vm: vm, reward: widget.game?.earnableReward ?? 0, inTour: _inTour),
    );
  }
}

/// Sonuç: süre, hata ve not sayısı (sayarak), çözülmüş ızgara, sıradaki tur oyunu, paylaşım, puan, geri sayım. Hata
/// eşiği aşıldıysa çözüm yine kutlanır, altında nazik not ("Çözdün! Günün Turu için en çok 3 hata gerekiyordu, 5
/// yaptın."; turda değilse turdan söz etmez).
class _Result extends StatelessWidget {
  const _Result({super.key, required this.vm, this.game, this.inTour = false});

  final SudokuViewModel vm;
  final Game? game;
  final bool inTour;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final time = vm.elapsed;
    final clock = GameStat.formatSeconds(time.inSeconds);
    return GameResultPanel(
      success: true,
      headline: l.gameFrameWon,
      caption: l.gameSudokuWonBody(clock),
      stats: [
        GameStat.time(label: l.gameFrameStatTime, value: time),
        GameStat(label: l.gameSudokuStatMistakes, value: '${vm.mistakes}', countTo: vm.mistakes),
        GameStat(label: l.gameSudokuStatNotes, value: '${vm.noteCount}', countTo: vm.noteCount),
      ],
      preview: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220),
          child: AspectRatio(aspectRatio: 1, child: SudokuBoard(vm: vm)),
        ),
      ),
      note: vm.success
          ? null
          : GameThresholdNote(
              text: inTour
                  ? l.gameSudokuThresholdTour(vm.threshold, vm.mistakes)
                  : l.gameSudokuThresholdPlain(vm.threshold, vm.mistakes),
            ),
      next: const TourNextButton(gameId: GameIds.sudoku),
      shareText: l.gameSudokuShareText(dayLabelOf(vm.day, l.localeName), clock),
      game: game,
      result: vm.result,
      submitting: vm.submitting,
      submitFailed: vm.submitFailed,
      onRetry: vm.retrySubmit,
      nextAt: vm.nextPuzzleAt,
      clock: () => vm.now,
      onNextDay: vm.checkDay,
    );
  }
}
