import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/training/athlete_dues.dart';
import '../../../../data/repositories/training_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/widgets/list_skeleton.dart';
import '../../../profile/widgets/profile_ui.dart';
import '../../../services/widgets/svc_format.dart';
import '../view_model/dues_view_model.dart';
import '../widgets/athlete_dues_card.dart';
import '../widgets/dues_format.dart';

/// I · Aidatlarım (tam ekran; web `hesabim/aidatlar`): eğitmenin kaydettiği sporcu kayıtları (kişinin kendisi ya da
/// çocuğu), ay ay aidat durumu ve ödeme geçmişi.
class DuesView extends StatelessWidget {
  const DuesView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (_) => DuesViewModel(sl<TrainingRepository>())..load(),
        child: const _Body(),
      );
}

class _Body extends StatelessWidget {
  const _Body();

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
              empty: (_) => EmptyState(title: l.aidatEmptyTitle, message: l.aidatEmptyMessage),
              builder: (context, data, {required offline}) => RefreshIndicator(
                onRefresh: vm.refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.paddingOf(context).bottom + 32),
                  children: [
                    if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
                    Text(l.aidatIntro, style: AppTypography.body(14, weight: FontWeight.w600, height: 1.5, color: context.palette.mut)),
                    for (final a in data.athletes) ...[const SizedBox(height: 14), AthleteDuesCard(athlete: a)],
                    if (data.payments case final payments?) ...[
                      const SizedBox(height: 26),
                      SectionHeader(title: l.aidatHistory, padding: EdgeInsets.zero),
                      const SizedBox(height: 10),
                      if (payments.isEmpty)
                        Text(l.aidatHistoryEmpty, style: AppTypography.body(14, weight: FontWeight.w700, color: context.palette.mut))
                      else
                        DividedCard(margin: EdgeInsets.zero, children: [for (final p in payments) _PaymentRow(payment: p)]),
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

/// "Ela S. E. · Yüzme", "Eylül 2026", "4 Eylül 2026 · Ödendi", sağda tutar.
class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.payment});

  final DuesPayment payment;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final locale = Localizations.localeOf(context).toString();
    final (label, color) = duesPaymentLabel(context, payment.status);
    final at = payment.at;
    return MergeSemantics(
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
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(SvcFmt.money(context, payment.amount), style: AppTypography.number(16, color: p.ink)),
          ],
        ),
      ),
    );
  }
}
