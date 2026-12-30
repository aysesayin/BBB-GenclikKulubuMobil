import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/card_palette.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/cached_qr.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../../opportunities/widgets/ticket_parts.dart';

/// Dokununca Y ekseninde 3B dönen kart: ön yüz [front], arka yüz [back].
/// "Hareketi azalt" / Kolay Mod'da animasyonsuz anlık geçiş.
class FlipCard extends StatefulWidget {
  const FlipCard({
    super.key,
    required this.front,
    required this.back,
    required this.flipped,
    required this.onTap,
    this.frontLabel,
    this.backLabel,
    this.secondsLeft,
  });

  final Widget front, back;
  final bool flipped;
  final VoidCallback onTap;

  /// Yüzler çizim olarak okunmaz; ekran okuyucu görünen yüzün içeriğini buradan duyar (WCAG 1.1.1): ön yüzde ad ve
  /// kullanıcı kodu, arka yüzde QR ve kod ([cardBackSemantics]); arka yüzde [secondsLeft] kalan süreyi de ekler.
  final String? frontLabel, backLabel;
  final ValueListenable<int>? secondsLeft;

  @override
  State<FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<FlipCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
    value: widget.flipped ? 1 : 0,
  );

  @override
  void didUpdateWidget(FlipCard old) {
    super.didUpdateWidget(old);
    if (old.flipped == widget.flipped) return;
    final target = widget.flipped ? 1.0 : 0.0;
    if (context.reduceMotion) {
      _c.value = target;
    } else {
      _c.animateTo(target, curve: Curves.easeInOutCubic);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final faces = Semantics(
      hint: l.cardFlipHint,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final angle = _c.value * math.pi;
          final showBack = angle > math.pi / 2;
          // Arka yüz ayna görüntüsü olmasın diye π kadar geri çevrilir.
          final transform = Matrix4.identity()
            ..setEntry(3, 2, 1 / 800)
            ..rotateY(showBack ? angle - math.pi : angle);
          return Transform(
            alignment: Alignment.center,
            transform: transform,
            child: showBack ? ExcludeSemantics(child: widget.back) : ExcludeSemantics(child: widget.front),
          );
        },
      ),
    );
    final face = widget.flipped ? widget.backLabel : widget.frontLabel;
    final seconds = widget.secondsLeft;
    // Arka yüzde kalan süre her saniye etikette yenilenir; yalnız düğümün etiketi değişir, yüzler yeniden kurulmaz.
    // Ağaç çevrilince de aynı kalır: klavye odağı çevirdikten sonra kartta durur (WCAG 2.4.3).
    return ValueListenableBuilder<int>(
      valueListenable: seconds ?? const AlwaysStoppedAnimation<int>(0),
      child: faces,
      builder: (context, s, faces) => Pressable(
        onTap: widget.onTap,
        haptic: PressHaptic.selection,
        borderRadius: BorderRadius.circular(26),
        // Örtü düz çizilir, 3B dönüşü izlemez: basış yalnız küçülmeyle görünür (odak halkası yine çizilir).
        overlay: false,
        semanticLabel: [
          l.cardFlipSemantics(widget.flipped ? l.cardFlipBack : l.cardFlipFront),
          if (face != null && face.isNotEmpty) face,
          if (widget.flipped && seconds != null) l.cardRefreshIn(s),
        ].join(', '),
        child: faces,
      ),
    );
  }
}

/// Kartın arka yüzünün ekran okuyucu metni: QR ve harf harf kod ("Kart kodu 8 3 1 5"); QR yoksa nedeni.
String cardBackSemantics(AppLocalizations l, {String? token, String? pin, bool offline = false}) => [
  if (token != null) l.cardQrSemantics else if (offline) l.cardOfflineQr,
  if (pin != null && pin.isNotEmpty) l.cardPinSemantics(spellOut(pin)),
].join(', ');

/// Kartın arka yüzü: büyük QR + 4 haneli kod (aynı en-boy oranı). Zemin kart renginin koyusu ([palette]); QR penceresi
/// her renkte beyaz zeminde koyu kod (okuyucular için).
class CardBackFace extends StatelessWidget {
  const CardBackFace({super.key, required this.token, required this.pin, required this.secondsLeft, required this.ttl, this.palette = CardPalette.bursa});

  final String? token, pin;

  /// Saniyede bir değişir: yalnız sayaç satırı (halka + saniye) yeniden kurulur, QR ve kod yerinde kalır.
  final ValueListenable<int> secondsLeft;

  /// Token ömrü (sn): halka = kalan / ömür.
  final int ttl;
  final CardPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return AspectRatio(
      aspectRatio: CardPalette.aspectRatio,
      child: Container(
        decoration: BoxDecoration(
          color: palette.back,
          borderRadius: BorderRadius.circular(26),
          boxShadow: palette.shadows,
        ),
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (context, c) {
            final qr = (c.maxHeight - 32).clamp(96.0, 180.0);
            return Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: p.paper, borderRadius: BorderRadius.circular(16)),
                  child: SizedBox.square(
                    dimension: qr,
                    child: token != null
                        ? CachedQr(data: token!, size: qr, background: p.paper)
                        : Center(child: AppIcon(AppIcons.qr, size: 48, color: p.line, strokeWidth: 1.8)),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.cardBackTitle, style: AppTypography.body(12, weight: FontWeight.w900, color: p.paper.withValues(alpha: .8))),
                      const SizedBox(height: 8),
                      if (pin case final code?)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: PinBoxes(
                            parts: code.split(''),
                            minWidth: 36,
                            height: 48,
                            fontSize: 28,
                            radius: 12,
                            background: p.paper,
                            foreground: p.onTile,
                          ),
                        ),
                      const SizedBox(height: 10),
                      // Saniyelik çizim kendi katmanında: gölge, QR ve kod her saniye yeniden boyanmaz.
                      RepaintBoundary(
                        child: ValueListenableBuilder<int>(
                          valueListenable: secondsLeft,
                          builder: (context, s, _) => Row(
                            children: [
                              ProgressRing(value: s / ttl, color: p.cta, size: 22, stroke: 3, track: p.paper.withValues(alpha: .25)),
                              const SizedBox(width: 6),
                              Text(l.cardTurnstileSeconds(s), style: AppTypography.number(12, color: p.paper)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
