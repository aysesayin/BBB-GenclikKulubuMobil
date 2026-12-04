import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/application.dart';
import '../../../../l10n/l10n.dart';

/// Bekleme listesinden yer açıldı: program, tesis · grup, kalan süre (sunucunun son yanıt zamanına göre) ve
/// "Kabul et" / "Reddet". Süre geçince yer sıradakine geçer.
class WaitlistOfferCard extends StatelessWidget {
  const WaitlistOfferCard({
    super.key,
    required this.offer,
    required this.now,
    required this.busy,
    required this.onAccept,
    required this.onReject,
  });

  final WaitlistOffer offer;
  final DateTime now;
  final bool busy;
  final VoidCallback onAccept, onReject;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final left = offer.deadline.difference(now);
    final deadline = switch (left) {
      Duration(inMinutes: <= 0) => l.svcOfferExpired,
      Duration(inHours: final h) when h > 0 => l.svcOfferDeadlineHours(h, left.inMinutes % 60),
      _ => l.svcOfferDeadlineMinutes(left.inMinutes),
    };
    final sub = [offer.place, offer.group].where((s) => s.isNotEmpty).join(' · ');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.sf,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: p.teal, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(offer.title, style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink)),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(sub, style: AppTypography.body(13, color: p.mut)),
          ],
          const SizedBox(height: 8),
          Text(deadline, style: AppTypography.body(13, weight: FontWeight.w800, color: p.warningText)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton(label: l.svcOfferAccept, size: AppButtonSize.medium, busy: busy, onPressed: busy ? null : onAccept),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  label: l.svcOfferReject,
                  variant: AppButtonVariant.outlineInk,
                  size: AppButtonSize.medium,
                  onPressed: busy ? null : onReject,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
