import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/application.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/services_icons.dart';
import '../../widgets/svc_format.dart';
import '../../widgets/svc_navigation.dart';
import '../view_model/applications_view_model.dart';
import 'application_parts.dart';

/// Başvuru kartı: durum, kota/indirim notu, QR bilet, eylemler.
class ApplicationCard extends StatelessWidget {
  const ApplicationCard({
    super.key,
    required this.app,
    required this.vm,
    required this.onCancel,
    required this.onPay,
    required this.onToggleTicket,
  });

  final Application app;
  final ApplicationsViewModel vm;
  final VoidCallback onCancel;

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
    final notes = [
      ...[app.quotaNote, app.note].whereType<String>().where((s) => s.isNotEmpty),
      if (coupon > 0) l.svcAppCouponNote(SvcFmt.price(context, coupon)),
      if (app.escort == Escort.parent && app.isActive) l.svcEscortParentCancelNote,
    ];
    final actions = _actions(context);
    return Container(
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card), boxShadow: p.cardShadow),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Tasarımdaki kartta ayrı bir "Ayrıntılar" düğmesi yok: başvuru ayrıntısı kart başlığına dokununca açılır.
          Semantics(
            button: app.id.isNotEmpty,
            hint: app.id.isEmpty ? null : l.svcActDetails,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: app.id.isEmpty ? null : () => context.push('${Routes.applications}/${app.id}', extra: app),
                child: ApplicationHeader(app: app, hoursLeft: vm.hoursLeft(app), icon: SvcIcons.of(app.icon)),
              ),
            ),
          ),
          for (final n in notes) ApplicationNote(n),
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
        ],
      ),
    );
  }

  List<Widget> _actions(BuildContext context) {
    final l = context.l10n;
    final busy = vm.isBusy(app.id);
    Widget secondary(String label, VoidCallback? onTap, {bool loading = false}) =>
        AppButton(label: label, onPressed: onTap, busy: loading, variant: AppButtonVariant.outlineInk, size: AppButtonSize.medium);
    final cancelLabel = switch (app.cancelKind) {
      CancelKind.cancel => l.svcActCancel,
      CancelKind.withdraw => l.svcActWithdraw,
      CancelKind.request => l.svcActRequest,
    };
    final paying = vm.isPaying(app.id);
    final cancel = app.canCancel ? secondary(cancelLabel, busy || paying ? null : onCancel, loading: busy) : null;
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
          AppButton(label: l.svcActPay, busy: paying, onPressed: busy || paying ? null : onPay, size: AppButtonSize.medium),
        ?cancel,
      ];
    }
    return [
      if (app.status == ApplicationStatus.attended && app.sourceId.isNotEmpty)
        secondary(l.svcActReapply, () => app.sourceType == ApplicationSource.event
            ? context.push(Routes.event(app.sourceId))
            : openSessions(context, app.sourceId)),
      if (app.status == ApplicationStatus.cancelled && (app.couponAmount ?? 0) > 0) secondary(l.svcActCoupons, () => context.push(Routes.coupons)),
    ];
  }
}
