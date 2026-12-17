import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/di/locator.dart';
import '../../../core/storage/cache_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/games/game.dart';
import '../../../data/repositories/games_repository.dart';
import '../../../l10n/l10n.dart';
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
    create: (_) => MemoryGameViewModel(repository ?? sl<GamesRepository>(), gameId: game?.id ?? GameIds.memory, store: store ?? _store()),
    child: _MemoryFlow(game: game),
  );
}

CacheStore? _store() => sl.isRegistered<CacheStore>() ? sl<CacheStore>() : null;

/// Hareket süreleri. "Hareketi azalt"ta (Kolay Mod dahil) hiçbiri oynamaz: son durum hemen çizilir.
abstract final class _Motion {
  /// Kartın yarım dönüşü (kapalı ↔ açık).
  static const flipMs = 250;

  /// Eşleşen çiftin kısa nabzı; ikinci kartın dönüşü bitince başlar. Sonra kart "tamam" görünümüne geçer.
  static const pulseMs = 220;

  static const flip = Duration(milliseconds: flipMs);
  static const match = Duration(milliseconds: flipMs + pulseMs);

  /// Son çift görünsün diye sonuç, son eşleşmeden bu kadar sonra gelir.
  static const settle = Duration(milliseconds: flipMs + pulseMs + 80);
}

const _cardRadius = 14.0;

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
  late final AnimationController _settle = AnimationController(vsync: this, duration: _Motion.settle);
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

  void _help() => GameIntro.show(context, title: _title(context), steps: _introSteps(context.l10n));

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
        : MemoryGameBoard(key: ValueKey(vm.round));
    return GameScaffold(
      title: _title(context),
      onHelp: _help,
      overlay: IgnorePointer(child: CelebrationOverlay(play: (vm.result?.awarded ?? 0) > 0, haptic: false)),
      body: body,
    );
  }
}

/// Hafıza Kartları oyun alanı: üstte hamle / süre / rekor şeridi, altta 4 sütunlu kart ızgarası. Kendi kabuğu yoktur
/// ([MemoryGameView] onu [GameScaffold] içine koyar). Görünüm modeli ([MemoryGameViewModel]) [Provider] ile verilir.
class MemoryGameBoard extends StatelessWidget {
  const MemoryGameBoard({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<MemoryGameViewModel>();
    final names = _symbolNames(l);
    final tiles = _symbolTiles(p);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _MemoryStats(),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: .82,
          children: [
            for (var i = 0; i < vm.deck.length; i++)
              _MemoryCard(
                up: vm.isFaceUp(i),
                matched: vm.isMatched(i),
                wrong: vm.isMismatched(i),
                icon: _symbolIcon(vm.deck[i]),
                color: tiles[vm.deck[i] % tiles.length],
                label: _label(l, vm, i, names[vm.deck[i] % names.length]),
                onTap: () => _flip(vm, i),
              ),
          ],
        ),
      ],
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

List<String> _symbolNames(AppLocalizations l) => [
  l.gameSymbolKoza,
  l.gameSymbolKilicKalkan,
  l.gameSymbolKaragoz,
  l.gameSymbolCami,
  l.gameSymbolTeleferik,
  l.gameSymbolKestane,
];

List<Color> _symbolTiles(AppPalette p) => [p.tile1, p.tile2, p.tile3, p.tile5, p.tile6, p.tile4];

String _symbolIcon(int symbol) => GameIcons.symbols[symbol % GameIcons.symbols.length];

/// Oyun sürerken hamle · süre · en iyi şeridi.
class _MemoryStats extends StatelessWidget {
  const _MemoryStats();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<MemoryGameViewModel>();
    final best = vm.best;
    final divider = VerticalDivider(width: 1, thickness: 1, indent: 4, endIndent: 4, color: p.line);
    return GameSurface(
      tone: GameSurfaceTone.muted,
      radius: 16,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _Stat(label: l.gameFrameStatMoves, value: '${vm.moves}'),
            ),
            divider,
            Expanded(
              child: _ElapsedStat(vm: vm, running: vm.started && !vm.finished),
            ),
            divider,
            Expanded(
              child: _Stat(
                label: l.gameFrameStatBest,
                value: best == null ? '–' : '$best',
                spoken: best == null ? l.gameMemoryBestNone : l.gameMemoryMoves(best),
                highlight: vm.isNewBest,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.spoken, this.highlight = false});

  final String label, value;

  /// Ekran okuyucunun değeri (ör. "–" yerine "Henüz yok").
  final String? spoken;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      label: context.l10n.gameFrameStat(label, spoken ?? value),
      excludeSemantics: true,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.label.copyWith(color: p.mut),
          ),
          const SizedBox(height: 2),
          // Büyük yazıda değer hücreye sığacak kadar küçülür (etiket ise satır kırar).
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, maxLines: 1, style: AppTypography.number(18, color: highlight ? p.successText : p.ink)),
          ),
        ],
      ),
    );
  }
}

/// Geçen süre; oyun sürerken yarım saniyede bir yenilenir, bitince son eşleşmedeki değerde durur.
class _ElapsedStat extends StatefulWidget {
  const _ElapsedStat({required this.vm, required this.running});

  final MemoryGameViewModel vm;
  final bool running;

  @override
  State<_ElapsedStat> createState() => _ElapsedStatState();
}

class _ElapsedStatState extends State<_ElapsedStat> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_ElapsedStat old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.running) {
      _tick ??= Timer.periodic(const Duration(milliseconds: 500), (_) => setState(() {}));
    } else {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Stat(label: context.l10n.gameFrameStatTime, value: GameStat.formatSeconds(widget.vm.elapsed.inSeconds));
}

/// Kart: dokununca perspektifli Y ekseninde döner; eşleşince kısa nabız atar ve "tamam" görünümünde (düz, soluk, köşede
/// onay) açık kalır; eşleşmeyen çift açılınca hafifçe sallanır, görünüm modeli kapatınca aynı dönüşle kapanır.
class _MemoryCard extends StatefulWidget {
  const _MemoryCard({
    required this.up,
    required this.matched,
    required this.wrong,
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final bool up, matched, wrong;
  final String icon, label;
  final Color color;
  final VoidCallback onTap;

  @override
  State<_MemoryCard> createState() => _MemoryCardState();
}

class _MemoryCardState extends State<_MemoryCard> with TickerProviderStateMixin {
  late final AnimationController _flip = AnimationController(vsync: this, duration: _Motion.flip, value: widget.up ? 1 : 0);

  // Eşleşme zaman çizelgesi: ikinci kartın dönüşü (bekleme) → nabız; bitince "tamam" görünümü.
  late final AnimationController _match = AnimationController(vsync: this, duration: _Motion.match, value: widget.matched ? 1 : 0);

  // Eşleşmeyen çift: ikinci kart açılınca ikisi birlikte sallanır.
  late final AnimationController _wrongHold = AnimationController(vsync: this, duration: _Motion.flip)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) setState(() => _shakes++);
    });
  late final Animation<double> _turn = CurvedAnimation(parent: _flip, curve: Curves.easeInOutCubic);
  late final Listenable _motion = Listenable.merge([_flip, _match]);
  int _shakes = 0;

  static const _pulseStart = _Motion.flipMs / (_Motion.flipMs + _Motion.pulseMs);

  @override
  void didUpdateWidget(_MemoryCard old) {
    super.didUpdateWidget(old);
    final still = MediaQuery.disableAnimationsOf(context);
    if (widget.up != old.up) {
      if (still) {
        _flip.value = widget.up ? 1 : 0;
      } else if (widget.up) {
        _flip.forward();
      } else {
        _flip.reverse();
      }
    }
    if (widget.matched != old.matched) {
      if (still || !widget.matched) {
        _match.value = widget.matched ? 1 : 0;
      } else {
        _match.forward(from: 0);
      }
    }
    if (widget.wrong && !old.wrong && !still) _wrongHold.forward(from: 0);
  }

  @override
  void dispose() {
    _flip.dispose();
    _match.dispose();
    _wrongHold.dispose();
    super.dispose();
  }

  double _pulseScale(double m) {
    if (m <= _pulseStart || m >= 1) return 1;
    return 1 + .07 * math.sin(math.pi * (m - _pulseStart) / (1 - _pulseStart));
  }

  @override
  Widget build(BuildContext context) {
    return Pressable(
      // Açık kart dokunulmaz (pasif): basınca küçülmez. Titreşimi oyun verir (sonuca göre).
      onTap: widget.up ? null : widget.onTap,
      borderRadius: BorderRadius.circular(_cardRadius),
      semanticLabel: widget.label,
      child: ExcludeSemantics(
        child: GameShake(
          trigger: _shakes,
          distance: 5,
          child: AnimatedBuilder(
            animation: _motion,
            builder: (context, _) {
              final t = _turn.value;
              final front = t >= .5;
              // Arka yüz 0 → 90°, ön yüz -90° → 0: dönüş tek yönde sürer, ön yüz aynalanmaz.
              final angle = front ? (t - 1) * math.pi : t * math.pi;
              return Transform.scale(
                scale: _pulseScale(_match.value),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .0015)
                    ..rotateY(angle),
                  child: front
                      ? _CardFace(
                          icon: widget.icon,
                          color: widget.color,
                          // Kırmızı çerçeve kart tam açılınca: dönerken belirmez.
                          wrong: widget.wrong && _flip.isCompleted,
                          done: widget.matched && _match.isCompleted,
                        )
                      : const _CardBack(),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CardFace extends StatelessWidget {
  const _CardFace({required this.icon, required this.color, required this.wrong, required this.done});

  final String icon;
  final Color color;
  final bool wrong;

  /// Eşleşmiş: düz ("kilitli" ton), soluk yüz, köşede onay.
  final bool done;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fade = MediaQuery.disableAnimationsOf(context) ? Duration.zero : GameSurface.toneDuration;
    return LayoutBuilder(
      builder: (context, c) {
        final side = c.biggest.shortestSide;
        final badge = (side * .26).clamp(14.0, 22.0);
        return GameSurface(
          tone: wrong
              ? GameSurfaceTone.wrong
              : done
              ? GameSurfaceTone.locked
              : GameSurfaceTone.plain,
          radius: _cardRadius,
          color: done ? Color.lerp(color, p.sf, .35) : color,
          borderColor: wrong || done ? null : Color.lerp(color, p.onTile, .16),
          child: SizedBox.expand(
            child: Stack(
              children: [
                Center(
                  child: AnimatedOpacity(
                    duration: fade,
                    opacity: done ? .6 : 1,
                    child: AppIcon(icon, size: side * .5, color: p.onTile, strokeWidth: 2),
                  ),
                ),
                Positioned(
                  top: 5,
                  right: 5,
                  child: AnimatedOpacity(
                    duration: fade,
                    opacity: done ? 1 : 0,
                    child: Container(
                      width: badge,
                      height: badge,
                      decoration: BoxDecoration(color: p.success, shape: BoxShape.circle),
                      alignment: Alignment.center,
                      child: AppIcon(AppIcons.check, size: badge * .64, color: p.sf, strokeWidth: 3),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Kapalı kartın arka yüzü: ince çerçeveli sakin dolgu, hafif çapraz desen ve ortada küçük mühür.
class _CardBack extends StatelessWidget {
  const _CardBack();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GameSurface(
      radius: _cardRadius,
      color: p.tealS,
      borderColor: p.teal.withValues(alpha: .28),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: _BackPattern(fill: p.tealS, lines: p.teal.withValues(alpha: .09), mark: p.teal.withValues(alpha: .55)),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _BackPattern extends CustomPainter {
  const _BackPattern({required this.fill, required this.lines, required this.mark});

  final Color fill, lines, mark;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = lines
      ..strokeWidth = 1;
    // İki yönlü çapraz ızgara.
    const gap = 10.0;
    final span = size.width + size.height;
    for (var d = -size.height; d < span; d += gap) {
      canvas
        ..drawLine(Offset(d, 0), Offset(d + size.height, size.height), line)
        ..drawLine(Offset(d + size.height, 0), Offset(d, size.height), line);
    }
    // Ortada mühür: halka ve içinde küçük baklava.
    final center = size.center(Offset.zero);
    final r = size.shortestSide * .17;
    canvas
      ..drawCircle(center, r + 3, Paint()..color = fill)
      ..drawCircle(
        center,
        r,
        Paint()
          ..color = mark
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    final k = r * .45;
    canvas.drawPath(
      Path()
        ..moveTo(center.dx, center.dy - k)
        ..lineTo(center.dx + k, center.dy)
        ..lineTo(center.dx, center.dy + k)
        ..lineTo(center.dx - k, center.dy)
        ..close(),
      Paint()..color = mark,
    );
  }

  @override
  bool shouldRepaint(_BackPattern old) => old.fill != fill || old.lines != lines || old.mark != mark;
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
      headline: vm.isNewBest ? l.gameMemoryNewBest : l.gameFrameWon,
      caption: l.gameMemoryDone,
      stats: [
        GameStat(label: l.gameFrameStatMoves, value: '${vm.moves}', countTo: vm.moves),
        GameStat.time(label: l.gameFrameStatTime, value: vm.elapsed),
        if (best != null) GameStat(label: l.gameFrameStatBest, value: '$best', countTo: best),
      ],
      preview: const _SolvedPreview(),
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

/// Sonuçta küçük çözülmüş tahta (süs; ekran okuyucu atlar).
class _SolvedPreview extends StatelessWidget {
  const _SolvedPreview();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final vm = context.watch<MemoryGameViewModel>();
    final tiles = _symbolTiles(p);
    return ExcludeSemantics(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 176),
          child: GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: .82,
            children: [
              for (final s in vm.deck)
                DecoratedBox(
                  decoration: BoxDecoration(color: tiles[s % tiles.length], borderRadius: BorderRadius.circular(8)),
                  child: LayoutBuilder(
                    builder: (context, c) => Center(
                      child: AppIcon(_symbolIcon(s), size: c.biggest.shortestSide * .55, color: p.onTile, strokeWidth: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
