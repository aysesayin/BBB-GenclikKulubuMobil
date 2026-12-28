import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/payment.dart';
import '../../../../data/models/training/athlete_dues.dart';
import '../../../../l10n/l10n.dart';
import '../../../services/apply/widgets/apply_parts.dart';
import '../../../services/widgets/group_format.dart';
import '../../../services/widgets/registration_summary_card.dart';
import '../../../services/widgets/svc_format.dart';
import '../view_model/dues_pay_view_model.dart';

/// Aidat öde: sporcunun özeti, ödenecek aylar ve "kontrol ettim" onayı. "Ödemeye geç" kart ekranının girdisini
/// ([PaymentRequest.dues]) döner; geri dönülürse null.
class DuesPayView extends StatelessWidget {
  const DuesPayView({super.key, required this.athlete});

  final AthleteDues athlete;

  static Future<PaymentRequest?> open(BuildContext context, AthleteDues athlete) => Navigator.of(context).push<PaymentRequest>(
    MaterialPageRoute(settings: const RouteSettings(name: 'aidat-ode'), builder: (_) => DuesPayView(athlete: athlete)),
  );

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => DuesPayViewModel(athlete), child: const _Body());
}

class _Body extends StatelessWidget {
  const _Body();

  /// Özet: branş, tesis, sporcu, grup ve saat; [months] kart ekranında yazar.
  static RegistrationSummary _summary(BuildContext context, AthleteDues a, {String months = ''}) => RegistrationSummary(
    title: a.branch,
    place: a.facility,
    participant: a.name,
    forChild: a.isChild,
    details: [a.group, GroupFormat.days(context, a.days), GroupFormat.time(a.start, a.end)].where((s) => s.isNotEmpty).join(' · '),
    months: months,
  );

  void _pay(BuildContext context, DuesPayViewModel vm) {
    final locale = Localizations.localeOf(context).toString();
    final months = [for (final m in vm.selected) Fmt.monthYear(m.date, locale)].join(', ');
    Navigator.of(context).pop(
      PaymentRequest.dues(vm.target, amount: vm.total, summary: _summary(context, vm.athlete, months: months)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DuesPayViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final count = vm.selected.length;
    return Scaffold(
      backgroundColor: p.bg,
      bottomNavigationBar: StickyBottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                count == 0 ? l.aidatPayPickOne : l.aidatPaySelected(count, SvcFmt.money(context, vm.total)),
                textAlign: TextAlign.center,
                style: AppTypography.body(15, weight: FontWeight.w900, color: count == 0 ? p.errorText : p.ink),
              ),
            ),
            const SizedBox(height: 10),
            AppButton(label: l.aidatPayContinue, onPressed: vm.canPay ? () => _pay(context, vm) : null),
          ],
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.aidatPayTitle),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                AppCard(padding: const EdgeInsets.all(18), child: RegistrationSummaryView(summary: _summary(context, vm.athlete))),
                const SizedBox(height: 14),
                _MonthsCard(vm: vm),
                const SizedBox(height: 10),
                ApplyCheckRow(label: l.aidatPayConfirm, value: vm.confirmed, onChanged: (v) => vm.confirm(value: v)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ödenecek aylar: kutu + "Kasım 2026 · 600 ₺ · Gecikti".
class _MonthsCard extends StatelessWidget {
  const _MonthsCard({required this.vm});

  final DuesPayViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    // Tutar satırın içinde: ayrı sütunda büyük yazıyla ay adına yer kalmıyordu.
    String label(DuesMonth m) => [
      Fmt.monthYear(m.date, locale),
      SvcFmt.price(context, m.amount),
      if (m.status == DuesMonthStatus.overdue) l.aidatLate,
    ].join(' · ');
    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(l.aidatPayMonths, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink))),
          const SizedBox(height: 4),
          Text(l.aidatPayRule, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.4)),
          const SizedBox(height: 6),
          for (final m in vm.months)
            ApplyCheckRow(
              label: label(m),
              value: vm.isSelected(m),
              onChanged: (v) => vm.toggle(m, value: v),
            ),
        ],
      ),
    );
  }
}
