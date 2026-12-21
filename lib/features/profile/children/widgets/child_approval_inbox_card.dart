import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/child_approval.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/child_approval_inbox_view_model.dart';

/// "Onay bekleyen istekler" kartı (veli tarafı, hesap karar 0005): başka biri bu velinin çocuğuna veli olarak eklenmek
/// istiyor; veli Onayla / Reddet ile karar verir (red onay sheet'iyle). Liste boşsa ya da okunamadıysa kart hiç
/// çizilmez (isteğe bağlı blok; "Yakında" ya da hata gösterilmez).
class ChildApprovalInboxCard extends StatelessWidget {
  const ChildApprovalInboxCard({super.key});

  @override
  Widget build(BuildContext context) {
    final inbox = context.watch<ChildApprovalInboxViewModel>();
    final items = inbox.items;
    if (items.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(l.childAprInboxTitle, style: AppTypography.display(20, color: p.ink)),
          ),
          const SizedBox(height: 8),
          Text(l.childAprInboxBody, style: AppTypography.body(13, color: p.mut, height: 1.4)),
          for (final item in items) ...[
            const SizedBox(height: 14),
            _IncomingRow(item: item, inbox: inbox),
          ],
        ],
      ),
    );
  }
}

class _IncomingRow extends StatelessWidget {
  const _IncomingRow({required this.item, required this.inbox});

  final IncomingChildApproval item;
  final ChildApprovalInboxViewModel inbox;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final name = item.requesterMaskedName ?? l.childAprUnnamedParent;
    final until = item.expiresAt?.toLocal();
    final locale = Localizations.localeOf(context).languageCode;
    final busy = inbox.decidingId == item.id;
    final locked = inbox.decidingId != null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: p.line, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.childAprInboxRow(name, item.childName), style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink, height: 1.3)),
          if (until != null) ...[
            const SizedBox(height: 4),
            Text(
              l.childAprInboxValidUntil('${Fmt.fullDate(until, locale)} ${Fmt.time(until, locale)}'),
              style: AppTypography.body(12, color: p.mut),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: l.childAprApprove,
                  semanticLabel: l.childAprApproveSemantics(name),
                  size: AppButtonSize.small,
                  busy: busy,
                  onPressed: locked ? null : () => unawaited(_decide(context, approve: true)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  label: l.childAprReject,
                  semanticLabel: l.childAprRejectSemantics(name),
                  variant: AppButtonVariant.outlineLine,
                  size: AppButtonSize.small,
                  onPressed: locked ? null : () => unawaited(_decide(context, approve: false)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Red onay sheet'iyle; sonuç snack ile bildirilir.
  Future<void> _decide(BuildContext context, {required bool approve}) async {
    final l = context.l10n;
    final name = item.requesterMaskedName ?? l.childAprUnnamedParent;
    if (!approve) {
      final ok = await showConfirmSheet(
        context,
        title: l.childAprRejectConfirmTitle,
        message: l.childAprRejectConfirmBody(name, item.childName),
        confirmLabel: l.childAprReject,
        destructive: true,
      );
      if (!ok || !context.mounted) return;
    }
    final error = await inbox.decide(item, approve: approve);
    if (!context.mounted || error is CancelledException) return;
    if (error == null) {
      unawaited(Haptics.medium());
      showProfileSnack(context, approve ? l.childAprApprovedSnack : l.childAprRejectedSnack);
      return;
    }
    showProfileSnack(context, _errorText(context, error));
  }

  static String _errorText(BuildContext context, AppException e) {
    final l = context.l10n;
    return switch (e) {
      RateLimitException(:final retryAfterSeconds?) => l.profileChildRateLimited(retryAfterSeconds),
      AppException(code: ChildApprovalCodes.parentLimit) => l.childAprParentLimit,
      // İstek yok ya da kapandı (süresi doldu, iptal edildi, çocuk zaten bağlandı): listeden düştü.
      NotFoundException() || ConflictException() => l.childAprRequestGone,
      NetworkException() => errorMessageOf(context, e),
      _ when childProfileMessageFor(l, e) != null => errorMessageOf(context, e),
      _ => l.childAprFailed,
    };
  }
}
