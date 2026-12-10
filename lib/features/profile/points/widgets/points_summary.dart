import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../l10n/l10n.dart';

/// Puanlarım özeti (uygulama içi cüzdan): bu sistemde kazanılan puan, onay bekleyen ve Bursa Hesabı cüzdan bakiyesi.
/// Bakiye okunamadıysa ([balance] null) bakiyenin Bursa Hesabı cüzdanında olduğu notu; siteye bağlantı yok.
class PointsSummary extends StatelessWidget {
  const PointsSummary({super.key, required this.earned, required this.pending, this.balance});

  final int earned, pending;
  final int? balance;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final amount = balance;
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
          if (amount == null)
            Text(l.pointsBalanceNote, style: AppTypography.body(12, color: p.ink, height: 1.35))
          else
            // Etiket kısa ("Bakiyen"); tutar kalan genişlikte sağa yaslanır, sığmazsa küçülür.
            MergeSemantics(
              child: Row(
                children: [
                  Text(l.buanRewardBalance, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        l.buanAmount(Fmt.number(amount)),
                        maxLines: 1,
                        style: AppTypography.number(16, color: p.ink),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
