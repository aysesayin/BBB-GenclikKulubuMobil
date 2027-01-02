import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/session/child_access_controller.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/invoice.dart';
import '../../../../data/models/services/payment.dart' show RefundCredit;
import '../../../../data/models/training/athlete_dues.dart';
import '../../../../data/models/training/training_approval.dart';
import '../../../../data/repositories/invoice_repository.dart';
import '../../../../data/repositories/training_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../../../../l10n/l10n.dart';
import '../../../events/widgets/payment_notice.dart';
import '../../../profile/consents/consent_gate.dart';
import '../../../profile/widgets/list_skeleton.dart';
import '../../../profile/widgets/profile_ui.dart';
import '../../../services/invoice/widgets/invoice_row.dart';
import '../../../services/widgets/svc_format.dart';
import '../view_model/dues_view_model.dart';
import '../widgets/athlete_dues_card.dart';
import '../widgets/dues_format.dart';
import '../widgets/training_approval_card.dart';
import '../widgets/training_approval_texts.dart';
import 'dues_pay_view.dart';

/// I · Aidatlarım (tam ekran; web `hesabim/aidatlar`): eğitmenin kaydettiği sporcu kayıtları (kişinin kendisi ya da
/// çocuğu), ay ay aidat durumu, ödeme (ay seçimi → kart ekranı) ve ödeme geçmişi. Üstte eğitmenin eklediği ve kabulü
/// bekleyen kayıtlar (GK-038, site `AntrenmanOnayKarti`); çocuk oturumunda istenmez ve çizilmez (veli onaylar; ekran
/// zaten veliye ait).
class DuesView extends StatelessWidget {
  const DuesView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (c) {
          final child = ChildAccessScope.read(c).isChild;
          return DuesViewModel(
            sl<TrainingRepository>(),
            approvalsEnabled: !child,
            invoices: child || !sl.isRegistered<InvoiceRepository>() ? null : sl<InvoiceRepository>(),
          )..load();
        },
        child: const _Body(),
      );
}

class _Body extends StatelessWidget {
  const _Body();

  /// Öde: ay seçimi ve onay → kart ekranı (banka dahil) → sonuç bildirimi ve listenin yenilenmesi.
  static Future<void> _pay(BuildContext context, DuesViewModel vm, AthleteDues athlete) async {
    final request = await DuesPayView.open(context, athlete);
    if (request == null) return;
    final r = await sl<PaymentLauncher>().pay(request);
    unawaited(vm.paid(r));
    if (!context.mounted) return;
    final l = context.l10n;
    switch (r.outcome) {
      case PaymentOutcome.success:
        PaymentNotice.show(context, tone: PaymentNoticeTone.success, title: l.svcPayDoneTitle, body: l.aidatPayDone(athlete.name));
      case PaymentOutcome.pending:
        PaymentNotice.show(context, tone: PaymentNoticeTone.checking, title: l.aidatPayCheckingTitle, body: l.aidatPayCheckingBody);
      case PaymentOutcome.failed:
        PaymentNotice.show(context, tone: PaymentNoticeTone.failed, title: l.aidatPayFailedTitle, body: r.message ?? l.aidatPayDeclined);
      case PaymentOutcome.cancelled:
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DuesViewModel>();
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.aidatTitle),
          Expanded(
            child: ViewStateBuilder<DuesOverview>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [320, 120]),
              // Son kayıt reddedildiyse sonuç iletisi boş durumun üstünde kalır (site: sonuç + "aidat yok").
              empty: (_) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (vm.outcome case final o?) Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 0), child: _OutcomeBanner(outcome: o)),
                  Expanded(child: EmptyState(title: l.aidatEmptyTitle, message: l.aidatEmptyMessage)),
                ],
              ),
              builder: (context, data, {required offline}) => RefreshIndicator(
                onRefresh: vm.refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.paddingOf(context).bottom + 32),
                  children: [
                    if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
                    Text(l.aidatIntro, style: AppTypography.body(14, weight: FontWeight.w600, height: 1.5, color: context.palette.mut)),
                    if (vm.outcome case final o?) ...[const SizedBox(height: 14), _OutcomeBanner(outcome: o)],
                    if (vm.approvalsEnabled)
                      for (final a in data.approvals) ...[const SizedBox(height: 14), _ApprovalCard(approval: a)],
                    for (final a in data.athletes) ...[const SizedBox(height: 14), AthleteDuesCard(athlete: a, onPay: vm.canPay(a) ? () => _pay(context, vm, a) : null)],
                    if (data.payments case final payments?) ...[
                      const SizedBox(height: 26),
                      SectionHeader(title: l.aidatHistory, padding: EdgeInsets.zero),
                      const SizedBox(height: 10),
                      if (payments.isEmpty)
                        Text(l.aidatHistoryEmpty, style: AppTypography.body(14, weight: FontWeight.w700, color: context.palette.mut))
                      else
                        DividedCard(margin: EdgeInsets.zero, children: [for (final p in payments) _PaymentRow(payment: p, invoices: data.invoicesOf(p), onStale: vm.refresh)]),
                    ],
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

/// Kartı görünüm modeline bağlar: kabul, iki adımlı ret, Onaylarım (kurumun seti) ve branş sayfası.
class _ApprovalCard extends StatelessWidget {
  const _ApprovalCard({required this.approval});

  final TrainingApproval approval;

  /// Onaylarım'ı aidatın gelir sahibi kurumunun setiyle açar (site `?kurum=`, dönüş buraya); dönünce liste yeniden
  /// okunur: eksik kalmadıysa "Kaydı kabul et" açılır.
  Future<void> _approveTexts(BuildContext context) async {
    final vm = context.read<DuesViewModel>();
    await ConsentGate.open(context, institutionId: approval.institutionId);
    if (!vm.isDisposed) await vm.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DuesViewModel>();
    final a = approval;
    final error = vm.errorFor(a.athleteId);
    return TrainingApprovalCard(
      approval: a,
      busy: vm.busyId == a.athleteId,
      locked: vm.busyId != null && vm.busyId != a.athleteId,
      error: error == null ? null : trainingApprovalErrorFor(context.l10n, error),
      onAccept: () => vm.accept(a),
      onReject: () => vm.reject(a),
      onApproveTexts: () => _approveTexts(context),
      onBranch: a.branchSlug.isEmpty ? null : () => context.push(Routes.trainingBranch(a.branchSlug)),
    );
  }
}

/// "Deniz kaydı kabul edildi." (site `antrenman-onay-sonuc`, `role="status"`).
class _OutcomeBanner extends StatelessWidget {
  const _OutcomeBanner({required this.outcome});

  final TrainingApprovalOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final text = switch (outcome.action) {
      TrainingApprovalAction.accepted => l.trnOnayAccepted(outcome.name),
      TrainingApprovalAction.rejected => l.trnOnayRejected(outcome.name),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('trainingApprovalOutcome'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: p.successSoft, borderRadius: BorderRadius.circular(AppRadii.lg)),
        child: Text(text, style: AppTypography.body(14, weight: FontWeight.w900, color: p.successText, height: 1.4)),
      ),
    );
  }
}

/// "Ela S. E. · Yüzme", "Eylül 2026", "4 Eylül 2026 · Ödendi", sağda tutar; altında iadenin yolu ve fatura.
class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.payment, required this.invoices, required this.onStale});

  final DuesPayment payment;
  final List<Invoice> invoices;
  final VoidCallback onStale;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final locale = Localizations.localeOf(context).toString();
    final (label, color) = duesPaymentLabel(context, payment.status);
    final at = payment.at;
    final row = MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text([payment.athlete, payment.branch].where((s) => s.isNotEmpty).join(' · '), style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                  if (payment.months.isNotEmpty)
                    Text(
                      payment.months.map((m) => Fmt.monthYear(m, locale)).join(', '),
                      style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.35),
                    ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: label, style: TextStyle(color: color, fontWeight: FontWeight.w900)),
                        if (at != null) TextSpan(text: ' · ${Fmt.fullDate(at, locale)}'),
                      ],
                    ),
                    style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut),
                  ),
                  if (payment.refundCredit case final credit?)
                    Text(
                      switch (credit) {
                        RefundCredit.balance => context.l10n.iadeDuesBalance,
                        RefundCredit.coupon => context.l10n.iadeDuesCoupon,
                      },
                      style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(SvcFmt.money(context, payment.amount), style: AppTypography.number(16, color: p.ink)),
          ],
        ),
      ),
    );
    if (invoices.isEmpty) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        for (final i in invoices)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 13),
            child: InvoiceRow(key: ValueKey('invoice-${i.id}-${i.status.name}'), invoice: i, name: payment.athlete, onStale: onStale),
          ),
      ],
    );
  }
}
