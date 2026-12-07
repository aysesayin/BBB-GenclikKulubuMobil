import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../l10n/l10n.dart';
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

/// Durumun şekil işaretlerini çizer: isabette sağ üst köşe üçgeni, "var"da noktalı iç çerçeve.
class WordStateDecoration extends StatelessWidget {
  const WordStateDecoration({super.key, required this.state, required this.radius, required this.child});

  final LetterState? state;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = state;
    if (s == null || s == LetterState.absent) return child;
    return CustomPaint(
      foregroundPainter: _StateMarkPainter(state: s, color: p.onTile, radius: radius),
      child: child,
    );
  }
}

class _StateMarkPainter extends CustomPainter {
  _StateMarkPainter({required this.state, required this.color, required this.radius});

  final LetterState state;
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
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
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: .7));
      return;
    }
    // "Var": içten noktalı çerçeve.
    final inset = (unit * .09).clamp(2.5, 5.0);
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(inset, inset, size.width - 2 * inset, size.height - 2 * inset),
      Radius.circular((radius - inset).clamp(2.0, radius)),
    );
    final paint = Paint()..color = color.withValues(alpha: .75);
    final dot = (unit * .045).clamp(1.2, 2.4);
    final metric = (Path()..addRRect(r)).computeMetrics().first;
    final step = dot * 3.2;
    for (var d = 0.0; d < metric.length; d += step) {
      final t = metric.getTangentForOffset(d);
      if (t != null) canvas.drawCircle(t.position, dot, paint);
    }
  }

  @override
  bool shouldRepaint(_StateMarkPainter old) => old.state != state || old.color != color || old.radius != radius;
}

/// Izgaradaki tek harf kutusu.
class WordTile extends StatelessWidget {
  const WordTile({super.key, required this.size, required this.index, this.letter, this.state, this.active = false});

  final double size;

  /// 1'den başlayan harf sırası (ekran okuyucu için).
  final int index;
  final String? letter;
  final LetterState? state;

  /// Yazılmakta olan satırda dolu kutu (koyu çerçeve).
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final s = state;
    final ch = letter;
    final radius = size * .2;
    final label = ch == null
        ? l.gameWordTileEmpty(index)
        : switch (s) {
            null => l.gameWordTileTyped(index, ch),
            LetterState.hit => l.gameWordTileHit(index, ch),
            LetterState.present => l.gameWordTilePresent(index, ch),
            LetterState.absent => l.gameWordTileAbsent(index, ch),
          };
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: WordStateDecoration(
        state: s,
        radius: radius,
        child: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : AppDurations.fast,
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: s == null ? p.sf : WordColors.fill(p, s),
            borderRadius: BorderRadius.circular(radius),
            border: s == null ? Border.all(color: ch != null && active ? p.ink : p.line, width: 2) : null,
          ),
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
    );
  }
}

/// Bir tahmin satırı (5 kutu).
class WordRow extends StatelessWidget {
  const WordRow({super.key, required this.row, required this.tileSize, required this.gap, this.letters = '', this.states, this.active = false});

  /// 1'den başlayan satır numarası.
  final int row;
  final double tileSize, gap;
  final String letters;
  final List<LetterState>? states;
  final bool active;

  @override
  Widget build(BuildContext context) {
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
            ),
          ],
        ],
      ),
    );
  }
}

/// Açıklama sayfasındaki örnek kutu + metin satırı.
class WordLegendRow extends StatelessWidget {
  const WordLegendRow({super.key, required this.letter, required this.state, required this.text});

  final String letter;
  final LetterState state;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        ExcludeSemantics(child: WordTile(size: 40, index: 1, letter: letter, state: state)),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: AppTypography.body(14, color: p.ink, height: 1.35))),
      ],
    );
  }
}
