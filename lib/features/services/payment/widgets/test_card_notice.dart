import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../apply/widgets/apply_parts.dart';
import '../test_card.dart';

/// Test sürümünde kart formunun üstünde: bankanın test kartı ve alanları tek dokunuşla dolduran düğme ([TestCard]).
class TestCardNotice extends StatelessWidget {
  const TestCardNotice({super.key, required this.onFill});

  /// null → pasif (ödeme başlatılırken).
  final VoidCallback? onFill;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return ApplyNotice(
      text: l.svcTestCardTitle,
      tone: NoticeTone.warning,
      child: Padding(
        padding: const EdgeInsets.only(left: 24, top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.svcTestCardDetails(TestCard.number, TestCard.expiry, TestCard.cvv, TestCard.otp),
              style: AppTypography.body(13, weight: FontWeight.w700, color: p.warningText, height: 1.45)
                  .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            const SizedBox(height: 10),
            AppButton(
              label: l.svcTestCardFill,
              variant: AppButtonVariant.outlineInk,
              size: AppButtonSize.small,
              expand: false,
              onPressed: onFill,
            ),
          ],
        ),
      ),
    );
  }
}
