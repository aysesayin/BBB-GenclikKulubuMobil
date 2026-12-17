import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../l10n/l10n.dart';

/// Kalan hata hakkı: dolu noktalar. Her hatada bir nokta kısa bir esneyip küçülmeyle boşalır (kalan halka görünür).
/// "Hareketi azalt"ta nokta hemen boşalır.
class MistakeDots extends StatelessWidget {
  const MistakeDots({super.key, required this.left, required this.total});

  final int left, total;

  static const _size = 14.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final d = context.reduceMotion ? Duration.zero : const Duration(milliseconds: 260);
    return Semantics(
      label: l.gameGroupsMistakesLeft(left),
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              l.gameGroupsMistakesLabel,
              textAlign: TextAlign.end,
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
            ),
          ),
          const SizedBox(width: 8),
          for (var i = 0; i < total; i++)
            Container(
              width: _size,
              height: _size,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: p.borderStrong, width: 1.5),
              ),
              child: AnimatedScale(
                scale: i < left ? 1 : 0,
                duration: d,
                curve: Curves.easeInBack,
                child: DecoratedBox(decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle)),
              ),
            ),
        ],
      ),
    );
  }
}
