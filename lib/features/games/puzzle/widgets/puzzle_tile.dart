import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../widgets/frame/frame.dart';
import 'puzzle_motion.dart';

/// Tek parça: resmin [piece]. dilimi, [GameSurface] içinde. Seçili ya da sürüklenen parça hafifçe kalkar (büyür,
/// yumuşak gölge, turkuaz çerçeve, sol üstte iki oklu "yer değiştir" rozeti), bırakılacak yer çöker (seçili tonu).
/// Doğru yerine gelince kısa bir parıltıyla oturur (doğru tonu), sonra kilitli tonda kalır; sağ altta yeşil onay
/// rozeti. Durum hem renkle hem işaretle belli. [closed] çözümde 0→1: çerçeve ve rozetler söner.
class PuzzleTile extends StatefulWidget {
  const PuzzleTile({
    super.key,
    required this.piece,
    required this.n,
    required this.tile,
    required this.radius,
    required this.closed,
    required this.picture,
    required this.placed,
    required this.lifted,
    required this.sunk,
  });

  final int piece, n;
  final double tile, radius, closed;
  final Widget picture;
  final bool placed, lifted, sunk;

  @override
  State<PuzzleTile> createState() => _TileState();
}

class _TileState extends State<PuzzleTile> with SingleTickerProviderStateMixin {
  late final AnimationController _settle = AnimationController(vsync: this, duration: PuzzleMotion.settle, value: 1);

  @override
  void didUpdateWidget(PuzzleTile old) {
    super.didUpdateWidget(old);
    if (widget.placed && !old.placed) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _settle.value = 1;
      } else {
        _settle.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final w = widget;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final row = w.piece ~/ w.n;
    final col = w.piece % w.n;
    double at(int i) => w.n == 1 ? 0 : -1 + 2 * i / (w.n - 1);
    final r = BorderRadius.circular(w.radius);
    final slice = OverflowBox(
      minWidth: w.tile * w.n,
      maxWidth: w.tile * w.n,
      minHeight: w.tile * w.n,
      maxHeight: w.tile * w.n,
      alignment: Alignment(at(col), at(row)),
      child: w.picture,
    );
    final shadow = p.isDark ? p.night.withValues(alpha: .6) : p.onTile.withValues(alpha: .26);
    final lift = reduce ? Duration.zero : PuzzleMotion.lift;
    final badge = (w.tile * .24).clamp(14.0, 22.0);
    return AnimatedBuilder(
      animation: _settle,
      child: slice,
      builder: (context, slice) {
        final t = _settle.value;
        final glowing = w.placed && t > PuzzleMotion.settleGlowFrom && t < 1;
        // Parıltı: kayma bitince 0→1→0.
        final glow = glowing
            ? math.sin((t - PuzzleMotion.settleGlowFrom) / (1 - PuzzleMotion.settleGlowFrom) * math.pi)
            : 0.0;
        final mark = w.placed ? const Interval(.7, 1, curve: Curves.easeOut).transform(t) * (1 - w.closed) : 0.0;
        final tone = w.lifted || w.sunk
            ? GameSurfaceTone.selected
            : w.placed
            ? (glowing ? GameSurfaceTone.correct : GameSurfaceTone.locked)
            : GameSurfaceTone.plain;
        // Çözümde çerçeve söner: resim tek parça.
        final border = w.closed > 0 ? GameSurface.colorsOf(p, tone).border.withValues(alpha: 1 - w.closed) : null;
        return Transform.scale(
          scale: 1 + .05 * glow,
          child: AnimatedScale(
            scale: w.lifted ? 1.07 : (w.sunk ? .93 : 1),
            duration: lift,
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: lift,
              decoration: BoxDecoration(
                borderRadius: r,
                boxShadow: [
                  BoxShadow(
                    color: w.lifted ? shadow : shadow.withValues(alpha: 0),
                    blurRadius: 16,
                    offset: Offset(0, w.lifted ? 6 : 0),
                  ),
                ],
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: r,
                  boxShadow: [
                    if (glow > 0)
                      BoxShadow(
                        color: p.success.withValues(alpha: .6 * glow),
                        blurRadius: 14 * glow,
                        spreadRadius: 1.5 * glow,
                      ),
                  ],
                ),
                child: GameSurface(
                  tone: tone,
                  radius: w.radius,
                  borderColor: border,
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      slice!,
                      if (glow > 0) ColoredBox(color: p.paper.withValues(alpha: .38 * glow)),
                      // Seçili: sol üstte "yer değiştir" rozeti.
                      Positioned(
                        left: 4,
                        top: 4,
                        child: AnimatedOpacity(
                          opacity: w.lifted && !w.sunk && w.closed == 0 ? 1 : 0,
                          duration: lift,
                          child: _Badge(size: badge, fill: p.teal, icon: puzzleSwapIcon),
                        ),
                      ),
                      if (mark > 0)
                        Positioned(
                          right: 4,
                          bottom: 4,
                          child: Opacity(
                            opacity: mark,
                            child: _Badge(size: badge, fill: p.success, icon: AppIcons.check),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Parça köşesindeki küçük durum rozeti: dolgulu daire, yüzey renginde ince halka ve ikon (açık / koyu temada okunur).
class _Badge extends StatelessWidget {
  const _Badge({required this.size, required this.fill, required this.icon});

  final double size;
  final Color fill;
  final String icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(color: p.sf, width: 1.5),
        boxShadow: GameSurface.softShadow(p),
      ),
      child: AppIcon(icon, size: size * .6, color: p.sf, strokeWidth: 3),
    );
  }
}
