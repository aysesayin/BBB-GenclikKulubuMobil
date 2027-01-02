import 'package:flutter/material.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/payment.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/widgets/legal_links.dart';
import '../../apply/widgets/apply_parts.dart';
import '../view_model/payment_consents.dart';
import 'refund_term_box.dart';

/// "Ödeme öncesi onaylar" (site `OdemeOnayMetinleri`): her metin için ayrı kutu ve metni açan "Oku". Metinleri kurum
/// panelden yayımlar. Altında, kurum para iadesi yapmıyorsa iade koşulu kutusu. Kutu yoksa bölüm çizilmez.
class PaymentConsentCard extends StatelessWidget {
  const PaymentConsentCard({super.key, required this.consents, required this.onChanged, required this.onRefundTerm});

  final PaymentConsents consents;
  final void Function(String id, {required bool value}) onChanged;
  final ValueChanged<bool> onRefundTerm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(14, 18, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(l.svcPayConsentTitle, style: AppTypography.cardTitle.copyWith(color: p.ink)),
            ),
            if (consents.items.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(l.svcPayConsentIntro, style: AppTypography.body(13, weight: FontWeight.w600, color: p.mut, height: 1.4)),
              const SizedBox(height: 6),
              for (final c in consents.items) _row(context, l, c),
            ],
            if (consents.refundTerm?.credit case final credit?)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(0, 10, 4, 8),
                child: RefundTermBox(credit: credit, accepted: consents.refundTermAccepted, onChanged: onRefundTerm),
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, AppLocalizations l, PaymentConsent c) {
    final title = c.title.isEmpty ? l.hspConsentTypeOther : c.title;
    final label = l.hspConsentsRead(title);
    return ApplyCheckRow(
      label: label,
      semanticLabel: requiredFieldSemantics(l, label),
      value: consents.accepted(c.id),
      onChanged: (v) => onChanged(c.id, value: v),
      // Kart alanları silinmesin: metin aynı ekranın üstünde açılır.
      trailing: TextButton(
        onPressed: () => showLegalText(context, title: title, text: Future.value(Success(c.body))),
        child: Text(l.svcApplyConsentRead, semanticsLabel: l.svcPayConsentRead(title)),
      ),
    );
  }
}
