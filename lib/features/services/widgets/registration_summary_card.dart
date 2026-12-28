import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/services/registration_summary.dart';
import '../../../l10n/l10n.dart';
import '../../events/widgets/event_format.dart';
import 'group_format.dart';

/// Kaydın özeti: program adı ve tesis, altında Kimin için · Dönem · Seans (ya da Tarih) satırları. Onay ekranının
/// seans kartı ve ödeme ekranının üstü aynı dili konuşur. Bilinmeyen satır çizilmez.
class RegistrationSummaryView extends StatelessWidget {
  const RegistrationSummaryView({super.key, required this.summary, this.titleSize = 18});

  final RegistrationSummary summary;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final s = summary;
    final title = EventFormat.shortTitle(s.title, s.place);
    final rows = summaryRows(context, s);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: AppTypography.body(titleSize, weight: FontWeight.w900, color: p.ink, height: 1.25)),
        ),
        if (s.place.isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              AppIcon(AppIcons.pin, size: 16, color: p.teal, strokeWidth: 2.4),
              const SizedBox(width: 6),
              Expanded(child: Text(s.place, style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut))),
            ],
          ),
        ],
        if (s.waitlist) ...[
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TagBadge(label: l.svcPurchaseWaitlistTag, background: p.yelS, foreground: p.warningText, fontSize: 12),
          ),
        ],
        if (rows.isNotEmpty) ...[
          const SizedBox(height: 14),
          Divider(height: 1, thickness: 1, color: p.line),
          for (final r in rows) ...[const SizedBox(height: 14), r],
        ],
      ],
    );
  }

  /// Satırlar: Kimin için, Dönem, Seans / Tarih, düz metin ayrıntı.
  static List<Widget> summaryRows(BuildContext context, RegistrationSummary s) {
    final l = context.l10n;
    final g = s.group;
    final slot = s.slotStart;
    final dates = dateRange(context, s.startsOn, s.endsOn);
    final loc = Localizations.localeOf(context).toString();
    return [
      if (s.participant.isNotEmpty)
        SummaryRow(
          icon: AppIcons.user,
          label: l.applyConfirmWho,
          value: s.participant,
          sub: s.forParent ? l.applyConfirmParent : s.forChild ? l.applyConfirmChild : l.applyConfirmSelf,
        ),
      if (s.period.isNotEmpty || dates.isNotEmpty)
        SummaryRow(
          icon: AppIcons.calendar,
          label: l.applyConfirmPeriod,
          value: s.period.isNotEmpty ? s.period : dates,
          sub: s.period.isNotEmpty ? dates : null,
        ),
      if (g != null)
        SummaryRow(
          icon: AppIcons.clock,
          label: l.applyConfirmGroup,
          value: GroupFormat.heading(context, g),
          sub: [
            GroupFormat.ages(l, g.minAge, g.maxAge),
            GroupFormat.time(g.start, g.end),
            GroupFormat.rhythm(l, g),
          ].where((x) => x.isNotEmpty).join(' · '),
        )
      else if (s.sessionName.isNotEmpty)
        SummaryRow(icon: AppIcons.clock, label: l.applyConfirmGroup, value: s.sessionName, sub: slot == null ? null : _when(context, slot)),
      if (g == null && s.sessionName.isEmpty && slot != null)
        SummaryRow(
          icon: AppIcons.clock,
          label: l.applyConfirmDate,
          value: Fmt.pattern('EEEE d MMMM', loc).format(slot),
          sub: Fmt.time(slot, loc),
        ),
      if (s.details.isNotEmpty) SummaryRow(icon: AppIcons.info, label: l.applyConfirmDetails, value: s.details),
      if (s.months.isNotEmpty) SummaryRow(icon: AppIcons.calendar, label: l.aidatPayMonths, value: s.months),
    ];
  }

  /// "Cuma 16 Ekim · 18:00".
  static String _when(BuildContext context, DateTime d) {
    final loc = Localizations.localeOf(context).toString();
    return '${Fmt.pattern('EEEE d MMMM', loc).format(d)} · ${Fmt.time(d, loc)}';
  }

  /// "5 Oca – 28 Şub 2027"; tek gün ya da yalnız başlangıç varsa o gün; ikisi de yoksa boş.
  static String dateRange(BuildContext context, DateTime? start, DateTime? end) {
    final loc = Localizations.localeOf(context).toString();
    if (start == null) return end == null ? '' : Fmt.fullDate(end, loc);
    if (end == null || DateUtils.isSameDay(start, end)) return Fmt.fullDate(start, loc);
    final full = Fmt.pattern('d MMM yyyy', loc);
    final from = start.year == end.year ? Fmt.pattern('d MMM', loc).format(start) : full.format(start);
    return '${from.replaceAll('.', '')} – ${full.format(end).replaceAll('.', '')}';
  }
}

/// Özet satırı: turkuaz ikon kutusu, küçük gri etiket, kalın değer, gri alt satır. Ekran okuyucu tek parça okur.
class SummaryRow extends StatelessWidget {
  const SummaryRow({super.key, required this.icon, required this.label, required this.value, this.sub});

  final String icon, label, value;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sub = this.sub;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: p.tealS, borderRadius: BorderRadius.circular(11)),
            alignment: Alignment.center,
            child: AppIcon(icon, size: 18, color: p.teal, strokeWidth: 2.4),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
                const SizedBox(height: 2),
                Text(value, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink, height: 1.3)),
                if (sub != null && sub.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(sub, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.35)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
