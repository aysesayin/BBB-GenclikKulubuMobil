import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/services/payment.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/amount_line.dart';
import '../../widgets/emphasis_text.dart';
import '../../widgets/refund_policy_link.dart';
import '../../widgets/svc_format.dart';

/// İptal talebi penceresinde para iadesi yapmayan kurumun bilgisi (proje kararı 0017, site `talepPenceresi.iadeYok`):
/// ücretin karta dönmeyeceği, karşılığının bakiye ya da kupon olacağı ve tutarı kurumun belirleyeceği.
class CancelNoRefundBlock extends StatelessWidget {
  const CancelNoRefundBlock({super.key, required this.credit, required this.paid});

  final RefundCredit credit;
  final num paid;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final (body, creditLabel) = switch (credit) {
      RefundCredit.balance => (l.iadeReqBodyBalance(emphasize(l.iadeReqEmphasisBalance)), l.iadeReqCreditBalance),
      RefundCredit.coupon => (l.iadeReqBodyCoupon(emphasize(l.iadeReqEmphasisCoupon)), l.iadeReqCreditCoupon),
    };
    return Column(
      key: const Key('cancelNoRefund'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.warningSoft,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.borderStrong),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.iadeReqTitle, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink, height: 1.3)),
              const SizedBox(height: 6),
              Text.rich(TextSpan(children: emphasisSpans(body)), style: AppTypography.body(14, color: p.ink, height: 1.4)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AmountLine(label: l.iadeReqPaid, value: SvcFmt.money(context, paid)),
        const SizedBox(height: 6),
        AmountLine(label: l.iadeReqCard, value: SvcFmt.money(context, 0)),
        const SizedBox(height: 6),
        AmountLine(label: creditLabel, value: l.iadeReqDecides),
        const SizedBox(height: 12),
        Text(l.iadeReqValid, style: AppTypography.body(14, color: p.mut, height: 1.4)),
        RefundPolicyLink(label: l.iadeReqTerms, title: l.iadeReqTerms),
      ],
    );
  }
}
