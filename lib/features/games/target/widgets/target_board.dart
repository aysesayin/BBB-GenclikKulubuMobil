import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/game_icons.dart';
import 'target_icons.dart';

/// Üstteki hedef kartı: koyu "skor tahtası" zemin, sağda hedef tahtası halkaları, solda büyük hedef sayı ve altında
/// yakınlık çipi ("En yakın 425 · hedefe 12 kaldı"). Halkalardaki işaret tahtadaki en yakın sayıyla merkeze yaklaşır
/// (süs; ekran okuyucu kartı tek cümle okur). "Hareketi azalt"ta işaret kaymadan yerine geçer.
class TargetBoard extends StatelessWidget {
  const TargetBoard({super.key, required this.target, required this.nearest});

  final int target;

  /// Tahtada hedefe en yakın sayı.
  final int nearest;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final hit = nearest == target;
    final proximity = targetProximity(l, nearest: nearest, target: target);
    // Uzaklık karekökle ölçeklenir: hedefe yaklaştıkça işaret belirgin ilerlesin.
    final closeness = hit ? 1.0 : 1 - math.sqrt(((nearest - target).abs() / target).clamp(0.0, 1.0));
    // Hedef zaten iri: büyük yazıda en çok 1.4 kat büyür, çip ve etiket serbest.
    final numberScaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    return Semantics(
      container: true,
      label: '${l.gameTargetSpoken(Fmt.number(target))}. $proximity',
      child: ExcludeSemantics(
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color.lerp(p.night, p.tealB, .35)!, p.night],
            ),
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: p.isDark ? Border.all(color: p.line) : null,
            boxShadow: p.cardShadow,
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: closeness),
                  duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 520),
                  curve: Curves.easeOutCubic,
                  builder: (context, t, _) => CustomPaint(
                    painter: _RingsPainter(
                      ring: p.onNight.withValues(alpha: .16),
                      band: p.onNight.withValues(alpha: .06),
                      bull: p.cta,
                      marker: p.glow,
                      markerEdge: p.onNight,
                      closeness: t,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        AppIcon(GameIcons.target, size: 16, color: p.glow, strokeWidth: 2.6),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            context.upper(l.gameTargetLabel),
                            style: AppTypography.body(
                              13,
                              weight: FontWeight.w900,
                              color: p.glow,
                            ).copyWith(letterSpacing: 1.4),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      Fmt.number(target),
                      maxLines: 1,
                      textScaler: numberScaler,
                      style: AppTypography.number(64, color: p.onNight, height: 1.08),
                    ),
                    const SizedBox(height: 8),
                    _ProximityPill(text: proximity, hit: hit),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Yakınlık çipi: koyu zeminde açık yazı; isabette onay ikonu (yalnız renk değil).
class _ProximityPill extends StatelessWidget {
  const _ProximityPill({required this.text, required this.hit});

  final String text;
  final bool hit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Color.lerp(p.night, p.onNight, .14),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(hit ? AppIcons.check : GameIcons.target, size: 14, color: hit ? p.cta : p.glow, strokeWidth: 2.6),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.onNight, height: 1.25),
            ),
          ),
        ],
      ),
    );
  }
}

/// Hedef tahtası: sağda kartın dışına taşan dört halka (iki bant dolgulu), ortada sarı merkez ve en yakın sayıyı
/// gösteren işaret: [closeness] 0 → dış halka, 1 → merkez.
class _RingsPainter extends CustomPainter {
  const _RingsPainter({
    required this.ring,
    required this.band,
    required this.bull,
    required this.marker,
    required this.markerEdge,
    required this.closeness,
  });

  final Color ring, band, bull, marker, markerEdge;
  final double closeness;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.height * .78;
    final c = Offset(size.width - size.height * .36, size.height / 2);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = ring;
    for (var k = 4; k >= 1; k--) {
      final rr = r * k / 4;
      if (k.isEven) canvas.drawCircle(c, rr, Paint()..color = band);
      canvas.drawCircle(c, rr, stroke);
    }
    canvas.drawCircle(c, r * .11, Paint()..color = bull);
    // İşaret sol üst çaprazda, merkeze doğru yaklaşır.
    const angle = math.pi * 1.2;
    final d = r * .92 * (1 - closeness.clamp(0.0, 1.0));
    final m = c + Offset(math.cos(angle) * d, math.sin(angle) * d);
    canvas
      ..drawCircle(m, 7.5, Paint()..color = markerEdge)
      ..drawCircle(m, 5, Paint()..color = marker);
  }

  @override
  bool shouldRepaint(_RingsPainter old) =>
      old.closeness != closeness ||
      old.ring != ring ||
      old.band != band ||
      old.bull != bull ||
      old.marker != marker ||
      old.markerEdge != markerEdge;
}
