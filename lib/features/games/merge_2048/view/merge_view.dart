import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/widgets/confirm_sheet.dart';
import '../../data/game_records.dart';
import '../../view_model/game_reward_mixin.dart' show panelThresholdOf;
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart' show GameTextX, earnableNow;
import '../data/merge_board.dart';
import '../view_model/merge_view_model.dart';
import '../widgets/merge_board_view.dart';
import '../widgets/merge_controls.dart';
import '../widgets/merge_goal.dart';

/// 2048 — sınırsız. Üstte puan, en iyi ve puan hedefi ([MergeGoal]), ortada tahta, altta yön düğmeleri; parmakla kaydırma ve klavye
/// okları da çalışır. 2048 yapılınca kutlama ve "Devam et"; hamle kalmayınca ortak sonuç paneli. Süren oyun saklanır.
class MergeView extends StatelessWidget {
  const MergeView({super.key, this.game, this.store, this.records, this.repository, this.random});

  /// Katalogdaki oyun (derin bağlantıda null).
  final Game? game;

  /// Testler için (verilmezse servis bulucudan / gerçek rastgele).
  final CacheStore? store;
  final GameRecords? records;
  final GamesRepository? repository;
  final math.Random? random;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => MergeViewModel(
      store: store,
      records: records,
      repository: repository,
      threshold: panelThresholdOf(GameIds.merge2048),
      random: random,
    ),
    child: _Body(game: game, store: store),
  );
}

class _Body extends StatefulWidget {
  const _Body({this.game, this.store});

  final Game? game;
  final CacheStore? store;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late final MergeViewModel _vm = context.read<MergeViewModel>();
  late final AppLifecycleListener _lifecycle;

  /// Sonuç ekranına bu açılışta gelindi: kutlama yalnız o an (kayıtlı "kazandın"a dönünce yinelenmez).
  bool _justEnded = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _vm.saveBest);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        GameIntro.maybeShowOnce(
          context,
          gameId: GameIds.merge2048,
          title: _title(context.l10n),
          steps: _steps(context.l10n),
          store: widget.store,
        ),
      );
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  String _title(AppLocalizations l) => widget.game?.localTitle(l) ?? l.gameNameMerge;

  static List<GameIntroStep> _steps(AppLocalizations l) => [
    GameIntroStep(icon: GameIcons.merge2048, text: l.gameMergeIntro1),
    GameIntroStep(icon: AppIcons.plus, text: l.gameMergeIntro2),
    GameIntroStep(icon: AppIcons.trophy, text: l.gameMergeIntro3),
  ];

  void _move(MergeDirection direction) {
    final l = context.l10n;
    if (_vm.phase != MergePhase.playing || _vm.settling) return;
    final spoken = MediaQuery.maybeAccessibleNavigationOf(context) ?? false;
    final result = _vm.move(direction);
    if (result == null) {
      GameFeedback.wrong();
      if (spoken) context.announce(l.gameMergeStuck);
      return;
    }
    if (_vm.settling) {
      _justEnded = true;
      _vm.reachedGoal ? GameFeedback.win() : GameFeedback.wrong();
    } else if (result.gained > 0) {
      GameFeedback.correct();
    } else {
      GameFeedback.tap();
    }
    if (!spoken) return;
    final t = result.spawned;
    context.announce(
      [
        if (result.gained > 0) l.gameMergeGained(Fmt.number(result.gained)),
        if (t != null) l.gameMergeSpawned(t.value, t.row + 1, t.col + 1),
      ].join('. '),
    );
  }

  KeyEventResult _onKey(KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final direction = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowUp => MergeDirection.up,
      LogicalKeyboardKey.arrowDown => MergeDirection.down,
      LogicalKeyboardKey.arrowLeft => MergeDirection.left,
      LogicalKeyboardKey.arrowRight => MergeDirection.right,
      _ => null,
    };
    if (direction == null) return KeyEventResult.ignored;
    _move(direction);
    return KeyEventResult.handled;
  }

  /// Süren oyun silineceği için sorulur; daha hamle yapılmadıysa sorulmaz.
  Future<void> _restart() async {
    final l = context.l10n;
    if (_vm.score > 0) {
      final ok = await showConfirmSheet(
        context,
        title: l.gameMergeRestartTitle,
        message: l.gameMergeRestartBody,
        confirmLabel: l.gameMergeRestart,
      );
      if (!ok || !mounted) return;
    }
    _vm.restart();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final vm = context.watch<MergeViewModel>();
    final playing = vm.phase == MergePhase.playing;
    if (playing && !vm.settling) _justEnded = false;
    return GameScaffold(
      title: _title(l),
      accent: GameLook.tileOf(p, GameIds.merge2048),
      onHelp: () => GameIntro.show(context, title: _title(l), steps: _steps(l), gameId: GameIds.merge2048),
      actions: [
        if (playing)
          GameBarButton(
            icon: AppIcons.refresh,
            semanticLabel: l.gameMergeRestart,
            onPressed: () => unawaited(_restart()),
          ),
      ],
      celebration: CelebrationOverlay(
        play: _justEnded && (vm.phase == MergePhase.won || (!playing && vm.newRecord)),
        haptic: false,
      ),
      scrollable: !playing,
      padding: playing ? const EdgeInsets.fromLTRB(AppSpacing.screenH, 4, AppSpacing.screenH, 16) : null,
      body: playing
          ? Focus(
              key: const ValueKey('play'),
              autofocus: true,
              onKeyEvent: (_, e) => _onKey(e),
              child: _Play(vm: vm, game: widget.game, onMove: _move),
            )
          : _Result(key: ValueKey(vm.phase), vm: vm, game: widget.game),
    );
  }
}

class _Play extends StatelessWidget {
  const _Play({required this.vm, required this.onMove, this.game});

  final MergeViewModel vm;
  final Game? game;
  final ValueChanged<MergeDirection> onMove;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return GameBoardLayout(
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GameStatBar(
            children: [
              GameStatChip(icon: AppIcons.sparkle, value: Fmt.number(vm.score), label: l.gameFrameStatScore),
              GameStatChip(
                icon: AppIcons.trophy,
                value: Fmt.number(vm.best),
                label: l.gameFrameStatBest,
                color: p.accentText,
              ),
            ],
          ),
          MergeGoal(vm: vm, game: game),
        ],
      ),
      board: GameShake(
        trigger: vm.stuck,
        distance: 5,
        child: MergeBoardView(
          board: vm.board,
          semanticLabel: l.gameMergeBoard(MergeBoardView.rowsOf(l, vm.board)),
          onMove: onMove,
        ),
      ),
      bottom: MergeControls(onMove: onMove),
    );
  }
}

/// Sonuç: 2048 yapıldıysa kutlama ve "Devam et"; hamle kalmadıysa puan, en büyük karo, en iyi. Son tahta küçük önizlemede.
class _Result extends StatelessWidget {
  const _Result({super.key, required this.vm, this.game});

  final MergeViewModel vm;
  final Game? game;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final won = vm.phase == MergePhase.won;
    final highest = vm.board.highest;
    return GameResultPanel(
      success: vm.reachedGoal || vm.newRecord,
      badgeIcon: vm.reachedGoal || vm.newRecord ? null : GameIcons.merge2048,
      highlight: vm.newRecord ? l.gameMergeNewRecord : null,
      headline: won ? l.gameMergeWon : l.gameMergeOver,
      caption: won ? (vm.canKeepGoing ? l.gameMergeWonBody : null) : l.gameMergeOverBody,
      stats: [
        GameStat(label: l.gameFrameStatScore, value: Fmt.number(vm.score), countTo: vm.score),
        GameStat(label: l.gameMergeHighest, value: '$highest'),
        GameStat(label: l.gameFrameStatBest, value: Fmt.number(vm.best)),
      ],
      preview: Center(
        child: SizedBox.square(
          dimension: 200,
          child: MergeBoardView(
            board: vm.board,
            semanticLabel: l.gameMergeFinalBoard(MergeBoardView.rowsOf(l, vm.board)),
          ),
        ),
      ),
      note: vm.goalPassed || earnableNow(game) <= 0 ? null : GameThresholdNote(text: l.gameGoalMissedMerge(vm.threshold)),
      next: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (vm.canKeepGoing) ...[
            AppButton(label: l.gameMergeKeepGoing, icon: AppIcons.play, onPressed: vm.keepGoing),
            const SizedBox(height: 10),
            AppButton.outline(label: l.gameMergeRestart, icon: AppIcons.refresh, onPressed: vm.restart),
          ] else
            AppButton(label: l.gameMergeAgain, icon: AppIcons.refresh, onPressed: vm.restart),
        ],
      ),
      shareText: l.gameMergeShareText(Fmt.number(vm.score), '$highest'),
      game: game,
      result: vm.result,
      submitting: vm.submitting,
      submitFailed: vm.submitFailed,
      onRetry: vm.retrySubmit,
    );
  }
}
