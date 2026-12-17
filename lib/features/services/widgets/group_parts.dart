import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/services/program_application.dart';
import '../../../l10n/l10n.dart';
import 'group_format.dart';

/// Grup kartının solundaki saat bloğu: başlangıç büyük, bitiş altında. Saat yoksa takvim ikonu.
class GroupTimeBlock extends StatelessWidget {
  const GroupTimeBlock({super.key, required this.group});

  final ApplicationGroup group;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final g = group;
    return Container(
      width: 58,
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(color: p.tealS, borderRadius: BorderRadius.circular(14)),
      alignment: Alignment.center,
      child: g.start.isEmpty
          ? AppIcon(AppIcons.calendar, size: 20, color: p.ink, strokeWidth: 2.4)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(fit: BoxFit.scaleDown, child: Text(g.start, maxLines: 1, style: AppTypography.number(16, color: p.ink))),
                if (g.end.isNotEmpty)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(g.end, maxLines: 1, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
                  ),
              ],
            ),
    );
  }
}

/// Grubun ders tarihleri: "Bu grubun 8 dersi" ve tarih çipleri ("Cmt 30 Oca"); geçmiş dersler gri ve üstü çizili,
/// etikette "geçti" (yalnız renkle değil, WCAG 1.4.1).
class GroupLessonDates extends StatelessWidget {
  const GroupLessonDates({super.key, required this.dates, this.max = 16});

  final List<DateTime> dates;

  /// En çok bu kadar çip; kalanı "+N".
  final int max;

  static bool _past(DateTime d, DateTime today) => d.isBefore(today);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final loc = Localizations.localeOf(context).toString();
    final f = Fmt.pattern('E d MMM', loc);
    final long = Fmt.pattern('d MMMM EEEE', loc);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final shown = dates.take(max).toList();
    Widget chip(String text, {bool muted = false, bool past = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(10)),
      child: Text(
        text,
        style: AppTypography.body(12, weight: FontWeight.w800, color: muted || past ? p.mut : p.ink).copyWith(
          decoration: past ? TextDecoration.lineThrough : null,
          decorationColor: p.mut,
        ),
      ),
    );
    String spoken(DateTime d) => _past(d, today) ? '${long.format(d)} (${l.a11yServicesLessonPast})' : long.format(d);
    return Semantics(
      container: true,
      label: '${l.pdGroupLessons(dates.length)}: ${dates.map(spoken).join(', ')}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(AppIcons.calendar, size: 15, color: p.teal, strokeWidth: 2.4),
              const SizedBox(width: 6),
              Expanded(child: Text(l.pdGroupLessons(dates.length), style: AppTypography.body(13, weight: FontWeight.w900, color: p.ink))),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final d in shown) chip(f.format(d).replaceAll('.', ''), past: _past(d, today)),
              if (dates.length > shown.length) chip(l.pdMoreLessons('${dates.length - shown.length}'), muted: true),
            ],
          ),
        ],
      ),
    );
  }
}

/// Grupları yaşa göre bölümler: yaş aralıkları farklıysa her yaşın başlığı, değilse düz liste. [age] verilirse
/// (başvurulan kişinin yaşı) o yaşa uyan bölüm önce gelir ve "Yaşı uygun" etiketi alır.
class GroupsByAge extends StatelessWidget {
  const GroupsByAge({super.key, required this.groups, required this.itemBuilder, this.age, this.headerPadding = EdgeInsets.zero});

  final List<ApplicationGroup> groups;
  final Widget Function(ApplicationGroup group) itemBuilder;
  final int? age;
  final EdgeInsets headerPadding;

  static bool _fits(ApplicationGroup g, int age) => (g.minAge == null || age >= g.minAge!) && (g.maxAge == null || age <= g.maxAge!);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final buckets = <String, List<ApplicationGroup>>{};
    for (final g in groups) {
      buckets.putIfAbsent(GroupFormat.ages(l, g.minAge, g.maxAge), () => []).add(g);
    }
    if (buckets.length < 2) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final g in groups) itemBuilder(g)]);
    final a = age;
    final all = buckets.entries.toList();
    final fitting = a == null ? const <String>{} : {for (final e in all) if (e.value.every((g) => _fits(g, a))) e.key};
    // Uyan yaş önce; sıra başka türlü sunucununki.
    final entries = [...all.where((e) => fitting.contains(e.key)), ...all.where((e) => !fitting.contains(e.key))];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, e) in entries.indexed) ...[
          Padding(
            padding: headerPadding.add(EdgeInsets.only(top: i == 0 ? 0 : 8, bottom: 8)),
            child: Semantics(
              header: true,
              child: Row(
                children: [
                  Text(e.key.isEmpty ? l.eventAgeAll : e.key, style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink)),
                  if (fitting.contains(e.key)) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: p.grnS, borderRadius: BorderRadius.circular(AppRadii.pill)),
                      child: Text(l.pdAgeFits, style: AppTypography.body(11, weight: FontWeight.w900, color: p.grnT)),
                    ),
                  ],
                ],
              ),
            ),
          ),
          for (final g in e.value) itemBuilder(g),
        ],
      ],
    );
  }
}
