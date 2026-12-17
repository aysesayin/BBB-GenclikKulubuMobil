import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/word_rules.dart';

/// Harf durumunun renkleri. Renk körlüğü için renk tek ipucu değildir: isabet köşe işaretli dolu kutu,
/// "var" noktalı çerçeveli, "yok" düz soluk kutu ([WordStateDecoration]).
abstract final class WordColors {
  static Color fill(AppPalette p, LetterState s) => switch (s) {
    LetterState.hit => p.grn,
    LetterState.present => p.yel,
    LetterState.absent => p.line,
  };

  static Color text(AppPalette p, LetterState s) => s == LetterState.absent ? p.mut : p.onTile;
}

/// Tahmin açılışının zaman çizelgesi (ms). Kutular sırayla döner; kazanınca satır dalgalanır, sonra sonuç gelir.
abstract final class WordReveal {
  /// İki kutunun dönüşe başlaması arasındaki süre.
  static const stagger = 250;

  /// Tek kutunun dönüşü.
  static const flip = 300;

  /// Bütün satırın açılışı.
  static const reveal = (WordRules.length - 1) * stagger + flip;

  /// Kazanan satırın dalgası: kısa bekleme, kutular arası gecikme, tek kutunun zıplaması.
  static const waveDelay = 80;
  static const waveStagger = 80;
  static const bounce = 320;
  static const waveStart = reveal + waveDelay;

  /// Açılış (ve dalga) bittikten sonra sonuç ekranından önce satırın görünür kaldığı süre.
  static const wonTotal = waveStart + (WordRules.length - 1) * waveStagger + bounce + 300;
  static const lostTotal = reveal + 600;

  /// [ms] anında [i]. kutunun dönüş ilerlemesi (0..1).
  static double flipAt(double ms, int i) => Curves.easeInOut.transform(((ms - i * stagger) / flip).clamp(0.0, 1.0));

  /// [ms] anında [i]. kutunun dalga yüksekliği (0..1..0).
  static double liftAt(double ms, int i) {
    final t = ((ms - waveStart - i * waveStagger) / bounce).clamp(0.0, 1.0);
    return math.sin(math.pi * Curves.easeOut.transform(t));
  }
}

/// Durumun şekil işaretlerini çizer: isabette sağ üst köşe üçgeni, "var"da noktalı iç çerçeve.
/// Ağaç her durumda aynı kalır (alttaki kutunun renk geçişi kesilmesin); [animate] ise durum değişince işaret
/// kısa bir solmayla gelir (ilk çizimde ve "Hareketi azalt"ta hemen).
class WordStateDecoration extends StatefulWidget {
  const WordStateDecoration({super.key, required this.state, required this.radius, required this.child, this.animate = false});

  final LetterState? state;
  final double radius;
  final Widget child;
  final bool animate;

  @override
  State<WordStateDecoration> createState() => _WordStateDecorationState();
}

class _WordStateDecorationState extends State<WordStateDecoration> with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(vsync: this, duration: AppDurations.fast, value: 1);

  @override
  void didUpdateWidget(WordStateDecoration old) {
    super.didUpdateWidget(old);
    if (old.state == widget.state) return;
    if (widget.animate && !context.reduceMotion) {
      _fade.forward(from: 0);
    } else {
      _fade.value = 1;
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = widget.state;
    final marked = s != null && s != LetterState.absent;
    return AnimatedBuilder(
      animation: _fade,
      child: widget.child,
      builder: (context, child) => CustomPaint(
        foregroundPainter: marked ? _StateMarkPainter(state: s, color: p.onTile, radius: widget.radius, opacity: _fade.value) : null,
        child: child,
      ),
    );
  }
}

class _StateMarkPainter extends CustomPainter {
  _StateMarkPainter({required this.state, required this.color, required this.radius, required this.opacity});

  final LetterState state;
  final Color color;
  final double radius, opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final unit = size.shortestSide;
    if (state == LetterState.hit) {
      // Sağ üst köşede küçük dolu üçgen.
      final m = (unit * .3).clamp(6.0, 16.0);
      final inset = (unit * .08).clamp(2.0, 5.0);
      final path = Path()
        ..moveTo(size.width - inset - m, inset)
        ..lineTo(size.width - inset, inset)
        ..lineTo(size.width - inset, inset + m)
        ..close();
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: .7 * opacity));
      return;
    }
    // "Var": içten noktalı çerçeve.
    final inset = (unit * .09).clamp(2.5, 5.0);
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(inset, inset, size.width - 2 * inset, size.height - 2 * inset),
      Radius.circular((radius - inset).clamp(2.0, math.max(2.0, radius))),
    );
    final paint = Paint()..color = color.withValues(alpha: .75 * opacity);
    final dot = (unit * .045).clamp(1.2, 2.4);
    final metric = (Path()..addRRect(r)).computeMetrics().first;
    final step = dot * 3.2;
    for (var d = 0.0; d < metric.length; d += step) {
      final t = metric.getTangentForOffset(d);
      if (t != null) canvas.drawCircle(t.position, dot, paint);
    }
  }

  @override
  bool shouldRepaint(_StateMarkPainter old) =>
      old.state != state || old.color != color || old.radius != radius || old.opacity != opacity;
}

/// Izgaradaki tek harf kutusu: çerçevenin karosu ([GameSurface]); dönüş, büyüme ve dalga onun çevresinde.
///
/// Harf yazılınca kısa bir büyüyüp geri gelme oynar; [flip] verilirse kutu yatay eksende döner ve
/// yarısında durum rengine geçer; [lift] kazanan satırın dalgasında kutuyu yukarı kaldırır.
/// "Hareketi azalt"ta hepsi kapalıdır, son hâl hemen görünür.
class WordTile extends StatefulWidget {
  const WordTile({
    super.key,
    required this.size,
    required this.index,
    this.letter,
    this.state,
    this.active = false,
    this.flip,
    this.lift = 0,
  });

  final double size;

  /// 1'den başlayan harf sırası (ekran okuyucu için).
  final int index;
  final String? letter;
  final LetterState? state;

  /// Yazılmakta olan satırda dolu kutu (koyu çerçeve).
  final bool active;

  /// Açılış dönüşünün ilerlemesi (0..1); null → dönmüyor. 0,5'ten önce yazılmış hâl, sonra [state] görünür.
  final double? flip;

  /// Dalga yüksekliği (0..1), kutu boyunun en çok beşte biri kadar.
  final double lift;

  @override
  State<WordTile> createState() => _WordTileState();
}

class _WordTileState extends State<WordTile> with SingleTickerProviderStateMixin {
  late final AnimationController _bump = AnimationController(vsync: this, duration: const Duration(milliseconds: 160));

  @override
  void didUpdateWidget(WordTile old) {
    super.didUpdateWidget(old);
    final typed = old.letter == null && widget.letter != null && widget.state == null;
    if (typed && !context.reduceMotion) _bump.forward(from: 0);
  }

  @override
  void dispose() {
    _bump.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final reduce = context.reduceMotion;
    final size = widget.size;
    final ch = widget.letter;
    final f = reduce ? null : widget.flip;
    // Dönüşün ilk yarısında yazılmış (renksiz) yüz, ikinci yarısında durum yüzü.
    final front = f != null && f < .5;
    final s = front ? null : widget.state;
    final active = front || widget.active;
    final radius = size * .2;
    final label = ch == null
        ? l.gameWordTileEmpty(widget.index)
        : switch (s) {
            null => l.gameWordTileTyped(widget.index, ch),
            LetterState.hit => l.gameWordTileHit(widget.index, ch),
            LetterState.present => l.gameWordTilePresent(widget.index, ch),
            LetterState.absent => l.gameWordTileAbsent(widget.index, ch),
          };
    // Çerçevenin karo tonları: boş yuva sönük, yazılan harf düz (koyu çerçeve), isabet doğru, "yok" kilitli.
    // İsabet / var / yok dolguları oyunun kendi renkleri (paylaşımdaki 🟩🟨⬛ ile aynı).
    final tone = switch (s) {
      null => ch == null ? GameSurfaceTone.muted : GameSurfaceTone.plain,
      LetterState.hit => GameSurfaceTone.correct,
      LetterState.present => GameSurfaceTone.plain,
      LetterState.absent => GameSurfaceTone.locked,
    };
    final fill = s == null ? null : WordColors.fill(p, s);
    final border = fill ?? (ch == null ? p.line : (active ? p.ink : null));
    // Ön ve arka yüz ayrı öğe: dönüşün yarısında arka yüz son rengiyle başlar (ton geçişi dönüşe karışmaz).
    final face = KeyedSubtree(
      key: ValueKey<bool>(front),
      child: WordStateDecoration(
        state: s,
        radius: radius,
        child: SizedBox.square(
          dimension: size,
          child: GameSurface(
            tone: tone,
            color: fill,
            borderColor: border,
            radius: radius,
            child: Center(
              child: ch == null
                  ? null
                  : Padding(
                      padding: EdgeInsets.all(size * .1),
                      child: FittedBox(
                        child: Text(
                          ch,
                          // Kutu boyutu zaten ekrana göre ölçeklenir; sistem yazı ölçeği kutudan taşırmasın.
                          textScaler: TextScaler.noScaling,
                          style: AppTypography.display(size * .52, color: s == null ? p.ink : WordColors.text(p, s), height: 1),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
    final angle = f == null ? 0.0 : (front ? f : f - 1) * math.pi;
    final lift = reduce ? 0.0 : widget.lift;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Transform.translate(
        offset: Offset(0, -lift * size * .2),
        child: AnimatedBuilder(
          animation: _bump,
          child: Transform(
            alignment: Alignment.center,
            // Dönmüyorken düz birim matris: perspektifli matris her kutuya ayrı katman açtırırdı.
            transform: f == null
                ? Matrix4.identity()
                : (Matrix4.identity()
                    ..setEntry(3, 2, .0012)
                    ..rotateX(angle)),
            child: face,
          ),
          builder: (context, child) => Transform.scale(scale: 1 + .08 * math.sin(math.pi * _bump.value), child: child),
        ),
      ),
    );
  }
}

/// Bir tahmin satırı (5 kutu). [clock] verilirse (açılış anından beri geçen ms) kutular sırayla döner;
/// [wave] ise açılıştan sonra dalgalanır.
class WordRow extends StatelessWidget {
  const WordRow({
    super.key,
    required this.row,
    required this.tileSize,
    required this.gap,
    this.letters = '',
    this.states,
    this.active = false,
    this.clock,
    this.wave = false,
  });

  /// 1'den başlayan satır numarası.
  final int row;
  final double tileSize, gap;
  final String letters;
  final List<LetterState>? states;
  final bool active;
  final Animation<double>? clock;
  final bool wave;

  Widget _row(BuildContext context, double? ms) {
    final chars = letters.split('');
    return Semantics(
      container: true,
      label: context.l10n.gameWordRow(row),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < WordRules.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            WordTile(
              size: tileSize,
              index: i + 1,
              letter: i < chars.length && chars[i].isNotEmpty ? chars[i] : null,
              state: states?[i],
              active: active,
              flip: ms == null || states == null ? null : WordReveal.flipAt(ms, i),
              lift: ms == null || !wave ? 0 : WordReveal.liftAt(ms, i),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = clock;
    // Ağaç saat olsa da olmasa da aynı: açılış başlayıp bitince kutular yeniden kurulmaz.
    return AnimatedBuilder(
      animation: c ?? const AlwaysStoppedAnimation<double>(0),
      builder: (context, _) => _row(context, c?.value),
    );
  }
}

/// "Nasıl oynanır?" sayfasındaki örnek: küçük kutu + kısa açıklama.
class WordLegendChip extends StatelessWidget {
  const WordLegendChip({super.key, required this.letter, required this.state, required this.text, this.size = 30});

  final String letter;
  final LetterState state;
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(child: WordTile(size: size, index: 1, letter: letter, state: state)),
        const SizedBox(width: 8),
        Flexible(child: Text(text, style: AppTypography.body(14, weight: FontWeight.w700, color: p.ink, height: 1.3))),
      ],
    );
  }
}
