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
import '../../../profile/widgets/document_picker.dart';
import '../view_model/application_detail_view_model.dart';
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

/// İşlem sonucu. Başarılı istek detayı yeniden yükler (ViewLoading) ve isteği başlatan satır ağaçtan düşebilir: messenger
/// ve metinler await'ten önce alınır, bildirim satırın bağlamına bakmadan gösterilir.
void _toast(ScaffoldMessengerState messenger, String text) {
  if (!messenger.mounted) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

String _date(BuildContext context, DateTime? d) => d == null ? '' : Fmt.fullDate(d.toLocal(), Localizations.localeOf(context).languageCode);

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
                    if (vm.app.subtitle.isNotEmpty)
                      Text(vm.app.subtitle, style: AppTypography.body(13, color: context.palette.mut)),
                    _Section(title: l.svcDetAttendance, children: [
                      if (d.attendance.isEmpty) _Muted(l.svcDetAttendanceEmpty),
                      for (final a in d.attendance) _AttendanceRow(a),
                    ]),
                    if (d.makeUps.isNotEmpty)
                      _Section(title: l.svcDetMakeUps, children: [for (final m in d.makeUps) _MakeUpRow(m)]),
                    if (d.quotas.isNotEmpty)
                      _Section(title: l.svcDetQuota, children: [
                        for (final q in d.quotas)
                          _Line(title: q.name, subtitle: q.limit, trailing: l.svcDetQuotaLine(q.remaining, q.total)),
                      ]),
                    SubmittedAnswersSection(app: vm.app),
                    if (d.documents.isNotEmpty) _DocumentsSection(documents: d.documents),
                    if (d.refunds.isNotEmpty) _RefundSection(details: d),
                    if (d.consents.isNotEmpty)
                      _Section(title: l.svcDetConsents, children: [for (final c in d.consents) _ConsentTile(c)]),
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

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink))),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card), boxShadow: p.cardShadow),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ],
      ),
    );
  }
}

class _Muted extends StatelessWidget {
  const _Muted(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(text, style: AppTypography.body(13, color: context.palette.mut)),
  );
}

class _Line extends StatelessWidget {
  const _Line({required this.title, this.subtitle = '', this.trailing, this.action});

  final String title, subtitle;
  final String? trailing;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink)),
                  if (subtitle.isNotEmpty) Text(subtitle, style: AppTypography.body(12, color: p.mut)),
                  if (trailing != null) Text(trailing!, style: AppTypography.body(12, weight: FontWeight.w800, color: p.accentText)),
                ],
              ),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

String _requestStatus(BuildContext context, RequestStatus s) {
  final l = context.l10n;
  return switch (s) {
    RequestStatus.requested => l.svcReqRequested,
    RequestStatus.pending => l.svcReqPending,
    RequestStatus.approved => l.svcReqApproved,
    RequestStatus.rejected => l.svcReqRejected,
    RequestStatus.planned => l.svcReqPlanned,
    RequestStatus.completed => l.svcReqCompleted,
    RequestStatus.failed => l.svcReqFailed,
    RequestStatus.sending => l.svcReqSending,
    RequestStatus.cancelled => l.svcReqCancelled,
    RequestStatus.unknown => l.svcReqUnknown,
  };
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
    _toast(messenger, error == null ? l.svcDetMakeUpSent : errorMessageFor(l, error));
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
    return _Line(
      title: [_date(context, a.date), a.time].where((s) => s.isNotEmpty).join(' · '),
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
    return _Line(
      title: _date(context, m.lessonDate),
      subtitle: m.makeUpDate == null ? (m.note ?? '') : l.svcDetMakeUpOn(_date(context, m.makeUpDate)),
      trailing: _requestStatus(context, m.status),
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
                      _toast(messenger, error == null ? l.svcDetMakeUpCancelled : errorMessageFor(l, error));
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
        Text(l.svcDetMakeUpAsk, style: AppTypography.display(20)),
        const SizedBox(height: 12),
        Text(l.svcDetMakeUpReason, style: AppTypography.body(13, color: context.palette.mut)),
        const SizedBox(height: 6),
        SegmentedTabs(
          labels: [l.svcDetReasonExcuse, l.svcDetReasonReport],
          index: _reason.index,
          onChanged: (i) => setState(() => _reason = MakeUpReason.values[i]),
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
    return _Section(
      title: l.svcDetRefund,
      children: [
        for (final r in details.refunds)
          _Line(
            title: Fmt.currency(r.approved ?? r.requested),
            subtitle: [
              _date(context, r.createdAt),
              if (r.couponCode != null) l.svcDetRefundCouponCode(r.couponCode!),
              if (r.balanceInstitution != null) l.svcDetRefundToBalance(r.balanceInstitution!),
            ].where((s) => s.isNotEmpty).join(' · '),
            trailing: _requestStatus(context, r.status),
          ),
      ],
    );
  }
}

/// İstenen belgeler (proje kararı 0013): karar, personel notu; geri çevrilen belge yeni dosyayla yeniden yüklenir.
class _DocumentsSection extends StatelessWidget {
  const _DocumentsSection({required this.documents});

  final List<RegistrationDocument> documents;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final review = context.watch<ApplicationDetailViewModel>().app.status == ApplicationStatus.documentReview;
    return _Section(
      title: l.kyiDocsTitle,
      children: [
        if (review) _Muted(l.kyiDocsNotePending),
        for (final doc in documents) _DocumentRow(doc),
      ],
    );
  }
}

class _DocumentRow extends StatelessWidget {
  const _DocumentRow(this.doc);

  final RegistrationDocument doc;

  Future<void> _reupload(BuildContext context) async {
    final vm = context.read<ApplicationDetailViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final file = await pickDocument(context);
    if (file == null || !context.mounted) return;
    if (file.tooLarge) {
      _toast(messenger, l.kyiReqDocumentTooLarge);
      return;
    }
    final error = await vm.reuploadDocument(doc, path: file.path, name: file.name);
    _toast(messenger, error == null ? l.kyiDocUploaded(doc.name) : errorMessageFor(l, error));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<ApplicationDetailViewModel>();
    final decision = switch (doc.decision) {
      DocumentDecision.pending => l.kyiDocDecisionPending,
      DocumentDecision.approved => l.kyiDocDecisionApproved,
      DocumentDecision.rejected => l.kyiDocDecisionRejected,
      DocumentDecision.unknown => l.svcReqUnknown,
    };
    return _Line(
      title: doc.required ? doc.name : '${doc.name} (${l.kyiDocOptional})',
      subtitle: [
        if (doc.fromEarlier) l.kyiDocFromEarlier,
        if (doc.fileName case final f?) l.kyiDocFile(f),
        if (doc.note case final n?) l.kyiDocStaffNote(n),
      ].join('\n'),
      trailing: decision,
      action: doc.canReupload
          ? AppButton.outline(
              label: l.kyiDocReupload,
              expand: false,
              busy: vm.isBusy(doc.id),
              onPressed: vm.isBusy(doc.id) ? null : () => _reupload(context),
            )
          : null,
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
            : Text(context.l10n.svcDetAcceptedAt(_date(context, c.acceptedAt)), style: AppTypography.body(12, color: p.mut)),
        children: [Text(c.body, style: AppTypography.body(13, color: p.ink, height: 1.4))],
      ),
    );
  }
}
