import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/bursa_hesap_link.dart';

/// Puanlarım özeti: bu sistemde kazanılan puan, onay bekleyen ve bakiyenin Bursa Hesabı cüzdanında olduğu notu.
class PointsSummary extends StatelessWidget {
  const PointsSummary({super.key, required this.earned, required this.pending});

  final int earned, pending;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: p.grnS, borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.pointsEarned, style: AppTypography.body(13, weight: FontWeight.w800, color: p.grnT)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(Fmt.number(earned), maxLines: 1, style: AppTypography.number(30, color: p.grnT)),
                ),
                if (pending > 0) ...[
                  const SizedBox(height: 2),
                  Text(l.pointsPending(Fmt.number(pending)), style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(l.pointsBalanceNote, style: AppTypography.body(12, color: p.ink, height: 1.35)),
          const SizedBox(height: 4),
          AppButton.text(label: l.buanWalletOpen, expand: false, onPressed: () => openBursaHesap(context)),
        ],
      ),
    );
  }
}
