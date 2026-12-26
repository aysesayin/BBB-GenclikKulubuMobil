import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../widgets/frame/frame.dart';
import 'memory_card_back.dart';
import 'memory_style.dart';

/// Kart: dokununca perspektifli Y ekseninde döner; eşleşince kısa nabız atar ve "tamam" görünümünde (yeşil çerçeve,
/// köşede onay rozeti) açık kalır; eşleşmeyen çift açılınca hafifçe sallanır (kırmızı çerçeve, köşede çarpı), görünüm
/// modeli kapatınca aynı dönüşle kapanır. "Hareketi azalt"ta dönüş, nabız ve sallanma yok: son hâl hemen çizilir.
class MemoryCard extends StatefulWidget {
  const MemoryCard({
    super.key,
    required this.up,
    required this.matched,
    required this.wrong,
    required this.icon,
    required this.color,
    required this.name,
    required this.label,
    required this.onTap,
  });

  final bool up, matched, wrong;

  /// Sembolün çizgi ikonu ve kart yüzündeki küçük adı.
  final String icon, name;

  /// Ekran okuyucu metni (kapalı kartın sırası, açık kartın sembolü, eşleşmişte "eşleşti").
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  State<MemoryCard> createState() => _MemoryCardState();
}

class _MemoryCardState extends State<MemoryCard> with TickerProviderStateMixin {
  late final AnimationController _flip = AnimationController(
    vsync: this,
    duration: MemoryMotion.flip,
    value: widget.up ? 1 : 0,
  );

  // Eşleşme zaman çizelgesi: ikinci kartın dönüşü (bekleme) → nabız; bitince "tamam" görünümü.
  late final AnimationController _match = AnimationController(
    vsync: this,
    duration: MemoryMotion.match,
    value: widget.matched ? 1 : 0,
  );

  // Eşleşmeyen çift: ikinci kart açılınca ikisi birlikte sallanır.
  late final AnimationController _wrongHold = AnimationController(vsync: this, duration: MemoryMotion.flip)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) setState(() => _shakes++);
    });
  late final CurvedAnimation _turn = CurvedAnimation(parent: _flip, curve: Curves.easeInOutCubic);
  late final Listenable _motion = Listenable.merge([_flip, _match]);
  int _shakes = 0;

  static const _pulseStart = MemoryMotion.flipMs / (MemoryMotion.flipMs + MemoryMotion.pulseMs);

  @override
  void didUpdateWidget(MemoryCard old) {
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
    _turn.dispose();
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
      borderRadius: BorderRadius.circular(memoryCardRadius),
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
                          name: widget.name,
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

/// Açık kartın yüzü: sembolün pastel rengi, ortada açık madalyon içinde çizgi ikon, yer varsa altında adı. Eşleşince
/// yeşil çerçeve ve sağ üstte onay rozeti; eşleşmeyen çiftte kırmızı çerçeve ve çarpı rozeti.
class _CardFace extends StatelessWidget {
  const _CardFace({
    required this.icon,
    required this.name,
    required this.color,
    required this.wrong,
    required this.done,
  });

  final String icon, name;
  final Color color;
  final bool wrong;

  /// Eşleşmiş: yeşil çerçeve, köşede onay, ikon biraz soluk (oyun alanında "bitti" hissi).
  final bool done;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fade = MediaQuery.disableAnimationsOf(context) ? Duration.zero : GameSurface.toneDuration;
    return LayoutBuilder(
      builder: (context, c) {
        final side = c.biggest.shortestSide;
        final badge = (side * .26).clamp(16.0, 22.0);
        // Ad yalnız kart yeterince uzunsa (küçük kartta ikon yeter; ad ekran okuyucuda var).
        final showName = c.biggest.height >= 96;
        return GameSurface(
          tone: wrong
              ? GameSurfaceTone.wrong
              : done
              ? GameSurfaceTone.correct
              : GameSurfaceTone.plain,
          radius: memoryCardRadius,
          // Eşleşmiş kart yeşile, yanlış çift kırmızıya çalar; sembolün rengi yine seçilir.
          color: done
              ? Color.lerp(color, p.successSoft, .5)
              : wrong
              ? Color.lerp(color, p.errorSoft, .5)
              : color,
          borderColor: wrong || done ? null : Color.lerp(color, p.onTile, .18),
          child: SizedBox.expand(
            child: Stack(
              children: [
                Center(
                  child: AnimatedOpacity(
                    duration: fade,
                    opacity: done ? .72 : 1,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: side * .64,
                            height: side * .64,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: p.paper.withValues(alpha: .55), shape: BoxShape.circle),
                            child: AppIcon(icon, size: side * .4, color: p.onTile, strokeWidth: 2),
                          ),
                          if (showName) ...[
                            const SizedBox(height: 6),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                name,
                                maxLines: 1,
                                style: AppTypography.body(11, weight: FontWeight.w900, color: p.onTile),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 5,
                  right: 5,
                  child: AnimatedOpacity(
                    duration: fade,
                    opacity: done ? 1 : 0,
                    child: _Badge(size: badge, fill: p.success, icon: AppIcons.check),
                  ),
                ),
                if (wrong)
                  Positioned(
                    top: 5,
                    right: 5,
                    child: _Badge(size: badge, fill: p.error, icon: AppIcons.close),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Köşe rozeti: dolgulu daire, yüzey renginde halka ve ikon.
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
      ),
      child: AppIcon(icon, size: size * .6, color: p.sf, strokeWidth: 3),
    );
  }
}

/// Kapalı kart (testler bu adla sayar): marka arka yüzü.
class _CardBack extends StatelessWidget {
  const _CardBack();

  @override
  Widget build(BuildContext context) => const MemoryCardBackArt();
}
