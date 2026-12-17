import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';

/// Çok sözcüklü kelime ortaya en yakın boşluktan (ya da tireden) iki satıra bölünür: karo dar, tek satırda küçülürdü.
/// Kısa kelime ve "II. Murad" gibi sıra sayısı bölünmez.
String twoLines(String w) {
  if (w.length <= 7) return w;
  final mid = w.length / 2;
  var best = -1;
  for (var i = 1; i < w.length - 1; i++) {
    final breakable = (w[i] == ' ' && w[i - 1] != '.') || w[i] == '-';
    if (breakable && (best < 0 || (i - mid).abs() < (best - mid).abs())) best = i;
  }
  if (best < 0) return w;
  // Tire ilk satırda kalır ("Yeşil-\nbeyaz"); boşluk satır sonuna dönüşür.
  return w[best] == '-' ? '${w.substring(0, best + 1)}\n${w.substring(best + 1)}' : '${w.substring(0, best)}\n${w.substring(best + 1)}';
}

/// Dörtlü Bul karosu: ortak [GameSurface] (sade yüzey, ince çerçeve; seçilince turkuaz ton). Seçili karo biraz büyür,
/// yumuşak gölgeyle kalkar ve köşesinde ✓ rozeti çıkar (seçim yalnız renkle anlaşılmasın). [tint] verilince (doğru grup bir araya toplanırken) grubun rengine döner. [hop] gönderimdeki
/// kısa sıçrama (0 → 1; yerde başlar, yerde biter). "Hareketi azalt"ta renk ve boy hemen değişir.
class WordTile extends StatelessWidget {
  const WordTile({
    super.key,
    required this.word,
    required this.selected,
    required this.onTap,
    this.tint,
    this.hop,
    this.tapHaptic = true,
  });

  final String word;
  final bool selected;
  final VoidCallback onTap;
  final Color? tint;
  final Animation<double>? hop;

  /// Dokununca seçim titreşimi (gönderim animasyonu sürerken kapalı: dokunuş yok sayılıyor).
  final bool tapHaptic;

  static const radius = 14.0;

  /// Seçili karonun büyümesi.
  static const liftScale = 1.05;

  /// Sıçrama yüksekliği.
  static const hopHeight = 10.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final d = context.reduceMotion ? Duration.zero : GameSurface.toneDuration;
    final lifted = selected || tint != null;
    final tone = selected ? GameSurfaceTone.selected : GameSurfaceTone.plain;
    // Grup renkleri pastel: üstündeki yazı her temada koyu.
    final ink = tint == null ? GameSurface.colorsOf(p, tone).foreground : p.onTile;
    final shadow = p.shadowColor.withValues(alpha: p.isDark ? .5 : .16);
    final surface = AnimatedContainer(
      duration: d,
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(color: lifted ? shadow : shadow.withValues(alpha: 0), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: GameSurface(
        tone: tone,
        color: tint,
        borderColor: tint,
        radius: radius,
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
        onTap: onTap,
        tapHaptic: tapHaptic,
        semanticLabel: selected ? l.gameGroupsWordSelected(word) : word,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: AnimatedDefaultTextStyle(
              duration: d,
              style: AppTypography.body(15, weight: FontWeight.w800, color: ink, height: 1.15),
              child: Text(twoLines(word), textAlign: TextAlign.center),
            ),
          ),
        ),
      ),
    );
    return AnimatedBuilder(
      animation: hop ?? kAlwaysDismissedAnimation,
      builder: (context, child) {
        final v = hop?.value ?? 0;
        return Transform.translate(offset: Offset(0, -hopHeight * math.sin(math.pi * v)), child: child);
      },
      child: AnimatedScale(
        scale: lifted ? liftScale : 1,
        duration: d,
        curve: Curves.easeOutCubic,
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.passthrough,
          children: [
            surface,
            // Seçim rozeti: karonun köşesine taşar (yazının üstüne binmez); süs, seçimi etiket söyler.
            Positioned(
              top: -6,
              right: -6,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: AnimatedScale(
                    scale: selected ? 1 : 0,
                    duration: d,
                    curve: Curves.easeOutBack,
                    child: Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: p.teal, shape: BoxShape.circle, border: Border.all(color: p.sf, width: 2)),
                      child: AppIcon(AppIcons.check, size: 11, color: p.sf, strokeWidth: 3.2),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
