import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/application.dart';
import '../../../../data/models/services/application_details.dart';
import '../../../../data/repositories/application_repository.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/application_detail_view_model.dart';
import '../widgets/application_parts.dart';
import '../widgets/detail_documents.dart';
import '../widgets/detail_parts.dart';
import '../widgets/submitted_answers_section.dart';

/// Başvuru ayrıntısı (`/profil/basvurularim/:id`): katılımlar ve telafi, istenen belgeler, iade sonuçları, kalan hak,
/// onaylanan metinler.
class ApplicationDetailView extends StatelessWidget {
  const ApplicationDetailView({super.key, required this.app});

  final Application app;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => ApplicationDetailViewModel(sl<ApplicationRepository>(), app)..load(),
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ApplicationDetailViewModel>();
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: l.svcDetTitle, titleSize: 22),
          Expanded(
            child: ViewStateBuilder<ApplicationDetails>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const Center(child: CircularProgressIndicator(strokeWidth: 3)),
              builder: (context, d, {required offline}) => RefreshIndicator(
                onRefresh: vm.load,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 24),
                  children: [
                    if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
                    Text(vm.app.title, style: AppTypography.display(20)),
                    if (applicationSubtitle(context.l10n, vm.app) case final s when s.isNotEmpty)
                      Text(s, style: AppTypography.body(13, color: context.palette.mut)),
                    // Para iadesi açılmışsa ücret çekilmiştir: not yalnız iadesiz başvuruda.
                    if (vm.app.status == ApplicationStatus.paymentIncomplete && d.refunds.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '${l.basvuruStatusIncomplete}. ${l.basvuruIncompleteNote}',
                          style: AppTypography.body(13, weight: FontWeight.w800, color: context.palette.warningText),
                        ),
                      ),
                    DetailSection(title: l.svcDetAttendance, children: [
                      if (d.attendance.isEmpty) DetailMuted(l.svcDetAttendanceEmpty),
                      for (final a in d.attendance) _AttendanceRow(a),
                    ]),
                    if (d.makeUps.isNotEmpty)
                      DetailSection(title: l.svcDetMakeUps, children: [for (final m in d.makeUps) _MakeUpRow(m)]),
                    if (d.quotas.isNotEmpty)
                      DetailSection(title: l.svcDetQuota, children: [
                        for (final q in d.quotas)
                          DetailLine(title: q.name, subtitle: q.limit, trailing: l.svcDetQuotaLine(q.remaining, q.total)),
                      ]),
                    SubmittedAnswersSection(app: vm.app),
                    if (d.documents.isNotEmpty) DetailDocumentsSection(documents: d.documents),
                    if (d.refunds.isNotEmpty) _RefundSection(details: d),
                    if (d.consents.isNotEmpty)
                      DetailSection(title: l.svcDetConsents, children: [for (final c in d.consents) _ConsentTile(c)]),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AttendanceRow extends StatelessWidget {
  const _AttendanceRow(this.a);

  final AttendanceRecord a;

  Future<void> _ask(BuildContext context) async {
    final vm = context.read<ApplicationDetailViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final input = await AppSheet.show<(MakeUpReason, String)>(context, builder: (_) => const _MakeUpForm());
    if (input == null || !context.mounted) return;
    final error = await vm.requestMakeUp(a.lessonId, input.$1, input.$2);
    showDetailToast(messenger, error == null ? l.svcDetMakeUpSent : errorMessageFor(l, error));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<ApplicationDetailViewModel>();
    final status = switch (a.status) {
      AttendanceStatus.attended => l.svcDetAttended,
      AttendanceStatus.absent => l.svcDetAbsent,
      AttendanceStatus.excused => l.svcDetExcused,
      AttendanceStatus.late => l.svcDetLate,
      AttendanceStatus.unknown => l.svcReqUnknown,
    };
    return DetailLine(
      title: [detailDate(context, a.date), a.time].where((s) => s.isNotEmpty).join(' · '),
      trailing: status,
      action: a.makeUpAllowed
          ? AppButton.outline(
              label: l.svcDetMakeUpAsk,
              expand: false,
              busy: vm.isBusy(a.lessonId),
              onPressed: vm.isBusy(a.lessonId) ? null : () => _ask(context),
            )
          : null,
    );
  }
}

class _MakeUpRow extends StatelessWidget {
  const _MakeUpRow(this.m);

  final MakeUpRequest m;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<ApplicationDetailViewModel>();
    return DetailLine(
      title: detailDate(context, m.lessonDate),
      subtitle: m.makeUpDate == null ? (m.note ?? '') : l.svcDetMakeUpOn(detailDate(context, m.makeUpDate)),
      trailing: requestStatusText(context, m.status),
      action: m.cancellable
          ? AppButton.text(
              label: l.svcActCancel,
              expand: false,
              busy: vm.isBusy(m.id),
              onPressed: vm.isBusy(m.id)
                  ? null
                  : () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final error = await vm.cancelMakeUp(m.id);
                      showDetailToast(messenger, error == null ? l.svcDetMakeUpCancelled : errorMessageFor(l, error));
                    },
            )
          : null,
    );
  }
}

class _MakeUpForm extends StatefulWidget {
  const _MakeUpForm();

  @override
  State<_MakeUpForm> createState() => _MakeUpFormState();
}

class _MakeUpFormState extends State<_MakeUpForm> {
  final _note = TextEditingController();
  var _reason = MakeUpReason.excuse;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.svcDetMakeUpAsk, style: AppTypography.display(20))),
        const SizedBox(height: 12),
        // "Neden" etiketi sekmelerin grup adı: ekran okuyucu sekmeye gelince hangi soruyu yanıtladığını duyar (WCAG 1.3.1).
        ExcludeSemantics(child: Text(l.svcDetMakeUpReason, style: AppTypography.body(13, color: context.palette.mut))),
        const SizedBox(height: 6),
        Semantics(
          container: true,
          label: l.svcDetMakeUpReason,
          child: SegmentedTabs(
            labels: [l.svcDetReasonExcuse, l.svcDetReasonReport],
            index: _reason.index,
            onChanged: (i) => setState(() => _reason = MakeUpReason.values[i]),
          ),
        ),
        const SizedBox(height: 12),
        AppTextField(label: l.svcDetNote, controller: _note, maxLines: 3),
        const SizedBox(height: 16),
        AppButton(label: l.svcDetSend, onPressed: () => Navigator.of(context).pop((_reason, _note.text))),
      ],
    );
  }
}

/// İade sonuçları (`iade/taleplerim`). Ayrı iade talebi yok (proje kararı 0014): iade, iptal talebinin onayıyla kurumun
/// yöntemiyle başlar ve burada görünür.
class _RefundSection extends StatelessWidget {
  const _RefundSection({required this.details});

  final ApplicationDetails details;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return DetailSection(
      title: l.svcDetRefund,
      children: [
        for (final r in details.refunds)
          DetailLine(
            // Karar verilmeden ve rette tutar yok (site gibi): başlık durum olur.
            title: switch (r.shownAmount) {
              final amount? => Fmt.currency(amount),
              null => requestStatusText(context, r.status),
            },
            subtitle: [
              detailDate(context, r.createdAt),
              if (r.couponCode != null) l.svcDetRefundCouponCode(r.couponCode!),
              if (r.balanceInstitution != null) l.svcDetRefundToBalance(r.balanceInstitution!),
            ].where((s) => s.isNotEmpty).join(' · '),
            trailing: r.shownAmount == null ? null : requestStatusText(context, r.status),
          ),
      ],
    );
  }
}

class _ConsentTile extends StatelessWidget {
  const _ConsentTile(this.c);

  final AcceptedConsent c;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 10),
        title: Text(c.title, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink)),
        subtitle: c.acceptedAt == null
            ? null
            : Text(context.l10n.svcDetAcceptedAt(detailDate(context, c.acceptedAt)), style: AppTypography.body(12, color: p.mut)),
        children: [Text(c.body, style: AppTypography.body(13, color: p.ink, height: 1.4))],
      ),
    );
  }
}
