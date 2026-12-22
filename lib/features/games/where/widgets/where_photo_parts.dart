import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';

/// Fotoğrafın altındaki yazı alanı: üstten alta koyulaşan karartma (yazı her fotoğrafta okunur), açık renkli yazı.
/// Karartma ve yazı dokunuşu tutmaz (fotoğrafa dokunmak büyütür); içine konan düğme dokunulur.
class WherePhotoCaption extends StatelessWidget {
  const WherePhotoCaption({super.key, required this.child});

  final Widget child;

  /// Karartma üstündeki yazı rengi.
  static Color colorOf(AppPalette p) => p.onNight;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [p.night.withValues(alpha: 0), p.night.withValues(alpha: .72), p.night.withValues(alpha: .9)],
                  stops: const [0, .42, 1],
                ),
              ),
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(16, 40, 16, 14), child: child),
      ],
    );
  }
}

/// Fotoğraf yüklenemedi: sade yedek kart — koyu zeminde harita deseni, kamera simgesi, kısa açıklama, "Tekrar dene" ve soru.
/// Büyük yazıda kutu uzar.
class WherePhotoFallback extends StatelessWidget {
  const WherePhotoFallback({super.key, required this.minHeight, required this.onRetry, this.caption});

  final double minHeight;
  final VoidCallback onRetry;

  /// Soru (açık renkli yazı karartmasız okunmaz: burada koyu zeminde gösterilir).
  final Widget? caption;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight, minWidth: double.infinity),
      child: DecoratedBox(
        decoration: BoxDecoration(color: p.night),
        child: CustomPaint(
          painter: _TopoPainter(color: p.onNight.withValues(alpha: .08)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ExcludeSemantics(
                      child: Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: p.onNight.withValues(alpha: .14), shape: BoxShape.circle),
                        child: AppIcon(AppIcons.camera, size: 18, color: p.onNight, strokeWidth: 2.2),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          l.gameWherePhotoError,
                          style: AppTypography.body(13, weight: FontWeight.w800, color: p.onNight, height: 1.3),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _RetryPill(label: l.commonRetry, onTap: onRetry),
                ),
                if (caption case final c?) ...[const SizedBox(height: 12), c],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Koyu zeminde "Tekrar dene": açık çerçeveli hap (≥ 44 px dokunma alanı).
class _RetryPill extends StatelessWidget {
  const _RetryPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      scale: PressScale.small,
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: p.onNight.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(color: p.onNight.withValues(alpha: .6), width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(AppIcons.refresh, size: 16, color: p.onNight, strokeWidth: 2.4),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: AppTypography.body(14, weight: FontWeight.w900, color: p.onNight),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Yedek kartın süsü: birkaç yumuşak eş yükselti eğrisi (harita hissi).
class _TopoPainter extends CustomPainter {
  const _TopoPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final w = size.width, h = size.height;
    for (var i = 0; i < 6; i++) {
      final y = h * (.15 + i * .16);
      canvas.drawPath(
        Path()
          ..moveTo(-10, y)
          ..cubicTo(w * .25, y - 22, w * .45, y + 26, w * .7, y - 6)
          ..cubicTo(w * .82, y - 18, w * .92, y + 8, w + 10, y - 4),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_TopoPainter old) => old.color != color;
}
