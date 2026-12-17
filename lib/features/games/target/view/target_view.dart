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
import '../../widgets/game_reward_note.dart' show GameTextX;
import '../data/target_puzzle.dart';
import '../view_model/target_view_model.dart';
import '../widgets/target_icons.dart';
import '../widgets/target_play.dart';
import '../widgets/target_result.dart';

/// Hedef Sayı — oyun çerçevesinde ([GameScaffold]) tam ekran. Üstte hedef kartı, altında 6 sayı (2×3) ve dört işlem;
/// sayı → işlem → sayı ile birleştirip hedefe ulaşılır. İsabette kutlama ve ortak sonuç paneli ([GameResultPanel]);
/// "Pes et" günün çözümünü gösterir. İlk açılışta "Nasıl oynanır?", "?" ile yeniden.
///
/// "Doğru" eşiği (hedefe en çok uzaklık, 0 = tam) panelden: [GameSettingsController] (kayıtlı değilse varsayılan). Eşik
/// > 0 ve oyun bugünün turundaysa yeterince yakın sonuçla bitirilebilir ([TargetPlay]).
class TargetView extends StatelessWidget {
  const TargetView({super.key, this.game, this.repository, this.store, this.puzzleOf});

  /// Katalogdaki oyun (derin bağlantıda null).
  final Game? game;

  /// Testler için (verilmezse servis bulucudan).
  final GamesRepository? repository;
  final CacheStore? store;

  /// Testler için günün bulmacası (verilmezse [TargetPuzzle.ofDay]).
  final TargetPuzzle Function(int dayNumber)? puzzleOf;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => TargetViewModel(
      repository ?? sl<GamesRepository>(),
      store ?? sl<CacheStore>(),
      puzzleOf: puzzleOf,
      threshold: sl.isRegistered<GameSettingsController>() ? sl<GameSettingsController>().thresholdOf(GameIds.target) : null,
    ),
    child: _Body(game: game, store: store),
  );
}

/// "Nasıl oynanır?" adımları: ilk açılış tanıtımı ve "?" düğmesi.
List<GameIntroStep> _introSteps(BuildContext context) {
  final l = context.l10n;
  return [
    GameIntroStep(icon: GameIcons.target, text: l.gameTargetIntro1),
    GameIntroStep(icon: TargetIcons.multiply, text: l.gameTargetIntro2, example: const _IntroExample()),
    GameIntroStep(icon: TargetIcons.undo, text: l.gameTargetIntro3),
  ];
}

class _Body extends StatefulWidget {
  const _Body({this.game, this.store});

  final Game? game;
  final CacheStore? store;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => mounted ? context.read<TargetViewModel>().checkDay() : null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        GameIntro.maybeShowOnce(
          context,
          gameId: GameIds.target,
          title: _title(context),
          steps: _introSteps(context),
          store: widget.store,
        ),
      );
    });
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  String _title(BuildContext context) => widget.game?.localTitle(context.l10n) ?? context.l10n.gameNameTarget;

  /// Oyun bugünün Günün Turu'nda mı (tur DI'da yoksa — testlerde — değil).
  static bool get _inTour => sl.isRegistered<DailyTourController>() && sl<DailyTourController>().today?.stepOf(GameIds.target) != null;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TargetViewModel>();
    return GameScaffold(
      title: _title(context),
      subtitle: dayLabelOf(vm.day, context.l10n.localeName),
      onHelp: () => GameIntro.show(context, title: _title(context), steps: _introSteps(context)),
      // Kazanma titreşimi dokunuşta / "… ile bitir" onayında (GameFeedback.win); kutlama yalnız bitiş anında.
      overlay: IgnorePointer(child: CelebrationOverlay(play: vm.finishedNow && vm.success, haptic: false)),
      body: vm.finished ? TargetResult(vm: vm, game: widget.game, inTour: _inTour) : TargetPlay(vm: vm, inTour: _inTour),
    );
  }
}

/// Tanıtımdaki küçük örnek: "50 × 4 = 200" karoları.
class _IntroExample extends StatelessWidget {
  const _IntroExample();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget chip(String text, {bool result = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: result ? p.purS : p.sf2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.line),
      ),
      child: Text(text, style: AppTypography.number(16, color: p.ink)),
    );
    const step = TargetStep(50, TargetOp.multiply, 4, 200);
    return Semantics(
      label: targetStepSpoken(context.l10n, step),
      child: ExcludeSemantics(
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            chip('50'),
            Text(step.op.symbol, style: AppTypography.number(18, color: p.mut)),
            chip('4'),
            Text('=', style: AppTypography.number(18, color: p.mut)),
            chip('200', result: true),
          ],
        ),
      ),
    );
  }
}
