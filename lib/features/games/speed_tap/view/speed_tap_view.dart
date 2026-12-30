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
import '../../data/game_records.dart';
import '../../view_model/game_reward_mixin.dart' show panelThresholdOf;
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart' show GameTextX, earnableNow;
import '../speed_tap_format.dart';
import '../view_model/speed_tap_view_model.dart';
import '../widgets/speed_tap_board.dart';
import '../widgets/speed_tap_hud.dart';
import '../widgets/speed_tap_result.dart';
import '../widgets/speed_tap_start_card.dart';

/// Hızlı Parmak — sınırsız refleks oyunu. Başlangıç kartı (puan hedefi, rekor, oynama sayısı, "Başla") → 3-2-1 → 5×5
/// ızgarada 1–25'e sırayla dokunma (üstte salise sayacı ve "Sıradaki") → ortak sonuç paneli (süre, hata, en iyi,
/// "Tekrar oyna", paylaş). Uygulama arka plana geçerse tur iptal olur ve başlangıç kartına dönülür.
class SpeedTapView extends StatelessWidget {
  const SpeedTapView({super.key, this.game, this.records, this.repository, this.clock, this.random, this.store});

  /// Katalogdaki oyun (derin bağlantıda null).
  final Game? game;

  /// Testler için (verilmezse servis bulucudan / gerçek saat ve rastgele).
  final GameRecords? records;
  final GamesRepository? repository;
  final Duration Function()? clock;
  final math.Random Function()? random;
  final CacheStore? store;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => SpeedTapViewModel(
      records: records,
      repository: repository,
      threshold: panelThresholdOf(GameIds.speedTap),
      clock: clock,
      random: random,
    ),
    child: _Body(game: game, store: store),
  );
}

/// "Nasıl oynanır?" adımları: ilk açılış tanıtımı ve "?" düğmesi.
List<GameIntroStep> _introSteps(AppLocalizations l) => [
  GameIntroStep(icon: GameIcons.speedTap, text: l.gameTapIntro1),
  GameIntroStep(icon: AppIcons.clock, text: l.gameTapIntro2),
  GameIntroStep(icon: AppIcons.trophy, text: l.gameTapIntro3),
];

class _Body extends StatefulWidget {
  const _Body({this.game, this.store});

  final Game? game;
  final CacheStore? store;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late final AppLifecycleListener _lifecycle;

  /// Bitişi (titreşim, duyuru) işlenen son koşu: her tur bir kez.
  int _handledRun = 0;

  @override
  void initState() {
    super.initState();
    // Arka plana geçince süre geçersiz olur (saat durmaz): tur iptal, başlangıç kartı.
    _lifecycle = AppLifecycleListener(onHide: () => mounted ? context.read<SpeedTapViewModel>().cancelRun() : null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        GameIntro.maybeShowOnce(
          context,
          gameId: GameIds.speedTap,
          title: _title(context),
          steps: _introSteps(context.l10n),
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

  String _title(BuildContext context) => widget.game?.localTitle(context.l10n) ?? context.l10n.gameNameSpeedTap;

  void _tap(int number) {
    final vm = context.read<SpeedTapViewModel>();
    switch (vm.tap(number)) {
      case SpeedTapOutcome.correct || SpeedTapOutcome.finished:
        GameFeedback.tap();
      case SpeedTapOutcome.wrong:
        GameFeedback.wrong();
        context.announce(context.l10n.gameTapWrongAnnounce);
      case SpeedTapOutcome.ignored:
        break;
    }
  }

  /// Bitiş anı: rekorda kazanma titreşimi, ekran okuyucuya süre ve hata.
  void _onFinished(SpeedTapViewModel vm) {
    _handledRun = vm.run;
    final l = context.l10n;
    final text = l.gameTapResultAnnounce(vm.mistakes, SpeedTapFormat.duration(vm.elapsed, l.localeName));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (vm.newRecord) GameFeedback.win();
      context.announce(text);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final vm = context.watch<SpeedTapViewModel>();
    final phase = vm.phase;
    final finished = phase == SpeedTapPhase.finished;
    final inRun = phase == SpeedTapPhase.countdown || phase == SpeedTapPhase.playing;
    if (finished && vm.run != _handledRun) _onFinished(vm);
    return GameScaffold(
      title: _title(context),
      accent: GameLook.tileOf(p, GameIds.speedTap),
      // Tur sürerken "?" yok (saat işlerken alt sayfa açılmasın); yerine "Baştan başla".
      onHelp: inRun ? null : () => GameIntro.show(context, title: _title(context), steps: _introSteps(l), gameId: GameIds.speedTap),
      actions: [
        if (inRun)
          AppIconButton(
            icon: AppIcons.refresh,
            semanticLabel: l.gameTapRestart,
            color: p.ink,
            background: p.sf,
            onPressed: vm.start,
          ),
      ],
      overlay: IgnorePointer(child: CelebrationOverlay(play: finished && (vm.newRecord || (vm.result?.awarded ?? 0) > 0), haptic: false)),
      scrollable: !inRun,
      bottomBar: phase == SpeedTapPhase.ready
          ? AppButton(label: l.gameTapStart, icon: GameIcons.speedTap, onPressed: vm.start)
          : null,
      body: switch (phase) {
        SpeedTapPhase.ready => SpeedTapStartCard(
          key: const ValueKey('ready'),
          record: vm.record,
          interrupted: vm.interrupted,
          goal: switch (earnableNow(widget.game)) {
            > 0 && final reward => GameGoalLine(goal: l.gameGoalTap(vm.threshold), reward: reward),
            _ => null,
          },
        ),
        SpeedTapPhase.countdown ||
        SpeedTapPhase.playing => _Playfield(key: const ValueKey('play'), vm: vm, onTap: _tap),
        SpeedTapPhase.finished => SpeedTapResult(key: const ValueKey('result'), vm: vm, game: widget.game),
      },
    );
  }
}

/// Oyun alanı: dikey ekranda üstte sayaç kartı, altında kalan alana sığan kare ızgara; yatay ekranda sayaç solda dar
/// sütunda (kendi içinde kayar), ızgara sağda.
class _Playfield extends StatelessWidget {
  const _Playfield({super.key, required this.vm, required this.onTap});

  final SpeedTapViewModel vm;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final board = SpeedTapBoard(vm: vm, onTap: onTap);
      if (c.maxWidth > c.maxHeight * 1.25) {
        final hudWidth = math.min(240.0, c.maxWidth - c.maxHeight - 16).clamp(160.0, 240.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: hudWidth,
              child: SingleChildScrollView(child: SpeedTapHud(vm: vm, compact: true)),
            ),
            const SizedBox(width: 16),
            Expanded(child: board),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SpeedTapHud(vm: vm),
          const SizedBox(height: 16),
          Expanded(child: board),
        ],
      );
    },
  );
}
