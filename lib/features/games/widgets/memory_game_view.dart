import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/di/locator.dart';
import '../../../core/storage/cache_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/games/game.dart';
import '../../../data/repositories/games_repository.dart';
import '../../../l10n/l10n.dart';
import '../memory/widgets/memory_card.dart';
import '../memory/widgets/memory_hud.dart';
import '../memory/widgets/memory_solved_preview.dart';
import '../memory/widgets/memory_style.dart';
import '../view_model/game_reward_mixin.dart' show panelThresholdOf;
import '../view_model/memory_game_view_model.dart';
import 'frame/frame.dart';
import 'game_icons.dart';
import 'game_reward_note.dart';

/// Hafıza Kartları (4×3) tam sayfa ([GameScaffold]), `GameRoutes.memory` ile açılır. Oyun alanı [MemoryGameBoard],
/// bitiş ekranı ortak [GameResultPanel].
class MemoryGameView extends StatelessWidget {
  const MemoryGameView({super.key, this.game, this.repository, this.store});

  final Game? game;

  /// Testler için (verilmezse servis bulucudan).
  final GamesRepository? repository;
  final CacheStore? store;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => MemoryGameViewModel(repository ?? sl<GamesRepository>(), gameId: game?.id ?? GameIds.memory, store: store ?? _store(), threshold: panelThresholdOf(GameIds.memory)),
    child: _MemoryFlow(game: game),
  );
}

CacheStore? _store() => sl.isRegistered<CacheStore>() ? sl<CacheStore>() : null;

/// "Nasıl oynanır?" adımları (ilk açılış tanıtımı ve "?" düğmesi).
List<GameIntroStep> _introSteps(AppLocalizations l) => [
  GameIntroStep(icon: GameIcons.memory, text: l.gameMemoryIntro1),
  GameIntroStep(icon: AppIcons.refresh, text: l.gameMemoryIntro2),
  GameIntroStep(icon: AppIcons.trophy, text: l.gameMemoryIntro3),
];

/// Oyun akışı: ilk açılışta tanıtım; oyun bitince (son çift görüldükten sonra) sonuç paneli. Görünüm modeli [Provider]
/// ile verilir.
class _MemoryFlow extends StatefulWidget {
  const _MemoryFlow({required this.game});

  final Game? game;

  @override
  State<_MemoryFlow> createState() => _MemoryFlowState();
}

class _MemoryFlowState extends State<_MemoryFlow> with SingleTickerProviderStateMixin {
  late final MemoryGameViewModel _vm = context.read<MemoryGameViewModel>();
  late final AnimationController _settle = AnimationController(vsync: this, duration: MemoryMotion.settle);
  late bool _wasFinished = _vm.finished;
  bool _still = false;

  @override
  void initState() {
    super.initState();
    _settle.value = _wasFinished ? 1 : 0;
    _settle.addStatusListener((_) => setState(() {}));
    _vm.addListener(_onChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(GameIntro.maybeShowOnce(context, gameId: GameIds.memory, title: _title(context), steps: _introSteps(context.l10n)));
    });
  }

  String _title(BuildContext context) => widget.game?.localTitle(context.l10n) ?? context.l10n.gameNameMemory;

  void _help() => GameIntro.show(context, title: _title(context), steps: _introSteps(context.l10n), gameId: GameIds.memory);

  /// Oyun bitince sonuç hemen değil, son çiftin dönüşü ve nabzı bittikten sonra gelir.
  void _onChange() {
    final finished = _vm.finished;
    if (finished == _wasFinished) return;
    _wasFinished = finished;
    if (finished && !_still) {
      _settle.forward(from: 0);
    } else {
      _settle.value = finished ? 1 : 0;
    }
  }

  @override
  void dispose() {
    _vm.removeListener(_onChange);
    _settle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MemoryGameViewModel>();
    _still = MediaQuery.disableAnimationsOf(context);
    // Yeni dağıtımda oyun alanı baştan kurulur: kartlar kapalı başlar, eski yüzler görünmez.
    final body = vm.finished && _settle.isCompleted
        ? _MemoryResult(key: const ValueKey('memory-result'), game: widget.game)
        : MemoryGameBoard(key: ValueKey(vm.round), reward: earnableNow(widget.game));
    return GameScaffold(
      title: _title(context),
      onHelp: _help,
      overlay: IgnorePointer(child: CelebrationOverlay(play: (vm.result?.awarded ?? 0) > 0, haptic: false)),
      body: body,
    );
  }
}

/// Hafıza Kartları oyun alanı: üstte hamle / süre / eşleşme / en iyi çipleri, ilerleme çubuğu ve ([reward] > 0 ise) puan
/// hedefi ("En çok 12 hamlede bitir"; sınır geçilince bunu söyler), altında tepside 4 sütunlu kart ızgarası (geniş ekranda ortalı, en çok 560 px). Kendi kabuğu yoktur ([MemoryGameView] onu
/// [GameScaffold] içine koyar). Görünüm modeli ([MemoryGameViewModel]) [Provider] ile verilir.
class MemoryGameBoard extends StatelessWidget {
  const MemoryGameBoard({super.key, this.reward = 0});

  /// Bugün kazanılabilecek BU'AN (0 → hedef satırı yok).
  final int reward;

  static const _maxWidth = 560.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<MemoryGameViewModel>();
    final names = memorySymbolNames(l);
    final tiles = memorySymbolTiles(p);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MemoryHud(vm: vm),
            if (reward > 0) ...[
              const SizedBox(height: 12),
              !vm.finished && vm.moves >= vm.threshold
                  ? GameRuleHint(text: l.gameGoalMemoryExceeded, exceeded: true)
                  : GameGoalLine(goal: l.gameGoalMemory(vm.threshold), reward: reward),
            ],
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                color: p.sf2,
                borderRadius: BorderRadius.circular(AppRadii.lg + 4),
                border: Border.all(color: p.line),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: .82,
                  children: [
                    for (var i = 0; i < vm.deck.length; i++)
                      MemoryCard(
                        up: vm.isFaceUp(i),
                        matched: vm.isMatched(i),
                        wrong: vm.isMismatched(i),
                        icon: memorySymbolIcon(vm.deck[i]),
                        name: names[vm.deck[i] % names.length],
                        color: tiles[vm.deck[i] % tiles.length],
                        label: _label(l, vm, i, names[vm.deck[i] % names.length]),
                        onTap: () => _flip(vm, i),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Kartı çevirir ve sonucun titreşimini verir: ilk kart seçim, eşleşme doğru (sonuncusu kazanma), eşleşmeyen yanlış.
  static void _flip(MemoryGameViewModel vm, int i) {
    final moves = vm.moves;
    // Durum çağrının eşzamanlı kısmında güncellenir; gönderim / kapanma beklemesi arka planda sürer.
    unawaited(vm.flip(i));
    if (!vm.isFaceUp(i)) return; // eşleşmeyen çift kapanırken dokunuş yok sayıldı
    if (vm.moves == moves) {
      GameFeedback.select();
    } else if (!vm.isMatched(i)) {
      GameFeedback.wrong();
    } else if (vm.finished) {
      GameFeedback.win();
    } else {
      GameFeedback.correct();
    }
  }

  /// Ekran okuyucu: kapalı kartın sırası, açık kartın sembolü, eşleşmişte "eşleşti".
  static String _label(AppLocalizations l, MemoryGameViewModel vm, int i, String name) {
    if (!vm.isFaceUp(i)) return l.gameMemoryCardHidden(i + 1);
    return vm.isMatched(i) ? l.gameMemoryCardMatched(name) : name;
  }
}

/// Bitiş: ortak sonuç paneli (hamle, süre, en iyi; küçük çözülmüş tahta; "Tekrar oyna"; paylaş; puan satırı).
class _MemoryResult extends StatelessWidget {
  const _MemoryResult({super.key, required this.game});

  final Game? game;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<MemoryGameViewModel>();
    final best = vm.best;
    // Puan gönderilemediyse panel "Tekrar dene" gösterir (puansız oyunda göstermez): o varken yeni oyun bu sonucu
    // bırakırdı, "Tekrar oyna" gizlenir.
    final retrying = vm.submitFailed && game?.reward != 0;
    return GameResultPanel(
      success: true,
      badgeIcon: GameIcons.memory,
      headline: vm.isNewBest ? l.gameMemoryNewBest : l.gameFrameWon,
      caption: l.gameMemoryDone,
      stats: [
        GameStat(label: l.gameFrameStatMoves, value: '${vm.moves}', countTo: vm.moves),
        GameStat.time(label: l.gameFrameStatTime, value: vm.elapsed),
        if (best != null) GameStat(label: l.gameFrameStatBest, value: '$best', countTo: best),
      ],
      preview: const MemorySolvedPreview(),
      note: vm.goalMet || earnableNow(game) <= 0 ? null : GameThresholdNote(text: l.gameGoalMissedMemory(vm.threshold)),
      next: retrying ? null : AppButton(label: l.gameMemoryAgain, size: AppButtonSize.medium, onPressed: vm.submitting ? null : vm.restart),
      shareText: l.gameMemoryShareText(vm.moves, GameStat.formatSeconds(vm.elapsed.inSeconds)),
      game: game,
      result: vm.result,
      submitting: vm.submitting,
      submitFailed: vm.submitFailed,
      onRetry: vm.retrySubmit,
    );
  }
}
