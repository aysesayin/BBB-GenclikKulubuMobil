import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/application.dart';
import '../../../../l10n/l10n.dart';
import '../../../home/home_links.dart' show openLink;
import '../../invoice/widgets/invoice_row.dart';
import '../../widgets/services_icons.dart';
import '../../widgets/svc_format.dart';
import '../../widgets/svc_navigation.dart';
import '../view_model/applications_view_model.dart';
import 'application_parts.dart';
import 'application_shortcuts.dart';
import 'detail_parts.dart' show requestStatusText;

/// Başvuru kartı: durum, kota/indirim notu, QR bilet, eylemler.
class ApplicationCard extends StatelessWidget {
  const ApplicationCard({
    super.key,
    required this.app,
    required this.vm,
    required this.onCancel,
    required this.onWithdrawRequest,
    required this.onPay,
    required this.onToggleTicket,
  });

  final Application app;
  final ApplicationsViewModel vm;
  final VoidCallback onCancel;

  /// Bekleyen iptal talebini geri çek (proje kararı 0014).
  final VoidCallback onWithdrawRequest;

  /// Ödeme bekleyen kayıt: `odeme/baslat` → 3D Secure.
  final VoidCallback onPay;
  final VoidCallback onToggleTicket;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final ticket = vm.ticketOf(app);
    final open = vm.openTicketId == app.id && ticket != null;
    final coupon = app.couponAmount ?? 0;
    final refund = vm.refundOf(app);
    final notes = [
      ...[app.quotaNote, app.note].whereType<String>().where((s) => s.isNotEmpty),
      if (app.queuePosition case final n?) l.aplQueuePosition('$n'),
      if (coupon > 0) l.svcAppCouponNote(SvcFmt.price(context, coupon)),
      if (app.status == ApplicationStatus.paymentIncomplete && refund == null) l.basvuruIncompleteNote,
      // Kayda açılan para iadesi (site gibi): durum ve tutar; bakiyeye ya da kupona döndüyse o da.
      if (refund != null)
        switch (refund.shownAmount) {
          final amount? => l.basvuruRefundNote(requestStatusText(context, refund.status), Fmt.currency(amount)),
          null => l.basvuruRefundStatusNote(requestStatusText(context, refund.status)),
        },
      if (refund?.balanceInstitution case final institution?) l.svcDetRefundToBalance(institution),
      if (refund?.couponCode case final code?) l.svcDetRefundCouponCode(code),
      if (app.escort == Escort.parent && app.isActive) l.svcEscortParentCancelNote,
      ?_documentNote(context),
      ?_cancelRequestNote(context),
    ];
    final actions = _actions(context);
    final header = ApplicationHeader(app: app, icon: SvcIcons.of(app.icon), now: vm.now);
    return Container(
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card), boxShadow: p.cardShadow),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Tasarımdaki kartta ayrı bir "Ayrıntılar" düğmesi yok: başvuru ayrıntısı kart başlığına dokununca açılır.
          // Çocukta ayrıntı (başvuru formu, belgeler, onaylar) veliye ait: başlık açılmaz.
          if (app.id.isEmpty || vm.readOnly)
            header
          else
            Pressable(
              onTap: () => context.push('${Routes.applications}/${app.id}', extra: app),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.card)),
              child: Semantics(hint: l.svcActDetails, child: header),
            ),
          for (final n in notes) ApplicationNote(n),
          for (final i in vm.invoicesOf(app))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: InvoiceRow(key: ValueKey('invoice-${i.id}-${i.status.name}'), invoice: i, name: app.title, onStale: vm.load),
            ),
          // Tasarım: başlıktan sonra bilet ve düğmeler 12 px aşağıda; notun kendi 8 px alt boşluğu sayılır.
          if (open) Padding(padding: EdgeInsets.only(top: notes.isEmpty ? 8 : 0), child: ApplicationTicketView(ticket: ticket)),
          if (actions.isNotEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(16, notes.isNotEmpty && !open ? 4 : 12, 16, 14),
              child: Row(
                children: [
                  for (var i = 0; i < actions.length; i++) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: actions[i])],
                ],
              ),
            )
          else
            const SizedBox(height: 6),
          ApplicationShortcuts(app: app, now: vm.now(), readOnly: vm.readOnly),
        ],
      ),
    );
  }

  String _date(BuildContext context, DateTime d) => Fmt.fullDate(d.toLocal(), Localizations.localeOf(context).languageCode);

  /// İstenen belgelerin özeti (proje kararı 0013): inceleniyor · uygun · geri çevrildi (son yükleme anıyla).
  String? _documentNote(BuildContext context) {
    final l = context.l10n;
    if (!app.isActive) return null;
    return switch (app.documentReview) {
      DocumentReview.pending => l.kyiDocsNotePending,
      DocumentReview.approved => app.status == ApplicationStatus.documentReview ? l.kyiDocsNoteApproved : null,
      DocumentReview.returned => switch (app.documentDeadline) {
        final d? => l.kyiDocsNoteReturnedUntil(_date(context, d)),
        null => l.kyiDocsNoteReturned,
      },
      null => null,
    };
  }

  /// İptal talebinin durumu (bekliyor / reddedildi / onaylandı) ya da süresi geçmişken talep gönderilebileceği.
  String? _cancelRequestNote(BuildContext context) {
    final l = context.l10n;
    final r = app.cancelRequest;
    if (r != null) {
      switch (r.status) {
        case CancelRequestStatus.pending:
          return r.requestedAt == null ? l.kyiReqPendingNoteNoDate : l.kyiReqPendingNote(_date(context, r.requestedAt!));
        case CancelRequestStatus.rejected when app.isActive:
          return r.decisionNote == null ? l.kyiReqRejected : l.kyiReqRejectedNote(r.decisionNote!);
        case CancelRequestStatus.approved when r.decidedAt != null:
          return l.kyiReqApproved(_date(context, r.decidedAt!));
        default:
          break;
      }
    }
    final late = app.cancelBlocker == 'SURE_GECTI' || app.cancelBlocker == 'IPTAL_KAPALI';
    if (app.isActive && app.canRequestCancel && late) return l.kyiReqDeadlineNote;
    return null;
  }

  List<Widget> _actions(BuildContext context) {
    final l = context.l10n;
    // Çocuk oturumu: yalnız bilet QR'ı (`kayitlarim/{id}/qr` açık); iptal, ödeme, yeniden başvuru veliye ait.
    if (vm.readOnly) {
      return [
        if (app.isActive && vm.hasTicket(app))
          AppButton(
            label: vm.openTicketId == app.id ? l.svcTicketHide : l.svcTicketShow,
            busy: vm.isTicketLoading(app.id),
            onPressed: onToggleTicket,
            size: AppButtonSize.medium,
          ),
      ];
    }
    final busy = vm.isBusy(app.id);
    Widget secondary(String label, VoidCallback? onTap, {bool loading = false}) =>
        AppButton(label: label, onPressed: onTap, busy: loading, variant: AppButtonVariant.outlineInk, size: AppButtonSize.medium);
    final cancelLabel = switch (app.cancelKind) {
      CancelKind.cancel => l.svcActCancel,
      CancelKind.withdraw => l.svcActWithdraw,
      CancelKind.request => l.svcActRequest,
    };
    final paying = vm.isPaying(app.id);
    final cancel = app.cancelRequestPending
        ? secondary(l.kyiReqWithdraw, busy || paying ? null : onWithdrawRequest, loading: busy)
        : app.canCancel
        ? secondary(cancelLabel, busy || paying ? null : onCancel, loading: busy)
        : null;
    final documents = app.documentReview == DocumentReview.returned && app.isActive
        ? AppButton(
            label: l.kyiDocsAction,
            size: AppButtonSize.medium,
            onPressed: () => context.push('${Routes.applications}/${app.id}', extra: app),
          )
        : null;
    if (app.isActive) {
      return [
        if (vm.hasTicket(app))
          AppButton(
            label: vm.openTicketId == app.id ? l.svcTicketHide : l.svcTicketShow,
            busy: vm.isTicketLoading(app.id),
            onPressed: onToggleTicket,
            size: AppButtonSize.medium,
          )
        else if (app.status == ApplicationStatus.pendingPayment)
          AppButton(label: l.svcActPay, busy: paying, onPressed: busy || paying ? null : onPay, size: AppButtonSize.medium)
        else
          ?documents,
        ?cancel,
      ];
    }
    return [
      if (app.status == ApplicationStatus.paymentIncomplete)
        if (app.retryLink case final link?)
          AppButton(label: l.basvuruActRetry, onPressed: () => openLink(context, link), size: AppButtonSize.medium),
      // Yeni dönem önerisi varken biten programa yeniden başvuru gösterilmez.
      if (app.status == ApplicationStatus.attended && app.sourceId.isNotEmpty && app.nextTermLink == null)
        secondary(l.svcActReapply, () => app.sourceType == ApplicationSource.event
            ? context.push(Routes.event(app.sourceId))
            : openSessions(context, app.sourceId)),
      if (app.status == ApplicationStatus.cancelled && (app.couponAmount ?? 0) > 0) secondary(l.svcActCoupons, () => context.push(Routes.coupons)),
    ];
  }
}
