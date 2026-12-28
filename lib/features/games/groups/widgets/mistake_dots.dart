import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';

/// Kalan hata hakkı: çerçevenin istatistik çipi gibi hap ("Hata hakkı ● ● ● ○"). Her hatada bir nokta kısa bir
/// esneyip küçülmeyle boşalır (kalan halka görünür). Son hakta çip kırmızıya döner. "Hareketi azalt"ta nokta hemen
/// boşalır.
class MistakeDots extends StatelessWidget {
  const MistakeDots({super.key, required this.left, required this.total});

  final int left, total;

  static const _size = 12.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final reduce = context.reduceMotion;
    final d = reduce ? Duration.zero : const Duration(milliseconds: 260);
    final alert = left <= 1;
    final fg = alert ? p.errorText : p.mut;
    final dot = alert ? p.error : p.ink;
    return Semantics(
      container: true,
      label: l.gameGroupsMistakesLeft(left),
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: reduce ? Duration.zero : GameSurface.toneDuration,
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 11, 4),
        decoration: BoxDecoration(
          color: alert ? p.errorSoft : p.sf,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(color: alert ? p.error : p.line, width: alert ? 2 : 1),
          boxShadow: alert ? const [] : GameSurface.softShadow(p),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(l.gameGroupsMistakesLabel, style: AppTypography.body(13, weight: FontWeight.w800, color: fg)),
            ),
            const SizedBox(width: 8),
            for (var i = 0; i < total; i++)
              Container(
                width: _size,
                height: _size,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: p.borderStrong, width: 1.5),
                ),
                child: AnimatedScale(
                  scale: i < left ? 1 : 0,
                  duration: d,
                  curve: Curves.easeInBack,
                  child: DecoratedBox(decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
