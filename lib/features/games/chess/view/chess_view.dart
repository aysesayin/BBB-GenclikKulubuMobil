import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/widgets/confirm_sheet.dart';
import '../../data/game_records.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart' show GameTextX, earnableNow;
import '../view_model/chess_view_model.dart';
import '../widgets/chess_board_view.dart';
import '../widgets/chess_icons.dart';
import '../widgets/chess_play.dart';
import '../widgets/chess_setup.dart';
import '../widgets/chess_texts.dart';

/// Satranç — sınırsız; telefonu yenince günde bir kez puan. Rakip seçimi (telefon: üç zorluk; ya da aynı telefonda iki kişi) → tahta → ortak sonuç
/// paneli. Süren oyun saklanır, sayfa açılınca kaldığı yerden sürer.
class ChessView extends StatelessWidget {
  const ChessView({super.key, this.game, this.store, this.records, this.repository, this.engine, this.random});

  /// Katalogdaki oyun (derin bağlantıda null).
  final Game? game;

  /// Testler için (verilmezse servis bulucudan / telefonun kendi hamlesi / gerçek rastgele).
  final CacheStore? store;
  final GameRecords? records;
  final GamesRepository? repository;
  final ChessEngine? engine;
  final math.Random? random;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => ChessViewModel(
      store: store,
      records: records,
      repository: repository,
      engine: engine,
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
  late final ChessViewModel _vm = context.read<ChessViewModel>();

  /// Son bakılan hamle sayısı: artınca hamle (kişinin ya da telefonun) titretilir ve okunur.
  late int _ply = _vm.game.moves.length;

  @override
  void initState() {
    super.initState();
    _vm.addListener(_onChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        GameIntro.maybeShowOnce(
          context,
          gameId: GameIds.chess,
          title: _title(context.l10n),
          steps: _steps(context.l10n),
          store: widget.store,
        ),
      );
    });
  }

  @override
  void dispose() {
    _vm.removeListener(_onChange);
    super.dispose();
  }

  String _title(AppLocalizations l) => widget.game?.localTitle(l) ?? l.gameNameChess;

  static List<GameIntroStep> _steps(AppLocalizations l) => [
    GameIntroStep(icon: ChessIcons.board, text: l.gameChessIntro1),
    GameIntroStep(icon: GameIcons.chess, text: l.gameChessIntro2),
    GameIntroStep(icon: AppIcons.sparkle, text: l.gameChessIntro3),
  ];

  void _onChange() {
    final game = _vm.game;
    final ply = game.moves.length;
    final played = ply > _ply;
    _ply = ply;
    if (!played || !mounted) return;
    final outcome = game.outcome;
    if (outcome == null) {
      game.lastCaptured != 0 || game.inCheck ? GameFeedback.correct() : GameFeedback.tap();
    } else if (_vm.humanWon == false) {
      GameFeedback.wrong();
    } else {
      outcome.isDraw ? GameFeedback.correct() : GameFeedback.win();
    }
    final l = context.l10n;
    context.announce([ChessTexts.spokenMove(l, game), ?ChessTexts.reason(l, outcome)].join('. '));
  }

  Future<void> _tap(int square) async {
    switch (_vm.tap(square)) {
      case ChessTap.selected || ChessTap.cleared:
        GameFeedback.select();
      case ChessTap.promotion:
        final piece = await showChessPromotion(context, white: _vm.game.whiteToMove);
        if (mounted) _vm.promote(piece);
      case ChessTap.moved || ChessTap.ignored:
        break;
    }
  }

  void _undo() {
    if (!_vm.undo()) return;
    GameFeedback.tap();
    context.announce(context.l10n.gameChessUndone);
  }

  /// Süren oyun silineceği için sorulur; daha hamle yapılmadıysa sorulmaz.
  Future<void> _newGame() async {
    final l = context.l10n;
    if (_vm.canUndo) {
      final ok = await showConfirmSheet(
        context,
        title: l.gameChessNewTitle,
        message: l.gameChessNewBody,
        confirmLabel: l.gameChessNew,
      );
      if (!ok || !mounted) return;
    }
    _vm.newGame();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final vm = context.watch<ChessViewModel>();
    final playing = vm.phase == ChessPhase.playing;
    return GameScaffold(
      title: _title(l),
      accent: GameLook.tileOf(p, GameIds.chess),
      onHelp: () => GameIntro.show(context, title: _title(l), steps: _steps(l), gameId: GameIds.chess),
      actions: [
        if (playing)
          GameBarButton(icon: AppIcons.refresh, semanticLabel: l.gameChessNew, onPressed: () => unawaited(_newGame())),
      ],
      celebration: CelebrationOverlay(play: vm.phase == ChessPhase.finished && _won(vm), haptic: false),
      scrollable: !playing,
      padding: playing ? const EdgeInsets.fromLTRB(AppSpacing.screenH, 4, AppSpacing.screenH, 16) : null,
      bottomBar: vm.phase == ChessPhase.setup
          ? AppButton(label: l.gameChessStart, icon: AppIcons.play, onPressed: vm.start)
          : null,
      body: switch (vm.phase) {
        ChessPhase.setup => ChessSetup(vm: vm, reward: earnableNow(widget.game)),
        ChessPhase.playing => ChessPlay(vm: vm, onTap: (s) => unawaited(_tap(s)), onUndo: _undo),
        ChessPhase.finished => _Result(vm: vm, game: widget.game),
      },
    );
  }

  /// Kutlanacak bitiş: telefona karşı kişinin galibiyeti, iki kişide herhangi bir mat.
  static bool _won(ChessViewModel vm) =>
      vm.mode == ChessMode.twoPlayers ? vm.game.whiteWon != null : (vm.humanWon ?? false);
}

/// Sonuç: kim, nasıl kazandı; hamle sayısı ve telefona karşı karne. Son konum küçük önizlemede.
class _Result extends StatelessWidget {
  const _Result({required this.vm, this.game});

  final ChessViewModel vm;
  final Game? game;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final phone = vm.mode == ChessMode.phone;
    final won = _BodyState._won(vm);
    final record = vm.record;
    return GameResultPanel(
      success: won,
      badgeIcon: won ? null : GameIcons.chess,
      headline: ChessTexts.headline(l, vm),
      caption: ChessTexts.reason(l, vm.game.outcome),
      stats: [
        GameStat(label: l.gameFrameStatMoves, value: '${vm.moveCount}', countTo: vm.moveCount),
        if (phone && record != null) ...[
          GameStat(label: l.gameChessWins, value: '${record.best}'),
          GameStat(label: l.gameChessPlays, value: '${record.plays}'),
        ],
      ],
      preview: Center(
        child: SizedBox.square(dimension: 232, child: ChessBoardView(vm: vm)),
      ),
      next: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(label: l.gameChessAgain, icon: AppIcons.refresh, onPressed: vm.start),
          const SizedBox(height: 10),
          AppButton.outline(label: l.gameChessChange, onPressed: vm.newGame),
        ],
      ),
      shareText: phone && won ? l.gameChessShareText(vm.moveCount, ChessTexts.level(l, vm.level)) : null,
      game: game,
      result: vm.result,
      submitting: vm.submitting,
      submitFailed: vm.submitFailed,
      onRetry: vm.retrySubmit,
    );
  }
}
