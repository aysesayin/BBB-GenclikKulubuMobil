import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/training/athlete_dues.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/widgets/profile_icons.dart';
import '../../../profile/widgets/profile_ui.dart';

/// Aidat ayının durum hapı ("Gecikti"): metin + ikon + renk.
class DuesMonthPill extends StatelessWidget {
  const DuesMonthPill(this.status, {super.key});

  final DuesMonthStatus status;

  static String label(AppLocalizations l, DuesMonthStatus s) => switch (s) {
        DuesMonthStatus.paid => l.aidatPaid,
        DuesMonthStatus.overdue => l.aidatLate,
        DuesMonthStatus.unpaid => l.aidatUnpaid,
        DuesMonthStatus.exempt => l.aidatExempt,
        DuesMonthStatus.removed => l.aidatRemoved,
        DuesMonthStatus.refunded => l.aidatRefunded,
      };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (icon, bg, fg) = switch (status) {
      DuesMonthStatus.paid => (AppIcons.check, p.successSoft, p.successText),
      DuesMonthStatus.overdue => (ProfileIcons.alert, p.errorSoft, p.errorText),
      DuesMonthStatus.unpaid => (AppIcons.clock, p.warningSoft, p.warningText),
      DuesMonthStatus.refunded => (AppIcons.refresh, p.tealS, p.teal),
      DuesMonthStatus.exempt || DuesMonthStatus.removed => (AppIcons.minus, p.sf2, p.ink),
    };
    return StatusPill(label: label(context.l10n, status), icon: icon, background: bg, foreground: fg);
  }
}

/// Ödeme geçmişi satırının durumu: metin ve rengi.
(String, Color) duesPaymentLabel(BuildContext context, DuesPaymentStatus s) {
  final p = context.palette;
  final l = context.l10n;
  return switch (s) {
    DuesPaymentStatus.paid => (l.aidatPaid, p.successText),
    DuesPaymentStatus.pending => (l.aidatPending, p.warningText),
    DuesPaymentStatus.failed => (l.aidatFailed, p.errorText),
    DuesPaymentStatus.renewed => (l.aidatRenewed, p.mut),
    DuesPaymentStatus.refunded => (l.aidatRefunded, p.teal),
    DuesPaymentStatus.notApplied => (l.aidatNotApplied, p.errorText),
  };
}
