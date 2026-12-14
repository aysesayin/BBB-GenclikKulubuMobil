import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/account_extras.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/profile_ui.dart';
import 'qualification_texts.dart';

/// Tek nitelik/başvuru kartı: tür, durum hapı, tarih, gerekçe; incelemedeyse "Başvuruyu geri çek".
class QualificationTile extends StatelessWidget {
  const QualificationTile({super.key, required this.item, this.onWithdraw, this.busy = false});

  final Qualification item;
  final VoidCallback? onWithdraw;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final details = [
      ?item.institution,
      if (item.createdAt case final d? when item.status != QualificationStatus.approved) l.hsqQualAppliedOn(ProfileFmt.dmy(d)),
      if (item.validUntil case final d?) l.hsqQualValidUntil(ProfileFmt.dmy(d)),
    ].where((s) => s.isNotEmpty).join(' · ');
    final reason = item.rejectReason?.trim() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  qualificationTypeName(l, item.type),
                  style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                ),
              ),
              const SizedBox(width: 8),
              qualificationStatusPill(context, item.status),
            ],
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(details, style: AppTypography.body(12, color: p.mut)),
          ],
          if (item.status == QualificationStatus.rejected && reason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(l.hsqQualRejectReason(reason), style: AppTypography.body(13, color: p.ink, height: 1.35)),
          ],
          if (item.withdrawable) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton.text(label: l.hsqQualWithdraw, expand: false, busy: busy, onPressed: onWithdraw),
            ),
          ],
        ],
      ),
    );
  }
}
