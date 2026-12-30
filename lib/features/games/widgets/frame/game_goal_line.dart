import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';

/// Sınırsız oyunda bugünün puan hedefi: jeton, hedef ("45 saniyede bitir") ve tutar ("+5 BU'AN"). Başlangıç kartında ya da
/// tahtanın üstünde durur; puan bugün alındıysa ekran koymaz. Hedef metni oyunun, tutar panelin. Dar ekranda / büyük
/// yazıda tutar alt satıra iner; ekran okuyucu tek cümle okur.
class GameGoalLine extends StatelessWidget {
  const GameGoalLine({super.key, required this.goal, required this.reward});

  final String goal;
  final int reward;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final amount = context.l10n.buanAmount(Fmt.signed(reward));
    return Semantics(
      container: true,
      label: '$goal, $amount',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 14, 8),
        decoration: BoxDecoration(
          color: p.purS,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: p.buanGlow),
        ),
        child: Row(
          children: [
            const BuanCoin(size: 26, ring: true),
            const SizedBox(width: 10),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 2,
                children: [
                  Text(
                    goal,
                    style: AppTypography.body(14.5, weight: FontWeight.w900, color: p.ink, height: 1.3),
                  ),
                  Text(
                    amount,
                    style: AppTypography.body(14.5, weight: FontWeight.w900, color: p.purT, height: 1.3),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
