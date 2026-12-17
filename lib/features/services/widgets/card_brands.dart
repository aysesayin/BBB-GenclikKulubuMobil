import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../l10n/l10n.dart';

/// "Sanal POS · 3D Secure" altındaki kabul edilen kart çipleri (metin; logo görseli yok).
class CardBrands extends StatelessWidget {
  const CardBrands({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final brands = l.svcCardBrands.split('|').where((b) => b.trim().isNotEmpty).toList();
    return Semantics(
      label: '${l.svcAcceptedCards}: ${brands.join(', ')}',
      excludeSemantics: true,
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final b in brands)
            // En az 22 px; büyük yazıda çip uzar, metin kırpılmaz (WCAG 1.4.4).
            Container(
              constraints: const BoxConstraints(minHeight: 22),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(11), border: Border.all(color: p.line)),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(b.trim(), style: AppTypography.body(11, weight: FontWeight.w900, color: p.ink)),
              ),
            ),
        ],
      ),
    );
  }
}
