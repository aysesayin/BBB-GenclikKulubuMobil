import 'package:flutter/material.dart';

import '../../../l10n/l10n.dart';
import '../../events/widgets/payment_notice.dart';

/// Belge incelemesine giren kaydın sonucu (site `basvuru` sayfası `basvuru-belge-sonucu`): başvuru alındı, belgeler
/// inceleniyor; [paid] ise ödeme adımının belgeler uygun bulununca Başvurularım'da açılacağı. [onApplications] verilirse
/// "Başvurularım" düğmesi çıkar (kişi zaten oraya götürülüyorsa verilmez).
void showDocumentReviewNotice(
  BuildContext context, {
  required String program,
  required bool paid,
  VoidCallback? onApplications,
}) {
  final l = context.l10n;
  PaymentNotice.show(
    context,
    tone: PaymentNoticeTone.checking,
    title: l.kyiReviewTitle,
    body: l.kyiReviewBody(program),
    detail: paid ? l.kyiReviewPay : null,
    actionLabel: l.svcAppsTitle,
    onAction: onApplications,
  );
}
