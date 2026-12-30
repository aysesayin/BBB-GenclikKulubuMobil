import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../data/game_records.dart';
import '../../view_model/game_reward_mixin.dart' show panelThresholdOf;
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart' show GameTextX, earnableNow;
import '../view_model/math_sprint_view_model.dart';
import '../widgets/sprint_result.dart';
import '../widgets/sprint_run_body.dart';
import '../widgets/sprint_start_card.dart';

/// Hızlı Hesap — oyun çerçevesinde ([GameScaffold]) tam ekran. Başlangıç kartı ("Başla") → 3-2-1 → 60 saniyelik koşu:
/// üstte süre / doğru / seri, ortada işlem, altta dört büyük seçenek. Doğru +1 ve sıradaki soru hemen gelir; yanlış
/// süreden 3 saniye düşer, seriyi sıfırlar, kart sallanır ve doğru cevap kısa süre gösterilir. Süre dolunca ortak sonuç
/// paneli ([GameResultPanel]): doğru, yanlış, doğruluk, en iyi; yeni rekorda ve puan alınca kutlama. Sınırsız;
/// rekor cihazda ([GameRecords]).
///
/// Zamanı ekranın `Ticker`'ı sürer (ekran kapanınca durur). Uygulama arka plana geçince ya da "?" açılınca koşu
/// duraklar, "Devam et" görünür. Süre sınırı oyunun özüdür (WCAG 2.2.1 gerçek zamanlı etkinlik istisnası).
class MathSprintView extends StatelessWidget {
  const MathSprintView({super.key, this.game, this.records, this.repository, this.random, this.store});

  /// Katalogdaki oyun (derin bağlantıda null).
  final Game? game;

  /// Testler için (verilmezse servis bulucudan).
  final GameRecords? records;
  final GamesRepository? repository;
  final math.Random? random;

  /// Tanıtımın "görüldü" kaydı (verilmezse servis bulucudan).
  final CacheStore? store;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => MathSprintViewModel(
      records: records,
      repository: repository,
      threshold: panelThresholdOf(GameIds.mathSprint),
      random: random,
    ),
    child: _Body(game: game, store: store),
  );
}

/// "Nasıl oynanır?" adımları: ilk açılış tanıtımı ve "?" düğmesi.
List<GameIntroStep> _introSteps(AppLocalizations l) => [
  GameIntroStep(icon: GameIcons.mathSprint, text: l.gameSprintIntro1),
  GameIntroStep(icon: AppIcons.clock, text: l.gameSprintIntro2),
  GameIntroStep(icon: AppIcons.trophy, text: l.gameSprintIntro3),
];

class _Body extends StatefulWidget {
  const _Body({this.game, this.store});

  final Game? game;
  final CacheStore? store;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> with SingleTickerProviderStateMixin {
  /// Bir karede en çok bu kadar süre ilerler: takılan / susturulan karede süre bir anda erimez.
  static const _maxStep = Duration(seconds: 1);

  late final MathSprintViewModel _vm = context.read<MathSprintViewModel>();
  late final Ticker _ticker;
  late final AppLifecycleListener _lifecycle;
  Duration _last = Duration.zero;
  SprintPhase _seenPhase = SprintPhase.ready;
  bool _seenHurry = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _vm.addListener(_onVm);
    // Uygulama öne çıkmış değilse (bildirim perdesi, uygulama değiştirme, arka plan) süre durur.
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) {
        if (s != AppLifecycleState.resumed) _vm.pause();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        GameIntro.maybeShowOnce(
          context,
          gameId: GameIds.mathSprint,
          title: _title(context),
          steps: _introSteps(context.l10n),
          store: widget.store,
        ),
      );
    });
  }

  @override
  void dispose() {
    _vm.removeListener(_onVm);
    _lifecycle.dispose();
    _ticker.dispose();
    super.dispose();
  }

  String _title(BuildContext context) => widget.game?.localTitle(context.l10n) ?? context.l10n.gameNameMathSprint;

  void _onTick(Duration elapsed) {
    final dt = elapsed - _last;
    _last = elapsed;
    _vm.advance(dt > _maxStep ? _maxStep : dt);
  }

  /// Ticker'ı evreye göre açar / kapar; son saniyeleri ve sonucu ekran okuyucuya söyler, yeni rekorda titreşir.
  void _onVm() {
    if (_vm.ticking && !_ticker.isActive) {
      _last = Duration.zero;
      unawaited(_ticker.start());
    } else if (!_vm.ticking && _ticker.isActive) {
      _ticker.stop();
    }
    if (!mounted) return;
    final l = context.l10n;
    if (_vm.hurry && !_seenHurry) context.announce(l.gameSprintHurryAnnounce(_vm.secondsLeft));
    _seenHurry = _vm.hurry;
    if (_vm.phase == SprintPhase.finished && _seenPhase != SprintPhase.finished) {
      if (_vm.newRecord) GameFeedback.win();
      final text = l.gameSprintResultAnnounce(_vm.correct, _vm.wrong, _vm.accuracyPercent);
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? context.announce(text) : null);
    }
    _seenPhase = _vm.phase;
  }

  void _answer(int value) {
    final q = _vm.question;
    final ok = _vm.answer(value);
    if (ok == null || q == null) return;
    if (ok) {
      GameFeedback.correct();
    } else {
      GameFeedback.wrong();
      context.announce(context.l10n.gameSprintWrongAnnounce(q.answer, MathSprintViewModel.penalty.inSeconds));
    }
  }

  void _help() {
    _vm.pause();
    unawaited(
      GameIntro.show(context, title: _title(context), steps: _introSteps(context.l10n), gameId: GameIds.mathSprint),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<MathSprintViewModel>();
    final phase = vm.phase;
    return GameScaffold(
      title: _title(context),
      onHelp: _help,
      accent: GameLook.tileOf(context.palette, GameIds.mathSprint),
      actions: [
        if (vm.ticking) GameBarButton(icon: AppIcons.pause, semanticLabel: l.gameSprintPause, onPressed: vm.pause),
      ],
      scrollable: !vm.inRun,
      overlay: IgnorePointer(
        child: CelebrationOverlay(play: phase == SprintPhase.finished && (vm.newRecord || (vm.result?.awarded ?? 0) > 0), haptic: false),
      ),
      bottomBar: switch (phase) {
        SprintPhase.ready => AppButton(label: l.gameSprintStart, icon: AppIcons.play, onPressed: vm.start),
        SprintPhase.paused => AppButton(label: l.gameSprintResume, icon: AppIcons.play, onPressed: vm.resume),
        _ => null,
      },
      body: switch (phase) {
        SprintPhase.ready => SprintStartCard(
          record: vm.record,
          goal: switch (earnableNow(widget.game)) {
            > 0 && final reward => GameGoalLine(goal: l.gameGoalSprint(vm.threshold), reward: reward),
            _ => null,
          },
        ),
        SprintPhase.finished => SprintResult(vm: vm, game: widget.game, onPlayAgain: vm.start),
        _ => SprintRunBody(vm: vm, onAnswer: _answer),
      },
    );
  }
}
