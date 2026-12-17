import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_icon.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../../core/widgets/app_sheet.dart';
import '../../../../data/models/services/application.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/pending_payments_view_model.dart';
import 'pending_payment_strip.dart' show pendingPayCardIcon;

/// Şeride dokununca açılan ayrıntı: başvuru, büyük kalan süre, süre çizgisi, ne olacağı; "Ödemeye geç" ve
/// "Başvurularımda gör". Kayıt ödenir ya da süresi dolarsa pencere kendiliğinden kapanır; kapanmadan önce nedeni
/// ekran okuyucuya söylenir (WCAG 4.1.3 / 3.2.5).
abstract final class PendingPaymentSheet {
  static Future<void> show(
    BuildContext context, {
    required PendingPaymentsViewModel vm,
    required Application app,
    required VoidCallback onPay,
    required VoidCallback onList,
  }) {
    var closing = false;
    return AppSheet.show<void>(
      context,
      builder: (ctx) => ListenableBuilder(
        listenable: vm,
        builder: (ctx, _) {
          final live = vm.task(PendingTask.payment(app).key);
          if (live == null) {
            if (!closing) {
              closing = true;
              // Süre dolduysa ayrılan yer düştü; dolmadıysa kayıt ödendi ya da artık ödeme beklemiyor.
              final expired = app.paymentDueAt != null && vm.remaining(PendingTask.payment(app)) == Duration.zero;
              ctx.announce(expired ? ctx.l10n.a11yServicesPendingExpired : ctx.l10n.a11yServicesPendingClosed);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (ctx.mounted) Navigator.of(ctx).maybePop();
              });
            }
            return const SizedBox.shrink();
          }
          return _Body(
            vm: vm,
            task: live,
            onPay: () {
              closing = true;
              Navigator.of(ctx).pop();
              onPay();
            },
            onList: () {
              closing = true;
              Navigator.of(ctx).pop();
              onList();
            },
          );
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.vm, required this.task, required this.onPay, required this.onList});

  final PendingPaymentsViewModel vm;
  final PendingTask task;
  final VoidCallback onPay, onList;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final app = task.application!;
    final urgent = vm.isUrgent(task);
    final bg = urgent ? p.errorSoft : p.warningSoft;
    final fg = urgent ? p.errorText : p.warningText;
    final accent = urgent ? p.error : p.warning;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadii.pill)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(urgent ? AppIcons.clock : pendingPayCardIcon, size: 13, color: fg, strokeWidth: 2.6),
                  const SizedBox(width: 6),
                  Text(l.pendPaySheetChip, style: AppTypography.body(12, weight: FontWeight.w900, color: fg)),
                ],
              ),
            ),
            const Spacer(),
            AppIconButton(
              icon: AppIcons.close,
              semanticLabel: l.commonClose,
              color: p.mut,
              iconSize: 20,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Semantics(header: true, child: Text(app.title, style: AppTypography.display(24, height: 1.2, color: p.ink))),
        if (app.subtitle.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(app.subtitle, style: AppTypography.body(14, weight: FontWeight.w600, color: p.mut)),
        ],
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadii.tile)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.pendPaySheetHeld, style: AppTypography.body(11, weight: FontWeight.w800, color: fg).copyWith(letterSpacing: .66)),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    formatPendingCountdown(vm.remaining(task)),
                    style: AppTypography.display(44, height: 1, color: urgent ? fg : p.ink).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                  const SizedBox(width: 8),
                  Text(l.pendPaySheetLeft, style: AppTypography.body(14, weight: FontWeight.w800, color: fg)),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: vm.progress(task),
                  minHeight: 6,
                  color: accent,
                  backgroundColor: fg.withValues(alpha: .16),
                ),
              ),
              const SizedBox(height: 10),
              Text(l.pendPaySheetNote, style: AppTypography.body(13, weight: FontWeight.w700, color: fg, height: 1.4)),
            ],
          ),
        ),
        const SizedBox(height: 20),
        AppButton(label: l.pendPaySheetPay, busy: vm.isPaying(app.id), onPressed: onPay),
        const SizedBox(height: 4),
        AppButton.text(label: l.pendPaySheetList, onPressed: onList),
      ],
    );
  }
}
