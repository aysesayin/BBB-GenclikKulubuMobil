import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/point_movement.dart';
import '../../../../l10n/l10n.dart';
import '../../../buan/widgets/buan_icons.dart';

/// Hareket türünün etiketi (sitedeki adlar).
String pointMovementTypeLabel(AppLocalizations l, PointMovementType t) => switch (t) {
  PointMovementType.earn => l.frmMovementEarn,
  PointMovementType.spend => l.frmMovementSpend,
  PointMovementType.refund => l.frmMovementRefund,
  PointMovementType.expiry => l.frmMovementExpiry,
  PointMovementType.campaignReverted => l.pkmMovementCampaignReverted,
  PointMovementType.other => l.frmMovementOther,
};

/// Tek hareket satırı: tür ikonu, başlık (yoksa tür), tür · saat ve işaretli tutar.
class PointMovementRow extends StatelessWidget {
  const PointMovementRow({super.key, required this.movement});

  final PointMovement movement;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final m = movement;
    final earn = m.amount >= 0;
    final c = earn ? p.grnT : p.purT;
    final amount = Fmt.number(m.amount.abs());
    final type = pointMovementTypeLabel(l, m.type);
    // Başlıksız kampanya satırı "Puan kampanyası" (site `basliksizHareketKeyi`); türü alt satırda.
    final title = m.title ?? (m.campaign ? l.pkmMovementCampaign : null);
    final time = Fmt.time(m.at.toLocal(), Localizations.localeOf(context).languageCode);
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: earn ? p.grnS : p.purS, borderRadius: BorderRadius.circular(14)),
              alignment: Alignment.center,
              child: AppIcon(earn ? BuanIcons.arrowUp : BuanIcons.arrowDown, size: 20, color: c, strokeWidth: 2.6),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title ?? type, style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink)),
                    const SizedBox(height: 2),
                    // Velinin çocuğun cüzdanıyla aldığı hediye ve iadesi (site `velinKullandi`): tür · Velin kullandı · saat.
                    Text.rich(
                      TextSpan(
                        children: [
                          if (title != null) TextSpan(text: '$type · '),
                          if (m.parentUsed) ...[
                            TextSpan(
                              text: l.gwlParentUsed,
                              style: AppTypography.body(12, weight: FontWeight.w900, color: p.purT),
                            ),
                            const TextSpan(text: ' · '),
                          ],
                          TextSpan(text: time),
                        ],
                      ),
                      style: AppTypography.body(12, color: p.mut),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              label: earn ? l.buanHistoryEarnSemantics(amount) : l.buanHistorySpendSemantics(amount),
              excludeSemantics: true,
              child: Text(Fmt.signed(m.amount), maxLines: 1, softWrap: false, style: AppTypography.number(16, color: c)),
            ),
          ],
        ),
      ),
    );
  }
}
