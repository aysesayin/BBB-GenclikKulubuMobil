import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/program_extras.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/svc_format.dart';

/// Ödemesiz kaydın iptal onayı (`kayitlarim/{id}/iptal-onizleme`): geri yüklenecek kupon/bakiye, eşlik zinciri ve
/// bekleme listesi teklifi. İptal edilemiyorsa yalnız neden ve kapat. `true` → iptal. Ödemeli kayıt (`onayGerekir`)
/// doğrudan iptal edilmez: iptal talebi `CancelRequestSheet` ile gönderilir.
class CancelPreviewSheet extends StatelessWidget {
  const CancelPreviewSheet({super.key, required this.preview, required this.fallbackTitle});

  final CancelPreview preview;
  final String fallbackTitle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final c = preview;
    final title = c.programTitle.isEmpty ? fallbackTitle : c.programTitle;
    if (!c.cancellable) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(l.kytCancelBlockedTitle, style: AppTypography.display(24, color: p.ink))),
          const SizedBox(height: 10),
          Text(c.blockerMessage ?? l.svcCancelConfirmBody(title), style: AppTypography.body(15, color: p.mut, height: 1.4)),
          const SizedBox(height: 20),
          AppButton.outline(label: l.kytClose, onPressed: () => Navigator.of(context).pop(false)),
        ],
      );
    }
    final deadline = c.cancelDeadline;
    final lines = <String>[
      if (c.couponRestored > 0) l.kytCancelCoupon(SvcFmt.price(context, c.couponRestored)),
      if (c.balanceRestored > 0) l.kytCancelBalance(SvcFmt.price(context, c.balanceRestored)),
      if (c.balanceInstitution case final inst?) l.kytCancelRefundToBalance(inst),
      if (c.closesTogether > 0) l.kytCancelEscort,
      if (c.offersToWaitlist) l.kytCancelWaitlist,
      l.kytCancelIrreversible,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.kytCancelTitle, style: AppTypography.display(24, color: p.ink))),
        const SizedBox(height: 10),
        Text(l.kytCancelBody(title), style: AppTypography.body(15, color: p.mut, height: 1.4)),
        if (c.paid > 0) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Text(l.kytCancelPaid, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink))),
              Text(SvcFmt.price(context, c.paid), style: AppTypography.number(16, color: p.ink)),
            ],
          ),
        ],
        const SizedBox(height: 12),
        for (final line in lines) _Bullet(text: line, strong: line == l.kytCancelIrreversible),
        if (deadline != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l.kytCancelDeadline(Fmt.pattern('d MMM HH:mm', Localizations.localeOf(context).toString()).format(deadline)),
              style: AppTypography.body(12, color: p.mut),
            ),
          ),
        const SizedBox(height: 20),
        AppButton(label: l.kytCancelYes, onPressed: () => Navigator.of(context).pop(true)),
        const SizedBox(height: 8),
        AppButton.text(label: l.kytCancelKeep, onPressed: () => Navigator.of(context).pop(false)),
      ],
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet({required this.text, this.strong = false});

  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: AppIcon(strong ? AppIcons.info : AppIcons.check, size: 16, color: strong ? p.pinkT : p.mut)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: AppTypography.body(14, weight: strong ? FontWeight.w800 : FontWeight.w500, color: p.ink, height: 1.35)),
          ),
        ],
      ),
    );
  }
}
