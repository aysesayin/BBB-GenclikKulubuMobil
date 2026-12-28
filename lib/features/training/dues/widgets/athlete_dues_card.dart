import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/training/athlete_dues.dart';
import '../../../../l10n/l10n.dart';
import '../../../services/widgets/group_format.dart';
import '../../../services/widgets/svc_format.dart';
import 'dues_format.dart';

/// Sporcu kartı: ad, branş · grup, tesis, gün ve saat, toplam borç, aylar. Borç varken önce yalnız ödenmemiş aylar;
/// "Tüm ayları göster" ile hepsi.
class AthleteDuesCard extends StatefulWidget {
  const AthleteDuesCard({super.key, required this.athlete, this.onPay});

  final AthleteDues athlete;

  /// "Öde"; null → ödenecek ay yok ya da online ödeme kapalı.
  final VoidCallback? onPay;

  @override
  State<AthleteDuesCard> createState() => _AthleteDuesCardState();
}

class _AthleteDuesCardState extends State<AthleteDuesCard> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final a = widget.athlete;
    final open = [for (final m in a.months) if (m.open) m];
    final months = _all || open.isEmpty ? a.months : open;
    final schedule = [GroupFormat.days(context, a.days), GroupFormat.time(a.start, a.end)].where((s) => s.isNotEmpty).join(' · ');
    final muted = AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.4);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: UnbrokenText(a.name, style: AppTypography.display(20, color: p.ink, height: 1.2))),
          const SizedBox(height: 3),
          Text([a.branch, a.group].where((s) => s.isNotEmpty).join(' · '), style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
          const SizedBox(height: 2),
          if (a.facility.isNotEmpty) Text(a.facility, style: muted),
          if (schedule.isNotEmpty) Text(schedule, style: muted),
          if (a.monthlyFee > 0) Text(l.trnMonthly(SvcFmt.price(context, a.monthlyFee)), style: muted),
          if (!a.active) ...[
            const SizedBox(height: 6),
            Text(l.aidatInactive, style: AppTypography.body(13, weight: FontWeight.w900, color: p.warningText)),
          ],
          const SizedBox(height: 14),
          _Debt(athlete: a, closed: widget.onPay == null),
          if (widget.onPay case final onPay?) ...[
            const SizedBox(height: 12),
            AppButton(label: l.aidatPay, semanticLabel: '${l.aidatPay}, ${a.name}', size: AppButtonSize.medium, onPressed: onPay),
          ],
          if (months.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (var i = 0; i < months.length; i++) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
              _MonthRow(month: months[i]),
            ],
          ],
          Wrap(
            spacing: 8,
            children: [
              if (open.isNotEmpty && open.length < a.months.length)
                _TextAction(
                  label: _all ? l.aidatOpenMonths : l.aidatAllMonths(a.months.length),
                  onTap: () => setState(() => _all = !_all),
                ),
              if (a.branchSlug.isNotEmpty)
                _TextAction(label: l.aidatBranchPage, onTap: () => context.push(Routes.trainingBranch(a.branchSlug))),
            ],
          ),
        ],
      ),
    );
  }
}

/// Toplam borç satırı; borç yoksa "Ödenmemiş ay yok". Online ödeme kapalıysa altında kapalı olduğu yazar.
class _Debt extends StatelessWidget {
  const _Debt({required this.athlete, required this.closed});

  final AthleteDues athlete;
  final bool closed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final a = athlete;
    final due = a.debt > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: due ? p.warningSoft : p.successSoft, borderRadius: BorderRadius.circular(AppRadii.md)),
      child: due
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(l.aidatDebt, style: AppTypography.body(13, weight: FontWeight.w800, color: p.warningText)),
                        if (a.overdueCount > 0)
                          Text(l.aidatOverdue(a.overdueCount), style: AppTypography.body(13, weight: FontWeight.w900, color: p.errorText)),
                      ],
                    ),
                    Text(SvcFmt.money(context, a.debt), style: AppTypography.number(22, color: p.ink)),
                  ],
                ),
                if (closed) ...[
                  const SizedBox(height: 6),
                  Text('${l.aidatClosedTitle}. ${l.aidatClosedBody}', style: AppTypography.body(13, weight: FontWeight.w700, color: p.warningText, height: 1.4)),
                ],
              ],
            )
          : Text(l.aidatNoDebt, style: AppTypography.body(14, weight: FontWeight.w900, color: p.successText)),
    );
  }
}

/// "Kasım 2026 · 600 ₺ · Son ödeme 10 Kasım" + durum hapı.
class _MonthRow extends StatelessWidget {
  const _MonthRow({required this.month});

  final DuesMonth month;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final sub = [
      if (month.amount > 0) SvcFmt.price(context, month.amount),
      if (month.open && month.dueDate != null) l.aidatDue(Fmt.dayMonth(month.dueDate!, locale)),
    ].join(' · ');
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 6,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(Fmt.monthYear(month.date, locale), style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                if (sub.isNotEmpty) Text(sub, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut)),
              ],
            ),
            DuesMonthPill(month.status),
          ],
        ),
      ),
    );
  }
}

class _TextAction extends StatelessWidget {
  const _TextAction({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(minimumSize: const Size(AppSpacing.minTouch, AppSpacing.minTouch), padding: const EdgeInsets.symmetric(horizontal: 4), foregroundColor: p.teal),
      child: Text(label, style: AppTypography.body(14, weight: FontWeight.w900, color: p.teal)),
    );
  }
}
