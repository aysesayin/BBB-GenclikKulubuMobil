import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/services/payment.dart';
import '../../../../l10n/l10n.dart';
import '../../apply/widgets/apply_parts.dart';
import '../../widgets/emphasis_text.dart';
import '../../widgets/refund_policy_link.dart';

/// İade koşulu kutusu (proje kararı 0017, site `OdemeOnayMetinleri`): kurum para iadesi yapmıyor, iptalde ücret bakiye
/// ya da kupon olur. Hukuki metinlerin altında ayrı, uyarı zemininde ve işaretsiz gelir.
class RefundTermBox extends StatelessWidget {
  const RefundTermBox({super.key, required this.credit, required this.accepted, required this.onChanged});

  final RefundCredit credit;
  final bool accepted;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final sentence = l.iadeSentence(
      emphasize(l.iadeNoRefund),
      emphasize(switch (credit) {
        RefundCredit.balance => l.iadeCreditBalance,
        RefundCredit.coupon => l.iadeCreditCoupon,
      }),
    );
    final plain = emphasisPlain(sentence);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const Key('refundTermBox'),
          padding: const EdgeInsetsDirectional.fromSTEB(2, 6, 10, 6),
          decoration: BoxDecoration(
            color: p.warningSoft,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.borderStrong),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ApplyCheckRow(
                label: plain,
                spans: emphasisSpans(sentence),
                semanticLabel: requiredFieldSemantics(l, plain),
                value: accepted,
                onChanged: onChanged,
              ),
              RefundPolicyLink(label: l.iadeTerms, title: l.iadeReqTerms),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(l.iadeTrace, style: AppTypography.body(12, weight: FontWeight.w600, color: p.mut, height: 1.4)),
      ],
    );
  }
}
