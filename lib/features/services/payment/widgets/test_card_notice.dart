import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../apply/widgets/apply_parts.dart';
import '../test_card.dart';

/// Test sürümünde kart formunun üstünde: bankanın test kartı ve alanları dolduran düğme ([TestCard]). Her basış
/// sıradaki test kartını doldurur (sonuncudan sonra baştan); yanında hangi kartın formda olduğu ("Test kartı 3/6").
class TestCardNotice extends StatelessWidget {
  const TestCardNotice({super.key, required this.index, required this.onFill});

  /// Formdaki test kartının [TestCard.cards] sırası; null → henüz doldurulmadı (kutuda ilk kart görünür).
  final int? index;

  /// null → pasif (ödeme başlatılırken).
  final VoidCallback? onFill;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final i = index;
    final card = TestCard.cards[i ?? 0];
    const figures = [FontFeature.tabularFigures()];
    return ApplyNotice(
      text: l.svcTestCardTitle,
      tone: NoticeTone.warning,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 24, top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.svcTestCardDetails(card.number, card.expiry, card.cvv, TestCard.otp),
              style: AppTypography.body(13, weight: FontWeight.w700, color: p.warningText, height: 1.45).copyWith(fontFeatures: figures),
            ),
            const SizedBox(height: 10),
            // Büyük yazıda sıra yazısı düğmenin altına iner (WCAG 1.4.4); düğme 48 px.
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                AppButton(
                  label: i == null ? l.svcTestCardFill : l.svcTestCardNext,
                  variant: AppButtonVariant.outlineInk,
                  size: AppButtonSize.medium,
                  expand: false,
                  onPressed: onFill,
                ),
                // Düğmeye basınca değişir: ekran okuyucu hangi kartın dolduğunu kendiliğinden okur (WCAG 4.1.3).
                if (i != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      l.svcTestCardPosition(i + 1, TestCard.cards.length),
                      style: AppTypography.body(12, weight: FontWeight.w800, color: p.warningText).copyWith(fontFeatures: figures),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
